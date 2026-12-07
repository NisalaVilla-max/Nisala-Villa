(() => {
  const state = {
    user: null,
    csrf: '',
    activeTab: 'overview',
    rooms: [],
    ratePlans: [],
    dayOutPackages: []
  };

  const $ = (id) => document.getElementById(id);
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const lkr = (n) => `LKR ${Number(n || 0).toLocaleString('en-LK')}`;

  async function api(url, opts = {}) {
    const headers = { 'Content-Type': 'application/json', ...(opts.headers || {}) };
    if (state.csrf && opts.method && opts.method !== 'GET') {
      headers['X-CSRF-Token'] = state.csrf;
    }
    const res = await fetch(url, { ...opts, headers });
    const json = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(json.error || `Error (${res.status})`);
    return json;
  }

  function openModal(html) {
    $('adminModalBody').innerHTML = html;
    $('adminModal').classList.add('open');
  }

  function closeModal() {
    $('adminModal').classList.remove('open');
  }

  async function uploadImageFile(fileInput) {
    const file = fileInput?.files?.[0];
    if (!file) return null;
    const dataUrl = await new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onload = () => resolve(reader.result);
      reader.onerror = reject;
      reader.readAsDataURL(file);
    });
    const res = await api('/api/admin/upload', {
      method: 'POST',
      body: JSON.stringify({ filename: file.name, data_base64: dataUrl })
    });
    return res.url;
  }

  async function checkSession() {
    try {
      const res = await api('/api/admin/me');
      state.user = res.user;
      state.csrf = res.csrf_token;
      showApp();
    } catch (_) {
      $('loginView').style.display = 'flex';
      $('appView').style.display = 'none';
    }
  }

  async function showApp() {
    $('loginView').style.display = 'none';
    $('appView').style.display = 'grid';
    $('userBadge').textContent = `Signed in as ${state.user.full_name} (${state.user.role})`;
    const [roomsRes, plansRes, dayOutRes] = await Promise.all([
      api('/api/admin/rooms'),
      api('/api/admin/rate-plans'),
      api('/api/admin/day-out-packages')
    ]);
    state.rooms = roomsRes.rooms || [];
    state.ratePlans = plansRes.rate_plans || [];
    state.dayOutPackages = dayOutRes.packages || [];
    loadTab(state.activeTab);
  }

  const TAB_TITLES = {
    overview: 'A. Dashboard Overview',
    reservations: 'B. Reservation Management',
    rooms: 'C. Room Categories & Availability Blocks',
    rates: 'D. Rate Management & Day Out Packages',
    guests: 'E. Guest Directory & Booking History',
    content: 'F. Website Content, Dining, Gallery & Reviews',
    reports: 'G. Financial Reports & Exports',
    system: 'H. Admin Roles, Notifications & Database Backup'
  };

  async function loadTab(tab) {
    state.activeTab = tab;
    $('tabTitle').textContent = TAB_TITLES[tab] || tab;
    document.querySelectorAll('.nav-btn').forEach((b) => b.classList.toggle('active', b.getAttribute('data-tab') === tab));

    const c = $('tabContainer');
    c.innerHTML = '<div class="panel">Loading...</div>';
    try {
      if (tab === 'overview') await renderOverview(c);
      else if (tab === 'reservations') await renderReservations(c);
      else if (tab === 'rooms') await renderRooms(c);
      else if (tab === 'rates') await renderRates(c);
      else if (tab === 'guests') await renderGuests(c);
      else if (tab === 'content') await renderContent(c);
      else if (tab === 'reports') await renderReports(c);
      else if (tab === 'system') await renderSystem(c);
    } catch (err) {
      c.innerHTML = `<div class="alert alert-error">${esc(err.message)}</div>`;
    }
  }

  // A. OVERVIEW
  async function renderOverview(c) {
    const data = await api('/api/admin/overview');
    const k = data.kpis;
    c.innerHTML = `
      <div class="kpi-grid">
        <div class="kpi-card"><small>Total Active Bookings</small><strong>${k.total_bookings}</strong></div>
        <div class="kpi-card"><small>Today's Arrivals</small><strong>${k.todays_arrivals}</strong></div>
        <div class="kpi-card"><small>Today's Departures</small><strong>${k.todays_departures}</strong></div>
        <div class="kpi-card"><small>Current Occupancy</small><strong>${k.current_occupancy_pct}%</strong></div>
        <div class="kpi-card"><small>Available Cottages Today</small><strong>${k.available_rooms} / ${k.total_units}</strong></div>
        <div class="kpi-card"><small>Monthly Revenue</small><strong>${lkr(k.monthly_revenue_lkr)}</strong></div>
        <div class="kpi-card"><small>Pending Reservations</small><strong>${k.pending_reservations}</strong></div>
        <div class="kpi-card"><small>Cancelled Reservations</small><strong>${k.cancelled_reservations}</strong></div>
      </div>

      <div class="grid-2">
        <div class="panel">
          <div class="panel-head"><h3>Upcoming &amp; Current Stays</h3></div>
          <div class="table-wrap">
            <table>
              <thead><tr><th>Ref</th><th>Guest</th><th>Item</th><th>Dates</th><th>Status</th><th>Total</th></tr></thead>
              <tbody>
                ${(data.upcoming_arrivals || []).map((r) => `
                  <tr>
                    <td><strong>${esc(r.reference_no)}</strong></td>
                    <td>${esc(r.guest_name)}<br/><small>${esc(r.guest_phone)}</small></td>
                    <td>${esc(r.room_name || r.day_out_name)}</td>
                    <td>${esc(r.check_in)} &rarr; ${esc(r.check_out)}</td>
                    <td><span class="badge badge-${esc(r.status)}">${esc(r.status)}</span></td>
                    <td>${lkr(r.total_amount_lkr)}</td>
                  </tr>
                `).join('') || '<tr><td colspan="6">No upcoming reservations.</td></tr>'}
              </tbody>
            </table>
          </div>
        </div>

        <div class="panel">
          <div class="panel-head">
            <h3>Action Alerts &amp; Automated Notifications</h3>
            <small>${k.pending_reviews} pending reviews · ${k.new_enquiries} new enquiries</small>
          </div>
          <div class="table-wrap">
            <table>
              <thead><tr><th>Channel</th><th>Recipient</th><th>Subject</th><th>Status</th></tr></thead>
              <tbody>
                ${(data.recent_notifications || []).map((n) => `
                  <tr>
                    <td><strong>${esc(n.channel)}</strong></td>
                    <td>${esc(n.recipient)}</td>
                    <td>${esc(n.subject)}</td>
                    <td><small>${esc(n.status)}</small></td>
                  </tr>
                `).join('')}
              </tbody>
            </table>
          </div>
        </div>
      </div>
    `;
  }

  // B. RESERVATIONS
  async function renderReservations(c) {
    const resData = await api('/api/admin/reservations');
    const rows = resData.reservations || [];

    c.innerHTML = `
      <div class="panel">
        <div class="panel-head">
          <div style="display:flex; gap:10px; flex-wrap:wrap; align-items:center;">
            <input type="text" id="resSearchInput" placeholder="Search name, phone, or NV-..." style="padding:8px 12px; border:1px solid var(--border); border-radius:7px; min-width:240px;" />
            <select id="resStatusFilter" style="padding:8px 12px; border:1px solid var(--border); border-radius:7px;">
              <option value="">All Statuses</option>
              <option value="pending">Pending</option>
              <option value="confirmed">Confirmed</option>
              <option value="checked_in">Checked In</option>
              <option value="checked_out">Checked Out</option>
              <option value="cancelled">Cancelled</option>
            </select>
            <button class="btn btn-outline btn-sm" id="resFilterBtn">Search</button>
          </div>
          <button class="btn btn-primary btn-sm" id="addManualResBtn">+ Create Manual Booking</button>
        </div>
        <div class="table-wrap">
          <table>
            <thead><tr><th>Reference</th><th>Type</th><th>Guest</th><th>Room / Package</th><th>Dates</th><th>Total / Paid</th><th>Status</th><th>Actions</th></tr></thead>
            <tbody id="resTbody"></tbody>
          </table>
        </div>
      </div>
    `;

    const drawRows = (list) => {
      $('resTbody').innerHTML = list.map((r) => `
        <tr>
          <td><strong>${esc(r.reference_no)}</strong><br/><small>${esc(r.booking_source)}</small></td>
          <td>${esc(r.booking_type)}</td>
          <td>${esc(r.guest_name)}<br/><small>${esc(r.guest_phone)}</small></td>
          <td>${esc(r.room_name || r.day_out_name)}<br/><small>${esc(r.rate_plan_name || '')}</small></td>
          <td>${esc(r.check_in)} &rarr; ${esc(r.check_out)}</td>
          <td><strong>${lkr(r.total_amount_lkr)}</strong><br/><small>Paid: ${lkr(r.paid_amount_lkr)} (${esc(r.payment_status)})</small></td>
          <td><span class="badge badge-${esc(r.status)}">${esc(r.status)}</span></td>
          <td style="display:flex; flex-wrap:wrap; gap:4px;">
            ${r.status === 'pending' ? `<button class="btn btn-primary btn-sm" data-res-status="${r.id}:confirmed">Confirm</button>` : ''}
            ${r.status === 'confirmed' ? `<button class="btn btn-outline btn-sm" data-res-status="${r.id}:checked_in">Check In</button>` : ''}
            ${r.status === 'checked_in' ? `<button class="btn btn-outline btn-sm" data-res-status="${r.id}:checked_out">Check Out</button>` : ''}
            <button class="btn btn-gold btn-sm" data-res-pay="${r.id}">Payment</button>
            <button class="btn btn-outline btn-sm" data-res-edit="${r.id}">Edit</button>
            ${r.status !== 'cancelled' ? `<button class="btn btn-danger btn-sm" data-res-status="${r.id}:cancelled">Cancel</button>` : ''}
          </td>
        </tr>
      `).join('') || '<tr><td colspan="8">No reservations matched.</td></tr>';

      document.querySelectorAll('[data-res-status]').forEach((btn) => {
        btn.addEventListener('click', async () => {
          const [id, status] = btn.getAttribute('data-res-status').split(':');
          await api(`/api/admin/reservations/${id}/status`, { method: 'POST', body: JSON.stringify({ status }) });
          loadTab('reservations');
        });
      });

      document.querySelectorAll('[data-res-pay]').forEach((btn) => {
        btn.addEventListener('click', () => {
          const r = list.find((x) => Number(x.id) === Number(btn.getAttribute('data-res-pay')));
          const bal = Math.max(Number(r.total_amount_lkr) - Number(r.paid_amount_lkr), 0);
          openModal(`
            <h2 class="serif" style="color:var(--forest); margin-bottom:12px;">Record Payment – ${esc(r.reference_no)}</h2>
            <p style="margin-bottom:12px;">Outstanding Balance: <strong>${lkr(bal)}</strong></p>
            <form id="recPayForm">
              <div class="field"><label>Amount (LKR)</label><input type="number" id="payAmt" value="${bal || r.total_amount_lkr}" required /></div>
              <div class="field"><label>Method</label><select id="payMethod"><option value="cash">Cash</option><option value="bank_transfer">Bank Transfer</option><option value="payhere_gateway">PayHere / Card</option></select></div>
              <div class="field"><label>Gateway / Bank Reference</label><input type="text" id="payRef" /></div>
              <div class="field"><label>Notes</label><input type="text" id="payNotes" /></div>
              <button class="btn btn-primary" type="submit">Record Payment</button>
            </form>
          `);
          $('recPayForm').addEventListener('submit', async (e) => {
            e.preventDefault();
            await api(`/api/admin/reservations/${r.id}/payment`, {
              method: 'POST',
              body: JSON.stringify({ amount_lkr: Number($('payAmt').value), method: $('payMethod').value, gateway_ref: $('payRef').value, notes: $('payNotes').value })
            });
            closeModal();
            loadTab('reservations');
          });
        });
      });

      document.querySelectorAll('[data-res-edit]').forEach((btn) => {
        btn.addEventListener('click', () => {
          const r = list.find((x) => Number(x.id) === Number(btn.getAttribute('data-res-edit')));
          openModal(`
            <h2 class="serif" style="color:var(--forest); margin-bottom:12px;">Edit Reservation ${esc(r.reference_no)}</h2>
            <form id="editResForm">
              <div class="grid-2">
                <div class="field"><label>Check-In</label><input type="date" id="erCi" value="${esc(r.check_in)}" required /></div>
                <div class="field"><label>Check-Out</label><input type="date" id="erCo" value="${esc(r.check_out)}" required /></div>
                <div class="field"><label>Adults</label><input type="number" id="erAdults" value="${r.adults}" /></div>
                <div class="field"><label>Total Amount (LKR)</label><input type="number" id="erTotal" value="${r.total_amount_lkr}" /></div>
              </div>
              <div class="field"><label>Special Requests</label><textarea id="erReq">${esc(r.special_requests)}</textarea></div>
              <button class="btn btn-primary" type="submit">Save Changes</button>
            </form>
          `);
          $('editResForm').addEventListener('submit', async (e) => {
            e.preventDefault();
            await api(`/api/admin/reservations/${r.id}`, {
              method: 'PUT',
              body: JSON.stringify({ check_in: $('erCi').value, check_out: $('erCo').value, adults: Number($('erAdults').value), total_amount_lkr: Number($('erTotal').value), special_requests: $('erReq').value })
            });
            closeModal();
            loadTab('reservations');
          });
        });
      });
    };

    drawRows(rows);
    $('resFilterBtn').addEventListener('click', async () => {
      const qs = new URLSearchParams({ q: $('resSearchInput').value.trim(), status: $('resStatusFilter').value });
      const filtered = await api(`/api/admin/reservations?${qs.toString()}`);
      drawRows(filtered.reservations || []);
    });
    $('addManualResBtn').addEventListener('click', openManualBookingModal);
  }

  function openManualBookingModal() {
    openModal(`
      <h2 class="serif" style="color:var(--forest); margin-bottom:12px;">Create Manual Reservation</h2>
      <form id="manualResForm">
        <div class="grid-2">
          <div class="field"><label>Booking Type</label><select id="mrType"><option value="room">Overnight Cottage</option><option value="day_out">Day Out Package</option></select></div>
          <div class="field"><label>Booking Source</label><select id="mrSource"><option value="phone">Phone</option><option value="whatsapp">WhatsApp</option><option value="walk_in">Walk-In</option><option value="ota">OTA / Agent</option></select></div>
          <div class="field"><label>Room Category</label><select id="mrRoom">${state.rooms.map((r) => `<option value="${r.id}">${esc(r.name)}</option>`).join('')}</select></div>
          <div class="field"><label>Rate Plan</label><select id="mrPlan">${state.ratePlans.map((p) => `<option value="${p.id}">${esc(p.name)}</option>`).join('')}</select></div>
          <div class="field"><label>Check-In / Event Date</label><input type="date" id="mrCi" required /></div>
          <div class="field"><label>Check-Out (for rooms)</label><input type="date" id="mrCo" required /></div>
          <div class="field"><label>Guest Name</label><input type="text" id="mrName" required /></div>
          <div class="field"><label>Guest Phone</label><input type="tel" id="mrPhone" required /></div>
          <div class="field"><label>Guest Email</label><input type="email" id="mrEmail" required /></div>
          <div class="field"><label>Guests (Adults)</label><input type="number" id="mrAdults" value="2" min="1" /></div>
          <div class="field"><label>Custom Total LKR (0 = auto)</label><input type="number" id="mrTotal" value="0" /></div>
          <div class="field"><label>Initial Status</label><select id="mrStatus"><option value="confirmed">Confirmed</option><option value="pending">Pending</option></select></div>
        </div>
        <div class="field"><label>Special Requests</label><input type="text" id="mrReq" /></div>
        <div id="mrAlert"></div>
        <button class="btn btn-primary" type="submit">Create Booking</button>
      </form>
    `);
    $('manualResForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      try {
        await api('/api/admin/reservations', {
          method: 'POST',
          body: JSON.stringify({
            booking_type: $('mrType').value,
            booking_source: $('mrSource').value,
            room_category_id: Number($('mrRoom').value),
            rate_plan_id: Number($('mrPlan').value),
            check_in: $('mrCi').value,
            check_out: $('mrCo').value,
            full_name: $('mrName').value,
            phone: $('mrPhone').value,
            email: $('mrEmail').value,
            adults: Number($('mrAdults').value),
            total_amount_lkr: Number($('mrTotal').value),
            status: $('mrStatus').value,
            special_requests: $('mrReq').value
          })
        });
        closeModal();
        loadTab('reservations');
      } catch (err) {
        $('mrAlert').innerHTML = `<div class="alert alert-error">${esc(err.message)}</div>`;
      }
    });
  }

  // C. ROOMS & MAINTENANCE BLOCKS
  async function renderRooms(c) {
    const [roomsRes, blocksRes] = await Promise.all([api('/api/admin/rooms'), api('/api/admin/room-blocks')]);
    state.rooms = roomsRes.rooms || [];
    const blocks = blocksRes.blocks || [];

    c.innerHTML = `
      <div class="panel">
        <div class="panel-head">
          <h3>Room &amp; Cottage Categories (${state.rooms.length})</h3>
          <button class="btn btn-primary btn-sm" id="addRoomBtn">+ Add New Room Category</button>
        </div>
        <div class="table-wrap">
          <table>
            <thead><tr><th>Name</th><th>Units</th><th>Max Guests</th><th>Standard / Weekend / Seasonal / Promo (LKR)</th><th>Extra Person</th><th>Actions</th></tr></thead>
            <tbody>
              ${state.rooms.map((r) => `
                <tr>
                  <td><strong>${esc(r.name)}</strong><br/><small>${esc(r.bed_config)} · ${r.room_size_sqm} m&sup2;</small></td>
                  <td>${r.unit_count}</td>
                  <td>${r.max_occupancy}</td>
                  <td>${lkr(r.standard_rate_lkr)} / ${lkr(r.weekend_rate_lkr)} / ${lkr(r.seasonal_rate_lkr)} / ${lkr(r.promo_rate_lkr)}</td>
                  <td>${lkr(r.extra_person_rate_lkr)}</td>
                  <td>
                    <button class="btn btn-outline btn-sm" data-edit-room="${r.id}">Edit / Upload Photo</button>
                  </td>
                </tr>
              `).join('')}
            </tbody>
          </table>
        </div>
      </div>

      <div class="panel">
        <div class="panel-head">
          <h3>Room Maintenance &amp; Availability Blocks</h3>
          <button class="btn btn-gold btn-sm" id="addBlockBtn">+ Block Room Dates</button>
        </div>
        <div class="table-wrap">
          <table>
            <thead><tr><th>Room Category</th><th>Start Date</th><th>End Date</th><th>Units Blocked</th><th>Reason</th><th></th></tr></thead>
            <tbody>
              ${blocks.map((b) => `
                <tr>
                  <td>${esc(b.room_name)}</td>
                  <td>${esc(b.start_date)}</td>
                  <td>${esc(b.end_date)}</td>
                  <td>${b.units_blocked}</td>
                  <td>${esc(b.reason)}</td>
                  <td><button class="btn btn-danger btn-sm" data-del-block="${b.id}">Remove</button></td>
                </tr>
              `).join('') || '<tr><td colspan="6">No maintenance blocks active.</td></tr>'}
            </tbody>
          </table>
        </div>
      </div>
    `;

    $('addRoomBtn').addEventListener('click', () => openRoomModal(null));
    document.querySelectorAll('[data-edit-room]').forEach((b) => {
      b.addEventListener('click', () => {
        const room = state.rooms.find((r) => Number(r.id) === Number(b.getAttribute('data-edit-room')));
        openRoomModal(room);
      });
    });

    $('addBlockBtn').addEventListener('click', () => {
      openModal(`
        <h2 class="serif" style="color:var(--forest); margin-bottom:12px;">Block Room Dates for Maintenance</h2>
        <form id="blockForm">
          <div class="field"><label>Room Category</label><select id="blkRoom">${state.rooms.map((r) => `<option value="${r.id}">${esc(r.name)}</option>`).join('')}</select></div>
          <div class="grid-2">
            <div class="field"><label>Start Date</label><input type="date" id="blkStart" required /></div>
            <div class="field"><label>End Date</label><input type="date" id="blkEnd" required /></div>
          </div>
          <div class="field"><label>Units Blocked</label><input type="number" id="blkUnits" value="1" min="1" /></div>
          <div class="field"><label>Reason</label><input type="text" id="blkReason" value="Scheduled Maintenance" /></div>
          <button class="btn btn-primary" type="submit">Save Block</button>
        </form>
      `);
      $('blockForm').addEventListener('submit', async (e) => {
        e.preventDefault();
        await api('/api/admin/room-blocks', {
          method: 'POST',
          body: JSON.stringify({ room_category_id: Number($('blkRoom').value), start_date: $('blkStart').value, end_date: $('blkEnd').value, units_blocked: Number($('blkUnits').value), reason: $('blkReason').value })
        });
        closeModal();
        loadTab('rooms');
      });
    });

    document.querySelectorAll('[data-del-block]').forEach((b) => {
      b.addEventListener('click', async () => {
        await api(`/api/admin/room-blocks/${b.getAttribute('data-del-block')}`, { method: 'DELETE' });
        loadTab('rooms');
      });
    });
  }

  function openRoomModal(room) {
    const r = room || {
      name: '', tagline: '', description: '', max_occupancy: 3, max_adults: 2, max_children: 1,
      bed_config: '1 King Bed', room_size_sqm: 45, ac_info: 'Split Inverter Air Conditioning',
      bathroom_info: 'En-suite rain shower', amenities: ['Air Conditioning', 'Wi-Fi'],
      included_services: ['Swimming Pool Access'], images: ['/images/cottage-exterior.jpg'],
      standard_rate_lkr: 28000, weekend_rate_lkr: 32000, seasonal_rate_lkr: 36000, promo_rate_lkr: 25000, extra_person_rate_lkr: 5000, unit_count: 1
    };
    openModal(`
      <h2 class="serif" style="color:var(--forest); margin-bottom:12px;">${room ? 'Edit Room Category' : 'Add Room Category'}</h2>
      <form id="roomForm">
        <div class="grid-2">
          <div class="field"><label>Room Name</label><input type="text" id="rmName" value="${esc(r.name)}" required /></div>
          <div class="field"><label>Tagline</label><input type="text" id="rmTagline" value="${esc(r.tagline)}" /></div>
          <div class="field"><label>Unit Count</label><input type="number" id="rmUnits" value="${r.unit_count}" min="1" /></div>
          <div class="field"><label>Max Occupancy</label><input type="number" id="rmMaxOcc" value="${r.max_occupancy}" min="1" /></div>
          <div class="field"><label>Bed Configuration</label><input type="text" id="rmBed" value="${esc(r.bed_config)}" /></div>
          <div class="field"><label>Room Size (m²)</label><input type="number" id="rmSize" value="${r.room_size_sqm}" /></div>
          <div class="field"><label>Standard Rate (LKR)</label><input type="number" id="rmStd" value="${r.standard_rate_lkr}" /></div>
          <div class="field"><label>Weekend Rate (LKR)</label><input type="number" id="rmWknd" value="${r.weekend_rate_lkr}" /></div>
          <div class="field"><label>Seasonal Rate (LKR)</label><input type="number" id="rmSeas" value="${r.seasonal_rate_lkr}" /></div>
          <div class="field"><label>Promotional Rate (LKR)</label><input type="number" id="rmPromo" value="${r.promo_rate_lkr}" /></div>
          <div class="field"><label>Extra Person Rate (LKR)</label><input type="number" id="rmExtra" value="${r.extra_person_rate_lkr}" /></div>
          <div class="field"><label>Upload Additional Photo</label><input type="file" id="rmPhotoUpload" accept="image/*" /></div>
        </div>
        <div class="field"><label>AC Info</label><input type="text" id="rmAc" value="${esc(r.ac_info)}" /></div>
        <div class="field"><label>Bathroom Facilities</label><input type="text" id="rmBath" value="${esc(r.bathroom_info)}" /></div>
        <div class="field"><label>Description</label><textarea id="rmDesc" rows="3">${esc(r.description)}</textarea></div>
        <div class="field"><label>Amenities (comma-separated)</label><input type="text" id="rmAmenities" value="${esc((r.amenities || []).join(', '))}" /></div>
        <div class="field"><label>Included Services (comma-separated)</label><input type="text" id="rmIncluded" value="${esc((r.included_services || []).join(', '))}" /></div>
        <div class="field"><label>Image URLs (comma-separated)</label><input type="text" id="rmImages" value="${esc((r.images || []).join(', '))}" /></div>
        <button class="btn btn-primary" type="submit">Save Room Category</button>
      </form>
    `);
    $('roomForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      let images = $('rmImages').value.split(',').map((s) => s.trim()).filter(Boolean);
      const uploadedUrl = await uploadImageFile($('rmPhotoUpload'));
      if (uploadedUrl) images.unshift(uploadedUrl);
      const payload = {
        name: $('rmName').value.trim(),
        tagline: $('rmTagline').value.trim(),
        unit_count: Number($('rmUnits').value),
        max_occupancy: Number($('rmMaxOcc').value),
        max_adults: Number($('rmMaxOcc').value),
        max_children: Math.max(Number($('rmMaxOcc').value) - 1, 0),
        bed_config: $('rmBed').value.trim(),
        room_size_sqm: Number($('rmSize').value),
        standard_rate_lkr: Number($('rmStd').value),
        weekend_rate_lkr: Number($('rmWknd').value),
        seasonal_rate_lkr: Number($('rmSeas').value),
        promo_rate_lkr: Number($('rmPromo').value),
        extra_person_rate_lkr: Number($('rmExtra').value),
        ac_info: $('rmAc').value.trim(),
        bathroom_info: $('rmBath').value.trim(),
        description: $('rmDesc').value.trim(),
        amenities: $('rmAmenities').value.split(',').map((s) => s.trim()).filter(Boolean),
        included_services: $('rmIncluded').value.split(',').map((s) => s.trim()).filter(Boolean),
        images
      };
      await api(room ? `/api/admin/rooms/${room.id}` : '/api/admin/rooms', { method: room ? 'PUT' : 'POST', body: JSON.stringify(payload) });
      closeModal();
      loadTab('rooms');
    });
  }

  // D. RATES & DAY OUT
  async function renderRates(c) {
    const [plansRes, rulesRes, pkgRes, doBlocksRes] = await Promise.all([
      api('/api/admin/rate-plans'),
      api('/api/admin/seasonal-rules'),
      api('/api/admin/day-out-packages'),
      api('/api/admin/day-out-blocks')
    ]);
    const plans = plansRes.rate_plans || [];
    const rules = rulesRes.seasonal_rules || [];
    const pkgs = pkgRes.packages || [];
    const doBlocks = doBlocksRes.blocks || [];

    c.innerHTML = `
      <div class="panel">
        <div class="panel-head"><h3>Rate Plans (Room Only, B&amp;B, Half Board, Full Board, Packages)</h3></div>
        <div class="table-wrap">
          <table>
            <thead><tr><th>Code</th><th>Plan Name</th><th>Per Adult Supplement (LKR)</th><th>Action</th></tr></thead>
            <tbody>
              ${plans.map((p) => `
                <tr>
                  <td><strong>${esc(p.code)}</strong></td>
                  <td>${esc(p.name)}</td>
                  <td><input type="number" id="planSupp_${p.id}" value="${p.per_person_supplement_lkr}" style="width:120px;padding:6px;border:1px solid var(--border);border-radius:6px;" /></td>
                  <td><button class="btn btn-primary btn-sm" data-save-plan="${p.id}">Update</button></td>
                </tr>
              `).join('')}
            </tbody>
          </table>
        </div>
      </div>

      <div class="grid-2">
        <div class="panel">
          <div class="panel-head">
            <h3>Seasonal &amp; Promotional Rate Rules</h3>
            <button class="btn btn-primary btn-sm" id="addRuleBtn">+ Add Rule</button>
          </div>
          <table>
            <thead><tr><th>Name</th><th>Dates</th><th>Type</th><th>Adj %</th><th></th></tr></thead>
            <tbody>
              ${rules.map((r) => `
                <tr>
                  <td>${esc(r.name)}</td>
                  <td>${esc(r.start_date)} &rarr; ${esc(r.end_date)}</td>
                  <td>${esc(r.rate_type)}</td>
                  <td>${r.adjustment_percent}%</td>
                  <td><button class="btn btn-danger btn-sm" data-del-rule="${r.id}">Del</button></td>
                </tr>
              `).join('') || '<tr><td colspan="5">No active seasonal rules.</td></tr>'}
            </tbody>
          </table>
        </div>

        <div class="panel">
          <div class="panel-head">
            <h3>Day Out Packages &amp; Blocked Dates</h3>
            <button class="btn btn-gold btn-sm" id="addDoBlockBtn">+ Block Day Out Date</button>
          </div>
          ${pkgs.map((p) => `
            <div style="border:1px solid var(--border); border-radius:10px; padding:14px; margin-bottom:12px;">
              <strong>${esc(p.name)}</strong> (${esc(p.operating_hours)})<br/>
              <div class="grid-2" style="margin-top:8px;">
                <div class="field"><label>Price (LKR)</label><input type="number" id="doPrice_${p.id}" value="${p.price_lkr}" /></div>
                <div class="field"><label>Max Guests</label><input type="number" id="doMax_${p.id}" value="${p.max_guests}" /></div>
              </div>
              <button class="btn btn-primary btn-sm" data-save-do="${p.id}">Update Package</button>
            </div>
          `).join('')}
          <h4 style="margin-top:14px; font-size:0.9rem;">Blocked Day Out Dates</h4>
          <div style="display:flex; flex-wrap:wrap; gap:6px; margin-top:8px;">
            ${doBlocks.map((b) => `<span class="badge badge-cancelled">${esc(b.block_date)} <button data-del-doblock="${b.id}" style="border:none;background:none;cursor:pointer;font-weight:700;">&times;</button></span>`).join('') || '<small>None</small>'}
          </div>
        </div>
      </div>
    `;

    document.querySelectorAll('[data-save-plan]').forEach((btn) => {
      btn.addEventListener('click', async () => {
        const id = Number(btn.getAttribute('data-save-plan'));
        const plan = plans.find((x) => Number(x.id) === id);
        await api(`/api/admin/rate-plans/${id}`, {
          method: 'PUT',
          body: JSON.stringify({ ...plan, inclusions: JSON.parse(plan.inclusions_json || '[]'), per_person_supplement_lkr: Number($(`planSupp_${id}`).value) })
        });
        loadTab('rates');
      });
    });

    document.querySelectorAll('[data-save-do]').forEach((btn) => {
      btn.addEventListener('click', async () => {
        const id = Number(btn.getAttribute('data-save-do'));
        const pkg = pkgs.find((x) => Number(x.id) === id);
        await api(`/api/admin/day-out-packages/${id}`, {
          method: 'PUT',
          body: JSON.stringify({
            ...pkg,
            inclusions: JSON.parse(pkg.inclusions_json || '[]'),
            meal_options: JSON.parse(pkg.meal_options_json || '[]'),
            additional_services: JSON.parse(pkg.additional_services_json || '[]'),
            price_lkr: Number($(`doPrice_${id}`).value),
            max_guests: Number($(`doMax_${id}`).value)
          })
        });
        loadTab('rates');
      });
    });

    $('addRuleBtn').addEventListener('click', () => {
      openModal(`
        <h2 class="serif" style="color:var(--forest); margin-bottom:12px;">Add Seasonal / Promo Rule</h2>
        <form id="ruleForm">
          <div class="field"><label>Rule Name</label><input type="text" id="rlName" required /></div>
          <div class="grid-2">
            <div class="field"><label>Start Date</label><input type="date" id="rlStart" required /></div>
            <div class="field"><label>End Date</label><input type="date" id="rlEnd" required /></div>
            <div class="field"><label>Type</label><select id="rlType"><option value="seasonal">Seasonal</option><option value="promo">Promotional</option></select></div>
            <div class="field"><label>Adjustment % (0 = use room seasonal/promo rate)</label><input type="number" step="0.5" id="rlAdj" value="0" /></div>
          </div>
          <button class="btn btn-primary" type="submit">Save Rule</button>
        </form>
      `);
      $('ruleForm').addEventListener('submit', async (e) => {
        e.preventDefault();
        await api('/api/admin/seasonal-rules', {
          method: 'POST',
          body: JSON.stringify({ name: $('rlName').value, start_date: $('rlStart').value, end_date: $('rlEnd').value, rate_type: $('rlType').value, adjustment_percent: Number($('rlAdj').value) })
        });
        closeModal();
        loadTab('rates');
      });
    });

    document.querySelectorAll('[data-del-rule]').forEach((b) => b.addEventListener('click', async () => {
      await api(`/api/admin/seasonal-rules/${b.getAttribute('data-del-rule')}`, { method: 'DELETE' });
      loadTab('rates');
    }));

    $('addDoBlockBtn').addEventListener('click', () => {
      openModal(`
        <h2 class="serif" style="color:var(--forest); margin-bottom:12px;">Block Day Out Date</h2>
        <form id="doBlkForm">
          <div class="field"><label>Date</label><input type="date" id="doBlkDate" required /></div>
          <div class="field"><label>Reason</label><input type="text" id="doBlkReason" value="Private Event / Maintenance" /></div>
          <button class="btn btn-primary" type="submit">Block Date</button>
        </form>
      `);
      $('doBlkForm').addEventListener('submit', async (e) => {
        e.preventDefault();
        await api('/api/admin/day-out-blocks', { method: 'POST', body: JSON.stringify({ block_date: $('doBlkDate').value, reason: $('doBlkReason').value }) });
        closeModal();
        loadTab('rates');
      });
    });

    document.querySelectorAll('[data-del-doblock]').forEach((b) => b.addEventListener('click', async () => {
      await api(`/api/admin/day-out-blocks/${b.getAttribute('data-del-doblock')}`, { method: 'DELETE' });
      loadTab('rates');
    }));
  }

  // E. GUESTS
  async function renderGuests(c) {
    const res = await api('/api/admin/guests');
    const guests = res.guests || [];
    c.innerHTML = `
      <div class="panel">
        <div class="panel-head"><h3>Guest Directory (${guests.length})</h3></div>
        <div class="table-wrap">
          <table>
            <thead><tr><th>Name</th><th>Email</th><th>Phone</th><th>Country</th><th>Bookings</th><th>Total Spend</th><th>Actions</th></tr></thead>
            <tbody>
              ${guests.map((g) => `
                <tr>
                  <td><strong>${esc(g.full_name)}</strong></td>
                  <td>${esc(g.email)}</td>
                  <td>${esc(g.phone)}</td>
                  <td>${esc(g.country)}</td>
                  <td>${g.total_bookings}</td>
                  <td>${lkr(g.total_spend_lkr)}</td>
                  <td><button class="btn btn-outline btn-sm" data-guest-hist="${g.id}">History &amp; Notes</button></td>
                </tr>
              `).join('')}
            </tbody>
          </table>
        </div>
      </div>
    `;
    document.querySelectorAll('[data-guest-hist]').forEach((b) => {
      b.addEventListener('click', async () => {
        const d = await api(`/api/admin/guests/${b.getAttribute('data-guest-hist')}/history`);
        openModal(`
          <h2 class="serif" style="color:var(--forest); margin-bottom:10px;">${esc(d.guest.full_name)}</h2>
          <p style="margin-bottom:14px;">${esc(d.guest.email)} · ${esc(d.guest.phone)}</p>
          <table>
            <thead><tr><th>Ref</th><th>Item</th><th>Dates</th><th>Status</th><th>Total</th></tr></thead>
            <tbody>
              ${(d.reservations || []).map((r) => `<tr><td>${esc(r.reference_no)}</td><td>${esc(r.room_name || r.day_out_name)}</td><td>${esc(r.check_in)} &rarr; ${esc(r.check_out)}</td><td>${esc(r.status)}</td><td>${lkr(r.total_amount_lkr)}</td></tr>`).join('')}
            </tbody>
          </table>
        `);
      });
    });
  }

  // F. WEBSITE CONTENT, MENU, GALLERY, OFFERS, REVIEWS
  async function renderContent(c) {
    const [setRes, menuRes, dinRes, galRes, offRes, revRes, enqRes] = await Promise.all([
      api('/api/admin/settings'),
      api('/api/admin/menu'),
      api('/api/admin/dining-reservations'),
      api('/api/admin/gallery'),
      api('/api/admin/offers'),
      api('/api/admin/reviews'),
      api('/api/admin/enquiries')
    ]);

    c.innerHTML = `
      <div class="panel">
        <div class="panel-head"><h3>Property Settings, Homepage Content, Payment Gateways &amp; SMTP</h3><button class="btn btn-primary btn-sm" id="saveSettingsBtn">Save All Settings</button></div>
        <div class="grid-2" id="settingsGrid">
          ${(setRes.settings || []).map((s) => `
            <div class="field">
              <label>${esc(s.label || s.key)} <small style="opacity:0.6;">(${esc(s.category)})</small></label>
              ${s.value.length > 90 || s.key.includes('policy') || s.key.includes('story') || s.key.includes('bank')
                ? `<textarea rows="2" class="setting-input" data-setting-key="${esc(s.key)}">${esc(s.value)}</textarea>`
                : `<input type="text" class="setting-input" data-setting-key="${esc(s.key)}" value="${esc(s.value)}" />`}
            </div>
          `).join('')}
        </div>
        <div id="settingsAlert"></div>
      </div>

      <div class="grid-2">
        <div class="panel">
          <div class="panel-head"><h3>Restaurant &amp; BBQ Menu</h3><button class="btn btn-primary btn-sm" id="addMenuBtn">+ Add Dish</button></div>
          <table>
            <thead><tr><th>Category</th><th>Item</th><th>Price</th><th></th></tr></thead>
            <tbody>
              ${(menuRes.menu_items || []).map((m) => `<tr><td>${esc(m.category)}</td><td>${esc(m.name)}</td><td>${lkr(m.price_lkr)}</td><td><button class="btn btn-danger btn-sm" data-del-menu="${m.id}">Del</button></td></tr>`).join('')}
            </tbody>
          </table>
        </div>

        <div class="panel">
          <div class="panel-head"><h3>Special Offers &amp; Promotions</h3><button class="btn btn-primary btn-sm" id="addOfferBtn">+ Add Offer</button></div>
          <table>
            <thead><tr><th>Title</th><th>Code</th><th>Discount</th><th></th></tr></thead>
            <tbody>
              ${(offRes.offers || []).map((o) => `<tr><td>${esc(o.title)}</td><td>${esc(o.promo_code)}</td><td>${o.discount_percent ? `${o.discount_percent}%` : lkr(o.discount_lkr)}</td><td><button class="btn btn-danger btn-sm" data-del-offer="${o.id}">Del</button></td></tr>`).join('')}
            </tbody>
          </table>
        </div>
      </div>

      <div class="grid-2">
        <div class="panel">
          <div class="panel-head"><h3>Gallery Photos &amp; Videos</h3><button class="btn btn-primary btn-sm" id="addGalBtn">+ Upload / Add Media</button></div>
          <table>
            <thead><tr><th>Category</th><th>Title</th><th>Type</th><th></th></tr></thead>
            <tbody>
              ${(galRes.gallery || []).map((g) => `<tr><td>${esc(g.category)}</td><td>${esc(g.title)}</td><td>${esc(g.media_type)}</td><td><button class="btn btn-danger btn-sm" data-del-gal="${g.id}">Del</button></td></tr>`).join('')}
            </tbody>
          </table>
        </div>

        <div class="panel">
          <div class="panel-head"><h3>Guest Reviews Moderation</h3></div>
          <table>
            <thead><tr><th>Guest</th><th>Rating</th><th>Review</th><th>Status</th><th>Action</th></tr></thead>
            <tbody>
              ${(revRes.reviews || []).map((r) => `
                <tr>
                  <td><strong>${esc(r.guest_name)}</strong></td>
                  <td>${r.rating}&#9733;</td>
                  <td><small>${esc(r.review_text.slice(0, 70))}...</small></td>
                  <td><span class="badge badge-${esc(r.status)}">${esc(r.status)}</span></td>
                  <td style="display:flex;gap:4px;">
                    <button class="btn btn-primary btn-sm" data-rev-st="${r.id}:approved">Approve</button>
                    <button class="btn btn-danger btn-sm" data-rev-st="${r.id}:rejected">Reject</button>
                  </td>
                </tr>
              `).join('')}
            </tbody>
          </table>
        </div>
      </div>

      <div class="grid-2">
        <div class="panel">
          <div class="panel-head"><h3>Dining Reservations</h3></div>
          <table>
            <thead><tr><th>Ref</th><th>Guest</th><th>Date &amp; Slot</th><th>Status</th><th></th></tr></thead>
            <tbody>
              ${(dinRes.dining_reservations || []).map((d) => `
                <tr>
                  <td>${esc(d.reference_no)}</td>
                  <td>${esc(d.guest_name)} (${d.guests_count})</td>
                  <td>${esc(d.reservation_date)} · ${esc(d.meal_slot)}</td>
                  <td><span class="badge badge-${esc(d.status)}">${esc(d.status)}</span></td>
                  <td><button class="btn btn-primary btn-sm" data-din-conf="${d.id}">Confirm</button></td>
                </tr>
              `).join('') || '<tr><td colspan="5">No dining requests yet.</td></tr>'}
            </tbody>
          </table>
        </div>

        <div class="panel">
          <div class="panel-head"><h3>Website Enquiries</h3></div>
          <table>
            <thead><tr><th>From</th><th>Subject</th><th>Message</th><th>Status</th></tr></thead>
            <tbody>
              ${(enqRes.enquiries || []).map((e) => `<tr><td>${esc(e.name)}<br/><small>${esc(e.email)}</small></td><td>${esc(e.subject)}</td><td><small>${esc(e.message.slice(0, 80))}</small></td><td><span class="badge badge-${esc(e.status)}">${esc(e.status)}</span></td></tr>`).join('') || '<tr><td colspan="4">No enquiries yet.</td></tr>'}
            </tbody>
          </table>
        </div>
      </div>
    `;

    $('saveSettingsBtn').addEventListener('click', async () => {
      const payload = {};
      document.querySelectorAll('.setting-input').forEach((el) => {
        payload[el.getAttribute('data-setting-key')] = el.value;
      });
      await api('/api/admin/settings', { method: 'PUT', body: JSON.stringify({ settings: payload }) });
      $('settingsAlert').innerHTML = '<div class="alert alert-success">Settings saved and live on public website!</div>';
    });

    $('addMenuBtn').addEventListener('click', () => {
      openModal(`
        <h2 class="serif" style="color:var(--forest); margin-bottom:12px;">Add Dining Menu Item</h2>
        <form id="menuForm">
          <div class="field"><label>Category</label><select id="mnCat"><option>Breakfast</option><option>Lunch & Dinner</option><option>BBQ Dining</option><option>Beverages & High Tea</option><option>Special Dining</option></select></div>
          <div class="field"><label>Dish Name</label><input type="text" id="mnName" required /></div>
          <div class="field"><label>Price (LKR)</label><input type="number" id="mnPrice" required /></div>
          <div class="field"><label>Dietary Tag</label><input type="text" id="mnTag" placeholder="Signature / Vegetarian / Halal" /></div>
          <div class="field"><label>Description</label><textarea id="mnDesc" rows="2"></textarea></div>
          <button class="btn btn-primary" type="submit">Add Item</button>
        </form>
      `);
      $('menuForm').addEventListener('submit', async (e) => {
        e.preventDefault();
        await api('/api/admin/menu', { method: 'POST', body: JSON.stringify({ category: $('mnCat').value, name: $('mnName').value, price_lkr: Number($('mnPrice').value), dietary_tags: $('mnTag').value, description: $('mnDesc').value }) });
        closeModal();
        loadTab('content');
      });
    });

    $('addOfferBtn').addEventListener('click', () => {
      openModal(`
        <h2 class="serif" style="color:var(--forest); margin-bottom:12px;">Publish Promotional Offer</h2>
        <form id="offerForm">
          <div class="field"><label>Title</label><input type="text" id="ofTitle" required /></div>
          <div class="grid-2">
            <div class="field"><label>Category</label><select id="ofCat"><option>Seasonal</option><option>Weekend</option><option>Couple</option><option>Family</option><option>Day Out</option><option>Long Stay</option><option>Special Event</option></select></div>
            <div class="field"><label>Promo Code</label><input type="text" id="ofCode" /></div>
            <div class="field"><label>Discount %</label><input type="number" id="ofPct" value="10" /></div>
            <div class="field"><label>Valid To</label><input type="date" id="ofTo" /></div>
          </div>
          <div class="field"><label>Summary</label><textarea id="ofSum" rows="2"></textarea></div>
          <button class="btn btn-primary" type="submit">Publish Offer</button>
        </form>
      `);
      $('offerForm').addEventListener('submit', async (e) => {
        e.preventDefault();
        await api('/api/admin/offers', { method: 'POST', body: JSON.stringify({ title: $('ofTitle').value, category: $('ofCat').value, promo_code: $('ofCode').value, discount_percent: Number($('ofPct').value), valid_to: $('ofTo').value, summary: $('ofSum').value, image_url: '/images/hero-villa.jpg' }) });
        closeModal();
        loadTab('content');
      });
    });

    $('addGalBtn').addEventListener('click', () => {
      openModal(`
        <h2 class="serif" style="color:var(--forest); margin-bottom:12px;">Add Gallery Photo or Video</h2>
        <form id="galForm">
          <div class="field"><label>Category</label><select id="glCat"><option>Property Exterior</option><option>Accommodation</option><option>Swimming Pool</option><option>Restaurant & Dining</option><option>Garden & Nature</option><option>Guest Experiences</option><option>Events & Celebrations</option></select></div>
          <div class="field"><label>Media Type</label><select id="glType"><option value="image">Image</option><option value="video">Video</option></select></div>
          <div class="field"><label>Title</label><input type="text" id="glTitle" required /></div>
          <div class="field"><label>Upload File</label><input type="file" id="glFile" accept="image/*,video/*" /></div>
          <div class="field"><label>Or Media URL</label><input type="text" id="glUrl" placeholder="/images/..." /></div>
          <div class="field"><label>Caption</label><input type="text" id="glCap" /></div>
          <button class="btn btn-primary" type="submit">Add to Gallery</button>
        </form>
      `);
      $('galForm').addEventListener('submit', async (e) => {
        e.preventDefault();
        const uploaded = await uploadImageFile($('glFile'));
        const url = uploaded || $('glUrl').value.trim();
        await api('/api/admin/gallery', { method: 'POST', body: JSON.stringify({ category: $('glCat').value, media_type: $('glType').value, title: $('glTitle').value, url, caption: $('glCap').value }) });
        closeModal();
        loadTab('content');
      });
    });

    document.querySelectorAll('[data-del-menu]').forEach((b) => b.addEventListener('click', async () => { await api(`/api/admin/menu/${b.getAttribute('data-del-menu')}`, { method: 'DELETE' }); loadTab('content'); }));
    document.querySelectorAll('[data-del-offer]').forEach((b) => b.addEventListener('click', async () => { await api(`/api/admin/offers/${b.getAttribute('data-del-offer')}`, { method: 'DELETE' }); loadTab('content'); }));
    document.querySelectorAll('[data-del-gal]').forEach((b) => b.addEventListener('click', async () => { await api(`/api/admin/gallery/${b.getAttribute('data-del-gal')}`, { method: 'DELETE' }); loadTab('content'); }));
    document.querySelectorAll('[data-rev-st]').forEach((b) => b.addEventListener('click', async () => {
      const [id, status] = b.getAttribute('data-rev-st').split(':');
      await api(`/api/admin/reviews/${id}`, { method: 'PUT', body: JSON.stringify({ status }) });
      loadTab('content');
    }));
    document.querySelectorAll('[data-din-conf]').forEach((b) => b.addEventListener('click', async () => {
      await api(`/api/admin/dining-reservations/${b.getAttribute('data-din-conf')}/status`, { method: 'POST', body: JSON.stringify({ status: 'confirmed' }) });
      loadTab('content');
    }));
  }

  // G. FINANCIAL REPORTS
  async function renderReports(c) {
    const rep = await api('/api/admin/reports/financial');
    const s = rep.summary;
    c.innerHTML = `
      <div class="panel">
        <div class="panel-head">
          <h3>Financial Performance</h3>
          <div style="display:flex; gap:10px;">
            <a href="/api/admin/reports/export.csv" class="btn btn-primary btn-sm">Export Excel (CSV)</a>
            <a href="/api/admin/reports/print" target="_blank" class="btn btn-gold btn-sm">Export PDF / Print Report</a>
          </div>
        </div>
        <div class="kpi-grid">
          <div class="kpi-card"><small>Today's Booking Revenue</small><strong>${lkr(s.daily_revenue_lkr)}</strong></div>
          <div class="kpi-card"><small>Monthly Revenue</small><strong>${lkr(s.monthly_revenue_lkr)}</strong></div>
          <div class="kpi-card"><small>Annual Revenue</small><strong>${lkr(s.annual_revenue_lkr)}</strong></div>
          <div class="kpi-card"><small>Outstanding Balances</small><strong>${lkr(s.outstanding_balance_lkr)}</strong></div>
        </div>
      </div>

      <div class="grid-2">
        <div class="panel">
          <h3>Revenue by Room Category &amp; Day Out</h3>
          <table>
            <thead><tr><th>Category / Package</th><th>Bookings</th><th>Total LKR</th><th>Collected LKR</th></tr></thead>
            <tbody>
              ${(rep.by_category || []).map((x) => `<tr><td>${esc(x.category_name)}</td><td>${x.bookings_count}</td><td>${lkr(x.total_lkr)}</td><td>${lkr(x.paid_lkr)}</td></tr>`).join('')}
            </tbody>
          </table>
        </div>
        <div class="panel">
          <h3>Booking Source Report</h3>
          <table>
            <thead><tr><th>Source</th><th>Bookings</th><th>Total Revenue</th></tr></thead>
            <tbody>
              ${(rep.by_source || []).map((x) => `<tr><td style="text-transform:uppercase;">${esc(x.booking_source)}</td><td>${x.bookings_count}</td><td>${lkr(x.total_lkr)}</td></tr>`).join('')}
            </tbody>
          </table>
        </div>
      </div>
    `;
  }

  // H. SYSTEM: ROLES, LOGS & BACKUP
  async function renderSystem(c) {
    const notifRes = await api('/api/admin/notifications');
    let usersHtml = '';
    if (state.user.role === 'super_admin') {
      const usersRes = await api('/api/admin/users');
      usersHtml = `
        <div class="panel">
          <div class="panel-head"><h3>Admin Role Management</h3><button class="btn btn-primary btn-sm" id="addUserBtn">+ Add Admin User</button></div>
          <table>
            <thead><tr><th>Username</th><th>Full Name</th><th>Email</th><th>Role</th><th>Last Login</th></tr></thead>
            <tbody>
              ${(usersRes.users || []).map((u) => `<tr><td><strong>${esc(u.username)}</strong></td><td>${esc(u.full_name)}</td><td>${esc(u.email)}</td><td><span class="badge badge-confirmed">${esc(u.role)}</span></td><td>${esc(u.last_login_at || 'Never')}</td></tr>`).join('')}
            </tbody>
          </table>
        </div>
      `;
    }

    c.innerHTML = `
      <div class="panel">
        <div class="panel-head">
          <h3>Database Backup &amp; Security</h3>
          <a href="/api/admin/backup" class="btn btn-gold btn-sm">Download SQLite Database Backup (.sqlite3)</a>
        </div>
        <p style="font-size:0.88rem; color:var(--muted);">Creates an atomic online backup of all reservations, room rates, guest records, payments, and website content.</p>
      </div>
      ${usersHtml}
      <div class="panel">
        <div class="panel-head"><h3>Automated Email &amp; Alert Notification Log</h3></div>
        <div class="table-wrap">
          <table>
            <thead><tr><th>Time</th><th>Event</th><th>Channel</th><th>Recipient</th><th>Subject</th><th>Status</th></tr></thead>
            <tbody>
              ${(notifRes.notifications || []).map((n) => `<tr><td>${esc(n.created_at)}</td><td>${esc(n.event_type)}</td><td>${esc(n.channel)}</td><td>${esc(n.recipient)}</td><td>${esc(n.subject)}</td><td>${esc(n.status)}</td></tr>`).join('')}
            </tbody>
          </table>
        </div>
      </div>
    `;

    $('addUserBtn')?.addEventListener('click', () => {
      openModal(`
        <h2 class="serif" style="color:var(--forest); margin-bottom:12px;">Create Staff / Admin Account</h2>
        <form id="newUserForm">
          <div class="field"><label>Username</label><input type="text" id="nuUser" required /></div>
          <div class="field"><label>Full Name</label><input type="text" id="nuName" required /></div>
          <div class="field"><label>Email</label><input type="email" id="nuEmail" required /></div>
          <div class="field"><label>Role</label><select id="nuRole"><option value="receptionist">Receptionist</option><option value="manager">Manager</option><option value="super_admin">Super Admin</option></select></div>
          <div class="field"><label>Password</label><input type="password" id="nuPass" required /></div>
          <button class="btn btn-primary" type="submit">Create User</button>
        </form>
      `);
      $('newUserForm').addEventListener('submit', async (e) => {
        e.preventDefault();
        await api('/api/admin/users', { method: 'POST', body: JSON.stringify({ username: $('nuUser').value, full_name: $('nuName').value, email: $('nuEmail').value, role: $('nuRole').value, password: $('nuPass').value }) });
        closeModal();
        loadTab('system');
      });
    });
  }

  document.addEventListener('DOMContentLoaded', () => {
    $('loginForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      try {
        const res = await api('/api/admin/login', {
          method: 'POST',
          body: JSON.stringify({ username: $('loginUsername').value.trim(), password: $('loginPassword').value })
        });
        state.user = res.user;
        state.csrf = res.csrf_token;
        showApp();
      } catch (err) {
        $('loginAlert').innerHTML = `<div class="alert alert-error">${esc(err.message)}</div>`;
      }
    });

    $('logoutBtn').addEventListener('click', async () => {
      await api('/api/admin/logout', { method: 'POST', body: '{}' });
      location.reload();
    });

    document.querySelectorAll('.nav-btn').forEach((btn) => {
      btn.addEventListener('click', () => loadTab(btn.getAttribute('data-tab')));
    });
    $('refreshTabBtn').addEventListener('click', () => loadTab(state.activeTab));
    $('quickManualBookingBtn').addEventListener('click', openManualBookingModal);
    $('closeAdminModal').addEventListener('click', closeModal);
    $('adminModal').addEventListener('click', (e) => { if (e.target === $('adminModal')) closeModal(); });

    checkSession();
  });
})();
