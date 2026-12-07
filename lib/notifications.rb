# frozen_string_literal: true

require 'net/smtp'
require 'uri'

module Nisala
  module Notifications
    def self.settings_map
      rows = Db.query('SELECT key, value FROM settings')
      rows.each_with_object({}) { |r, h| h[r['key']] = r['value'] }
    end

    def self.dispatch(event_type:, recipient:, subject:, body:, channel: 'email')
      status = 'logged'

      if channel == 'email'
        cfg = settings_map
        smtp_host = cfg['smtp_host'].to_s.strip
        smtp_port = cfg['smtp_port'].to_i
        smtp_user = cfg['smtp_user'].to_s.strip
        smtp_pass = cfg['smtp_password'].to_s.strip
        from_email = cfg['smtp_from_email'].to_s.strip
        from_email = cfg['property_email'].to_s.strip if from_email.empty?

        if !smtp_host.empty? && smtp_port.positive? && !from_email.empty? && !recipient.to_s.strip.empty?
          begin
            msg = <<~EMAIL
              From: NISALA VILLA <#{from_email}>
              To: <#{recipient}>
              Subject: #{subject}
              MIME-Version: 1.0
              Content-Type: text/plain; charset=UTF-8

              #{body}
            EMAIL
            smtp = Net::SMTP.new(smtp_host, smtp_port)
            smtp.enable_starttls_auto if smtp.respond_to?(:enable_starttls_auto)
            if !smtp_user.empty? && !smtp_pass.empty?
              smtp.start('nisalavilla.lk', smtp_user, smtp_pass, :login) do |s|
                s.send_message(msg, from_email, recipient)
              end
            else
              smtp.start('nisalavilla.lk') do |s|
                s.send_message(msg, from_email, recipient)
              end
            end
            status = 'sent'
          rescue StandardError => e
            status = "queued_offline (#{e.message[0, 60]})"
          end
        else
          status = 'logged_ready_for_smtp'
        end
      end

      Db.insert(
        'INSERT INTO notifications_log (event_type, recipient, channel, subject, body, status) VALUES (?, ?, ?, ?, ?, ?)',
        [event_type, recipient.to_s, channel, subject.to_s, body.to_s, status]
      )
      { status: status }
    end

    def self.whatsapp_link(phone_digits, text)
      clean_phone = phone_digits.to_s.gsub(/[^0-9]/, '')
      clean_phone = "94#{clean_phone[1..]}" if clean_phone.start_with?('0')
      "https://wa.me/#{clean_phone}?text=#{URI.encode_www_form_component(text)}"
    end

    def self.notify_booking_created(reservation:, guest:, item_name:)
      cfg = settings_map
      admin_email = cfg['admin_notification_email'].to_s.strip
      admin_email = cfg['property_email'].to_s if admin_email.empty?

      guest_subject = "NISALA VILLA Booking Confirmation – #{reservation['reference_no']}"
      guest_body = <<~TEXT
        Dear #{guest['full_name']},

        Warm greetings from NISALA VILLA, Aluthgama, Sri Lanka.

        We are pleased to confirm receipt of your reservation:
        - Booking Reference: #{reservation['reference_no']}
        - Accommodation / Package: #{item_name}
        - Check-In / Date: #{reservation['check_in']}
        - Check-Out: #{reservation['check_out']}
        - Guests: #{reservation['adults']} Adults, #{reservation['children']} Children
        - Total Amount: LKR #{reservation['total_amount_lkr']}
        - Payment Method: #{reservation['payment_method']}
        - Payment Status: #{reservation['payment_status']}
        - Reservation Status: #{reservation['status']}

        Cancellation Policy:
        #{cfg['cancellation_policy']}

        For personal assistance, reach us on #{cfg['property_phone']} or WhatsApp.

        Warm regards,
        NISALA VILLA
        #{cfg['property_address']}
      TEXT

      dispatch(
        event_type: 'booking_created',
        recipient: guest['email'],
        subject: guest_subject,
        body: guest_body,
        channel: 'email'
      )

      admin_subject = "[New Reservation] #{reservation['reference_no']} – #{guest['full_name']}"
      admin_body = "New #{reservation['booking_type']} booking #{reservation['reference_no']} for #{item_name} (#{reservation['check_in']} to #{reservation['check_out']}), Total LKR #{reservation['total_amount_lkr']}."
      dispatch(
        event_type: 'admin_new_booking',
        recipient: admin_email,
        subject: admin_subject,
        body: admin_body,
        channel: 'admin_alert'
      )

      wa_msg = "Hello NISALA VILLA, my booking reference is #{reservation['reference_no']} (#{item_name}, #{reservation['check_in']} to #{reservation['check_out']})."
      whatsapp_link(cfg['whatsapp_number'] || cfg['property_phone'], wa_msg)
    end
  end
end
