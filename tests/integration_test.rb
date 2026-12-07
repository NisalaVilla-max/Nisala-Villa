# frozen_string_literal: true

require 'json'
require 'date'
require 'fileutils'
require 'tmpdir'

test_db = File.join(Dir.tmpdir, "nisala_test_#{Process.pid}.sqlite3")
FileUtils.rm_f(test_db)

require_relative '../lib/db'
Nisala::Db.db_path = test_db
require_relative '../server'

SERVER = Nisala::Server.new(port: 4599, host: '127.0.0.1')

class MockReq
  attr_reader :request_method, :path, :query_string, :body

  def initialize(method, full_path, body: nil, headers: {}, cookie: nil)
    @request_method = method.to_s.upcase
    @path, @query_string = full_path.split('?', 2)
    @body = body ? JSON.generate(body) : ''
    @headers = {}
    headers.each { |k, v| @headers[k.downcase] = v }
    @headers['cookie'] = cookie if cookie
  end

  def [](key)
    @headers[key.to_s.downcase]
  end
end

class MockRes
  attr_accessor :status, :body

  def initialize
    @status = 200
    @headers = {}
    @body = ''
  end

  def [](key)
    @headers[key.to_s.downcase]
  end

  def []=(key, val)
    @headers[key.to_s.downcase] = val
  end
end

def req_json(method, path, body: nil, headers: {}, cookie: nil)
  req = MockReq.new(method, path, body: body, headers: headers, cookie: cookie)
  res = MockRes.new
  SERVER.dispatch(req, res)
  parsed = JSON.parse(res.body) rescue res.body
  [res.status.to_i, parsed, res]
end

def assert(cond, msg)
  raise "ASSERTION FAILED: #{msg}" unless cond
  puts "PASS: #{msg}"
end

begin
  # 1. Public bootstrap & SEO
  code, boot, _ = req_json(:get, '/api/public/bootstrap')
  assert(code == 200, 'Bootstrap returns 200')
  assert(boot['rooms'].length == 2, 'Two private AC cottages seeded')
  assert(boot['rate_plans'].length == 5, 'Five rate plans seeded')
  assert(boot['day_out_packages'].first['price_lkr'].to_i == 45000, 'Day Out reference price is LKR 45000')

  code_robots, _, _ = req_json(:get, '/robots.txt')
  assert(code_robots == 200, 'robots.txt served')
  code_sitemap, _, _ = req_json(:get, '/sitemap.xml')
  assert(code_sitemap == 200, 'sitemap.xml served')
  code_home, home_body, _ = req_json(:get, '/')
  assert(code_home == 200 && home_body.include?('NISALA VILLA'), 'Homepage HTML served')
  code_adm, adm_body, _ = req_json(:get, '/admin.html')
  assert(code_adm == 200 && adm_body.include?('Administration Dashboard'), 'Admin HTML served')

  # 2. Availability & Booking + Double-booking prevention
  ci = (Date.today + 3).iso8601
  co = (Date.today + 5).iso8601
  code, avail, _ = req_json(:get, "/api/public/availability?check_in=#{ci}&check_out=#{co}&adults=2&children=0")
  assert(code == 200, 'Availability check returns 200')
  cottage1 = avail['rooms'].find { |r| r['id'].to_i == 1 }
  assert(cottage1['is_available'] == true, 'Cottage I available before booking')

  code, booked, _ = req_json(:post, '/api/public/bookings', body: {
    room_category_id: 1,
    rate_plan_id: 2,
    check_in: ci,
    check_out: co,
    adults: 2,
    children: 0,
    promo_code: 'COUPLE10',
    full_name: 'Test Guest',
    email: 'testguest@example.com',
    phone: '+94 77 123 4567',
    payment_method: 'payhere_gateway'
  })
  assert(code == 201, 'Room booking created (201)')
  ref = booked['reservation']['reference_no']
  assert(ref.start_with?('NV-'), "Reference generated (#{ref})")
  assert(booked['quote']['discount_amount_lkr'].to_i > 0, 'COUPLE10 promo discount applied')

  # Attempt double booking on same cottage & overlapping dates
  code2, _, _ = req_json(:post, '/api/public/bookings', body: {
    room_category_id: 1,
    rate_plan_id: 1,
    check_in: ci,
    check_out: co,
    adults: 2,
    full_name: 'Overlap Guest',
    email: 'overlap@example.com',
    phone: '+94 77 999 8888',
    payment_method: 'pay_at_property'
  })
  assert(code2 == 409, 'Overlapping booking rejected with 409 Conflict (no double bookings)')

  # Complete PayHere payment & Lookup
  code_pay, pay_res, _ = req_json(:post, '/api/public/bookings/pay', body: {
    reference_no: ref,
    email: 'testguest@example.com',
    payment_method: 'payhere_gateway'
  })
  assert(code_pay == 200 && pay_res['reservation']['payment_status'] == 'paid', 'PayHere payment marks booking paid & confirmed')

  code_lk, lk_res, _ = req_json(:get, "/api/public/bookings/lookup?ref=#{ref}&email=testguest@example.com")
  assert(code_lk == 200 && lk_res['reservation']['status'] == 'confirmed', 'Guest booking lookup verified')

  # Cancel booking and confirm availability restores
  code_can, _, _ = req_json(:post, '/api/public/bookings/cancel', body: { reference_no: ref, email: 'testguest@example.com', reason: 'Test cancel' })
  assert(code_can == 200, 'Guest booking cancellation succeeded')
  _, avail_after, _ = req_json(:get, "/api/public/availability?check_in=#{ci}&check_out=#{co}&adults=2")
  assert(avail_after['rooms'].find { |r| r['id'].to_i == 1 }['is_available'] == true, 'Cottage I available again after cancellation')

  # 3. Day Out booking & capacity/conflict validation
  do_date = (Date.today + 6).iso8601
  code_do_fail, _, _ = req_json(:post, '/api/public/day-out/bookings', body: {
    package_id: 1, event_date: do_date, guests_count: 25, full_name: 'Too Many', email: 'a@b.com', phone: '0771112222'
  })
  assert(code_do_fail == 400, 'Day Out rejects >20 guests')

  code_do, do_res, _ = req_json(:post, '/api/public/day-out/bookings', body: {
    package_id: 1, event_date: do_date, guests_count: 15, full_name: 'Day Out Host', email: 'host@example.com', phone: '0771112222', payment_method: 'pay_at_property'
  })
  assert(code_do == 201 && do_res['reservation']['total_amount_lkr'].to_i == 45000, 'Day Out booking created at LKR 45000')

  code_do2, _, _ = req_json(:post, '/api/public/day-out/bookings', body: {
    package_id: 1, event_date: do_date, guests_count: 8, full_name: 'Second Group', email: 'g2@example.com', phone: '0773334444'
  })
  assert(code_do2 == 409, 'Duplicate Day Out date blocked with 409')

  # 4. Dining, Enquiries & Review moderation
  code_din, _, _ = req_json(:post, '/api/public/dining-reservations', body: {
    guest_name: 'Diner', email: 'diner@example.com', phone: '0771112233', reservation_date: do_date, meal_slot: 'Dinner', guests_count: 4
  })
  assert(code_din == 201, 'Dining reservation created')

  code_rev, _, _ = req_json(:post, '/api/public/reviews', body: {
    guest_name: 'Pending Reviewer', rating: 5, review_text: 'Lovely cinnamon estate!'
  })
  assert(code_rev == 201, 'Review submitted')
  _, boot_mid, _ = req_json(:get, '/api/public/bootstrap')
  assert(boot_mid['reviews'].none? { |r| r['guest_name'] == 'Pending Reviewer' }, 'Unapproved review hidden from public')

  # 5. Admin Auth, CSRF, Overview, Moderation, Reports & Backup
  unauth_code, _, _ = req_json(:get, '/api/admin/overview')
  assert(unauth_code == 401, 'Unauthenticated admin overview blocked (401)')

  login_code, login_res, login_http = req_json(:post, '/api/admin/login', body: { username: 'admin', password: 'NisalaAdmin2026!' })
  assert(login_code == 200, 'Admin login succeeded')
  cookie = login_http['set-cookie'].split(';').first
  csrf = login_res['csrf_token']

  ov_code, ov_res, _ = req_json(:get, '/api/admin/overview', cookie: cookie)
  assert(ov_code == 200 && ov_res['kpis']['total_bookings'].to_i >= 2, 'Admin overview KPIs returned')

  # CSRF check on mutation
  no_csrf_code, _, _ = req_json(:post, '/api/admin/room-blocks', body: { room_category_id: 1, start_date: ci, end_date: co }, cookie: cookie)
  assert(no_csrf_code == 403, 'CSRF protection blocks mutation without X-CSRF-Token')

  # Approve review with CSRF token
  _, adm_revs, _ = req_json(:get, '/api/admin/reviews', cookie: cookie)
  pending = adm_revs['reviews'].find { |r| r['guest_name'] == 'Pending Reviewer' }
  app_code, _, _ = req_json(:put, "/api/admin/reviews/#{pending['id']}", body: { status: 'approved' }, headers: { 'X-CSRF-Token' => csrf }, cookie: cookie)
  assert(app_code == 200, 'Admin approved pending review')
  _, boot_after_rev, _ = req_json(:get, '/api/public/bootstrap')
  assert(boot_after_rev['reviews'].any? { |r| r['guest_name'] == 'Pending Reviewer' }, 'Approved review now visible publicly')

  # Financial report, CSV & Backup
  fin_code, fin_res, _ = req_json(:get, '/api/admin/reports/financial', cookie: cookie)
  assert(fin_code == 200 && fin_res['summary'].key?('monthly_revenue_lkr'), 'Financial report generated')

  csv_code, csv_body, _ = req_json(:get, '/api/admin/reports/export.csv', cookie: cookie)
  assert(csv_code == 200 && csv_body.include?('NV-DAY'), 'CSV financial export includes booking records')

  bk_code, bk_body, _ = req_json(:get, '/api/admin/backup', cookie: cookie)
  assert(bk_code == 200 && bk_body.to_s.start_with?('SQLite format 3'), 'SQLite database backup stream valid')

  puts "\nALL INTEGRATION TESTS PASSED!"
ensure
  FileUtils.rm_f(test_db)
end
