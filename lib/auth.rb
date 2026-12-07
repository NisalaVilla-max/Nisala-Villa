# frozen_string_literal: true

require 'openssl'
require 'securerandom'
require 'base64'
require 'json'

module Nisala
  module Auth
    SECRET_KEY_PATH = File.expand_path('../db/.session_secret', __dir__)

    def self.secret_key
      return @secret_key if @secret_key
      if File.exist?(SECRET_KEY_PATH)
        @secret_key = File.read(SECRET_KEY_PATH).strip
      else
        FileUtils.mkdir_p(File.dirname(SECRET_KEY_PATH))
        @secret_key = SecureRandom.hex(32)
        File.write(SECRET_KEY_PATH, @secret_key)
        File.chmod(0o600, SECRET_KEY_PATH)
      end
      @secret_key
    end

    def self.hash_password(password)
      salt = SecureRandom.hex(16)
      dk = OpenSSL::PKCS5.pbkdf2_hmac(
        password.to_s,
        salt,
        120_000,
        32,
        OpenSSL::Digest::SHA256.new
      ).unpack1('H*')
      "pbkdf2_sha256$120000$#{salt}$#{dk}"
    end

    def self.verify_password(password, stored_hash)
      parts = stored_hash.to_s.split('$')
      return false unless parts.length == 4 && parts[0] == 'pbkdf2_sha256'
      iters = parts[1].to_i
      salt = parts[2]
      expected = parts[3]
      return false if iters < 10_000 || salt.empty? || expected.empty?

      dk = OpenSSL::PKCS5.pbkdf2_hmac(
        password.to_s,
        salt,
        iters,
        32,
        OpenSSL::Digest::SHA256.new
      ).unpack1('H*')
      secure_compare(dk, expected)
    end

    def self.sign_session(payload)
      data = Base64.urlsafe_encode64(JSON.generate(payload), padding: false)
      sig = OpenSSL::HMAC.hexdigest('SHA256', secret_key, data)
      "#{data}.#{sig}"
    end

    def self.verify_session(token)
      return nil if token.nil? || token.empty?
      data, sig = token.split('.', 2)
      return nil if data.nil? || sig.nil?

      expected_sig = OpenSSL::HMAC.hexdigest('SHA256', secret_key, data)
      return nil unless secure_compare(sig, expected_sig)

      payload = JSON.parse(Base64.urlsafe_decode64(data))
      return nil if payload['exp'].to_i < Time.now.to_i
      payload
    rescue StandardError
      nil
    end

    def self.secure_compare(a, b)
      return false unless a.bytesize == b.bytesize
      l = a.unpack('C*')
      res = 0
      b.each_byte.with_index { |byte, i| res |= byte ^ l[i] }
      res.zero?
    end
  end
end
