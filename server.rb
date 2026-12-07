# frozen_string_literal: true

require 'webrick'
require 'pathname'
require_relative 'lib/db'
require_relative 'db/seed'
require_relative 'lib/router'
require_relative 'lib/public_api'
require_relative 'lib/admin_api'

module Nisala
  class Server
    include HttpHelpers

    PUBLIC_DIR = File.expand_path('public', __dir__)

    def initialize(port: (ENV['PORT'] || 4567).to_i, host: ENV['HOST'] || '127.0.0.1')
      @port = port
      @host = host
      @public_api = PublicApi.new
      @admin_api = AdminApi.new
      Db.init!
      Seed.run!
    end

    def start
      server = WEBrick::HTTPServer.new(
        Port: @port,
        BindAddress: @host,
        Logger: WEBrick::Log.new($stderr, WEBrick::Log::INFO),
        AccessLog: [[$stderr, WEBrick::AccessLog::COMMON_LOG_FORMAT]]
      )

      server.mount_proc('/') do |req, res|
        dispatch(req, res)
      end

      trap('INT') { server.shutdown }
      trap('TERM') { server.shutdown }

      puts "NISALA VILLA server listening on http://#{@host}:#{@port}"
      server.start
    end

    def dispatch(req, res)
      path = req.path.to_s

      if path.start_with?('/api/public/')
        @public_api.handle(req, res, path)
      elsif path.start_with?('/api/admin/')
        @admin_api.handle(req, res, path)
      elsif path == '/robots.txt'
        text_response(res, 200, "User-agent: *\nAllow: /\nDisallow: /admin.html\nDisallow: /api/admin/\nSitemap: /sitemap.xml\n")
      elsif path == '/sitemap.xml'
        serve_sitemap(req, res)
      elsif path == '/admin' || path == '/admin/'
        serve_file(res, File.join(PUBLIC_DIR, 'admin.html'))
      else
        serve_static(res, path)
      end
    end

    def serve_sitemap(req, res)
      host_hdr = req['Host'] || "localhost:#{@port}"
      scheme = req['X-Forwarded-Proto'] || 'http'
      base = "#{scheme}://#{host_hdr}"
      xml = <<~XML
        <?xml version="1.0" encoding="UTF-8"?>
        <urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
          <url><loc>#{base}/</loc><priority>1.0</priority></url>
          <url><loc>#{base}/#accommodation</loc><priority>0.9</priority></url>
          <url><loc>#{base}/#rates</loc><priority>0.9</priority></url>
          <url><loc>#{base}/#day-out</loc><priority>0.9</priority></url>
          <url><loc>#{base}/#dining</loc><priority>0.8</priority></url>
          <url><loc>#{base}/#experiences</loc><priority>0.8</priority></url>
          <url><loc>#{base}/#gallery</loc><priority>0.8</priority></url>
          <url><loc>#{base}/#offers</loc><priority>0.8</priority></url>
          <url><loc>#{base}/#contact</loc><priority>0.8</priority></url>
        </urlset>
      XML
      text_response(res, 200, xml, content_type: 'application/xml; charset=utf-8')
    end

    def serve_static(res, path)
      rel = path == '/' ? 'index.html' : path.sub(%r{^/+}, '')
      target = File.expand_path(rel, PUBLIC_DIR)

      # Prevent directory traversal outside PUBLIC_DIR
      unless target.start_with?(PUBLIC_DIR + '/') || target == File.join(PUBLIC_DIR, 'index.html')
        return text_response(res, 403, 'Forbidden')
      end

      if File.directory?(target)
        target = File.join(target, 'index.html')
      end

      unless File.file?(target)
        return serve_file(res, File.join(PUBLIC_DIR, 'index.html')) unless rel.include?('.')
        return text_response(res, 404, 'Not Found')
      end

      serve_file(res, target)
    end

    def serve_file(res, filepath)
      ext = File.extname(filepath).downcase
      res.status = 200
      res['Content-Type'] = MIME_TYPES[ext] || 'application/octet-stream'
      if %w[.jpg .jpeg .png .webp .css .js].include?(ext)
        res['Cache-Control'] = 'public, max-age=3600'
      else
        res['Cache-Control'] = 'no-cache'
      end
      set_security_headers(res)
      res.body = File.binread(filepath)
    end
  end
end

if __FILE__ == $PROGRAM_NAME
  Nisala::Server.new.start
end
