# frozen_string_literal: true

require 'date'
require 'json'
require_relative '../lib/db'
require_relative '../lib/auth'

module Nisala
  module Seed
    def self.run!(force: false)
      Db.init!
      existing_users = Db.query_one('SELECT COUNT(*) AS cnt FROM users')
      return false if !force && existing_users && existing_users['cnt'].to_i > 0

      settings = [
        ['property_name', 'NISALA VILLA', 'brand', 'Property Name'],
        ['property_tagline', 'A Peaceful Luxury Retreat Surrounded by a Fragrant Cinnamon Estate', 'brand', 'Tagline'],
        ['property_address', 'Keppetigahalanda Rd, Puwakwatta, Darga Town, Aluthgama, Sri Lanka', 'contact', 'Property Address'],
        ['property_phone', '077 758 2169', 'contact', 'Telephone Number'],
        ['whatsapp_number', '+94777582169', 'contact', 'WhatsApp Number'],
        ['property_email', 'reservations@nisalavilla.example (Editable in Admin)', 'contact', 'Property Email'],
        ['admin_notification_email', 'reservations@nisalavilla.example', 'notifications', 'Admin Alert Email'],
        ['google_rating', '4.5', 'social', 'Google Rating'],
        ['google_review_count', '22', 'social', 'Google Review Count'],
        ['google_maps_query', 'Nisala Villa, Keppetigahalanda Rd, Puwakwatta, Darga Town, Aluthgama, Sri Lanka', 'contact', 'Google Maps Location Query'],
        ['directions_summary', 'Located along Keppetigahalanda Road in Puwakwatta, Darga Town, Aluthgama — approximately 15 minutes from the Southern Expressway (Welipenna Exit) and 10 minutes from Bentota & Aluthgama town.', 'contact', 'Directions Summary'],
        ['instagram_url', '', 'social', 'Instagram URL'],
        ['facebook_url', '', 'social', 'Facebook URL'],
        ['tripadvisor_url', '', 'social', 'TripAdvisor / Booking URL'],
        ['ga_measurement_id', '', 'seo', 'Google Analytics Measurement ID'],
        ['seo_title', 'NISALA VILLA | Luxury Boutique Villa in Aluthgama, Sri Lanka', 'seo', 'SEO Page Title'],
        ['seo_description', 'NISALA VILLA is a peaceful luxury boutique villa surrounded by a cinnamon estate in Aluthgama, Sri Lanka. Featuring two private air-conditioned cottages, swimming pool, dining, and private day-out packages.', 'seo', 'SEO Meta Description'],
        ['hero_eyebrow', 'ALUTHGAMA · SRI LANKA', 'homepage', 'Hero Eyebrow'],
        ['hero_title', 'Sanctuary Among the Cinnamon Groves', 'homepage', 'Hero Headline'],
        ['hero_subtitle', 'A peaceful luxury boutique villa in Aluthgama offering private air-conditioned cottages, serene poolside relaxation, and bespoke Sri Lankan hospitality.', 'homepage', 'Hero Subtitle'],
        ['hero_image_url', '/images/hero-villa.jpg', 'homepage', 'Hero Background Image URL'],
        ['hero_video_url', '', 'homepage', 'Optional Hero Video URL (MP4)'],
        ['about_title', 'Privacy, Nature & Personalised Sri Lankan Hospitality', 'homepage', 'About Us Headline'],
        ['about_story', 'Tucked along quiet Keppetigahalanda Road in Aluthgama, NISALA VILLA is an intimate boutique retreat nestled within a tranquil cinnamon estate. Designed for discerning travellers, couples, families, and private gatherings, our sanctuary pairs two secluded air-conditioned cottages with a calm slate swimming pool, dedicated dining pavilion, kitchen and BBQ facilities, and attentive personal care.', 'homepage', 'About Us Story'],
        ['check_in_time', '2:00 PM', 'policy', 'Standard Check-In Time'],
        ['check_out_time', '11:00 AM', 'policy', 'Standard Check-Out Time'],
        ['cancellation_policy', 'Free cancellation up to 7 days prior to arrival. Cancellations within 7 days incur a 50% stay charge; no-shows or cancellations within 24 hours are charged 100% of the reservation.', 'policy', 'Cancellation Policy'],
        ['payment_bank_details', "Bank Name: Configure in Admin Settings\nAccount Name: NISALA VILLA\nAccount Number: Configure in Admin Settings\nBranch: Aluthgama, Sri Lanka\nPlease share your transfer slip via WhatsApp (077 758 2169) with your booking reference.", 'payment', 'Sri Lankan Bank Transfer Instructions'],
        ['payhere_merchant_id', 'SANDBOX_CONFIGURE_IN_ADMIN', 'payment', 'PayHere Sri Lanka Merchant ID'],
        ['payhere_mode', 'sandbox', 'payment', 'PayHere Mode (sandbox / live)'],
        ['smtp_host', '', 'notifications', 'SMTP Host'],
        ['smtp_port', '587', 'notifications', 'SMTP Port'],
        ['smtp_user', '', 'notifications', 'SMTP Username'],
        ['smtp_password', '', 'notifications', 'SMTP Password'],
        ['smtp_from_email', '', 'notifications', 'SMTP From Email']
      ]

      settings.each do |k, v, cat, lbl|
        Db.execute(
          'INSERT OR REPLACE INTO settings (key, value, category, label) VALUES (?, ?, ?, ?)',
          [k, v, cat, lbl]
        )
      end

      # Default Admin Users (Super Admin + Manager)
      if Db.query_one('SELECT COUNT(*) AS cnt FROM users')['cnt'].to_i.zero?
        Db.execute(
          'INSERT INTO users (username, email, full_name, role, password_hash) VALUES (?, ?, ?, ?, ?)',
          ['admin', 'admin@nisalavilla.example', 'Nisala Villa Administrator', 'super_admin', Auth.hash_password('NisalaAdmin2026!')]
        )
        Db.execute(
          'INSERT INTO users (username, email, full_name, role, password_hash) VALUES (?, ?, ?, ?, ?)',
          ['manager', 'manager@nisalavilla.example', 'Property Manager', 'manager', Auth.hash_password('NisalaManager2026!')]
        )
      end

      # Room Categories: Two private air-conditioned cottages (editable placeholder names/rates)
      if Db.query_one('SELECT COUNT(*) AS cnt FROM room_categories')['cnt'].to_i.zero?
        Db.execute(
          'INSERT INTO room_categories (slug, name, tagline, description, max_occupancy, max_adults, max_children, bed_config, room_size_sqm, ac_info, bathroom_info, amenities_json, included_services_json, images_json, standard_rate_lkr, weekend_rate_lkr, seasonal_rate_lkr, promo_rate_lkr, extra_person_rate_lkr, unit_count, sort_order) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [
            'private-cottage-one',
            'Private Air-Conditioned Cottage I',
            'Secluded Cinnamon Garden Sanctuary (Sample Details — Editable in Admin)',
            'A private, air-conditioned standalone cottage surrounded by lush cinnamon foliage with a shaded timber verandah, peaceful estate views, and attentive personalised service. All room specifications and rates can be updated anytime via the Administration Dashboard.',
            3, 2, 1,
            '1 King Bed (Configurable)',
            45,
            'Split Inverter Air Conditioning + Ceiling Fan',
            'Private en-suite bathroom with hot water rain shower & organic toiletries',
            JSON.generate(['Air Conditioning', 'Private Verandah', 'Wi-Fi Access', 'Tea & Ceylon Cinnamon Infusions', 'Pool Access', 'Estate Garden Views', 'In-Room Safe']),
            JSON.generate(['Welcome Refreshment on Arrival', 'Swimming Pool Access', 'Private Cinnamon Estate Stroll', 'Complimentary Parking']),
            JSON.generate(['/images/cottage-exterior.jpg', '/images/cottage-interior.jpg']),
            28000, 32000, 36000, 25000, 5000, 1, 1
          ]
        )
        Db.execute(
          'INSERT INTO room_categories (slug, name, tagline, description, max_occupancy, max_adults, max_children, bed_config, room_size_sqm, ac_info, bathroom_info, amenities_json, included_services_json, images_json, standard_rate_lkr, weekend_rate_lkr, seasonal_rate_lkr, promo_rate_lkr, extra_person_rate_lkr, unit_count, sort_order) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [
            'private-cottage-two',
            'Private Air-Conditioned Cottage II',
            'Poolside Tropical Pavilion (Sample Details — Editable in Admin)',
            'Our second private air-conditioned boutique cottage offering direct proximity to the swimming pool, generous natural light, and serene privacy for couples or small families. Room details, photographs, and LKR rates are fully editable in the Admin Dashboard.',
            4, 3, 2,
            '1 King Bed + Optional Daybed (Configurable)',
            48,
            'Split Inverter Air Conditioning + Ceiling Fan',
            'Private en-suite bathroom with hot water shower & luxury bath linens',
            JSON.generate(['Air Conditioning', 'Poolside Terrace', 'Wi-Fi Access', 'Tea & Coffee Station', 'Pool Access', 'Private Seating Area', 'Mini Cooler']),
            JSON.generate(['Welcome Refreshment on Arrival', 'Swimming Pool Access', 'Cinnamon Garden Access', 'Complimentary Parking']),
            JSON.generate(['/images/cottage-interior.jpg', '/images/cottage-exterior.jpg']),
            30000, 34000, 38000, 27000, 5000, 1, 2
          ]
        )
      end

      # Rate Plans
      if Db.query_one('SELECT COUNT(*) AS cnt FROM rate_plans')['cnt'].to_i.zero?
        plans = [
          ['RO', 'Room Only', 'Accommodation in your private air-conditioned cottage with full estate & pool access.', 0, ['Private AC Cottage', 'Swimming Pool Access', 'Welcome Drink'], 1],
          ['BB', 'Bed & Breakfast', 'Includes freshly prepared Sri Lankan or Continental breakfast served in the dining pavilion.', 3500, ['Private AC Cottage', 'Daily Artisanal Breakfast', 'Swimming Pool Access'], 2],
          ['HB', 'Half Board', 'Includes daily breakfast plus your choice of curated lunch or candlelit Sri Lankan dinner.', 7500, ['Private AC Cottage', 'Daily Breakfast', 'Curated Lunch or Dinner', 'Swimming Pool Access'], 3],
          ['FB', 'Full Board', 'Complete culinary immersion with breakfast, lunch, evening Ceylon tea, and dinner.', 11500, ['Private AC Cottage', 'Breakfast, Lunch & Dinner', 'Evening Ceylon Tea', 'Swimming Pool Access'], 4],
          ['PKG', 'Special Retreat Package', 'Includes Bed & Breakfast plus private cinnamon estate walk and evening garden dining experience.', 9500, ['Private AC Cottage', 'Daily Breakfast', 'Private Estate Walk', 'Special Dinner Setup'], 5]
        ]
        plans.each do |code, name, desc, supp, inc, sort|
          Db.execute(
            'INSERT INTO rate_plans (code, name, description, per_person_supplement_lkr, inclusions_json, sort_order) VALUES (?, ?, ?, ?, ?, ?)',
            [code, name, desc, supp, JSON.generate(inc), sort]
          )
        end
      end

      # Extra Services (editable)
      if Db.query_one('SELECT COUNT(*) AS cnt FROM extra_services')['cnt'].to_i.zero?
        extras = [
          ['Private Garden BBQ Setup & Grill Master', 'dining', 'Custom evening charcoal BBQ setup in the cinnamon garden (configurable in Admin).', 12000, 'per_stay'],
          ['Candlelit Pavilion Dinner for Two', 'dining', 'Romantic private lantern-lit Sri Lankan tasting menu by the pool.', 9500, 'per_stay'],
          ['Airport / Expressway Private Transfer', 'transfer', 'Dedicated private air-conditioned vehicle arrangement (rates editable in Admin).', 18000, 'per_stay'],
          ['Guided Cinnamon Estate Walk & Tasting', 'experience', 'Discover traditional Ceylon cinnamon harvesting and spice tea tasting.', 3500, 'per_person']
        ]
        extras.each do |n, c, d, p, t|
          Db.execute('INSERT INTO extra_services (name, category, description, price_lkr, pricing_type) VALUES (?, ?, ?, ?, ?)', [n, c, d, p, t])
        end
      end

      # Day Out Packages (exact details from specification)
      if Db.query_one('SELECT COUNT(*) AS cnt FROM day_out_packages')['cnt'].to_i.zero?
        Db.execute(
          'INSERT INTO day_out_packages (name, description, operating_hours, max_guests, price_lkr, inclusions_json, meal_options_json, additional_services_json, event_type, image_url, sort_order) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [
            'Private Villa Day Out Package',
            'Enjoy exclusive daytime sanctuary at NISALA VILLA from 8:00 AM to 6:00 PM for families, corporate retreats, and intimate celebrations of up to 20 guests.',
            '8:00 AM – 6:00 PM',
            20,
            45000,
            JSON.generate([
              'Two air-conditioned private cottages',
              'Restaurant facilities',
              'Swimming pool access',
              'Kitchen facilities',
              'BBQ facilities',
              'Private relaxation areas across the cinnamon estate'
            ]),
            JSON.generate([
              { 'name' => 'Self-Catering / Kitchen & BBQ Access', 'price_lkr' => 0 },
              { 'name' => 'Curated Sri Lankan Rice & Curry Buffet (Per Guest)', 'price_lkr' => 3500 },
              { 'name' => 'Evening BBQ & Grill Platter Upgrade (Per Guest)', 'price_lkr' => 4500 }
            ]),
            JSON.generate([
              { 'name' => 'Dedicated BBQ Grill Assistant', 'price_lkr' => 6000 },
              { 'name' => 'Celebration Floral & Table Styling', 'price_lkr' => 8500 }
            ]),
            'Private Group Day Out',
            '/images/poolside-cabana.jpg',
            1
          ]
        )
      end

      # Facilities
      if Db.query_one('SELECT COUNT(*) AS cnt FROM facilities')['cnt'].to_i.zero?
        facilities = [
          ['swimming-pool', 'Swimming Pool', 'Tranquil Slate Pool & Sun Deck', 'Framed by tropical palms and cinnamon trees, our serene swimming pool offers complete privacy for morning laps and afternoon lounging.', '/images/swimming-pool.jpg', ['Private poolside loungers', 'Poolside relaxation deck', 'Surrounded by lush greenery'], 1],
          ['private-cottages', 'Private Air-Conditioned Cottages', 'Two Secluded Garden Pavilions', 'Two thoughtfully appointed air-conditioned cottages offering restful quietude, crisp linens, and private verandahs overlooking the estate.', '/images/cottage-exterior.jpg', ['Two private AC cottages', 'En-suite bathrooms', 'Shaded garden verandahs'], 2],
          ['restaurant', 'Restaurant & Dining Pavilion', 'Open-Air Culinary Hospitality', 'Savour authentic Sri Lankan home-style flavours and continental favourites in our intimate open-air dining pavilion.', '/images/dining-pavilion.jpg', ['Fresh local ingredients', 'Indoor & outdoor seating', 'Bespoke meal requests'], 3],
          ['kitchen-facilities', 'Kitchen Facilities', 'Well-Equipped Guest & Event Kitchen', 'Available for private day-out gatherings and extended stays, allowing guests and private chefs to prepare preferred meals effortlessly.', '/images/dining-pavilion.jpg', ['Clean prep counters', 'Refrigeration & cookware', 'Ideal for family day-outs'], 4],
          ['bbq-facilities', 'BBQ Facilities', 'Evening Garden Grill Under the Stars', 'Host memorable charcoal BBQ evenings beneath warm garden lanterns amidst the fragrance of the surrounding cinnamon estate.', '/images/garden-bbq.jpg', ['Dedicated outdoor BBQ station', 'Garden dining seating', 'Evening lantern lighting'], 5],
          ['cinnamon-estate', 'Cinnamon Estate Surroundings', 'Botanical Privacy in Aluthgama', 'Wake to birdsong and warm spice breezes across our peaceful cinnamon plantation, far from city noise yet close to coastal beaches.', '/images/hero-villa.jpg', ['Lush cinnamon groves', 'Peaceful walking paths', 'Natural tropical shade'], 6],
          ['relaxation-spaces', 'Outdoor Relaxation Spaces', 'Poolside Cabana & Verandah Lounges', 'Unwind with Ceylon tea or a good book across shaded garden cabanas, timber decks, and quiet lawns.', '/images/poolside-cabana.jpg', ['Shaded poolside seating', 'Garden loungers', 'Quiet reading corners'], 7],
          ['private-celebrations', 'Private Gatherings & Celebrations', 'Intimate Milestones & Day Retreats', 'Celebrate birthdays, anniversaries, family reunions, or boutique corporate offsites for up to 20 guests in total privacy.', '/images/garden-bbq.jpg', ['Up to 20 guests (Day Out)', 'Custom table arrangements', 'Full-property privacy'], 8]
        ]
        facilities.each do |slug, title, sub, desc, img, hi, sort|
          Db.execute(
            'INSERT INTO facilities (slug, title, subtitle, description, image_url, highlights_json, sort_order) VALUES (?, ?, ?, ?, ?, ?, ?)',
            [slug, title, sub, desc, img, JSON.generate(hi), sort]
          )
        end
      end

      # Dining Menu Items (editable sample items)
      if Db.query_one('SELECT COUNT(*) AS cnt FROM menu_items')['cnt'].to_i.zero?
        menu = [
          ['Breakfast', 'Traditional Sri Lankan Heritage Breakfast', 'Crisp string hoppers or milk rice served with coconut sambol, dhal curry, and Ceylon spiced tea (Sample item — editable in Admin).', 2800, 'Local Specialty', '/images/dining-pavilion.jpg', 1],
          ['Breakfast', 'Estate Continental Breakfast', 'Seasonal tropical fruit platter, farm eggs to order, artisanal toast, butter, preserves, and freshly brewed coffee.', 2600, 'Vegetarian Option', '/images/dining-pavilion.jpg', 2],
          ['Lunch & Dinner', 'Aluthgama Rice & Curry Feast', 'Fragrant red or saffron rice accompanied by five seasonal vegetable curries, chef-selected protein, papadam, and chutney.', 3800, 'Authentic', '/images/dining-pavilion.jpg', 3],
          ['Lunch & Dinner', 'Coastal Grilled Catch of the Day', 'Fresh southern-coast fish marinated in lime, garlic, and cinnamon leaf, served with herb potatoes and garden greens.', 4800, 'Gluten-Free', '/images/dining-pavilion.jpg', 4],
          ['BBQ Dining', 'Nisala Garden Charcoal BBQ Platter', 'Marinated chicken, spiced seafood skewers, grilled corn, garlic bread, and garden salad prepared fresh at the outdoor grill.', 5500, 'Signature BBQ', '/images/garden-bbq.jpg', 5],
          ['Beverages & High Tea', 'Ceylon Cinnamon Iced Tea & King Coconut', 'Chilled single-estate Ceylon tea infused with freshly harvested cinnamon bark or fresh chilled thambili.', 950, 'Refreshing', '/images/poolside-cabana.jpg', 6],
          ['Special Dining', 'Private Candlelit Garden Tasting Menu', 'Bespoke three-course private dining arrangement beside the swimming pool with floral table styling.', 9500, 'Advance Reservation', '/images/garden-bbq.jpg', 7]
        ]
        menu.each do |cat, name, desc, price, tags, img, sort|
          Db.execute(
            'INSERT INTO menu_items (category, name, description, price_lkr, dietary_tags, image_url, sort_order) VALUES (?, ?, ?, ?, ?, ?, ?)',
            [cat, name, desc, price, tags, img, sort]
          )
        end
      end

      # Photo & Video Gallery (all 7 required categories)
      if Db.query_one('SELECT COUNT(*) AS cnt FROM gallery_items')['cnt'].to_i.zero?
        gallery = [
          ['Property Exterior', 'image', 'Twilight Sanctuary', 'NISALA VILLA glowing softly at dusk amidst tropical greenery', '/images/hero-villa.jpg', 1],
          ['Accommodation', 'image', 'Private Cottage Verandah', 'Shaded teak verandah surrounded by cinnamon foliage', '/images/cottage-exterior.jpg', 2],
          ['Accommodation', 'image', 'Minimalist Cottage Suite', 'Air-conditioned bedroom opening to the garden terrace', '/images/cottage-interior.jpg', 3],
          ['Swimming Pool', 'image', 'Slate Infinity Swimming Pool', 'Tranquil pool deck framed by palms and frangipani', '/images/swimming-pool.jpg', 4],
          ['Restaurant & Dining', 'image', 'Candlelit Dining Pavilion', 'Intimate evening dining experience at NISALA VILLA', '/images/dining-pavilion.jpg', 5],
          ['Garden & Nature', 'image', 'Cinnamon Estate Canopy', 'Lush green surroundings along Keppetigahalanda Road', '/images/cottage-exterior.jpg', 6],
          ['Guest Experiences', 'image', 'Poolside Cabana Lounge', 'Day-out relaxation and tropical refreshments by the pool', '/images/poolside-cabana.jpg', 7],
          ['Events & Celebrations', 'image', 'Garden Lantern BBQ Evening', 'Private outdoor celebrations under warm estate lanterns', '/images/garden-bbq.jpg', 8]
        ]
        gallery.each do |cat, type, title, cap, url, sort|
          Db.execute(
            'INSERT INTO gallery_items (category, media_type, title, caption, url, thumbnail_url, sort_order) VALUES (?, ?, ?, ?, ?, ?, ?)',
            [cat, type, title, cap, url, url, sort]
          )
        end
      end

      # Special Offers (editable)
      if Db.query_one('SELECT COUNT(*) AS cnt FROM offers')['cnt'].to_i.zero?
        offers = [
          ['Cinnamon Estate Couple Escape', 'Couple', 'COUPLE10', 10, 0, 'Enjoy 10% savings on 2+ night cottage stays with complimentary welcome refreshments and late check-out subject to availability.', 'Valid on direct website bookings. Editable in Admin Dashboard.', '2026-01-01', '2027-12-31', '/images/cottage-interior.jpg'],
          ['Extended Retreat Offer', 'Long Stay', 'STAY3PLUS', 15, 0, 'Stay three nights or longer in our private air-conditioned cottages and receive 15% off your total room tariff.', 'Applicable to direct online reservations of 3+ nights.', '2026-01-01', '2027-12-31', '/images/swimming-pool.jpg'],
          ['Private Group Day Out Special', 'Day Out', 'DAYOUT45', 0, 0, 'Book the full Day Out Package (8:00 AM – 6:00 PM for up to 20 guests) starting at LKR 45,000 with access to both AC cottages, pool, kitchen & BBQ.', 'Subject to date availability. Package inclusions customizable in Admin.', '2026-01-01', '2027-12-31', '/images/poolside-cabana.jpg']
        ]
        offers.each do |title, cat, code, pct, lkr, sum, terms, vf, vt, img|
          Db.execute(
            'INSERT INTO offers (title, category, promo_code, discount_percent, discount_lkr, summary, terms, valid_from, valid_to, image_url) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            [title, cat, code, pct, lkr, sum, terms, vf, vt, img]
          )
        end
      end

      # Guest Reviews (approved placeholders reflecting 4.5 Google rating context, editable/moderated in Admin)
      if Db.query_one('SELECT COUNT(*) AS cnt FROM reviews')['cnt'].to_i.zero?
        reviews = [
          ['Dilshan Perera', 'Colombo, Sri Lanka', 5, 'An unforgettable hidden gem in Aluthgama. Surrounded by cinnamon trees, the private air-conditioned cottages and swimming pool gave our family total peace and privacy.', '2026-10-18', '', 'google', 'approved'],
          ['Amaya & Kasun', 'Kandy, Sri Lanka', 5, 'We hosted our intimate family day-out here and loved having the pool, kitchen, and BBQ facilities all to ourselves. Warm hospitality from start to finish.', '2026-11-04', '', 'google', 'approved'],
          ['Sophie Laurent', 'Zurich, Switzerland', 4, 'Calm, spotless, and wonderfully quiet. Waking up to birdsong in the cinnamon estate and enjoying Sri Lankan breakfast by the garden was the highlight of our south coast trip.', '2026-11-22', '', 'website', 'approved']
        ]
        reviews.each do |name, loc, rating, text, date, photo, src, status|
          Db.execute(
            'INSERT INTO reviews (guest_name, guest_location, rating, review_text, stay_date, photo_url, source, status) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
            [name, loc, rating, text, date, photo, src, status]
          )
        end
      end

      # Sample initial guest & reservation far enough in the future (14 days out on Cottage II) so today/near-term remains free
      if Db.query_one('SELECT COUNT(*) AS cnt FROM reservations')['cnt'].to_i.zero?
        gid = Db.insert(
          'INSERT INTO guests (full_name, email, phone, country, notes) VALUES (?, ?, ?, ?, ?)',
          ['Sample Guest (Editable)', 'sample.guest@example.com', '+94 77 000 0000', 'Sri Lanka', 'Sample record for Admin Dashboard demonstration']
        )
        ci = (Date.today + 14).iso8601
        co = (Date.today + 16).iso8601
        rid = Db.insert(
          'INSERT INTO reservations (reference_no, booking_type, room_category_id, rate_plan_id, guest_id, check_in, check_out, adults, children, nights, extra_persons, base_amount_lkr, extras_amount_lkr, discount_amount_lkr, total_amount_lkr, paid_amount_lkr, payment_method, payment_status, status, booking_source, special_requests) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          ['NV-SAMPLE-0001', 'room', 2, 2, gid, ci, co, 2, 0, 2, 0, 74000, 0, 0, 74000, 37000, 'bank_transfer', 'deposit_paid', 'confirmed', 'website', 'Sample future booking — manage or cancel in Admin']
        )
        Db.execute(
          'INSERT INTO payments (reservation_id, amount_lkr, method, gateway_ref, status, notes) VALUES (?, ?, ?, ?, ?, ?)',
          [rid, 37000, 'bank_transfer', 'SAMPLE-TXN-01', 'completed', '50% advance deposit (sample record)']
        )
      end

      true
    end
  end
end

if __FILE__ == $PROGRAM_NAME
  Nisala::Seed.run!
  puts "Database seeded at #{Nisala::Db.db_path}"
end
