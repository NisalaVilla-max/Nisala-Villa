(() => {
  const state = {
    data: null,
    selectedMenuCategory: 'All',
    selectedGalleryCategory: 'All',
    booking: {
      checkIn: '',
      checkOut: '',
      adults: 2,
      children: 0,
      ratePlanId: null,
      selectedRoom: null,
      extraServiceIds: [],
      promoCode: '',
      quote: null,
      lastCreated: null
    }
  };

  const $ = (id) => document.getElementById(id);
  const esc = (str) => String(str ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const formatLKR = (n) => `LKR ${Number(n || 0).toLocaleString('en-LK')}`;

  function addDays(dateStr, days) {
    const d = new Date(`${dateStr}T00:00:00`);
    d.setDate(d.getDate() + days);
    return d.toISOString().slice(0, 10);
  }

  function todayStr() {
    const now = new Date();
    const offset = now.getTimezoneOffset() * 60000;
    return new Date(now - offset).toISOString().slice(0, 10);
  }

  async function api(url, opts = {}) {
    const res = await fetch(url, {
      headers: { 'Content-Type': 'application/json', ...(opts.headers || {}) },
      ...opts
    });
    const json = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(json.error || `Request failed (${res.status})`);
    return json;
  }

  function showAlert(containerId, msg, type = 'success') {
    const el = $(containerId);
    if (!el) return;
    el.innerHTML = `<div class="alert alert-${type === 'error' ? 'error' : 'success'}">${esc(msg)}</div>`;
  }

  function openModal(id) {
    $(id)?.classList.add('open');
  }

  function closeModal(id) {
    $(id)?.classList.remove('open');
  }

  function initChrome() {
    const nav = $('mainNav');
    const onScroll = () => {
      if (window.scrollY > 48) nav.classList.add('scrolled');
      else nav.classList.remove('scrolled');
    };
    window.addEventListener('scroll', onScroll, { passive: true });
    onScroll();

    $('mobileMenuBtn').addEventListener('click', () => {
      $('navLinks').classList.toggle('open');
    });
    document.querySelectorAll('#navLinks a').forEach((a) => {
      a.addEventListener('click', () => $('navLinks').classList.remove('open'));
    });

    document.querySelectorAll('[data-close-modal]').forEach((btn) => {
      btn.addEventListener('click', () => closeModal(btn.getAttribute('data-close-modal')));
    });
    document.querySelectorAll('.modal-backdrop').forEach((backdrop) => {
      backdrop.addEventListener('click', (e) => {
        if (e.target === backdrop) backdrop.classList.remove('open');
      });
    });

    const today = todayStr();
    const tomorrow = addDays(today, 1);
    const dayAfter = addDays(today, 2);
    $('searchCheckIn').min = today;
    $('searchCheckIn').value = tomorrow;
    $('searchCheckOut').min = addDays(tomorrow, 1);
    $('searchCheckOut').value = dayAfter;

    $('searchCheckIn').addEventListener('change', () => {
      const ci = $('searchCheckIn').value;
      const minCo = addDays(ci, 1);
      $('searchCheckOut').min = minCo;
      if ($('searchCheckOut').value <= ci) $('searchCheckOut').value = minCo;
    });

    $('dayOutDate').min = today;
    $('dayOutDate').value = addDays(today, 3);
    $('dinDate').min = today;
    $('dinDate').value = tomorrow;
    $('footerYear').textContent = new Date().getFullYear();
  }

  function applySettings(s) {
    if (!s) return;
    if (s.seo_title) document.title = s.seo_title;
    if (s.seo_description) $('seoDesc')?.setAttribute('content', s.seo_description);
    $('navBrandName').textContent = s.property_name || 'NISALA VILLA';
    $('heroEyebrow').textContent = s.hero_eyebrow || 'ALUTHGAMA · SRI LANKA';
    $('heroTitle').textContent = s.hero_title || 'Sanctuary Among the Cinnamon Groves';
    $('heroSubtitle').textContent = s.hero_subtitle || '';
    $('heroGoogleBadge').innerHTML = `&#9733; ${esc(s.google_rating || '4.5')} (${esc(s.google_review_count || '22')} Google Reviews)`;

    if (s.hero_video_url) {
      $('heroMedia').innerHTML = `<video autoplay muted loop playsinline poster="${esc(s.hero_image_url || '/images/hero-villa.jpg')}"><source src="${esc(s.hero_video_url)}" type="video/mp4"></video>`;
    } else if (s.hero_image_url) {
      $('heroImg').src = s.hero_image_url;
    }

    $('aboutTitle').textContent = s.about_title || '';
    $('aboutStory').textContent = s.about_story || '';
    $('statGoogleRating').innerHTML = `${esc(s.google_rating || '4.5')} &#9733;`;
    $('statGoogleCount').textContent = `${s.google_review_count || '22'} Google Reviews`;
    $('reviewsSummaryLine').textContent = `Rated ${s.google_rating || '4.5'} out of 5 across ${s.google_review_count || '22'} Google reviews for warmth, privacy, and peaceful hospitality.`;

    $('contactAddress').textContent = s.property_address || '';
    $('contactPhoneLink').textContent = s.property_phone || '077 758 2169';
    $('contactPhoneLink').href = `tel:${(s.property_phone || '0777582169').replace(/\s+/g, '')}`;
    $('contactEmail').textContent = s.property_email || '';
    $('contactDirections').textContent = s.directions_summary || '';
    $('footerTagline').textContent = s.property_tagline || '';
    $('footerCheckIn').textContent = s.check_in_time || '2:00 PM';
    $('footerCheckOut').textContent = s.check_out_time || '11:00 AM';
    $('footerCancelPolicy').textContent = s.cancellation_policy || '';
    $('bkCancelPolicyBox').innerHTML = `<strong>Cancellation Policy:</strong> ${esc(s.cancellation_policy || '')}`;

    const waDigits = (s.whatsapp_number || '94777582169').replace(/[^0-9]/g, '');
    const waHref = `https://wa.me/${waDigits}?text=${encodeURIComponent('Hello NISALA VILLA, I would like to inquire about a reservation.')}`;
    $('contactWhatsappBtn').href = waHref;
    $('floatingWhatsapp').href = waHref;

    if (s.google_maps_query) {
      const q = encodeURIComponent(s.google_maps_query);
      $('googleMapIframe').src = `https://maps.google.com/maps?q=${q}&t=&z=14&ie=UTF8&iwloc=&output=embed`;
      $('directionsLink').href = `https://www.google.com/maps/search/?api=1&query=${q}`;
    }

    const socials = [];
    if (s.instagram_url) socials.push(`<a href="${esc(s.instagram_url)}" target="_blank" rel="noopener" style="color:var(--forest);font-weight:600;">Instagram</a>`);
    if (s.facebook_url) socials.push(`<a href="${esc(s.facebook_url)}" target="_blank" rel="noopener" style="color:var(--forest);font-weight:600;">Facebook</a>`);
    if (s.tripadvisor_url) socials.push(`<a href="${esc(s.tripadvisor_url)}" target="_blank" rel="noopener" style="color:var(--forest);font-weight:600;">TripAdvisor</a>`);
    $('socialLinksRow').innerHTML = socials.join(' · ');

    if (s.ga_measurement_id && !window.__gaLoaded) {
      window.__gaLoaded = true;
      const gaScript = document.createElement('script');
      gaScript.async = true;
      gaScript.src = `https://www.googletagmanager.com/gtag/js?id=${encodeURIComponent(s.ga_measurement_id)}`;
      document.head.appendChild(gaScript);
      window.dataLayer = window.dataLayer || [];
      function gtag() { window.dataLayer.push(arguments); }
      gtag('js', new Date());
      gtag('config', s.ga_measurement_id);
    }
  }

  function renderRooms() {
    const rooms = state.data.rooms || [];
    const totalUnits = rooms.reduce((acc, r) => acc + Number(r.unit_count || 1), 0);
    $('statCottages').textContent = String(totalUnits);

    $('roomsGrid').innerHTML = rooms.map((r) => {
      const img = (r.images && r.images[0]) || '/images/cottage-exterior.jpg';
      const amenities = (r.amenities || []).slice(0, 6).map((a) => `<span class="amenity-tag">${esc(a)}</span>`).join('');
      const included = (r.included_services || []).join(' · ');
      return `
        <article class="room-card">
          <div class="room-card-img">
            <img src="${esc(img)}" alt="${esc(r.name)}" loading="lazy" />
            <div class="room-price-pill">From <strong>${formatLKR(r.standard_rate_lkr)}</strong> / night</div>
          </div>
          <div class="room-card-body">
            <h3>${esc(r.name)}</h3>
            <div class="room-tagline">${esc(r.tagline)}</div>
            <p style="font-size:0.92rem; color:var(--muted);">${esc(r.description)}</p>
            <div class="room-specs">
              <span class="room-spec-chip">Max ${esc(r.max_occupancy)} Guests</span>
              <span class="room-spec-chip">${esc(r.room_size_sqm)} m&sup2;</span>
              <span class="room-spec-chip">${esc(r.bed_config)}</span>
            </div>
            <p style="font-size:0.82rem; color:var(--charcoal); margin-bottom:4px;"><strong>Climate:</strong> ${esc(r.ac_info)}</p>
            <p style="font-size:0.82rem; color:var(--charcoal); margin-bottom:4px;"><strong>Bathroom:</strong> ${esc(r.bathroom_info)}</p>
            <p style="font-size:0.82rem; color:var(--muted);"><strong>Included:</strong> ${esc(included)}</p>
            <div class="amenities-list">${amenities}</div>
            <div class="room-card-actions">
              <button class="btn btn-forest btn-sm" type="button" data-book-room="${r.id}">Reserve Cottage</button>
              <button class="btn btn-outline btn-sm" type="button" data-view-cal="${r.id}">Availability Calendar</button>
            </div>
          </div>
        </article>
      `;
    }).join('');

    $('ratesTableBody').innerHTML = rooms.map((r) => `
      <tr>
        <td><strong>${esc(r.name)}</strong><br/><small style="color:var(--muted);">${esc(r.bed_config)}</small></td>
        <td>Up to ${esc(r.max_occupancy)} guests</td>
        <td><strong>${formatLKR(r.standard_rate_lkr)}</strong></td>
        <td>${formatLKR(r.weekend_rate_lkr)}</td>
        <td>${formatLKR(r.seasonal_rate_lkr)}</td>
        <td style="color:var(--gold-dark); font-weight:600;">${formatLKR(r.promo_rate_lkr)}</td>
        <td>${formatLKR(r.extra_person_rate_lkr)} / night</td>
        <td><button class="btn btn-forest btn-sm" type="button" data-book-room="${r.id}">Book</button></td>
      </tr>
    `).join('');

    document.querySelectorAll('[data-book-room]').forEach((btn) => {
      btn.addEventListener('click', () => openBookingEngine(Number(btn.getAttribute('data-book-room'))));
    });
    document.querySelectorAll('[data-view-cal]').forEach((btn) => {
      btn.addEventListener('click', () => openRoomCalendar(Number(btn.getAttribute('data-view-cal'))));
    });
  }

  function renderRatePlans() {
    const plans = state.data.rate_plans || [];
    const optionsHtml = plans.map((p) => `<option value="${p.id}">${esc(p.name)}${p.per_person_supplement_lkr > 0 ? ` (+${formatLKR(p.per_person_supplement_lkr)}/guest)` : ''}</option>`).join('');
    $('searchRatePlan').innerHTML = optionsHtml;
    $('bkRatePlan').innerHTML = optionsHtml;

    $('ratePlansGrid').innerHTML = plans.map((p) => `
      <div class="plan-card">
        <h4>${esc(p.name)}</h4>
        <div class="plan-price">${p.per_person_supplement_lkr > 0 ? `+ ${formatLKR(p.per_person_supplement_lkr)} per adult / night` : 'Included in Base Tariff'}</div>
        <p style="font-size:0.84rem; color:var(--muted); margin-bottom:10px;">${esc(p.description)}</p>
        <ul>${(p.inclusions || []).map((inc) => `<li>&#10003; ${esc(inc)}</li>`).join('')}</ul>
      </div>
    `).join('');
  }

  function openRoomCalendar(roomId) {
    const room = (state.data.rooms || []).find((r) => Number(r.id) === roomId);
    if (!room) return;
    $('calModalTitle').textContent = `${room.name} – Availability`;
    const blocks = (state.data.room_calendar_blocks || []).filter((b) => Number(b.room_category_id) === roomId);
    const today = todayStr();
    const cells = [];
    for (let i = 0; i < 28; i += 1) {
      const d = addDays(today, i);
      const overlapping = blocks.filter((b) => b.check_in <= d && b.check_out > d).length;
      const busy = overlapping >= Number(room.unit_count || 1);
      cells.push(`<div class="cal-day ${busy ? 'busy' : 'avail'}"><strong>${d.slice(5)}</strong><br/>${busy ? 'Reserved' : 'Open'}</div>`);
    }
    $('calModalGrid').innerHTML = cells.join('');
    openModal('calendarModal');
  }

  function renderDayOut() {
    const packages = state.data.day_out_packages || [];
    if (!packages.length) return;
    const pkg = packages[0];

    $('dayOutShowcase').innerHTML = `
      <img src="${esc(pkg.image_url || '/images/poolside-cabana.jpg')}" alt="${esc(pkg.name)}" />
      <div class="dayout-showcase-body">
        <span style="font-size:0.75rem; letter-spacing:0.15em; text-transform:uppercase; color:var(--gold-light);">${esc(pkg.event_type)}</span>
        <h3 class="serif" style="font-size:2rem; color:var(--white); margin:6px 0 10px;">${esc(pkg.name)}</h3>
        <p style="color:rgba(255,255,255,0.82); font-size:0.94rem;">${esc(pkg.description)}</p>
        <div class="dayout-meta-row">
          <div class="dayout-meta-box"><small>Hours</small><strong>${esc(pkg.operating_hours)}</strong></div>
          <div class="dayout-meta-box"><small>Capacity</small><strong>Up to ${esc(pkg.max_guests)} Guests</strong></div>
          <div class="dayout-meta-box"><small>Package Rate</small><strong>${formatLKR(pkg.price_lkr)}</strong></div>
        </div>
        <strong style="font-size:0.84rem; letter-spacing:0.1em; text-transform:uppercase; color:var(--gold-light);">Package Inclusions</strong>
        <ul class="dayout-inclusions">
          ${(pkg.inclusions || []).map((i) => `<li>&#10003; ${esc(i)}</li>`).join('')}
        </ul>
      </div>
    `;

    $('dayOutPackageSelect').innerHTML = packages.map((p) => `<option value="${p.id}">${esc(p.name)} (${formatLKR(p.price_lkr)})</option>`).join('');
    const updateDayOutFormOptions = () => {
      const selected = packages.find((p) => Number(p.id) === Number($('dayOutPackageSelect').value)) || pkg;
      $('dayOutGuests').max = selected.max_guests;
      $('dayOutMealOption').innerHTML = (selected.meal_options || []).map((m) => `<option value="${esc(m.name)}" data-price="${m.price_lkr}">${esc(m.name)}${m.price_lkr > 0 ? ` (+${formatLKR(m.price_lkr)} / guest)` : ' (Included)'}</option>`).join('');
      $('dayOutAddonsList').innerHTML = (selected.additional_services || []).map((a) => `
        <label style="display:flex; align-items:center; gap:8px; cursor:pointer;">
          <input type="checkbox" class="dayout-addon" value="${esc(a.name)}" data-price="${a.price_lkr}" />
          <span>${esc(a.name)} (+${formatLKR(a.price_lkr)})</span>
        </label>
      `).join('');
      recalcDayOutTotal();
    };

    const recalcDayOutTotal = () => {
      const selected = packages.find((p) => Number(p.id) === Number($('dayOutPackageSelect').value)) || pkg;
      const guests = Math.min(Math.max(Number($('dayOutGuests').value || 1), 1), Number(selected.max_guests || 20));
      const mealOpt = $('dayOutMealOption').selectedOptions[0];
      const mealUnit = Number(mealOpt?.getAttribute('data-price') || 0);
      let addonsTotal = 0;
      document.querySelectorAll('.dayout-addon:checked').forEach((cb) => {
        addonsTotal += Number(cb.getAttribute('data-price') || 0);
      });
      const total = Number(selected.price_lkr) + (mealUnit * guests) + addonsTotal;
      $('dayOutTotalPreview').textContent = formatLKR(total);
    };

    $('dayOutPackageSelect').addEventListener('change', updateDayOutFormOptions);
    $('dayOutGuests').addEventListener('input', recalcDayOutTotal);
    $('dayOutMealOption').addEventListener('change', recalcDayOutTotal);
    $('dayOutAddonsList').addEventListener('change', recalcDayOutTotal);
    updateDayOutFormOptions();
  }

  function renderDining() {
    const items = state.data.menu_items || [];
    const cats = ['All', ...new Set(items.map((i) => i.category))];
    $('menuCategoryTabs').innerHTML = cats.map((c) => `
      <button type="button" class="pill-tab ${state.selectedMenuCategory === c ? 'active' : ''}" data-menu-cat="${esc(c)}">${esc(c)}</button>
    `).join('');
    document.querySelectorAll('[data-menu-cat]').forEach((btn) => {
      btn.addEventListener('click', () => {
        state.selectedMenuCategory = btn.getAttribute('data-menu-cat');
        renderDining();
      });
    });

    const filtered = state.selectedMenuCategory === 'All' ? items : items.filter((i) => i.category === state.selectedMenuCategory);
    $('menuGrid').innerHTML = filtered.map((m) => `
      <div class="menu-item-card">
        <div>
          <div class="menu-item-top">
            <h4>${esc(m.name)}</h4>
            <span class="menu-price">${formatLKR(m.price_lkr)}</span>
          </div>
          <p style="font-size:0.86rem; color:var(--muted); margin-bottom:10px;">${esc(m.description)}</p>
        </div>
        <div style="display:flex; justify-content:space-between; align-items:center; font-size:0.75rem; color:var(--gold-dark); font-weight:600;">
          <span>${esc(m.category)}</span>
          <span>${esc(m.dietary_tags)}</span>
        </div>
      </div>
    `).join('');
  }

  function renderFacilities() {
    const list = state.data.facilities || [];
    $('facilitiesGrid').innerHTML = list.map((f) => `
      <article class="facility-card">
        <img src="${esc(f.image_url || '/images/hero-villa.jpg')}" alt="${esc(f.title)}" loading="lazy" />
        <div class="facility-card-body">
          <h3>${esc(f.title)}</h3>
          <div class="facility-sub">${esc(f.subtitle)}</div>
          <p style="font-size:0.88rem; color:var(--muted); margin-bottom:12px;">${esc(f.description)}</p>
          <ul style="list-style:none; font-size:0.82rem; color:var(--forest);">
            ${(f.highlights || []).map((h) => `<li>&#10003; ${esc(h)}</li>`).join('')}
          </ul>
        </div>
      </article>
    `).join('');
  }

  function renderGallery() {
    const items = state.data.gallery || [];
    const requiredCats = ['All', 'Property Exterior', 'Accommodation', 'Swimming Pool', 'Restaurant & Dining', 'Garden & Nature', 'Guest Experiences', 'Events & Celebrations'];
    $('galleryCategoryTabs').innerHTML = requiredCats.map((c) => `
      <button type="button" class="pill-tab ${state.selectedGalleryCategory === c ? 'active' : ''}" data-gal-cat="${esc(c)}">${esc(c)}</button>
    `).join('');
    document.querySelectorAll('[data-gal-cat]').forEach((btn) => {
      btn.addEventListener('click', () => {
        state.selectedGalleryCategory = btn.getAttribute('data-gal-cat');
        renderGallery();
      });
    });

    const filtered = state.selectedGalleryCategory === 'All' ? items : items.filter((g) => g.category === state.selectedGalleryCategory);
    $('galleryGrid').innerHTML = filtered.map((g, idx) => `
      <div class="gallery-tile" data-gal-idx="${idx}">
        ${g.media_type === 'video'
          ? `<video muted playsinline preload="metadata" poster="${esc(g.thumbnail_url)}"><source src="${esc(g.url)}" type="video/mp4"></video>`
          : `<img src="${esc(g.url)}" alt="${esc(g.title)}" loading="lazy" />`}
        <div class="gallery-caption">
          <small>${esc(g.category)}</small>
          <div style="font-weight:600; font-size:0.96rem;">${esc(g.title)}</div>
        </div>
      </div>
    `).join('');

    document.querySelectorAll('[data-gal-idx]').forEach((tile) => {
      tile.addEventListener('click', () => {
        const g = filtered[Number(tile.getAttribute('data-gal-idx'))];
        if (!g) return;
        $('lightboxMedia').innerHTML = g.media_type === 'video'
          ? `<video controls autoplay style="width:100%; max-height:70vh; border-radius:10px;"><source src="${esc(g.url)}" type="video/mp4"></video>`
          : `<img src="${esc(g.url)}" alt="${esc(g.title)}" style="width:100%; max-height:70vh; object-fit:contain; border-radius:10px;" />`;
        $('lightboxTitle').textContent = g.title;
        $('lightboxCaption').textContent = `${g.category} — ${g.caption || ''}`;
        openModal('lightboxModal');
      });
    });
  }

  function renderOffers() {
    const offers = state.data.offers || [];
    $('offersGrid').innerHTML = offers.map((o) => `
      <article class="offer-card">
        <img src="${esc(o.image_url || '/images/hero-villa.jpg')}" alt="${esc(o.title)}" loading="lazy" />
        <div class="offer-body">
          <span style="font-size:0.74rem; font-weight:700; letter-spacing:0.12em; text-transform:uppercase; color:var(--gold-dark); margin-bottom:6px;">${esc(o.category)}</span>
          <h3 class="serif" style="font-size:1.65rem; color:var(--forest); margin-bottom:8px;">${esc(o.title)}</h3>
          ${o.promo_code ? `<span class="offer-code">CODE: ${esc(o.promo_code)}</span>` : ''}
          <p style="font-size:0.9rem; color:var(--muted); margin-bottom:14px; flex:1;">${esc(o.summary)}</p>
          <p style="font-size:0.78rem; color:var(--muted); margin-bottom:14px;">${esc(o.terms)}</p>
          <button class="btn btn-forest btn-sm" type="button" data-apply-offer="${esc(o.promo_code || '')}" data-offer-cat="${esc(o.category)}">Book with Offer</button>
        </div>
      </article>
    `).join('');

    document.querySelectorAll('[data-apply-offer]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const cat = btn.getAttribute('data-offer-cat');
        if (cat === 'Day Out') {
          document.getElementById('day-out')?.scrollIntoView({ behavior: 'smooth' });
        } else {
          state.booking.promoCode = btn.getAttribute('data-apply-offer') || '';
          $('bkPromoCode').value = state.booking.promoCode;
          openBookingEngine();
        }
      });
    });
  }

  function renderReviews() {
    const reviews = state.data.reviews || [];
    $('reviewsGrid').innerHTML = reviews.map((r) => `
      <article class="review-card">
        <div class="stars">${'&#9733;'.repeat(Number(r.rating || 5))}${'&#9734;'.repeat(5 - Number(r.rating || 5))}</div>
        <p style="font-size:0.94rem; color:var(--charcoal); margin-bottom:14px;">&ldquo;${esc(r.review_text)}&rdquo;</p>
        <div style="display:flex; justify-content:space-between; align-items:center; font-size:0.82rem; color:var(--muted);">
          <div>
            <strong style="color:var(--forest);">${esc(r.guest_name)}</strong>
            ${r.guest_location ? ` · ${esc(r.guest_location)}` : ''}
          </div>
          <span>${esc(r.stay_date || '')}</span>
        </div>
      </article>
    `).join('');
  }

  // Booking Engine Logic
  function setBookingStep(step) {
    [1, 2, 3, 4].forEach((n) => {
      $(`bookingStep${n}`).style.display = n === step ? 'block' : 'none';
      $(`stepPill${n}`).classList.toggle('active', n === step);
    });
  }

  async function openBookingEngine(preselectedRoomId = null) {
    const ci = $('searchCheckIn').value || addDays(todayStr(), 1);
    const co = $('searchCheckOut').value || addDays(ci, 1);
    $('bkCheckIn').value = ci;
    $('bkCheckIn').min = todayStr();
    $('bkCheckOut').value = co;
    $('bkCheckOut').min = addDays(ci, 1);
    $('bkAdults').value = $('searchAdults').value || '2';
    $('bkChildren').value = $('searchChildren').value || '0';
    $('bkRatePlan').value = $('searchRatePlan').value || (state.data.rate_plans?.[0]?.id ?? '');
    setBookingStep(1);
    openModal('bookingModal');
    await refreshBookingAvailability(preselectedRoomId);
  }

  async function refreshBookingAvailability(preselectedRoomId = null) {
    const ci = $('bkCheckIn').value;
    const co = $('bkCheckOut').value;
    const adults = $('bkAdults').value;
    const children = $('bkChildren').value;
    const ratePlanId = $('bkRatePlan').value;

    $('bkAvailHint').textContent = 'Checking real-time availability...';
    $('bkRoomsResults').innerHTML = '';

    try {
      const qs = new URLSearchParams({
        check_in: ci,
        check_out: co,
        adults,
        children,
        rate_plan_id: ratePlanId,
        promo_code: $('bkPromoCode').value || state.booking.promoCode || ''
      });
      const res = await api(`/api/public/availability?${qs.toString()}`);
      $('bkAvailHint').textContent = `${res.nights} night(s) · ${res.adults} adult(s), ${res.children} child(ren)`;

      $('bkRoomsResults').innerHTML = res.rooms.map((r) => {
        const img = (r.images && r.images[0]) || '/images/cottage-exterior.jpg';
        const availText = !r.fits_occupancy
          ? `Exceeds max occupancy (${r.max_occupancy})`
          : r.is_available
            ? `${r.availability.available_units} cottage(s) available`
            : 'Unavailable / Reserved for selected dates';

        return `
          <div style="display:grid; grid-template-columns:160px 1fr auto; gap:16px; align-items:center; border:1px solid ${Number(preselectedRoomId) === Number(r.id) ? 'var(--gold-dark)' : 'var(--border)'}; border-radius:12px; padding:14px;">
            <img src="${esc(img)}" alt="${esc(r.name)}" style="width:160px; height:110px; object-fit:cover; border-radius:8px;" />
            <div>
              <h4 class="serif" style="font-size:1.45rem; color:var(--forest);">${esc(r.name)}</h4>
              <p style="font-size:0.84rem; color:${r.is_available ? '#1B7A43' : '#8B1E1E'}; font-weight:600; margin:4px 0;">${esc(availText)}</p>
              <p style="font-size:0.82rem; color:var(--muted);">${esc(r.bed_config)} · Max ${esc(r.max_occupancy)} guests</p>
            </div>
            <div style="text-align:right;">
              ${r.quote ? `<div style="font-size:1.15rem; font-weight:700; color:var(--forest); margin-bottom:8px;">${formatLKR(r.quote.total_amount_lkr)}</div>` : ''}
              <button class="btn btn-forest btn-sm" type="button" ${r.is_available ? '' : 'disabled style="opacity:0.45;cursor:not-allowed;"'} data-select-room="${r.id}">
                ${r.is_available ? 'Select Cottage' : 'Unavailable'}
              </button>
            </div>
          </div>
        `;
      }).join('');

      document.querySelectorAll('[data-select-room]').forEach((btn) => {
        btn.addEventListener('click', () => {
          const rid = Number(btn.getAttribute('data-select-room'));
          state.booking.selectedRoom = res.rooms.find((r) => Number(r.id) === rid);
          state.booking.checkIn = ci;
          state.booking.checkOut = co;
          state.booking.adults = Number(adults);
          state.booking.children = Number(children);
          state.booking.ratePlanId = Number(ratePlanId);
          renderBookingStep2();
          setBookingStep(2);
        });
      });
    } catch (err) {
      $('bkAvailHint').textContent = '';
      $('bkRoomsResults').innerHTML = `<div class="alert alert-error">${esc(err.message)}</div>`;
    }
  }

  async function renderBookingStep2() {
    const extras = state.data.extra_services || [];
    $('bkExtrasList').innerHTML = extras.map((e) => `
      <label style="display:flex; justify-content:space-between; align-items:center; gap:12px; padding:10px 12px; border:1px solid var(--border); border-radius:8px; cursor:pointer;">
        <span style="display:flex; align-items:start; gap:10px;">
          <input type="checkbox" class="bk-extra-cb" value="${e.id}" ${state.booking.extraServiceIds.includes(Number(e.id)) ? 'checked' : ''} style="margin-top:4px;" />
          <span>
            <strong style="display:block; font-size:0.9rem;">${esc(e.name)}</strong>
            <small style="color:var(--muted);">${esc(e.description)}</small>
          </span>
        </span>
        <strong style="white-space:nowrap; font-size:0.86rem; color:var(--forest);">${formatLKR(e.price_lkr)}<br/><small style="font-weight:400; color:var(--muted);">${esc(e.pricing_type.replace('_', ' '))}</small></strong>
      </label>
    `).join('');

    document.querySelectorAll('.bk-extra-cb').forEach((cb) => {
      cb.addEventListener('change', () => {
        state.booking.extraServiceIds = Array.from(document.querySelectorAll('.bk-extra-cb:checked')).map((el) => Number(el.value));
        updateLiveQuote();
      });
    });
    await updateLiveQuote();
  }

  async function updateLiveQuote() {
    const res = await api('/api/public/quote', {
      method: 'POST',
      body: JSON.stringify({
        room_category_id: state.booking.selectedRoom.id,
        rate_plan_id: state.booking.ratePlanId,
        check_in: state.booking.checkIn,
        check_out: state.booking.checkOut,
        adults: state.booking.adults,
        children: state.booking.children,
        extra_service_ids: state.booking.extraServiceIds,
        promo_code: $('bkPromoCode').value.trim()
      })
    });
    const q = res.quote;
    state.booking.quote = q;
    const plan = (state.data.rate_plans || []).find((p) => Number(p.id) === Number(state.booking.ratePlanId));

    $('bkQuoteSummary').innerHTML = `
      <h4 class="serif" style="font-size:1.5rem; color:var(--forest); margin-bottom:10px;">Reservation Summary</h4>
      <p style="font-size:0.86rem; margin-bottom:10px;"><strong>${esc(state.booking.selectedRoom.name)}</strong><br/>${esc(state.booking.checkIn)} to ${esc(state.booking.checkOut)} (${q.nights} nights)<br/>Plan: ${esc(plan?.name || 'Room Only')}</p>
      <div class="quote-line"><span>Accommodation (${q.nights} nights)</span><span>${formatLKR(q.room_subtotal_lkr)}</span></div>
      ${q.rate_plan_amount_lkr > 0 ? `<div class="quote-line"><span>Board Plan Supplement</span><span>${formatLKR(q.rate_plan_amount_lkr)}</span></div>` : ''}
      ${q.extra_person_amount_lkr > 0 ? `<div class="quote-line"><span>Extra Person Charges (${q.extra_persons})</span><span>${formatLKR(q.extra_person_amount_lkr)}</span></div>` : ''}
      ${q.extras_amount_lkr > 0 ? `<div class="quote-line"><span>Extra Services</span><span>${formatLKR(q.extras_amount_lkr)}</span></div>` : ''}
      ${q.discount_amount_lkr > 0 ? `<div class="quote-line" style="color:#1B7A43;"><span>Promo Discount (${esc(q.applied_offer?.promo_code || '')})</span><span>- ${formatLKR(q.discount_amount_lkr)}</span></div>` : ''}
      <div class="quote-line quote-total"><span>Total Payable</span><span>${formatLKR(q.total_amount_lkr)}</span></div>
    `;
  }

  function renderConfirmationStep(resData, isDayOut = false) {
    const r = resData.reservation;
    const itemName = isDayOut ? resData.package_name : resData.item_name;
    let paymentBox = '';

    if (r.payment_method === 'payhere_gateway' && r.payment_status !== 'paid') {
      paymentBox = `
        <div class="quote-box" style="margin:14px 0;">
          <h4 class="serif" style="font-size:1.35rem; color:var(--forest); margin-bottom:6px;">Sri Lankan Online Payment Gateway (PayHere Sandbox)</h4>
          <p style="font-size:0.88rem; color:var(--muted); margin-bottom:12px;">Complete your LKR ${Number(r.total_amount_lkr).toLocaleString()} payment via Visa / MasterCard / LankaQR simulation.</p>
          <button class="btn btn-gold btn-sm" id="completePayHereBtn" type="button">Complete PayHere Payment (${formatLKR(r.total_amount_lkr)})</button>
        </div>
      `;
    } else if (r.payment_method === 'bank_transfer') {
      paymentBox = `
        <div class="quote-box" style="margin:14px 0;">
          <h4 class="serif" style="font-size:1.35rem; color:var(--forest); margin-bottom:6px;">Sri Lankan Bank Transfer Instructions</h4>
          <pre style="white-space:pre-wrap; font-size:0.84rem; margin-bottom:12px;">${esc(resData.bank_details || '')}</pre>
          <div style="display:flex; gap:8px;">
            <input type="text" id="bankRefInput" placeholder="Enter Bank Transfer Reference #" style="flex:1; padding:8px 12px; border:1px solid var(--border); border-radius:6px;" />
            <button class="btn btn-forest btn-sm" id="submitBankRefBtn" type="button">Submit Reference</button>
          </div>
        </div>
      `;
    }

    $('bookingStep4').innerHTML = `
      <div class="alert alert-success">
        <strong>Reservation Recorded!</strong> Confirmation email has been dispatched to <strong>${esc(resData.guest.email)}</strong>.
      </div>
      <div class="quote-box">
        <div class="quote-line"><span>Booking Reference</span><strong>${esc(r.reference_no)}</strong></div>
        <div class="quote-line"><span>Property / Package</span><strong>${esc(itemName)}</strong></div>
        <div class="quote-line"><span>Dates</span><span>${esc(r.check_in)} to ${esc(r.check_out)}</span></div>
        <div class="quote-line"><span>Reservation Status</span><strong style="text-transform:uppercase;">${esc(r.status)}</strong></div>
        <div class="quote-line"><span>Payment Status</span><strong style="text-transform:uppercase;">${esc(r.payment_status)}</strong></div>
        <div class="quote-line quote-total"><span>Total Amount</span><span>${formatLKR(r.total_amount_lkr)}</span></div>
      </div>
      ${paymentBox}
      <div id="step4PayAlert"></div>
      <div style="display:flex; flex-wrap:wrap; gap:10px; margin-top:16px;">
        <a class="btn btn-forest btn-sm" href="${esc(resData.whatsapp_url)}" target="_blank" rel="noopener">Confirm via WhatsApp</a>
        <button class="btn btn-outline btn-sm" type="button" onclick="window.print()">Print Confirmation</button>
        <button class="btn btn-outline btn-sm" type="button" data-close-modal="bookingModal">Close</button>
      </div>
    `;

    $('bookingStep4').querySelectorAll('[data-close-modal]').forEach((b) => b.addEventListener('click', () => closeModal('bookingModal')));

    $('completePayHereBtn')?.addEventListener('click', async () => {
      try {
        const payRes = await api('/api/public/bookings/pay', {
          method: 'POST',
          body: JSON.stringify({
            reference_no: r.reference_no,
            email: resData.guest.email,
            payment_method: 'payhere_gateway'
          })
        });
        resData.reservation = payRes.reservation;
        renderConfirmationStep(resData, isDayOut);
        showAlert('step4PayAlert', 'Online payment successful! Your reservation is now CONFIRMED.', 'success');
      } catch (err) {
        showAlert('step4PayAlert', err.message, 'error');
      }
    });

    $('submitBankRefBtn')?.addEventListener('click', async () => {
      try {
        const refVal = $('bankRefInput').value.trim();
        await api('/api/public/bookings/pay', {
          method: 'POST',
          body: JSON.stringify({
            reference_no: r.reference_no,
            email: resData.guest.email,
            payment_method: 'bank_transfer',
            gateway_ref: refVal
          })
        });
        showAlert('step4PayAlert', 'Bank transfer reference recorded for verification. Thank you!', 'success');
      } catch (err) {
        showAlert('step4PayAlert', err.message, 'error');
      }
    });
  }

  function wireForms() {
    $('navBookBtn').addEventListener('click', () => openBookingEngine());
    $('heroBookBtn').addEventListener('click', () => openBookingEngine());
    $('availabilitySearchForm').addEventListener('submit', (e) => {
      e.preventDefault();
      openBookingEngine();
    });

    $('bkRefreshAvailBtn').addEventListener('click', () => refreshBookingAvailability());
    $('bkCheckIn').addEventListener('change', () => {
      const minCo = addDays($('bkCheckIn').value, 1);
      $('bkCheckOut').min = minCo;
      if ($('bkCheckOut').value <= $('bkCheckIn').value) $('bkCheckOut').value = minCo;
    });

    $('bkApplyPromoBtn').addEventListener('click', () => updateLiveQuote().catch((err) => alert(err.message)));
    $('bkBackTo1').addEventListener('click', () => setBookingStep(1));
    $('bkGoTo3').addEventListener('click', () => setBookingStep(3));
    $('bkBackTo2').addEventListener('click', () => setBookingStep(2));

    $('bkConfirmForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      try {
        const res = await api('/api/public/bookings', {
          method: 'POST',
          body: JSON.stringify({
            room_category_id: state.booking.selectedRoom.id,
            rate_plan_id: state.booking.ratePlanId,
            check_in: state.booking.checkIn,
            check_out: state.booking.checkOut,
            adults: state.booking.adults,
            children: state.booking.children,
            extra_service_ids: state.booking.extraServiceIds,
            promo_code: $('bkPromoCode').value.trim(),
            full_name: $('bkFullName').value.trim(),
            email: $('bkEmail').value.trim(),
            phone: $('bkPhone').value.trim(),
            country: $('bkCountry').value.trim(),
            special_requests: $('bkRequests').value.trim(),
            payment_method: $('bkPaymentMethod').value
          })
        });
        renderConfirmationStep(res, false);
        setBookingStep(4);
        await reloadBootstrap();
      } catch (err) {
        showAlert('bkSubmitAlert', err.message, 'error');
      }
    });

    // Day Out Booking
    $('dayOutBookingForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      try {
        const addons = Array.from(document.querySelectorAll('.dayout-addon:checked')).map((c) => c.value);
        const res = await api('/api/public/day-out/bookings', {
          method: 'POST',
          body: JSON.stringify({
            package_id: $('dayOutPackageSelect').value,
            event_date: $('dayOutDate').value,
            guests_count: Number($('dayOutGuests').value),
            meal_option: $('dayOutMealOption').value,
            additional_services: addons,
            full_name: $('dayOutName').value.trim(),
            phone: $('dayOutPhone').value.trim(),
            email: $('dayOutEmail').value.trim(),
            payment_method: $('dayOutPayMethod').value,
            special_requests: $('dayOutRequests').value.trim()
          })
        });
        showAlert('dayOutAlert', `Day Out reservation confirmed! Reference: ${res.reservation.reference_no}. Confirmation email logged for ${res.guest.email}.`, 'success');
        openModal('bookingModal');
        renderConfirmationStep(res, true);
        setBookingStep(4);
        await reloadBootstrap();
      } catch (err) {
        showAlert('dayOutAlert', err.message, 'error');
      }
    });

    // Dining Reservation
    $('diningReservationForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      try {
        const res = await api('/api/public/dining-reservations', {
          method: 'POST',
          body: JSON.stringify({
            dining_experience: $('dinExp').value,
            reservation_date: $('dinDate').value,
            meal_slot: $('dinSlot').value,
            guests_count: Number($('dinGuests').value),
            phone: $('dinPhone').value.trim(),
            guest_name: $('dinName').value.trim(),
            email: $('dinEmail').value.trim(),
            special_requests: $('dinNotes').value.trim()
          })
        });
        showAlert('diningAlert', `Dining request submitted! Reference: ${res.dining_reservation.reference_no}.`, 'success');
        e.target.reset();
      } catch (err) {
        showAlert('diningAlert', err.message, 'error');
      }
    });

    // Contact Enquiry
    $('contactEnquiryForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      try {
        const res = await api('/api/public/enquiries', {
          method: 'POST',
          body: JSON.stringify({
            name: $('enqName').value.trim(),
            email: $('enqEmail').value.trim(),
            phone: $('enqPhone').value.trim(),
            subject: $('enqSubject').value.trim(),
            message: $('enqMessage').value.trim()
          })
        });
        showAlert('enquiryAlert', res.message, 'success');
        e.target.reset();
      } catch (err) {
        showAlert('enquiryAlert', err.message, 'error');
      }
    });

    // Guest Review Submission
    $('openReviewModalBtn').addEventListener('click', () => openModal('reviewModal'));
    $('reviewSubmitForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      try {
        const res = await api('/api/public/reviews', {
          method: 'POST',
          body: JSON.stringify({
            guest_name: $('revName').value.trim(),
            guest_location: $('revLocation').value.trim(),
            rating: Number($('revRating').value),
            stay_date: $('revStayDate').value,
            review_text: $('revText').value.trim()
          })
        });
        showAlert('reviewAlert', res.message, 'success');
        e.target.reset();
      } catch (err) {
        showAlert('reviewAlert', err.message, 'error');
      }
    });

    // Manage / Lookup Booking
    const openLookup = (e) => {
      e?.preventDefault();
      openModal('lookupModal');
    };
    $('openLookupBtn').addEventListener('click', openLookup);
    $('footerLookupLink').addEventListener('click', openLookup);

    $('lookupForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      try {
        const ref = $('lkRef').value.trim();
        const email = $('lkEmail').value.trim();
        const data = await api(`/api/public/bookings/lookup?ref=${encodeURIComponent(ref)}&email=${encodeURIComponent(email)}`);
        const r = data.reservation;
        const canCancel = !['cancelled', 'checked_in', 'checked_out'].includes(r.status);
        $('lookupResult').innerHTML = `
          <div class="quote-box">
            <div class="quote-line"><span>Reference</span><strong>${esc(r.reference_no)}</strong></div>
            <div class="quote-line"><span>Guest</span><span>${esc(r.full_name)} (${esc(r.phone)})</span></div>
            <div class="quote-line"><span>Accommodation / Package</span><strong>${esc(r.room_name || r.day_out_name)}</strong></div>
            <div class="quote-line"><span>Dates</span><span>${esc(r.check_in)} to ${esc(r.check_out)}</span></div>
            <div class="quote-line"><span>Status</span><strong style="text-transform:uppercase;">${esc(r.status)}</strong></div>
            <div class="quote-line"><span>Payment</span><strong style="text-transform:uppercase;">${esc(r.payment_status)} (${formatLKR(r.paid_amount_lkr)} / ${formatLKR(r.total_amount_lkr)})</strong></div>
            <p style="font-size:0.82rem; color:var(--muted); margin-top:10px;"><strong>Cancellation Policy:</strong> ${esc(data.cancellation_policy)}</p>
            ${canCancel ? `<button type="button" class="btn btn-outline btn-sm" id="lkCancelBtn" style="margin-top:12px;">Cancel Reservation</button>` : ''}
          </div>
        `;
        $('lkCancelBtn')?.addEventListener('click', async () => {
          if (!confirm(`Are you sure you want to cancel ${r.reference_no}?`)) return;
          await api('/api/public/bookings/cancel', {
            method: 'POST',
            body: JSON.stringify({ reference_no: r.reference_no, email: r.email, reason: 'Cancelled via Guest Portal' })
          });
          $('lookupForm').dispatchEvent(new Event('submit'));
          await reloadBootstrap();
        });
      } catch (err) {
        $('lookupResult').innerHTML = `<div class="alert alert-error">${esc(err.message)}</div>`;
      }
    });
  }

  async function reloadBootstrap() {
    state.data = await api('/api/public/bootstrap');
    applySettings(state.data.settings);
    renderRooms();
    renderRatePlans();
    renderDayOut();
    renderDining();
    renderFacilities();
    renderGallery();
    renderOffers();
    renderReviews();
  }

  document.addEventListener('DOMContentLoaded', async () => {
    initChrome();
    wireForms();
    try {
      await reloadBootstrap();
    } catch (err) {
      console.error('Bootstrap error:', err);
    }
  });
})();
