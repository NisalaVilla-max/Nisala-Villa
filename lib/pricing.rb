# frozen_string_literal: true

require 'date'
require 'json'

module Nisala
  module Pricing
    ACTIVE_BOOKING_STATUSES = %w[pending confirmed checked_in].freeze

    def self.parse_date(str)
      Date.iso8601(str.to_s.strip)
    rescue ArgumentError
      nil
    end

    def self.available_units_for_range(room, check_in_date, check_out_date, exclude_reservation_id: nil)
      ci = check_in_date.iso8601
      co = check_out_date.iso8601

      params = [room['id'].to_i, co, ci]
      extra_clause = ''
      if exclude_reservation_id
        extra_clause = ' AND id != ?'
        params << exclude_reservation_id.to_i
      end

      booked_row = Db.query_one(
        "SELECT COUNT(*) AS cnt FROM reservations
         WHERE booking_type = 'room'
           AND room_category_id = ?
           AND status IN ('pending', 'confirmed', 'checked_in')
           AND check_in < ?
           AND check_out > ?#{extra_clause}",
        params
      )
      booked_units = booked_row ? booked_row['cnt'].to_i : 0

      blocked_row = Db.query_one(
        'SELECT COALESCE(SUM(units_blocked), 0) AS blocked FROM room_blocks
         WHERE room_category_id = ?
           AND start_date < ?
           AND end_date > ?',
        [room['id'].to_i, co, ci]
      )
      blocked_units = blocked_row ? blocked_row['blocked'].to_i : 0

      total = room['unit_count'].to_i
      available = [total - booked_units - blocked_units, 0].max
      {
        total_units: total,
        booked_units: booked_units,
        blocked_units: blocked_units,
        available_units: available
      }
    end

    def self.calculate_room_quote(room:, rate_plan:, check_in:, check_out:, adults:, children: 0, extra_service_ids: [], promo_code: '')
      ci = check_in.is_a?(Date) ? check_in : parse_date(check_in)
      co = check_out.is_a?(Date) ? check_out : parse_date(check_out)
      raise ArgumentError, 'Invalid check-in or check-out date' unless ci && co && co > ci

      nights = (co - ci).to_i
      adults_i = [adults.to_i, 1].max
      children_i = [children.to_i, 0].max
      total_guests = adults_i + children_i
      raise ArgumentError, "Maximum occupancy for #{room['name']} is #{room['max_occupancy']} guests" if total_guests > room['max_occupancy'].to_i

      rules = Db.query('SELECT * FROM seasonal_rules WHERE active = 1')
      nightly_breakdown = []
      room_subtotal = 0

      (0...nights).each do |offset|
        night_date = ci + offset
        night_str = night_date.iso8601
        matching_rules = rules.select { |r| r['start_date'] <= night_str && r['end_date'] >= night_str }

        promo_rule = matching_rules.find { |r| r['rate_type'] == 'promo' }
        seasonal_rule = matching_rules.find { |r| r['rate_type'] == 'seasonal' }
        is_weekend = (night_date.wday == 5 || night_date.wday == 6) # Fri & Sat nights

        rate_label = 'Standard Rate'
        night_rate = room['standard_rate_lkr'].to_i

        if promo_rule
          base = room['promo_rate_lkr'].to_i > 0 ? room['promo_rate_lkr'].to_i : room['standard_rate_lkr'].to_i
          adj = promo_rule['adjustment_percent'].to_f
          night_rate = adj.zero? ? base : (base * (1.0 + adj / 100.0)).round
          rate_label = promo_rule['name']
        elsif seasonal_rule
          base = room['seasonal_rate_lkr'].to_i > 0 ? room['seasonal_rate_lkr'].to_i : room['standard_rate_lkr'].to_i
          adj = seasonal_rule['adjustment_percent'].to_f
          night_rate = adj.zero? ? base : (base * (1.0 + adj / 100.0)).round
          rate_label = seasonal_rule['name']
        elsif is_weekend && room['weekend_rate_lkr'].to_i > 0
          night_rate = room['weekend_rate_lkr'].to_i
          rate_label = 'Weekend Rate'
        end

        room_subtotal += night_rate
        nightly_breakdown << {
          date: night_str,
          rate_label: rate_label,
          amount_lkr: night_rate
        }
      end

      plan_supp_per_person = rate_plan ? rate_plan['per_person_supplement_lkr'].to_i : 0
      # Adults counted at full supplement, children at 50%
      effective_plan_guests = adults_i + (children_i * 0.5)
      rate_plan_amount = (plan_supp_per_person * effective_plan_guests * nights).round

      base_occupancy = 2
      extra_persons = [total_guests - base_occupancy, 0].max
      extra_person_amount = extra_persons * room['extra_person_rate_lkr'].to_i * nights

      selected_extras = []
      extras_amount = 0
      clean_extra_ids = Array(extra_service_ids).map(&:to_i).uniq.select(&:positive?)
      unless clean_extra_ids.empty?
        placeholders = clean_extra_ids.map { '?' }.join(', ')
        services = Db.query("SELECT * FROM extra_services WHERE active = 1 AND id IN (#{placeholders})", clean_extra_ids)
        services.each do |svc|
          price = svc['price_lkr'].to_i
          svc_total = case svc['pricing_type']
                      when 'per_night' then price * nights
                      when 'per_person' then price * total_guests
                      else price
                      end
          extras_amount += svc_total
          selected_extras << {
            id: svc['id'].to_i,
            name: svc['name'],
            pricing_type: svc['pricing_type'],
            unit_price_lkr: price,
            total_lkr: svc_total
          }
        end
      end

      base_amount = room_subtotal + rate_plan_amount + extra_person_amount
      gross_total = base_amount + extras_amount

      discount_amount = 0
      applied_offer = nil
      code = promo_code.to_s.strip.upcase
      unless code.empty?
        today_str = Date.today.iso8601
        offer = Db.query_one(
          'SELECT * FROM offers WHERE active = 1 AND UPPER(promo_code) = ? LIMIT 1',
          [code]
        )
        if offer
          valid_from_ok = offer['valid_from'].to_s.empty? || offer['valid_from'] <= today_str
          valid_to_ok = offer['valid_to'].to_s.empty? || offer['valid_to'] >= today_str
          if valid_from_ok && valid_to_ok
            pct = offer['discount_percent'].to_i
            flat = offer['discount_lkr'].to_i
            discount_amount = pct.positive? ? ((gross_total * pct) / 100.0).round : flat
            discount_amount = [discount_amount, gross_total].min
            applied_offer = { id: offer['id'], title: offer['title'], promo_code: offer['promo_code'] }
          end
        end
      end

      total_amount = [gross_total - discount_amount, 0].max

      {
        nights: nights,
        adults: adults_i,
        children: children_i,
        extra_persons: extra_persons,
        room_subtotal_lkr: room_subtotal,
        rate_plan_amount_lkr: rate_plan_amount,
        extra_person_amount_lkr: extra_person_amount,
        base_amount_lkr: base_amount,
        extras_amount_lkr: extras_amount,
        discount_amount_lkr: discount_amount,
        total_amount_lkr: total_amount,
        nightly_breakdown: nightly_breakdown,
        selected_extras: selected_extras,
        applied_offer: applied_offer
      }
    end
  end
end
