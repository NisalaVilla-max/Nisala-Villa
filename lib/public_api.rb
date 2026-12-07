# frozen_string_literal: true

require 'json'
require 'date'
require 'securerandom'
require 'openssl'
require 'thread'
require_relative 'db'
require_relative 'pricing'
require_relative 'notifications'
require_relative 'router'

module Nisala
  class PublicApi
    include HttpHelpers

    BOOKING_MUTEX = Mutex.new

    def handle(req, res, path)
      case [req.request_method, path]
      when ['GET', '/api/public/bootstrap']
        bootstrap(req, res)
      when ['GET', '/api/public/availability']
        check_availability(req, res)
      when ['POST', '/api/public/quote']
        calculate_quote(req, res)
      when ['POST', '/api/public/bookings']
        create_room_booking(req, res)
      when ['GET', '/api/public/bookings/lookup']
        lookup_booking(req, res)
      when ['POST', '/api/public/bookings/pay']
        process_payment(req, res)
      when ['POST', '/api/public/bookings/cancel']
        cancel_booking(req, res)
      when ['POST', '/api/public/day-out/bookings']
        create_day_out_booking(req, res)
      when ['POST', '/api/public/dining-reservations']
        create_dining_reservation(req, res)
      when ['POST', '/api/public/reviews']
        submit_review(req, res)
      when ['POST', '/api/public/enquiries']
        submit_enquiry(req, res)
      else
        json_response(res, 404, { error: 'Public endpoint not found' })
      end
    rescue ArgumentError => e
      json_response(res, 400, { error: e.message })
    rescue StandardError => e
      json_response(res, 500, { error: "Server error: #{e.message}" })
    end

    private

    def sanitize_room(row)
      row.merge(
        'amenities' => safe_json(row['amenities_json'], []),
        'included_services' => safe_json(row['included_services_json'], []),
        'images' => safe_json(row['images_json'], [])
      )
    end

    def safe_json(str, fallback)
      JSON.parse(str.to_s)
    rescue StandardError
      fallback
    end

    def public_settings
      rows = Db.query("SELECT key, value FROM settings WHERE key NOT IN ('smtp_password', 'smtp_user')")
      rows.each_with_object({}) { |r, h| h[r['key']] = r['value'] }
    end

    def bootstrap(_req, res)
      rooms = Db.query('SELECT * FROM room_categories WHERE active = 1 ORDER BY sort_order ASC, id ASC').map { |r| sanitize_room(r) }
      rate_plans = Db.query('SELECT * FROM rate_plans WHERE active = 1 ORDER BY sort_order ASC').map do |p|
        p.merge('inclusions' => safe_json(p['inclusions_json'], []))
      end
      extras = Db.query('SELECT * FROM extra_services WHERE active = 1 ORDER BY id ASC')
      day_out = Db.query('SELECT * FROM day_out_packages WHERE active = 1 ORDER BY sort_order ASC').map do |d|
        d.merge(
          'inclusions' => safe_json(d['inclusions_json'], []),
          'meal_options' => safe_json(d['meal_options_json'], []),
          'additional_services' => safe_json(d['additional_services_json'], [])
        )
      end
      today = Date.today.iso8601
      day_out_blocks = Db.query('SELECT block_date AS date, reason FROM day_out_blocks WHERE block_date >= ?', [today])
      day_out_booked = Db.query("SELECT check_in AS date FROM reservations WHERE booking_type = 'day_out' AND status IN ('pending', 'confirmed', 'checked_in') AND check_in >= ?", [today])

      facilities = Db.query('SELECT * FROM facilities WHERE active = 1 ORDER BY sort_order ASC').map do |f|
        f.merge('highlights' => safe_json(f['highlights_json'], []))
      end
      menu_items = Db.query('SELECT * FROM menu_items WHERE available = 1 ORDER BY sort_order ASC, id ASC')
      gallery = Db.query('SELECT * FROM gallery_items WHERE active = 1 ORDER BY sort_order ASC, id ASC')
      offers = Db.query('SELECT * FROM offers WHERE active = 1 ORDER BY id DESC')
      reviews = Db.query("SELECT id, guest_name, guest_location, rating, review_text, stay_date, photo_url, source, created_at FROM reviews WHERE status = 'approved' ORDER BY id DESC")

      # Occupied date ranges per room for public calendar display (no PII!)
      occupied_ranges = Db.query(
        "SELECT room_category_id, check_in, check_out FROM reservations
         WHERE booking_type = 'room' AND status IN ('pending', 'confirmed', 'checked_in') AND check_out >= ?",
        [today]
      )
      blocked_ranges = Db.query(
        'SELECT room_category_id, start_date AS check_in, end_date AS check_out, reason FROM room_blocks WHERE end_date >= ?',
        [today]
      )

      json_response(res, 200, {
        settings: public_settings,
        rooms: rooms,
        rate_plans: rate_plans,
        extra_services: extras,
        day_out_packages: day_out,
        day_out_unavailable_dates: (day_out_blocks.map { |r| r['date'] } + day_out_booked.map { |r| r['date'] }).uniq,
        facilities: facilities,
        menu_items: menu_items,
        gallery: gallery,
        offers: offers,
        reviews: reviews,
        room_calendar_blocks: occupied_ranges + blocked_ranges
      })
    end

    def check_availability(req, res)
      q = parse_query(req)
      ci = Pricing.parse_date(q['check_in'])
      co = Pricing.parse_date(q['check_out'])
      raise ArgumentError, 'Valid check_in and check_out dates (YYYY-MM-DD) are required' unless ci && co && co > ci
      raise ArgumentError, 'Check-in date cannot be in the past' if ci < Date.today

      adults = [q['adults'].to_i, 1].max
      children = [q['children'].to_i, 0].max
      rate_plan_id = q['rate_plan_id'].to_i
      rate_plan = if rate_plan_id.positive?
                    Db.query_one('SELECT * FROM rate_plans WHERE id = ? AND active = 1', [rate_plan_id])
                  else
                    Db.query_one('SELECT * FROM rate_plans WHERE active = 1 ORDER BY sort_order ASC LIMIT 1')
                  end
      promo_code = q['promo_code'].to_s

      rooms = Db.query('SELECT * FROM room_categories WHERE active = 1 ORDER BY sort_order ASC')
      results = rooms.map do |room|
        avail = Pricing.available_units_for_range(room, ci, co)
        fits_occupancy = (adults + children) <= room['max_occupancy'].to_i
        quote = nil
        if fits_occupancy
          quote = Pricing.calculate_room_quote(
            room: room,
            rate_plan: rate_plan,
            check_in: ci,
            check_out: co,
            adults: adults,
            children: children,
            promo_code: promo_code
          )
        end
        sanitize_room(room).merge(
          'availability' => avail,
          'fits_occupancy' => fits_occupancy,
          'is_available' => avail[:available_units].positive? && fits_occupancy,
          'quote' => quote
        )
      end

      json_response(res, 200, {
        check_in: ci.iso8601,
        check_out: co.iso8601,
        nights: (co - ci).to_i,
        adults: adults,
        children: children,
        rate_plan: rate_plan,
        rooms: results
      })
    end

    def calculate_quote(req, res)
      body = parse_json_body(req)
      room = Db.query_one('SELECT * FROM room_categories WHERE id = ? AND active = 1', [body['room_category_id'].to_i])
      raise ArgumentError, 'Room category not found' unless room

      rate_plan = Db.query_one('SELECT * FROM rate_plans WHERE id = ? AND active = 1', [body['rate_plan_id'].to_i])
      rate_plan ||= Db.query_one('SELECT * FROM rate_plans WHERE active = 1 ORDER BY sort_order ASC LIMIT 1')

      quote = Pricing.calculate_room_quote(
        room: room,
        rate_plan: rate_plan,
        check_in: body['check_in'],
        check_out: body['check_out'],
        adults: body['adults'] || 2,
        children: body['children'] || 0,
        extra_service_ids: body['extra_service_ids'] || [],
        promo_code: body['promo_code'].to_s
      )
      avail = Pricing.available_units_for_range(room, Pricing.parse_date(body['check_in']), Pricing.parse_date(body['check_out']))
      json_response(res, 200, { quote: quote, availability: avail })
    end

    def create_room_booking(req, res)
      body = parse_json_body(req)
      guest_name = body['full_name'].to_s.strip
      email = body['email'].to_s.strip
      phone = body['phone'].to_s.strip
      raise ArgumentError, 'Full name, valid email, and phone number are required' if guest_name.empty? || !email.include?('@') || phone.empty?

      ci = Pricing.parse_date(body['check_in'])
      co = Pricing.parse_date(body['check_out'])
      raise ArgumentError, 'Valid check-in and check-out dates are required' unless ci && co && co > ci
      raise ArgumentError, 'Check-in date cannot be in the past' if ci < Date.today

      payment_method = body['payment_method'].to_s
      payment_method = 'pay_at_property' unless %w[payhere_gateway bank_transfer pay_at_property].include?(payment_method)

      room_id = body['room_category_id'].to_i
      rate_plan_id = body['rate_plan_id'].to_i

      created = nil
      guest_row = nil
      room = nil
      quote = nil

      BOOKING_MUTEX.synchronize do
        room = Db.query_one('SELECT * FROM room_categories WHERE id = ? AND active = 1', [room_id])
        raise ArgumentError, 'Selected room category does not exist' unless room

        rate_plan = Db.query_one('SELECT * FROM rate_plans WHERE id = ? AND active = 1', [rate_plan_id])
        rate_plan ||= Db.query_one('SELECT * FROM rate_plans WHERE active = 1 ORDER BY sort_order ASC LIMIT 1')

        avail = Pricing.available_units_for_range(room, ci, co)
        if avail[:available_units] <= 0
          return json_response(res, 409, { error: 'Sorry, this cottage has just been reserved or blocked for the selected dates. Please choose alternative dates.' })
        end

        quote = Pricing.calculate_room_quote(
          room: room,
          rate_plan: rate_plan,
          check_in: ci,
          check_out: co,
          adults: body['adults'] || 2,
          children: body['children'] || 0,
          extra_service_ids: body['extra_service_ids'] || [],
          promo_code: body['promo_code'].to_s
        )

        # Upsert guest by email
        existing_guest = Db.query_one('SELECT * FROM guests WHERE LOWER(email) = LOWER(?) LIMIT 1', [email])
        guest_id = if existing_guest
                     Db.execute(
                       'UPDATE guests SET full_name = ?, phone = ?, country = ?, updated_at = datetime(\'now\') WHERE id = ?',
                       [guest_name, phone, body['country'].to_s.strip.empty? ? existing_guest['country'] : body['country'].to_s.strip, existing_guest['id']]
                     )
                     existing_guest['id'].to_i
                   else
                     Db.insert(
                       'INSERT INTO guests (full_name, email, phone, country) VALUES (?, ?, ?, ?)',
                       [guest_name, email, phone, body['country'].to_s.strip.empty? ? 'Sri Lanka' : body['country'].to_s.strip]
                     )
                   end
        guest_row = Db.query_one('SELECT * FROM guests WHERE id = ?', [guest_id])

        ref = generate_reference('NV')
        initial_status = payment_method == 'pay_at_property' ? 'confirmed' : 'pending'
        res_id = Db.insert(
          'INSERT INTO reservations (reference_no, booking_type, room_category_id, rate_plan_id, guest_id, check_in, check_out, adults, children, nights, extra_persons, extras_json, pricing_breakdown_json, base_amount_lkr, extras_amount_lkr, discount_amount_lkr, total_amount_lkr, paid_amount_lkr, payment_method, payment_status, status, booking_source, promo_code, special_requests) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [
            ref, 'room', room['id'].to_i, rate_plan ? rate_plan['id'].to_i : nil, guest_id,
            ci.iso8601, co.iso8601, quote[:adults], quote[:children], quote[:nights], quote[:extra_persons],
            JSON.generate(quote[:selected_extras]), JSON.generate(quote),
            quote[:base_amount_lkr], quote[:extras_amount_lkr], quote[:discount_amount_lkr], quote[:total_amount_lkr],
            0, payment_method, 'pending', initial_status, 'website',
            body['promo_code'].to_s.strip.upcase, body['special_requests'].to_s.strip
          ]
        )
        created = Db.query_one('SELECT * FROM reservations WHERE id = ?', [res_id])
      end

      return unless created

      wa_url = Notifications.notify_booking_created(reservation: created, guest: guest_row, item_name: room['name'])
      settings = public_settings

      json_response(res, 201, {
        reservation: created,
        guest: guest_row,
        item_name: room['name'],
        quote: quote,
        whatsapp_url: wa_url,
        cancellation_policy: settings['cancellation_policy'],
        bank_details: settings['payment_bank_details'],
        payhere_config: {
          merchant_id: settings['payhere_merchant_id'],
          mode: settings['payhere_mode'],
          order_id: created['reference_no'],
          amount_lkr: created['total_amount_lkr'],
          currency: 'LKR'
        }
      })
    end

    def lookup_booking(req, res)
      q = parse_query(req)
      ref = q['ref'].to_s.strip.upcase
      email = q['email'].to_s.strip.downcase
      raise ArgumentError, 'Booking reference and email are required' if ref.empty? || email.empty?

      row = Db.query_one(
        "SELECT r.*, g.full_name, g.email, g.phone, g.country,
                rc.name AS room_name, rp.name AS rate_plan_name, dp.name AS day_out_name
         FROM reservations r
         JOIN guests g ON g.id = r.guest_id
         LEFT JOIN room_categories rc ON rc.id = r.room_category_id
         LEFT JOIN rate_plans rp ON rp.id = r.rate_plan_id
         LEFT JOIN day_out_packages dp ON dp.id = r.day_out_package_id
         WHERE UPPER(r.reference_no) = ? AND LOWER(g.email) = ?",
        [ref, email]
      )
      return json_response(res, 404, { error: 'No reservation matched that reference number and email address' }) unless row

      payments = Db.query('SELECT * FROM payments WHERE reservation_id = ? ORDER BY id DESC', [row['id']])
      settings = public_settings
      json_response(res, 200, {
        reservation: row.merge(
          'extras' => safe_json(row['extras_json'], []),
          'pricing_breakdown' => safe_json(row['pricing_breakdown_json'], {})
        ),
        payments: payments,
        cancellation_policy: settings['cancellation_policy'],
        bank_details: settings['payment_bank_details']
      })
    end

    def process_payment(req, res)
      body = parse_json_body(req)
      ref = body['reference_no'].to_s.strip.upcase
      email = body['email'].to_s.strip.downcase
      method = body['payment_method'].to_s
      gateway_ref = body['gateway_ref'].to_s.strip
      raise ArgumentError, 'Booking reference and email are required' if ref.empty? || email.empty?

      row = Db.query_one(
        'SELECT r.*, g.email, g.full_name FROM reservations r JOIN guests g ON g.id = r.guest_id WHERE UPPER(r.reference_no) = ? AND LOWER(g.email) = ?',
        [ref, email]
      )
      return json_response(res, 404, { error: 'Reservation not found' }) unless row
      return json_response(res, 400, { error: 'Cannot pay for a cancelled reservation' }) if row['status'] == 'cancelled'

      amount = row['total_amount_lkr'].to_i
      if method == 'payhere_gateway'
        tx_ref = gateway_ref.empty? ? "PH-LKR-#{SecureRandom.hex(4).upcase}" : gateway_ref
        Db.insert(
          'INSERT INTO payments (reservation_id, amount_lkr, method, gateway_ref, status, notes) VALUES (?, ?, ?, ?, ?, ?)',
          [row['id'], amount, 'payhere_gateway', tx_ref, 'completed', 'Online payment via Sri Lankan PayHere checkout']
        )
        Db.execute(
          "UPDATE reservations SET paid_amount_lkr = ?, payment_status = 'paid', payment_method = 'payhere_gateway', status = CASE WHEN status = 'pending' THEN 'confirmed' ELSE status END, updated_at = datetime('now') WHERE id = ?",
          [amount, row['id']]
        )
        Notifications.dispatch(
          event_type: 'payment_confirmed',
          recipient: row['email'],
          subject: "Payment Received – #{row['reference_no']} | NISALA VILLA",
          body: "Dear #{row['full_name']},\n\nWe confirm receipt of LKR #{amount} via online payment (Ref: #{tx_ref}) for reservation #{row['reference_no']}. Your booking is now Confirmed.\n\nWarm regards,\nNISALA VILLA",
          channel: 'email'
        )
      elsif method == 'bank_transfer'
        raise ArgumentError, 'Please enter your bank transfer reference number' if gateway_ref.empty?
        Db.insert(
          'INSERT INTO payments (reservation_id, amount_lkr, method, gateway_ref, status, notes) VALUES (?, ?, ?, ?, ?, ?)',
          [row['id'], amount, 'bank_transfer', gateway_ref, 'pending_verification', 'Guest submitted Sri Lanka bank transfer reference']
        )
        Db.execute(
          "UPDATE reservations SET payment_method = 'bank_transfer', updated_at = datetime('now') WHERE id = ?",
          [row['id']]
        )
        Notifications.dispatch(
          event_type: 'bank_transfer_submitted',
          recipient: public_settings['admin_notification_email'] || 'admin',
          subject: "[Bank Transfer Submitted] #{row['reference_no']}",
          body: "Guest #{row['full_name']} submitted bank transfer ref '#{gateway_ref}' for #{row['reference_no']} (LKR #{amount}). Verify and mark paid in Admin.",
          channel: 'admin_alert'
        )
      else
        raise ArgumentError, 'Unsupported payment method'
      end

      updated = Db.query_one('SELECT * FROM reservations WHERE id = ?', [row['id']])
      json_response(res, 200, { reservation: updated, message: 'Payment update recorded successfully' })
    end

    def cancel_booking(req, res)
      body = parse_json_body(req)
      ref = body['reference_no'].to_s.strip.upcase
      email = body['email'].to_s.strip.downcase
      reason = body['reason'].to_s.strip

      row = Db.query_one(
        'SELECT r.*, g.email, g.full_name FROM reservations r JOIN guests g ON g.id = r.guest_id WHERE UPPER(r.reference_no) = ? AND LOWER(g.email) = ?',
        [ref, email]
      )
      return json_response(res, 404, { error: 'Reservation not found' }) unless row
      return json_response(res, 400, { error: 'Reservation is already cancelled' }) if row['status'] == 'cancelled'
      return json_response(res, 400, { error: 'Checked-in or completed stays cannot be cancelled online' }) if %w[checked_in checked_out].include?(row['status'])

      Db.execute(
        "UPDATE reservations SET status = 'cancelled', cancellation_reason = ?, updated_at = datetime('now') WHERE id = ?",
        [reason.empty? ? 'Cancelled by guest online' : reason, row['id']]
      )

      Notifications.dispatch(
        event_type: 'booking_cancelled',
        recipient: row['email'],
        subject: "Reservation Cancelled – #{row['reference_no']} | NISALA VILLA",
        body: "Dear #{row['full_name']},\n\nYour reservation #{row['reference_no']} has been cancelled as requested.\nReason: #{reason.empty? ? 'Guest request' : reason}\n\nWarm regards,\nNISALA VILLA",
        channel: 'email'
      )
      Notifications.dispatch(
        event_type: 'admin_booking_cancelled',
        recipient: public_settings['admin_notification_email'] || 'admin',
        subject: "[Booking Cancelled] #{row['reference_no']}",
        body: "Guest #{row['full_name']} cancelled reservation #{row['reference_no']}.",
        channel: 'admin_alert'
      )

      json_response(res, 200, { message: 'Reservation cancelled and availability updated', reference_no: row['reference_no'] })
    end

    def create_day_out_booking(req, res)
      body = parse_json_body(req)
      guest_name = body['full_name'].to_s.strip
      email = body['email'].to_s.strip
      phone = body['phone'].to_s.strip
      raise ArgumentError, 'Full name, valid email, and phone are required' if guest_name.empty? || !email.include?('@') || phone.empty?

      event_date = Pricing.parse_date(body['event_date'])
      raise ArgumentError, 'Valid Day Out date is required' unless event_date && event_date >= Date.today

      guests_count = body['guests_count'].to_i
      raise ArgumentError, 'Guests count must be at least 1' if guests_count < 1

      pkg_id = body['package_id'].to_i
      payment_method = %w[payhere_gateway bank_transfer pay_at_property].include?(body['payment_method'].to_s) ? body['payment_method'].to_s : 'pay_at_property'

      created = nil
      guest_row = nil
      pkg = nil

      BOOKING_MUTEX.synchronize do
        pkg = Db.query_one('SELECT * FROM day_out_packages WHERE id = ? AND active = 1', [pkg_id])
        pkg ||= Db.query_one('SELECT * FROM day_out_packages WHERE active = 1 ORDER BY sort_order ASC LIMIT 1')
        raise ArgumentError, 'Day Out package not found' unless pkg
        raise ArgumentError, "Maximum group capacity is #{pkg['max_guests']} guests" if guests_count > pkg['max_guests'].to_i

        d_str = event_date.iso8601
        blocked = Db.query_one('SELECT * FROM day_out_blocks WHERE block_date = ?', [d_str])
        existing = Db.query_one("SELECT id FROM reservations WHERE booking_type = 'day_out' AND check_in = ? AND status IN ('pending', 'confirmed', 'checked_in')", [d_str])
        if blocked || existing
          return json_response(res, 409, { error: 'Sorry, this date is already reserved or blocked for Day Out bookings. Please select another date.' })
        end

        meal_options = safe_json(pkg['meal_options_json'], [])
        add_services = safe_json(pkg['additional_services_json'], [])
        selected_meal = meal_options.find { |m| m['name'] == body['meal_option'].to_s }
        meal_total = selected_meal ? selected_meal['price_lkr'].to_i * guests_count : 0

        selected_addons = Array(body['additional_services']).map(&:to_s)
        addons_total = add_services.select { |a| selected_addons.include?(a['name']) }.sum { |a| a['price_lkr'].to_i }

        base_price = pkg['price_lkr'].to_i
        total_amount = base_price + meal_total + addons_total

        existing_guest = Db.query_one('SELECT * FROM guests WHERE LOWER(email) = LOWER(?) LIMIT 1', [email])
        guest_id = if existing_guest
                     Db.execute('UPDATE guests SET full_name = ?, phone = ?, updated_at = datetime(\'now\') WHERE id = ?', [guest_name, phone, existing_guest['id']])
                     existing_guest['id'].to_i
                   else
                     Db.insert('INSERT INTO guests (full_name, email, phone, country) VALUES (?, ?, ?, ?)', [guest_name, email, phone, 'Sri Lanka'])
                   end
        guest_row = Db.query_one('SELECT * FROM guests WHERE id = ?', [guest_id])

        ref = generate_reference('NV-DAY')
        extras_payload = {
          meal_option: selected_meal ? selected_meal['name'] : 'Self-Catering / Kitchen & BBQ Access',
          meal_total_lkr: meal_total,
          additional_services: selected_addons,
          addons_total_lkr: addons_total,
          operating_hours: pkg['operating_hours']
        }

        res_id = Db.insert(
          'INSERT INTO reservations (reference_no, booking_type, day_out_package_id, guest_id, check_in, check_out, adults, children, nights, extras_json, base_amount_lkr, extras_amount_lkr, discount_amount_lkr, total_amount_lkr, paid_amount_lkr, payment_method, payment_status, status, booking_source, special_requests) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [
            ref, 'day_out', pkg['id'].to_i, guest_id, d_str, d_str, guests_count, 0, 1,
            JSON.generate(extras_payload), base_price, meal_total + addons_total, 0, total_amount, 0,
            payment_method, 'pending', payment_method == 'pay_at_property' ? 'confirmed' : 'pending',
            'website', body['special_requests'].to_s.strip
          ]
        )
        created = Db.query_one('SELECT * FROM reservations WHERE id = ?', [res_id])
      end

      return unless created

      wa_url = Notifications.notify_booking_created(reservation: created, guest: guest_row, item_name: "#{pkg['name']} (#{pkg['operating_hours']})")
      json_response(res, 201, {
        reservation: created,
        guest: guest_row,
        package_name: pkg['name'],
        whatsapp_url: wa_url,
        bank_details: public_settings['payment_bank_details']
      })
    end

    def create_dining_reservation(req, res)
      body = parse_json_body(req)
      name = body['guest_name'].to_s.strip
      email = body['email'].to_s.strip
      phone = body['phone'].to_s.strip
      date = Pricing.parse_date(body['reservation_date'])
      slot = body['meal_slot'].to_s.strip
      guests_count = [body['guests_count'].to_i, 1].max
      experience = body['dining_experience'].to_s.strip
      experience = 'Restaurant Table' if experience.empty?

      raise ArgumentError, 'Guest name, email, phone, valid date, and meal slot are required' if name.empty? || !email.include?('@') || phone.empty? || !date || slot.empty?

      ref = generate_reference('NV-DIN')
      id = Db.insert(
        'INSERT INTO dining_reservations (reference_no, guest_name, email, phone, reservation_date, meal_slot, guests_count, dining_experience, special_requests) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [ref, name, email, phone, date.iso8601, slot, guests_count, experience, body['special_requests'].to_s.strip]
      )
      record = Db.query_one('SELECT * FROM dining_reservations WHERE id = ?', [id])

      Notifications.dispatch(
        event_type: 'dining_reservation',
        recipient: email,
        subject: "Dining Reservation Request – #{ref} | NISALA VILLA",
        body: "Dear #{name},\n\nThank you for your dining request at NISALA VILLA:\nReference: #{ref}\nExperience: #{experience}\nDate: #{date.iso8601} (#{slot})\nGuests: #{guests_count}\n\nOur culinary team will confirm shortly.",
        channel: 'email'
      )
      Notifications.dispatch(
        event_type: 'admin_dining_reservation',
        recipient: public_settings['admin_notification_email'] || 'admin',
        subject: "[Dining Request] #{ref} – #{name}",
        body: "#{name} (#{phone}) requested #{experience} on #{date.iso8601} (#{slot}) for #{guests_count} guests.",
        channel: 'admin_alert'
      )

      json_response(res, 201, { dining_reservation: record })
    end

    def submit_review(req, res)
      body = parse_json_body(req)
      name = body['guest_name'].to_s.strip
      text = body['review_text'].to_s.strip
      rating = body['rating'].to_i
      raise ArgumentError, 'Name, rating (1–5), and review text are required' if name.empty? || text.empty? || rating < 1 || rating > 5

      id = Db.insert(
        'INSERT INTO reviews (guest_name, guest_location, rating, review_text, stay_date, photo_url, source, status) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [name, body['guest_location'].to_s.strip, rating, text, body['stay_date'].to_s.strip, body['photo_url'].to_s.strip, 'website', 'pending']
      )
      Notifications.dispatch(
        event_type: 'new_review_pending',
        recipient: public_settings['admin_notification_email'] || 'admin',
        subject: "[New Guest Review Pending Approval] #{rating}★ from #{name}",
        body: "Review from #{name}: \"#{text}\". Please approve or reject in the Admin Dashboard.",
        channel: 'admin_alert'
      )
      json_response(res, 201, { id: id, message: 'Thank you! Your review has been submitted for verification.' })
    end

    def submit_enquiry(req, res)
      body = parse_json_body(req)
      name = body['name'].to_s.strip
      email = body['email'].to_s.strip
      message = body['message'].to_s.strip
      raise ArgumentError, 'Name, valid email, and message are required' if name.empty? || !email.include?('@') || message.empty?

      id = Db.insert(
        'INSERT INTO enquiries (name, email, phone, subject, message) VALUES (?, ?, ?, ?, ?)',
        [name, email, body['phone'].to_s.strip, body['subject'].to_s.strip.empty? ? 'Website Enquiry' : body['subject'].to_s.strip, message]
      )
      Notifications.dispatch(
        event_type: 'new_enquiry',
        recipient: public_settings['admin_notification_email'] || 'admin',
        subject: "[Website Enquiry] #{body['subject'].to_s.empty? ? name : body['subject']}",
        body: "From: #{name} (#{email}, #{body['phone']})\n\n#{message}",
        channel: 'admin_alert'
      )
      json_response(res, 201, { id: id, message: 'Thank you for reaching out. Our team will respond shortly.' })
    end
  end
end
