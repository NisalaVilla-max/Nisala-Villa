# frozen_string_literal: true

require 'json'
require 'date'
require 'csv'
require 'base64'
require 'securerandom'
require 'fileutils'
require 'erb'
require_relative 'db'
require_relative 'auth'
require_relative 'pricing'
require_relative 'notifications'
require_relative 'router'
require_relative 'public_api'

module Nisala
  class AdminApi
    include HttpHelpers

    UPLOAD_DIR = File.expand_path('../public/uploads', __dir__)
    ALLOWED_UPLOAD_EXTS = %w[.jpg .jpeg .png .webp .mp4 .webm].freeze

    def handle(req, res, path)
      case [req.request_method, path]
      when ['POST', '/api/admin/login']
        return login(req, res)
      when ['POST', '/api/admin/logout']
        return logout(req, res)
      when ['GET', '/api/admin/me']
        return me(req, res)
      end

      user = require_admin!(req, res)
      return unless user

      case [req.request_method, path]
      when ['GET', '/api/admin/overview']
        overview(req, res)
      when ['GET', '/api/admin/reservations']
        list_reservations(req, res)
      when ['POST', '/api/admin/reservations']
        create_manual_reservation(req, res)
      when ['GET', '/api/admin/rooms']
        list_rooms(req, res)
      when ['POST', '/api/admin/rooms']
        save_room(req, res, nil)
      when ['GET', '/api/admin/room-blocks']
        json_response(res, 200, { blocks: Db.query('SELECT rb.*, rc.name AS room_name FROM room_blocks rb JOIN room_categories rc ON rc.id = rb.room_category_id ORDER BY rb.start_date DESC') })
      when ['POST', '/api/admin/room-blocks']
        create_room_block(req, res)
      when ['GET', '/api/admin/rate-plans']
        json_response(res, 200, { rate_plans: Db.query('SELECT * FROM rate_plans ORDER BY sort_order ASC, id ASC') })
      when ['POST', '/api/admin/rate-plans']
        save_rate_plan(req, res, nil)
      when ['GET', '/api/admin/seasonal-rules']
        json_response(res, 200, { seasonal_rules: Db.query('SELECT * FROM seasonal_rules ORDER BY start_date ASC') })
      when ['POST', '/api/admin/seasonal-rules']
        save_seasonal_rule(req, res, nil)
      when ['GET', '/api/admin/extra-services']
        json_response(res, 200, { extra_services: Db.query('SELECT * FROM extra_services ORDER BY id ASC') })
      when ['POST', '/api/admin/extra-services']
        save_extra_service(req, res, nil)
      when ['GET', '/api/admin/day-out-packages']
        json_response(res, 200, { packages: Db.query('SELECT * FROM day_out_packages ORDER BY sort_order ASC, id ASC') })
      when ['POST', '/api/admin/day-out-packages']
        save_day_out_package(req, res, nil)
      when ['GET', '/api/admin/day-out-blocks']
        json_response(res, 200, { blocks: Db.query('SELECT * FROM day_out_blocks ORDER BY block_date ASC') })
      when ['POST', '/api/admin/day-out-blocks']
        create_day_out_block(req, res)
      when ['GET', '/api/admin/guests']
        list_guests(req, res)
      when ['GET', '/api/admin/settings']
        json_response(res, 200, { settings: Db.query('SELECT key, value, category, label FROM settings ORDER BY category ASC, key ASC') })
      when ['PUT', '/api/admin/settings']
        update_settings(req, res)
      when ['POST', '/api/admin/upload']
        handle_upload(req, res)
      when ['GET', '/api/admin/facilities']
        json_response(res, 200, { facilities: Db.query('SELECT * FROM facilities ORDER BY sort_order ASC, id ASC') })
      when ['POST', '/api/admin/facilities']
        save_facility(req, res, nil)
      when ['GET', '/api/admin/offers']
        json_response(res, 200, { offers: Db.query('SELECT * FROM offers ORDER BY id DESC') })
      when ['POST', '/api/admin/offers']
        save_offer(req, res, nil)
      when ['GET', '/api/admin/menu']
        json_response(res, 200, { menu_items: Db.query('SELECT * FROM menu_items ORDER BY sort_order ASC, id ASC') })
      when ['POST', '/api/admin/menu']
        save_menu_item(req, res, nil)
      when ['GET', '/api/admin/dining-reservations']
        json_response(res, 200, { dining_reservations: Db.query('SELECT * FROM dining_reservations ORDER BY reservation_date DESC, id DESC') })
      when ['GET', '/api/admin/gallery']
        json_response(res, 200, { gallery: Db.query('SELECT * FROM gallery_items ORDER BY sort_order ASC, id DESC') })
      when ['POST', '/api/admin/gallery']
        save_gallery_item(req, res, nil)
      when ['GET', '/api/admin/reviews']
        json_response(res, 200, { reviews: Db.query('SELECT * FROM reviews ORDER BY id DESC') })
      when ['GET', '/api/admin/enquiries']
        json_response(res, 200, { enquiries: Db.query('SELECT * FROM enquiries ORDER BY id DESC') })
      when ['GET', '/api/admin/notifications']
        json_response(res, 200, { notifications: Db.query('SELECT * FROM notifications_log ORDER BY id DESC LIMIT 100') })
      when ['GET', '/api/admin/users']
        return unless require_admin!(req, res, allowed_roles: %w[super_admin])
        json_response(res, 200, { users: Db.query('SELECT id, username, email, full_name, role, active, last_login_at, created_at FROM users ORDER BY id ASC') })
      when ['POST', '/api/admin/users']
        return unless require_admin!(req, res, allowed_roles: %w[super_admin])
        create_user(req, res)
      when ['GET', '/api/admin/reports/financial']
        financial_report(req, res)
      when ['GET', '/api/admin/reports/export.csv']
        export_financial_csv(req, res)
      when ['GET', '/api/admin/reports/print']
        print_financial_report(req, res)
      when ['GET', '/api/admin/backup']
        return unless require_admin!(req, res, allowed_roles: %w[super_admin manager])
        download_backup(req, res)
      else
        handle_dynamic_routes(req, res, path, user)
      end
    rescue ArgumentError => e
      json_response(res, 400, { error: e.message })
    rescue StandardError => e
      json_response(res, 500, { error: "Admin API error: #{e.message}" })
    end

    private

    def handle_dynamic_routes(req, res, path, user)
      case path
      when %r{^/api/admin/reservations/(\d+)$}
        id = Regexp.last_match(1).to_i
        return update_reservation(req, res, id) if req.request_method == 'PUT'
        if req.request_method == 'DELETE'
          return unless require_admin!(req, res, allowed_roles: %w[super_admin manager])
          Db.execute('DELETE FROM reservations WHERE id = ?', [id])
          return json_response(res, 200, { deleted: true })
        end
      when %r{^/api/admin/reservations/(\d+)/status$}
        return update_reservation_status(req, res, Regexp.last_match(1).to_i) if req.request_method == 'POST'
      when %r{^/api/admin/reservations/(\d+)/payment$}
        return record_payment(req, res, Regexp.last_match(1).to_i) if req.request_method == 'POST'
      when %r{^/api/admin/rooms/(\d+)$}
        id = Regexp.last_match(1).to_i
        return save_room(req, res, id) if req.request_method == 'PUT'
        if req.request_method == 'DELETE'
          Db.execute('DELETE FROM room_categories WHERE id = ?', [id])
          return json_response(res, 200, { deleted: true })
        end
      when %r{^/api/admin/room-blocks/(\d+)$}
        if req.request_method == 'DELETE'
          Db.execute('DELETE FROM room_blocks WHERE id = ?', [Regexp.last_match(1).to_i])
          return json_response(res, 200, { deleted: true })
        end
      when %r{^/api/admin/rate-plans/(\d+)$}
        id = Regexp.last_match(1).to_i
        return save_rate_plan(req, res, id) if req.request_method == 'PUT'
        if req.request_method == 'DELETE'
          Db.execute('DELETE FROM rate_plans WHERE id = ?', [id])
          return json_response(res, 200, { deleted: true })
        end
      when %r{^/api/admin/seasonal-rules/(\d+)$}
        id = Regexp.last_match(1).to_i
        return save_seasonal_rule(req, res, id) if req.request_method == 'PUT'
        if req.request_method == 'DELETE'
          Db.execute('DELETE FROM seasonal_rules WHERE id = ?', [id])
          return json_response(res, 200, { deleted: true })
        end
      when %r{^/api/admin/extra-services/(\d+)$}
        id = Regexp.last_match(1).to_i
        return save_extra_service(req, res, id) if req.request_method == 'PUT'
        if req.request_method == 'DELETE'
          Db.execute('DELETE FROM extra_services WHERE id = ?', [id])
          return json_response(res, 200, { deleted: true })
        end
      when %r{^/api/admin/day-out-packages/(\d+)$}
        id = Regexp.last_match(1).to_i
        return save_day_out_package(req, res, id) if req.request_method == 'PUT'
        if req.request_method == 'DELETE'
          Db.execute('DELETE FROM day_out_packages WHERE id = ?', [id])
          return json_response(res, 200, { deleted: true })
        end
      when %r{^/api/admin/day-out-blocks/(\d+)$}
        if req.request_method == 'DELETE'
          Db.execute('DELETE FROM day_out_blocks WHERE id = ?', [Regexp.last_match(1).to_i])
          return json_response(res, 200, { deleted: true })
        end
      when %r{^/api/admin/guests/(\d+)/history$}
        if req.request_method == 'GET'
          id = Regexp.last_match(1).to_i
          guest = Db.query_one('SELECT * FROM guests WHERE id = ?', [id])
          return json_response(res, 404, { error: 'Guest not found' }) unless guest
          history = Db.query(
            'SELECT r.*, rc.name AS room_name, dp.name AS day_out_name FROM reservations r LEFT JOIN room_categories rc ON rc.id = r.room_category_id LEFT JOIN day_out_packages dp ON dp.id = r.day_out_package_id WHERE r.guest_id = ? ORDER BY r.created_at DESC',
            [id]
          )
          return json_response(res, 200, { guest: guest, reservations: history })
        end
      when %r{^/api/admin/guests/(\d+)$}
        if req.request_method == 'PUT'
          id = Regexp.last_match(1).to_i
          b = parse_json_body(req)
          Db.execute(
            'UPDATE guests SET full_name = ?, email = ?, phone = ?, country = ?, notes = ?, updated_at = datetime(\'now\') WHERE id = ?',
            [b['full_name'].to_s, b['email'].to_s, b['phone'].to_s, b['country'].to_s, b['notes'].to_s, id]
          )
          return json_response(res, 200, { guest: Db.query_one('SELECT * FROM guests WHERE id = ?', [id]) })
        end
      when %r{^/api/admin/facilities/(\d+)$}
        id = Regexp.last_match(1).to_i
        return save_facility(req, res, id) if req.request_method == 'PUT'
        if req.request_method == 'DELETE'
          Db.execute('DELETE FROM facilities WHERE id = ?', [id])
          return json_response(res, 200, { deleted: true })
        end
      when %r{^/api/admin/offers/(\d+)$}
        id = Regexp.last_match(1).to_i
        return save_offer(req, res, id) if req.request_method == 'PUT'
        if req.request_method == 'DELETE'
          Db.execute('DELETE FROM offers WHERE id = ?', [id])
          return json_response(res, 200, { deleted: true })
        end
      when %r{^/api/admin/menu/(\d+)$}
        id = Regexp.last_match(1).to_i
        return save_menu_item(req, res, id) if req.request_method == 'PUT'
        if req.request_method == 'DELETE'
          Db.execute('DELETE FROM menu_items WHERE id = ?', [id])
          return json_response(res, 200, { deleted: true })
        end
      when %r{^/api/admin/dining-reservations/(\d+)/status$}
        if req.request_method == 'POST'
          id = Regexp.last_match(1).to_i
          b = parse_json_body(req)
          status = %w[pending confirmed cancelled].include?(b['status']) ? b['status'] : 'confirmed'
          Db.execute('UPDATE dining_reservations SET status = ? WHERE id = ?', [status, id])
          return json_response(res, 200, { dining_reservation: Db.query_one('SELECT * FROM dining_reservations WHERE id = ?', [id]) })
        end
      when %r{^/api/admin/gallery/(\d+)$}
        id = Regexp.last_match(1).to_i
        return save_gallery_item(req, res, id) if req.request_method == 'PUT'
        if req.request_method == 'DELETE'
          Db.execute('DELETE FROM gallery_items WHERE id = ?', [id])
          return json_response(res, 200, { deleted: true })
        end
      when %r{^/api/admin/reviews/(\d+)$}
        id = Regexp.last_match(1).to_i
        if req.request_method == 'PUT'
          b = parse_json_body(req)
          status = %w[pending approved rejected].include?(b['status']) ? b['status'] : 'approved'
          Db.execute('UPDATE reviews SET status = ? WHERE id = ?', [status, id])
          return json_response(res, 200, { review: Db.query_one('SELECT * FROM reviews WHERE id = ?', [id]) })
        elsif req.request_method == 'DELETE'
          Db.execute('DELETE FROM reviews WHERE id = ?', [id])
          return json_response(res, 200, { deleted: true })
        end
      when %r{^/api/admin/enquiries/(\d+)$}
        id = Regexp.last_match(1).to_i
        if req.request_method == 'PUT'
          b = parse_json_body(req)
          status = %w[new replied archived].include?(b['status']) ? b['status'] : 'replied'
          Db.execute('UPDATE enquiries SET status = ? WHERE id = ?', [status, id])
          return json_response(res, 200, { enquiry: Db.query_one('SELECT * FROM enquiries WHERE id = ?', [id]) })
        end
      when %r{^/api/admin/users/(\d+)$}
        return unless require_admin!(req, res, allowed_roles: %w[super_admin])
        id = Regexp.last_match(1).to_i
        if req.request_method == 'PUT'
          b = parse_json_body(req)
          Db.execute('UPDATE users SET full_name = ?, email = ?, role = ?, active = ? WHERE id = ?', [b['full_name'].to_s, b['email'].to_s, b['role'].to_s, b['active'].to_i, id])
          unless b['password'].to_s.strip.empty?
            Db.execute('UPDATE users SET password_hash = ? WHERE id = ?', [Auth.hash_password(b['password']), id])
          end
          return json_response(res, 200, { user: Db.query_one('SELECT id, username, email, full_name, role, active FROM users WHERE id = ?', [id]) })
        elsif req.request_method == 'DELETE'
          raise ArgumentError, 'Cannot delete your own active account' if id == user['id'].to_i
          Db.execute('DELETE FROM users WHERE id = ?', [id])
          return json_response(res, 200, { deleted: true })
        end
      end

      json_response(res, 404, { error: 'Admin endpoint not found' })
    end

    def login(req, res)
      body = parse_json_body(req)
      username = body['username'].to_s.strip
      password = body['password'].to_s
      user = Db.query_one('SELECT * FROM users WHERE (LOWER(username) = LOWER(?) OR LOWER(email) = LOWER(?)) AND active = 1', [username, username])

      unless user && Auth.verify_password(password, user['password_hash'])
        return json_response(res, 401, { error: 'Invalid username or password' })
      end

      Db.execute('UPDATE users SET last_login_at = datetime(\'now\') WHERE id = ?', [user['id']])
      csrf = SecureRandom.hex(24)
      token = Auth.sign_session({
        'user_id' => user['id'].to_i,
        'role' => user['role'],
        'csrf' => csrf,
        'exp' => Time.now.to_i + 86_400
      })

      res['Set-Cookie'] = "nisala_admin_session=#{token}; Path=/; HttpOnly; SameSite=Lax; Max-Age=86400"
      json_response(res, 200, {
        user: { id: user['id'], username: user['username'], full_name: user['full_name'], email: user['email'], role: user['role'] },
        csrf_token: csrf
      })
    end

    def logout(_req, res)
      res['Set-Cookie'] = 'nisala_admin_session=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0'
      json_response(res, 200, { ok: true })
    end

    def me(req, res)
      user = current_admin(req)
      return json_response(res, 401, { error: 'Not authenticated' }) unless user
      json_response(res, 200, {
        user: { id: user['id'], username: user['username'], full_name: user['full_name'], email: user['email'], role: user['role'] },
        csrf_token: user['csrf']
      })
    end

    def overview(_req, res)
      today = Date.today.iso8601
      month_prefix = Date.today.strftime('%Y-%m')

      total_bookings = Db.query_one("SELECT COUNT(*) AS cnt FROM reservations WHERE status != 'cancelled'")['cnt'].to_i
      arrivals = Db.query_one("SELECT COUNT(*) AS cnt FROM reservations WHERE check_in = ? AND status IN ('confirmed', 'pending')", [today])['cnt'].to_i
      departures = Db.query_one("SELECT COUNT(*) AS cnt FROM reservations WHERE check_out = ? AND status IN ('checked_in', 'confirmed')", [today])['cnt'].to_i
      pending_count = Db.query_one("SELECT COUNT(*) AS cnt FROM reservations WHERE status = 'pending'")['cnt'].to_i
      cancelled_count = Db.query_one("SELECT COUNT(*) AS cnt FROM reservations WHERE status = 'cancelled'")['cnt'].to_i

      total_units = Db.query_one('SELECT COALESCE(SUM(unit_count), 0) AS units FROM room_categories WHERE active = 1')['units'].to_i
      occupied_units = Db.query_one(
        "SELECT COUNT(*) AS cnt FROM reservations WHERE booking_type = 'room' AND status IN ('confirmed', 'checked_in') AND check_in <= ? AND check_out > ?",
        [today, today]
      )['cnt'].to_i
      blocked_units = Db.query_one(
        'SELECT COALESCE(SUM(units_blocked), 0) AS cnt FROM room_blocks WHERE start_date <= ? AND end_date > ?',
        [today, today]
      )['cnt'].to_i
      available_rooms = [total_units - occupied_units - blocked_units, 0].max
      occupancy_pct = total_units.positive? ? ((occupied_units.to_f / total_units) * 100).round(1) : 0.0

      monthly_rev = Db.query_one(
        "SELECT COALESCE(SUM(total_amount_lkr), 0) AS rev FROM reservations WHERE status != 'cancelled' AND substr(check_in, 1, 7) = ?",
        [month_prefix]
      )['rev'].to_i

      pending_reviews = Db.query_one("SELECT COUNT(*) AS cnt FROM reviews WHERE status = 'pending'")['cnt'].to_i
      new_enquiries = Db.query_one("SELECT COUNT(*) AS cnt FROM enquiries WHERE status = 'new'")['cnt'].to_i

      upcoming = Db.query(
        "SELECT r.id, r.reference_no, r.booking_type, r.check_in, r.check_out, r.status, r.payment_status, r.total_amount_lkr,
                g.full_name AS guest_name, g.phone AS guest_phone, rc.name AS room_name, dp.name AS day_out_name
         FROM reservations r
         JOIN guests g ON g.id = r.guest_id
         LEFT JOIN room_categories rc ON rc.id = r.room_category_id
         LEFT JOIN day_out_packages dp ON dp.id = r.day_out_package_id
         WHERE r.status != 'cancelled' AND r.check_out >= ?
         ORDER BY r.check_in ASC LIMIT 8",
        [today]
      )

      json_response(res, 200, {
        kpis: {
          total_bookings: total_bookings,
          todays_arrivals: arrivals,
          todays_departures: departures,
          current_occupancy_pct: occupancy_pct,
          occupied_units: occupied_units,
          total_units: total_units,
          available_rooms: available_rooms,
          monthly_revenue_lkr: monthly_rev,
          pending_reservations: pending_count,
          cancelled_reservations: cancelled_count,
          pending_reviews: pending_reviews,
          new_enquiries: new_enquiries
        },
        upcoming_arrivals: upcoming,
        recent_notifications: Db.query('SELECT * FROM notifications_log ORDER BY id DESC LIMIT 6')
      })
    end

    def list_reservations(req, res)
      q = parse_query(req)
      sql = +"SELECT r.*, g.full_name AS guest_name, g.email AS guest_email, g.phone AS guest_phone,
                     rc.name AS room_name, rp.name AS rate_plan_name, dp.name AS day_out_name
              FROM reservations r
              JOIN guests g ON g.id = r.guest_id
              LEFT JOIN room_categories rc ON rc.id = r.room_category_id
              LEFT JOIN rate_plans rp ON rp.id = r.rate_plan_id
              LEFT JOIN day_out_packages dp ON dp.id = r.day_out_package_id
              WHERE 1=1"
      params = []
      unless q['q'].to_s.strip.empty?
        term = "%#{q['q'].to_s.strip}%"
        sql << ' AND (r.reference_no LIKE ? OR g.full_name LIKE ? OR g.phone LIKE ? OR g.email LIKE ?)'
        params.push(term, term, term, term)
      end
      unless q['status'].to_s.strip.empty?
        sql << ' AND r.status = ?'
        params << q['status'].to_s.strip
      end
      unless q['type'].to_s.strip.empty?
        sql << ' AND r.booking_type = ?'
        params << q['type'].to_s.strip
      end
      sql << ' ORDER BY r.id DESC'
      json_response(res, 200, { reservations: Db.query(sql, params) })
    end

    def create_manual_reservation(req, res)
      b = parse_json_body(req)
      guest_name = b['full_name'].to_s.strip
      email = b['email'].to_s.strip
      phone = b['phone'].to_s.strip
      raise ArgumentError, 'Guest name, email, and phone are required' if guest_name.empty? || email.empty? || phone.empty?

      booking_type = b['booking_type'].to_s == 'day_out' ? 'day_out' : 'room'
      ci = Pricing.parse_date(b['check_in'])
      co = booking_type == 'day_out' ? ci : Pricing.parse_date(b['check_out'])
      raise ArgumentError, 'Valid dates are required' unless ci && co && (booking_type == 'day_out' || co > ci)

      PublicApi::BOOKING_MUTEX.synchronize do
        existing_guest = Db.query_one('SELECT * FROM guests WHERE LOWER(email) = LOWER(?) LIMIT 1', [email])
        guest_id = if existing_guest
                     existing_guest['id'].to_i
                   else
                     Db.insert('INSERT INTO guests (full_name, email, phone, country) VALUES (?, ?, ?, ?)', [guest_name, email, phone, b['country'].to_s.empty? ? 'Sri Lanka' : b['country'].to_s])
                   end

        if booking_type == 'room'
          room = Db.query_one('SELECT * FROM room_categories WHERE id = ?', [b['room_category_id'].to_i])
          raise ArgumentError, 'Room category not found' unless room
          avail = Pricing.available_units_for_range(room, ci, co)
          raise ArgumentError, 'Selected room category has no available units for these dates' if avail[:available_units] <= 0

          rate_plan = Db.query_one('SELECT * FROM rate_plans WHERE id = ?', [b['rate_plan_id'].to_i]) || Db.query_one('SELECT * FROM rate_plans ORDER BY sort_order ASC LIMIT 1')
          quote = Pricing.calculate_room_quote(room: room, rate_plan: rate_plan, check_in: ci, check_out: co, adults: b['adults'] || 2, children: b['children'] || 0)
          total = b['total_amount_lkr'].to_i > 0 ? b['total_amount_lkr'].to_i : quote[:total_amount_lkr]
          ref = generate_reference('NV-ADM')
          id = Db.insert(
            'INSERT INTO reservations (reference_no, booking_type, room_category_id, rate_plan_id, guest_id, check_in, check_out, adults, children, nights, base_amount_lkr, total_amount_lkr, paid_amount_lkr, payment_method, payment_status, status, booking_source, special_requests) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            [ref, 'room', room['id'], rate_plan ? rate_plan['id'] : nil, guest_id, ci.iso8601, co.iso8601, b['adults'].to_i, b['children'].to_i, quote[:nights], total, total, b['paid_amount_lkr'].to_i, b['payment_method'] || 'cash', b['payment_status'] || 'pending', b['status'] || 'confirmed', b['booking_source'] || 'phone', b['special_requests'].to_s]
          )
          created = Db.query_one('SELECT * FROM reservations WHERE id = ?', [id])
          return json_response(res, 201, { reservation: created })
        else
          pkg = Db.query_one('SELECT * FROM day_out_packages WHERE id = ?', [b['day_out_package_id'].to_i]) || Db.query_one('SELECT * FROM day_out_packages ORDER BY sort_order ASC LIMIT 1')
          raise ArgumentError, 'Day Out package not found' unless pkg
          total = b['total_amount_lkr'].to_i > 0 ? b['total_amount_lkr'].to_i : pkg['price_lkr'].to_i
          ref = generate_reference('NV-DAY')
          id = Db.insert(
            'INSERT INTO reservations (reference_no, booking_type, day_out_package_id, guest_id, check_in, check_out, adults, children, nights, base_amount_lkr, total_amount_lkr, paid_amount_lkr, payment_method, payment_status, status, booking_source, special_requests) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            [ref, 'day_out', pkg['id'], guest_id, ci.iso8601, ci.iso8601, b['adults'].to_i, 0, 1, total, total, b['paid_amount_lkr'].to_i, b['payment_method'] || 'cash', b['payment_status'] || 'pending', b['status'] || 'confirmed', b['booking_source'] || 'phone', b['special_requests'].to_s]
          )
          created = Db.query_one('SELECT * FROM reservations WHERE id = ?', [id])
          return json_response(res, 201, { reservation: created })
        end
      end
    end

    def update_reservation(req, res, id)
      b = parse_json_body(req)
      existing = Db.query_one('SELECT * FROM reservations WHERE id = ?', [id])
      return json_response(res, 404, { error: 'Reservation not found' }) unless existing

      Db.execute(
        "UPDATE reservations SET check_in = ?, check_out = ?, adults = ?, children = ?, total_amount_lkr = ?, status = ?, payment_status = ?, booking_source = ?, special_requests = ?, updated_at = datetime('now') WHERE id = ?",
        [
          b['check_in'] || existing['check_in'],
          b['check_out'] || existing['check_out'],
          b['adults'] ? b['adults'].to_i : existing['adults'],
          b['children'] ? b['children'].to_i : existing['children'],
          b['total_amount_lkr'] ? b['total_amount_lkr'].to_i : existing['total_amount_lkr'],
          b['status'] || existing['status'],
          b['payment_status'] || existing['payment_status'],
          b['booking_source'] || existing['booking_source'],
          b['special_requests'].nil? ? existing['special_requests'] : b['special_requests'].to_s,
          id
        ]
      )
      json_response(res, 200, { reservation: Db.query_one('SELECT * FROM reservations WHERE id = ?', [id]) })
    end

    def update_reservation_status(req, res, id)
      b = parse_json_body(req)
      new_status = b['status'].to_s
      raise ArgumentError, 'Invalid reservation status' unless %w[pending confirmed checked_in checked_out cancelled].include?(new_status)

      row = Db.query_one('SELECT r.*, g.email, g.full_name FROM reservations r JOIN guests g ON g.id = r.guest_id WHERE r.id = ?', [id])
      return json_response(res, 404, { error: 'Reservation not found' }) unless row

      Db.execute("UPDATE reservations SET status = ?, updated_at = datetime('now') WHERE id = ?", [new_status, id])
      if %w[confirmed cancelled].include?(new_status)
        Notifications.dispatch(
          event_type: "booking_#{new_status}",
          recipient: row['email'],
          subject: "NISALA VILLA Reservation #{new_status.capitalize} – #{row['reference_no']}",
          body: "Dear #{row['full_name']},\n\nYour reservation #{row['reference_no']} status has been updated to: #{new_status.upcase}.\n\nWarm regards,\nNISALA VILLA",
          channel: 'email'
        )
      end
      json_response(res, 200, { reservation: Db.query_one('SELECT * FROM reservations WHERE id = ?', [id]) })
    end

    def record_payment(req, res, id)
      b = parse_json_body(req)
      row = Db.query_one('SELECT r.*, g.email, g.full_name FROM reservations r JOIN guests g ON g.id = r.guest_id WHERE r.id = ?', [id])
      return json_response(res, 404, { error: 'Reservation not found' }) unless row

      amount = b['amount_lkr'].to_i
      raise ArgumentError, 'Payment amount must be greater than 0' if amount <= 0

      method = b['method'].to_s.empty? ? row['payment_method'] : b['method'].to_s
      Db.insert(
        'INSERT INTO payments (reservation_id, amount_lkr, method, gateway_ref, status, notes) VALUES (?, ?, ?, ?, ?, ?)',
        [id, amount, method, b['gateway_ref'].to_s, 'completed', b['notes'].to_s]
      )
      new_paid = row['paid_amount_lkr'].to_i + amount
      new_pstatus = new_paid >= row['total_amount_lkr'].to_i ? 'paid' : 'deposit_paid'
      Db.execute(
        "UPDATE reservations SET paid_amount_lkr = ?, payment_status = ?, status = CASE WHEN status = 'pending' THEN 'confirmed' ELSE status END, updated_at = datetime('now') WHERE id = ?",
        [new_paid, new_pstatus, id]
      )
      Notifications.dispatch(
        event_type: 'payment_confirmed',
        recipient: row['email'],
        subject: "Payment Confirmation – #{row['reference_no']} | NISALA VILLA",
        body: "Dear #{row['full_name']},\n\nWe have recorded a payment of LKR #{amount} for reservation #{row['reference_no']}. Total paid: LKR #{new_paid}.\n\nWarm regards,\nNISALA VILLA",
        channel: 'email'
      )
      json_response(res, 200, { reservation: Db.query_one('SELECT * FROM reservations WHERE id = ?', [id]) })
    end

    def list_rooms(_req, res)
      rooms = Db.query('SELECT * FROM room_categories ORDER BY sort_order ASC, id ASC').map do |r|
        r.merge(
          'amenities' => JSON.parse(r['amenities_json']),
          'included_services' => JSON.parse(r['included_services_json']),
          'images' => JSON.parse(r['images_json'])
        )
      end
      json_response(res, 200, { rooms: rooms })
    end

    def save_room(req, res, id)
      b = parse_json_body(req)
      name = b['name'].to_s.strip
      raise ArgumentError, 'Room name is required' if name.empty?
      slug = b['slug'].to_s.strip
      slug = name.downcase.gsub(/[^a-z0-9]+/, '-').gsub(/^-|-$/, '') if slug.empty?

      amenities = JSON.generate(Array(b['amenities']))
      included = JSON.generate(Array(b['included_services']))
      images = JSON.generate(Array(b['images']))

      if id
        Db.execute(
          "UPDATE room_categories SET slug=?, name=?, tagline=?, description=?, max_occupancy=?, max_adults=?, max_children=?, bed_config=?, room_size_sqm=?, ac_info=?, bathroom_info=?, amenities_json=?, included_services_json=?, images_json=?, standard_rate_lkr=?, weekend_rate_lkr=?, seasonal_rate_lkr=?, promo_rate_lkr=?, extra_person_rate_lkr=?, unit_count=?, active=?, updated_at=datetime('now') WHERE id=?",
          [slug, name, b['tagline'].to_s, b['description'].to_s, b['max_occupancy'].to_i, b['max_adults'].to_i, b['max_children'].to_i, b['bed_config'].to_s, b['room_size_sqm'].to_i, b['ac_info'].to_s, b['bathroom_info'].to_s, amenities, included, images, b['standard_rate_lkr'].to_i, b['weekend_rate_lkr'].to_i, b['seasonal_rate_lkr'].to_i, b['promo_rate_lkr'].to_i, b['extra_person_rate_lkr'].to_i, [b['unit_count'].to_i, 1].max, b['active'].nil? ? 1 : b['active'].to_i, id]
        )
        json_response(res, 200, { room: Db.query_one('SELECT * FROM room_categories WHERE id = ?', [id]) })
      else
        new_id = Db.insert(
          'INSERT INTO room_categories (slug, name, tagline, description, max_occupancy, max_adults, max_children, bed_config, room_size_sqm, ac_info, bathroom_info, amenities_json, included_services_json, images_json, standard_rate_lkr, weekend_rate_lkr, seasonal_rate_lkr, promo_rate_lkr, extra_person_rate_lkr, unit_count, active) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [slug, name, b['tagline'].to_s, b['description'].to_s, b['max_occupancy'].to_i, b['max_adults'].to_i, b['max_children'].to_i, b['bed_config'].to_s, b['room_size_sqm'].to_i, b['ac_info'].to_s, b['bathroom_info'].to_s, amenities, included, images, b['standard_rate_lkr'].to_i, b['weekend_rate_lkr'].to_i, b['seasonal_rate_lkr'].to_i, b['promo_rate_lkr'].to_i, b['extra_person_rate_lkr'].to_i, [b['unit_count'].to_i, 1].max, 1]
        )
        json_response(res, 201, { room: Db.query_one('SELECT * FROM room_categories WHERE id = ?', [new_id]) })
      end
    end

    def create_room_block(req, res)
      b = parse_json_body(req)
      sd = Pricing.parse_date(b['start_date'])
      ed = Pricing.parse_date(b['end_date'])
      raise ArgumentError, 'Valid start_date and end_date are required' unless sd && ed && ed > sd
      id = Db.insert(
        'INSERT INTO room_blocks (room_category_id, start_date, end_date, units_blocked, reason) VALUES (?, ?, ?, ?, ?)',
        [b['room_category_id'].to_i, sd.iso8601, ed.iso8601, [b['units_blocked'].to_i, 1].max, b['reason'].to_s.empty? ? 'Maintenance' : b['reason'].to_s]
      )
      json_response(res, 201, { block: Db.query_one('SELECT * FROM room_blocks WHERE id = ?', [id]) })
    end

    def save_rate_plan(req, res, id)
      b = parse_json_body(req)
      inclusions = JSON.generate(Array(b['inclusions']))
      if id
        Db.execute(
          'UPDATE rate_plans SET code=?, name=?, description=?, per_person_supplement_lkr=?, inclusions_json=?, active=? WHERE id=?',
          [b['code'].to_s.upcase, b['name'].to_s, b['description'].to_s, b['per_person_supplement_lkr'].to_i, inclusions, b['active'].nil? ? 1 : b['active'].to_i, id]
        )
        json_response(res, 200, { rate_plan: Db.query_one('SELECT * FROM rate_plans WHERE id = ?', [id]) })
      else
        new_id = Db.insert(
          'INSERT INTO rate_plans (code, name, description, per_person_supplement_lkr, inclusions_json, active) VALUES (?, ?, ?, ?, ?, ?)',
          [b['code'].to_s.upcase, b['name'].to_s, b['description'].to_s, b['per_person_supplement_lkr'].to_i, inclusions, 1]
        )
        json_response(res, 201, { rate_plan: Db.query_one('SELECT * FROM rate_plans WHERE id = ?', [new_id]) })
      end
    end

    def save_seasonal_rule(req, res, id)
      b = parse_json_body(req)
      if id
        Db.execute(
          'UPDATE seasonal_rules SET name=?, start_date=?, end_date=?, rate_type=?, adjustment_percent=?, active=? WHERE id=?',
          [b['name'].to_s, b['start_date'].to_s, b['end_date'].to_s, b['rate_type'].to_s, b['adjustment_percent'].to_f, b['active'].nil? ? 1 : b['active'].to_i, id]
        )
        json_response(res, 200, { seasonal_rule: Db.query_one('SELECT * FROM seasonal_rules WHERE id = ?', [id]) })
      else
        new_id = Db.insert(
          'INSERT INTO seasonal_rules (name, start_date, end_date, rate_type, adjustment_percent, active) VALUES (?, ?, ?, ?, ?, ?)',
          [b['name'].to_s, b['start_date'].to_s, b['end_date'].to_s, b['rate_type'].to_s, b['adjustment_percent'].to_f, 1]
        )
        json_response(res, 201, { seasonal_rule: Db.query_one('SELECT * FROM seasonal_rules WHERE id = ?', [new_id]) })
      end
    end

    def save_extra_service(req, res, id)
      b = parse_json_body(req)
      if id
        Db.execute(
          'UPDATE extra_services SET name=?, category=?, description=?, price_lkr=?, pricing_type=?, active=? WHERE id=?',
          [b['name'].to_s, b['category'].to_s, b['description'].to_s, b['price_lkr'].to_i, b['pricing_type'].to_s, b['active'].nil? ? 1 : b['active'].to_i, id]
        )
        json_response(res, 200, { extra_service: Db.query_one('SELECT * FROM extra_services WHERE id = ?', [id]) })
      else
        new_id = Db.insert(
          'INSERT INTO extra_services (name, category, description, price_lkr, pricing_type, active) VALUES (?, ?, ?, ?, ?, ?)',
          [b['name'].to_s, b['category'].to_s, b['description'].to_s, b['price_lkr'].to_i, b['pricing_type'].to_s, 1]
        )
        json_response(res, 201, { extra_service: Db.query_one('SELECT * FROM extra_services WHERE id = ?', [new_id]) })
      end
    end

    def save_day_out_package(req, res, id)
      b = parse_json_body(req)
      inc = JSON.generate(Array(b['inclusions']))
      meals = JSON.generate(Array(b['meal_options']))
      adds = JSON.generate(Array(b['additional_services']))
      if id
        Db.execute(
          'UPDATE day_out_packages SET name=?, description=?, operating_hours=?, max_guests=?, price_lkr=?, inclusions_json=?, meal_options_json=?, additional_services_json=?, event_type=?, image_url=?, active=? WHERE id=?',
          [b['name'].to_s, b['description'].to_s, b['operating_hours'].to_s, b['max_guests'].to_i, b['price_lkr'].to_i, inc, meals, adds, b['event_type'].to_s, b['image_url'].to_s, b['active'].nil? ? 1 : b['active'].to_i, id]
        )
        json_response(res, 200, { package: Db.query_one('SELECT * FROM day_out_packages WHERE id = ?', [id]) })
      else
        new_id = Db.insert(
          'INSERT INTO day_out_packages (name, description, operating_hours, max_guests, price_lkr, inclusions_json, meal_options_json, additional_services_json, event_type, image_url, active) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [b['name'].to_s, b['description'].to_s, b['operating_hours'].to_s, b['max_guests'].to_i, b['price_lkr'].to_i, inc, meals, adds, b['event_type'].to_s, b['image_url'].to_s, 1]
        )
        json_response(res, 201, { package: Db.query_one('SELECT * FROM day_out_packages WHERE id = ?', [new_id]) })
      end
    end

    def create_day_out_block(req, res)
      b = parse_json_body(req)
      d = Pricing.parse_date(b['block_date'])
      raise ArgumentError, 'Valid block_date is required' unless d
      id = Db.insert('INSERT OR REPLACE INTO day_out_blocks (block_date, reason) VALUES (?, ?)', [d.iso8601, b['reason'].to_s.empty? ? 'Blocked by Admin' : b['reason'].to_s])
      json_response(res, 201, { block: Db.query_one('SELECT * FROM day_out_blocks WHERE id = ?', [id]) })
    end

    def list_guests(req, res)
      q = parse_query(req)
      sql = +"SELECT g.*, COUNT(r.id) AS total_bookings, COALESCE(SUM(CASE WHEN r.status != 'cancelled' THEN r.total_amount_lkr ELSE 0 END), 0) AS total_spend_lkr
              FROM guests g LEFT JOIN reservations r ON r.guest_id = g.id WHERE 1=1"
      params = []
      unless q['q'].to_s.strip.empty?
        t = "%#{q['q'].to_s.strip}%"
        sql << ' AND (g.full_name LIKE ? OR g.email LIKE ? OR g.phone LIKE ?)'
        params.push(t, t, t)
      end
      sql << ' GROUP BY g.id ORDER BY g.id DESC'
      json_response(res, 200, { guests: Db.query(sql, params) })
    end

    def update_settings(req, res)
      b = parse_json_body(req)
      settings = b['settings'].is_a?(Hash) ? b['settings'] : b
      settings.each do |k, v|
        Db.execute("UPDATE settings SET value = ?, updated_at = datetime('now') WHERE key = ?", [v.to_s, k.to_s])
      end
      json_response(res, 200, { updated: true })
    end

    def handle_upload(req, res)
      b = parse_json_body(req)
      filename = File.basename(b['filename'].to_s.strip)
      ext = File.extname(filename).downcase
      raise ArgumentError, "Unsupported file extension #{ext}" unless ALLOWED_UPLOAD_EXTS.include?(ext)

      raw_b64 = b['data_base64'].to_s
      raw_b64 = raw_b64.split(',', 2).last if raw_b64.include?(',')
      binary = Base64.decode64(raw_b64)
      raise ArgumentError, 'File exceeds 10 MB limit' if binary.bytesize > 10 * 1024 * 1024
      raise ArgumentError, 'Empty file' if binary.empty?

      FileUtils.mkdir_p(UPLOAD_DIR)
      safe_name = "#{Time.now.strftime('%Y%m%d%H%M%S')}-#{SecureRandom.hex(4)}#{ext}"
      dest = File.join(UPLOAD_DIR, safe_name)
      File.binwrite(dest, binary)
      json_response(res, 201, { url: "/uploads/#{safe_name}" })
    end

    def save_facility(req, res, id)
      b = parse_json_body(req)
      hi = JSON.generate(Array(b['highlights']))
      slug = b['slug'].to_s.empty? ? b['title'].to_s.downcase.gsub(/[^a-z0-9]+/, '-') : b['slug'].to_s
      if id
        Db.execute('UPDATE facilities SET slug=?, title=?, subtitle=?, description=?, image_url=?, highlights_json=?, active=? WHERE id=?', [slug, b['title'].to_s, b['subtitle'].to_s, b['description'].to_s, b['image_url'].to_s, hi, b['active'].nil? ? 1 : b['active'].to_i, id])
        json_response(res, 200, { facility: Db.query_one('SELECT * FROM facilities WHERE id = ?', [id]) })
      else
        new_id = Db.insert('INSERT INTO facilities (slug, title, subtitle, description, image_url, highlights_json, active) VALUES (?, ?, ?, ?, ?, ?, ?)', [slug, b['title'].to_s, b['subtitle'].to_s, b['description'].to_s, b['image_url'].to_s, hi, 1])
        json_response(res, 201, { facility: Db.query_one('SELECT * FROM facilities WHERE id = ?', [new_id]) })
      end
    end

    def save_offer(req, res, id)
      b = parse_json_body(req)
      if id
        Db.execute('UPDATE offers SET title=?, category=?, promo_code=?, discount_percent=?, discount_lkr=?, summary=?, terms=?, valid_from=?, valid_to=?, image_url=?, active=? WHERE id=?', [b['title'].to_s, b['category'].to_s, b['promo_code'].to_s.upcase, b['discount_percent'].to_i, b['discount_lkr'].to_i, b['summary'].to_s, b['terms'].to_s, b['valid_from'].to_s, b['valid_to'].to_s, b['image_url'].to_s, b['active'].nil? ? 1 : b['active'].to_i, id])
        json_response(res, 200, { offer: Db.query_one('SELECT * FROM offers WHERE id = ?', [id]) })
      else
        new_id = Db.insert('INSERT INTO offers (title, category, promo_code, discount_percent, discount_lkr, summary, terms, valid_from, valid_to, image_url, active) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)', [b['title'].to_s, b['category'].to_s, b['promo_code'].to_s.upcase, b['discount_percent'].to_i, b['discount_lkr'].to_i, b['summary'].to_s, b['terms'].to_s, b['valid_from'].to_s, b['valid_to'].to_s, b['image_url'].to_s, 1])
        json_response(res, 201, { offer: Db.query_one('SELECT * FROM offers WHERE id = ?', [new_id]) })
      end
    end

    def save_menu_item(req, res, id)
      b = parse_json_body(req)
      if id
        Db.execute('UPDATE menu_items SET category=?, name=?, description=?, price_lkr=?, dietary_tags=?, image_url=?, available=? WHERE id=?', [b['category'].to_s, b['name'].to_s, b['description'].to_s, b['price_lkr'].to_i, b['dietary_tags'].to_s, b['image_url'].to_s, b['available'].nil? ? 1 : b['available'].to_i, id])
        json_response(res, 200, { menu_item: Db.query_one('SELECT * FROM menu_items WHERE id = ?', [id]) })
      else
        new_id = Db.insert('INSERT INTO menu_items (category, name, description, price_lkr, dietary_tags, image_url, available) VALUES (?, ?, ?, ?, ?, ?, ?)', [b['category'].to_s, b['name'].to_s, b['description'].to_s, b['price_lkr'].to_i, b['dietary_tags'].to_s, b['image_url'].to_s, 1])
        json_response(res, 201, { menu_item: Db.query_one('SELECT * FROM menu_items WHERE id = ?', [new_id]) })
      end
    end

    def save_gallery_item(req, res, id)
      b = parse_json_body(req)
      mtype = b['media_type'].to_s == 'video' ? 'video' : 'image'
      if id
        Db.execute('UPDATE gallery_items SET category=?, media_type=?, title=?, caption=?, url=?, thumbnail_url=?, active=? WHERE id=?', [b['category'].to_s, mtype, b['title'].to_s, b['caption'].to_s, b['url'].to_s, b['thumbnail_url'].to_s.empty? ? b['url'].to_s : b['thumbnail_url'].to_s, b['active'].nil? ? 1 : b['active'].to_i, id])
        json_response(res, 200, { item: Db.query_one('SELECT * FROM gallery_items WHERE id = ?', [id]) })
      else
        new_id = Db.insert('INSERT INTO gallery_items (category, media_type, title, caption, url, thumbnail_url, active) VALUES (?, ?, ?, ?, ?, ?, ?)', [b['category'].to_s, mtype, b['title'].to_s, b['caption'].to_s, b['url'].to_s, b['thumbnail_url'].to_s.empty? ? b['url'].to_s : b['thumbnail_url'].to_s, 1])
        json_response(res, 201, { item: Db.query_one('SELECT * FROM gallery_items WHERE id = ?', [new_id]) })
      end
    end

    def create_user(req, res)
      b = parse_json_body(req)
      raise ArgumentError, 'Username, email, full name, role, and password are required' if b['username'].to_s.strip.empty? || b['password'].to_s.strip.empty?
      role = %w[super_admin manager receptionist].include?(b['role']) ? b['role'] : 'receptionist'
      id = Db.insert(
        'INSERT INTO users (username, email, full_name, role, password_hash) VALUES (?, ?, ?, ?, ?)',
        [b['username'].to_s.strip, b['email'].to_s.strip, b['full_name'].to_s.strip, role, Auth.hash_password(b['password'])]
      )
      json_response(res, 201, { user: Db.query_one('SELECT id, username, email, full_name, role, active FROM users WHERE id = ?', [id]) })
    end

    def financial_report(_req, res)
      today = Date.today.iso8601
      month_prefix = Date.today.strftime('%Y-%m')
      year_prefix = Date.today.strftime('%Y')

      daily_revenue = Db.query_one("SELECT COALESCE(SUM(total_amount_lkr), 0) AS rev FROM reservations WHERE status != 'cancelled' AND substr(created_at, 1, 10) = ?", [today])['rev'].to_i
      monthly_revenue = Db.query_one("SELECT COALESCE(SUM(total_amount_lkr), 0) AS rev FROM reservations WHERE status != 'cancelled' AND substr(check_in, 1, 7) = ?", [month_prefix])['rev'].to_i
      annual_revenue = Db.query_one("SELECT COALESCE(SUM(total_amount_lkr), 0) AS rev FROM reservations WHERE status != 'cancelled' AND substr(check_in, 1, 4) = ?", [year_prefix])['rev'].to_i
      outstanding = Db.query_one("SELECT COALESCE(SUM(total_amount_lkr - paid_amount_lkr), 0) AS bal FROM reservations WHERE status != 'cancelled' AND total_amount_lkr > paid_amount_lkr")['bal'].to_i

      by_category = Db.query(
        "SELECT COALESCE(rc.name, dp.name, 'Other') AS category_name,
                r.booking_type,
                COUNT(r.id) AS bookings_count,
                COALESCE(SUM(r.total_amount_lkr), 0) AS total_lkr,
                COALESCE(SUM(r.paid_amount_lkr), 0) AS paid_lkr
         FROM reservations r
         LEFT JOIN room_categories rc ON rc.id = r.room_category_id
         LEFT JOIN day_out_packages dp ON dp.id = r.day_out_package_id
         WHERE r.status != 'cancelled'
         GROUP BY category_name, r.booking_type
         ORDER BY total_lkr DESC"
      )

      by_source = Db.query(
        "SELECT booking_source, COUNT(*) AS bookings_count, COALESCE(SUM(total_amount_lkr), 0) AS total_lkr
         FROM reservations WHERE status != 'cancelled' GROUP BY booking_source ORDER BY total_lkr DESC"
      )

      payment_summary = Db.query(
        "SELECT payment_method, payment_status, COUNT(*) AS count, COALESCE(SUM(total_amount_lkr), 0) AS total_lkr, COALESCE(SUM(paid_amount_lkr), 0) AS paid_lkr
         FROM reservations WHERE status != 'cancelled' GROUP BY payment_method, payment_status"
      )

      daily_series = Db.query(
        "SELECT substr(check_in, 1, 10) AS date, COUNT(*) AS bookings, COALESCE(SUM(total_amount_lkr), 0) AS revenue_lkr
         FROM reservations WHERE status != 'cancelled' GROUP BY substr(check_in, 1, 10) ORDER BY date DESC LIMIT 30"
      )

      json_response(res, 200, {
        summary: {
          daily_revenue_lkr: daily_revenue,
          monthly_revenue_lkr: monthly_revenue,
          annual_revenue_lkr: annual_revenue,
          outstanding_balance_lkr: outstanding
        },
        by_category: by_category,
        by_source: by_source,
        payment_summary: payment_summary,
        daily_series: daily_series
      })
    end

    def export_financial_csv(_req, res)
      rows = Db.query(
        "SELECT r.reference_no, r.booking_type, COALESCE(rc.name, dp.name) AS item_name, g.full_name AS guest_name,
                g.phone, r.check_in, r.check_out, r.adults, r.children, r.total_amount_lkr, r.paid_amount_lkr,
                (r.total_amount_lkr - r.paid_amount_lkr) AS balance_lkr, r.payment_method, r.payment_status, r.status, r.booking_source, r.created_at
         FROM reservations r
         JOIN guests g ON g.id = r.guest_id
         LEFT JOIN room_categories rc ON rc.id = r.room_category_id
         LEFT JOIN day_out_packages dp ON dp.id = r.day_out_package_id
         ORDER BY r.id DESC"
      )

      csv_data = CSV.generate do |csv|
        csv << ['Reference', 'Type', 'Room / Package', 'Guest Name', 'Phone', 'Check-In', 'Check-Out', 'Adults', 'Children', 'Total (LKR)', 'Paid (LKR)', 'Balance (LKR)', 'Payment Method', 'Payment Status', 'Status', 'Source', 'Created At']
        rows.each do |r|
          csv << [r['reference_no'], r['booking_type'], r['item_name'], r['guest_name'], r['phone'], r['check_in'], r['check_out'], r['adults'], r['children'], r['total_amount_lkr'], r['paid_amount_lkr'], r['balance_lkr'], r['payment_method'], r['payment_status'], r['status'], r['booking_source'], r['created_at']]
        end
      end

      res.status = 200
      res['Content-Type'] = 'text/csv; charset=utf-8'
      res['Content-Disposition'] = "attachment; filename=\"nisala-villa-financial-report-#{Date.today.iso8601}.csv\""
      res.body = "\xEF\xBB\xBF" + csv_data
    end

    def print_financial_report(_req, res)
      rows = Db.query(
        "SELECT r.reference_no, r.booking_type, COALESCE(rc.name, dp.name) AS item_name, g.full_name AS guest_name,
                r.check_in, r.check_out, r.total_amount_lkr, r.paid_amount_lkr, r.payment_status, r.status, r.booking_source
         FROM reservations r
         JOIN guests g ON g.id = r.guest_id
         LEFT JOIN room_categories rc ON rc.id = r.room_category_id
         LEFT JOIN day_out_packages dp ON dp.id = r.day_out_package_id
         ORDER BY r.id DESC"
      )
      total_rev = rows.reject { |r| r['status'] == 'cancelled' }.sum { |r| r['total_amount_lkr'].to_i }
      total_paid = rows.reject { |r| r['status'] == 'cancelled' }.sum { |r| r['paid_amount_lkr'].to_i }

      tbody = rows.map do |r|
        "<tr><td>#{ERB::Util.html_escape(r['reference_no'])}</td><td>#{ERB::Util.html_escape(r['item_name'])}</td><td>#{ERB::Util.html_escape(r['guest_name'])}</td><td>#{ERB::Util.html_escape(r['check_in'])} – #{ERB::Util.html_escape(r['check_out'])}</td><td>LKR #{r['total_amount_lkr']}</td><td>LKR #{r['paid_amount_lkr']}</td><td>#{ERB::Util.html_escape(r['status'])}</td><td>#{ERB::Util.html_escape(r['booking_source'])}</td></tr>"
      end.join

      html = <<~HTML
        <!DOCTYPE html>
        <html lang="en">
        <head>
          <meta charset="utf-8" />
          <title>NISALA VILLA – Financial Report (#{Date.today.iso8601})</title>
          <style>
            body { font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif; color: #1E2220; margin: 32px; }
            h1 { color: #153024; margin-bottom: 4px; }
            .meta { color: #666; margin-bottom: 24px; }
            .summary { display: flex; gap: 24px; margin-bottom: 24px; }
            .box { border: 1px solid #ddd; padding: 14px 20px; border-radius: 6px; }
            table { width: 100%; border-collapse: collapse; font-size: 13px; }
            th, td { border-bottom: 1px solid #e5e5e5; padding: 10px 8px; text-align: left; }
            th { background: #153024; color: #fff; }
            @media print { .no-print { display: none; } }
          </style>
        </head>
        <body>
          <button class="no-print" onclick="window.print()" style="padding:10px 18px;background:#153024;color:#fff;border:none;border-radius:4px;cursor:pointer;margin-bottom:20px;">Save as PDF / Print</button>
          <h1>NISALA VILLA – Financial & Reservation Report</h1>
          <div class="meta">Aluthgama, Sri Lanka · Generated on #{Time.now.strftime('%Y-%m-%d %H:%M')}</div>
          <div class="summary">
            <div class="box"><strong>Active Booking Revenue</strong><br/>LKR #{total_rev}</div>
            <div class="box"><strong>Total Collected</strong><br/>LKR #{total_paid}</div>
            <div class="box"><strong>Outstanding Balance</strong><br/>LKR #{total_rev - total_paid}</div>
          </div>
          <table>
            <thead><tr><th>Reference</th><th>Category / Package</th><th>Guest</th><th>Dates</th><th>Total</th><th>Paid</th><th>Status</th><th>Source</th></tr></thead>
            <tbody>#{tbody}</tbody>
          </table>
        </body>
        </html>
      HTML

      text_response(res, 200, html, content_type: 'text/html; charset=utf-8')
    end

    def download_backup(_req, res)
      tmp_file = "/tmp/nisala-backup-#{SecureRandom.hex(6)}.sqlite3"
      Db.run_raw_sql(".backup '#{tmp_file}'", json_output: false)
      data = File.binread(tmp_file)
      File.delete(tmp_file) if File.exist?(tmp_file)

      res.status = 200
      res['Content-Type'] = 'application/octet-stream'
      res['Content-Disposition'] = "attachment; filename=\"nisala-villa-backup-#{Date.today.iso8601}.sqlite3\""
      res.body = data
    end
  end
end
