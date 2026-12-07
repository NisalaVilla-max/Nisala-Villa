# frozen_string_literal: true

require 'json'
require 'uri'
require 'webrick'

module Nisala
  module HttpHelpers
    MIME_TYPES = {
      '.html' => 'text/html; charset=utf-8',
      '.css' => 'text/css; charset=utf-8',
      '.js' => 'application/javascript; charset=utf-8',
      '.json' => 'application/json; charset=utf-8',
      '.jpg' => 'image/jpeg',
      '.jpeg' => 'image/jpeg',
      '.png' => 'image/png',
      '.webp' => 'image/webp',
      '.svg' => 'image/svg+xml',
      '.ico' => 'image/x-icon',
      '.mp4' => 'video/mp4',
      '.webm' => 'video/webm',
      '.csv' => 'text/csv; charset=utf-8',
      '.sqlite3' => 'application/octet-stream'
    }.freeze

    def json_response(res, status, data)
      res.status = status
      res['Content-Type'] = 'application/json; charset=utf-8'
      res['Cache-Control'] = 'no-store'
      set_security_headers(res)
      res.body = JSON.generate(data)
    end

    def text_response(res, status, body, content_type: 'text/plain; charset=utf-8')
      res.status = status
      res['Content-Type'] = content_type
      set_security_headers(res)
      res.body = body
    end

    def set_security_headers(res)
      res['X-Content-Type-Options'] = 'nosniff'
      res['X-Frame-Options'] = 'SAMEORIGIN'
      res['Referrer-Policy'] = 'strict-origin-when-cross-origin'
    end

    def parse_json_body(req)
      raw = req.body.to_s
      return {} if raw.strip.empty?
      JSON.parse(raw)
    rescue JSON::ParserError
      raise ArgumentError, 'Invalid JSON request body'
    end

    def parse_query(req)
      return {} unless req.query_string && !req.query_string.empty?
      URI.decode_www_form(req.query_string).each_with_object({}) do |(k, v), h|
        h[k] = v
      end
    end

    def parse_cookies(req)
      cookie_hdr = req['Cookie'].to_s
      cookie_hdr.split(';').each_with_object({}) do |pair, h|
        k, v = pair.strip.split('=', 2)
        h[k] = v if k && v
      end
    end

    def current_admin(req)
      cookies = parse_cookies(req)
      token = cookies['nisala_admin_session']
      payload = Auth.verify_session(token)
      return nil unless payload
      user = Db.query_one('SELECT id, username, email, full_name, role, active FROM users WHERE id = ? AND active = 1', [payload['user_id'].to_i])
      return nil unless user
      user.merge('csrf' => payload['csrf'])
    end

    def require_admin!(req, res, allowed_roles: nil)
      user = current_admin(req)
      unless user
        json_response(res, 401, { error: 'Authentication required' })
        return nil
      end

      if %w[POST PUT PATCH DELETE].include?(req.request_method)
        csrf_hdr = req['X-CSRF-Token'].to_s
        if csrf_hdr.empty? || !Auth.secure_compare(csrf_hdr, user['csrf'].to_s)
          json_response(res, 403, { error: 'Invalid or missing CSRF token' })
          return nil
        end
      end

      if allowed_roles && !allowed_roles.include?(user['role'])
        json_response(res, 403, { error: "Insufficient permissions for role #{user['role']}" })
        return nil
      end

      user
    end

    def generate_reference(prefix = 'NV')
      "#{prefix}-#{Time.now.strftime('%Y%m%d')}-#{SecureRandom.hex(2).upcase}"
    end
  end
end
