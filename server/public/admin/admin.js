(function () {
  'use strict';

  const state = {
    token: localStorage.getItem('ridovexa_admin_jwt') || '',
    section: 'overview',
    overview: null,
    users: [],
    config: null,
    rules: [],
    notifications: [],
    orders: [],
  };

  function showToast(msg) {
    const el = document.getElementById('toast');
    el.textContent = msg;
    el.classList.remove('hidden');
    clearTimeout(showToast._t);
    showToast._t = setTimeout(() => el.classList.add('hidden'), 3200);
  }

  function esc(s) {
    return String(s ?? '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  const API_BASE = location.hostname === 'admin.zutech.online' ? 'https://allin1-production-66cf2f2e.up.railway.app' : '';

  async function api(path, opts = {}) {
    const headers = { 'Content-Type': 'application/json', ...(opts.headers || {}) };
    if (state.token) headers.Authorization = `Bearer ${state.token}`;
    const res = await fetch(`${API_BASE}${path}`, { ...opts, headers });
    const data = await res.json().catch(() => ({}));
    if (res.status === 401 && path !== '/api/admin/login') {
      logout();
      throw new Error('Session expired');
    }
    if (!res.ok) throw new Error(data.message || data.error || 'Request failed');
    return data;
  }

  function logout() {
    state.token = '';
    localStorage.removeItem('ridovexa_admin_jwt');
    document.getElementById('dashboard-view').classList.add('hidden');
    document.getElementById('login-view').classList.remove('hidden');
  }

  const togglePwBtn = document.getElementById('toggle-pw-vis');
  if (togglePwBtn) {
    togglePwBtn.onclick = () => {
      const inp = document.getElementById('login-password');
      const show = inp.type === 'password';
      inp.type = show ? 'text' : 'password';
      togglePwBtn.textContent = show ? '🙈' : '👁';
    };
  }

  document.getElementById('admin-login-form').onsubmit = async (e) => {
    e.preventDefault();
    const errEl = document.getElementById('login-error');
    errEl.textContent = '';
    try {
      const email = document.getElementById('login-email').value.trim();
      const password = document.getElementById('login-password').value.trim();
      const data = await api('/api/admin/login', {
        method: 'POST',
        body: JSON.stringify({ email, password }),
      });
      state.token = data.token;
      localStorage.setItem('ridovexa_admin_jwt', data.token);
      document.getElementById('login-view').classList.add('hidden');
      document.getElementById('dashboard-view').classList.remove('hidden');
      await loadAll();
    } catch (err) {
      errEl.textContent = err.message;
    }
  };

  document.getElementById('btn-logout').onclick = logout;
  document.getElementById('btn-refresh').onclick = () => loadAll(true);

  document.querySelectorAll('.nav-btn[data-section]').forEach((b) => {
    b.onclick = () => {
      state.section = b.dataset.section;
      document.querySelectorAll('.nav-btn[data-section]').forEach((x) => x.classList.toggle('active', x === b));
      renderSection();
    };
  });

  async function loadAll(toast = false) {
    try {
      const [ov, usr, cfg, rls, ntf, ord] = await Promise.all([
        api('/api/admin/overview'),
        api('/api/admin/users'),
        api('/api/admin/config'),
        api('/api/admin/rules'),
        api('/api/admin/notifications'),
        api('/api/admin/orders'),
      ]);
      state.overview = ov;
      state.users = usr.users || [];
      state.config = cfg.remoteConfig;
      state.rules = rls.platformRules || [];
      state.notifications = ntf.notifications || [];
      state.orders = ord.orders || [];

      const dbPill = document.getElementById('pill-db');
      dbPill.textContent = ov.dbReady ? 'DB: PostgreSQL OK' : 'DB: Not Configured';
      dbPill.className = `pill ${ov.dbReady ? 'ok' : 'warn'}`;

      const fbPill = document.getElementById('pill-fb');
      fbPill.textContent = ov.firebaseReady ? 'Firebase Auth & FCM: OK' : 'Firebase: Not Configured';
      fbPill.className = `pill ${ov.firebaseReady ? 'ok' : 'warn'}`;

      renderSection();
      if (toast) showToast('Refreshed live data');
    } catch (err) {
      showToast(err.message);
    }
  }

  function renderSection() {
    const titleEl = document.getElementById('section-title');
    const body = document.getElementById('section-body');

    if (state.section === 'overview') {
      titleEl.textContent = 'Dashboard Overview';
      const st = state.overview?.stats || {};
      const plats = state.overview?.platformBreakdown || [];
      const plans = state.overview?.planBreakdown || [];
      body.innerHTML = `
        <div class="grid-4">
          <div class="card"><div class="kpi-lbl">Google Drivers</div><div class="kpi-val">${st.totalUsers || 0}</div></div>
          <div class="card"><div class="kpi-lbl">Active (24h)</div><div class="kpi-val" style="color:#86efac;">${st.active24h || 0}</div></div>
          <div class="card"><div class="kpi-lbl">Total Accepted Orders</div><div class="kpi-val" style="color:var(--orange);">${st.totalAccepted || 0}</div></div>
          <div class="card"><div class="kpi-lbl">FCM Push Ready Devices</div><div class="kpi-val">${st.fcmReadyUsers || 0}</div></div>
        </div>
        <div class="grid-2">
          <div class="card">
            <h3 style="margin-top:0;">Orders by Platform</h3>
            ${
              plats.length === 0
                ? '<div style="color:var(--muted);">No order events synced yet.</div>'
                : plats
                    .map(
                      (p) => `<div style="display:flex;justify-content:space-between;padding:8px 0;border-bottom:1px solid var(--border);">
                        <strong style="text-transform:uppercase;">${esc(p.platform)}</strong>
                        <span>${p.count} orders</span>
                      </div>`
                    )
                    .join('')
            }
          </div>
          <div class="card">
            <h3 style="margin-top:0;">Drivers by Plan</h3>
            ${
              plans.length === 0
                ? '<div style="color:var(--muted);">No registered Google drivers yet.</div>'
                : plans
                    .map(
                      (p) => `<div style="display:flex;justify-content:space-between;padding:8px 0;border-bottom:1px solid var(--border);">
                        <strong style="text-transform:uppercase;">${esc(p.plan)}</strong>
                        <span>${p.count} users</span>
                      </div>`
                    )
                    .join('')
            }
          </div>
        </div>
      `;
    } else if (state.section === 'users') {
      titleEl.textContent = 'Google Drivers & Subscription Plans';
      body.innerHTML = `
        <div class="card">
          <div style="display:flex;gap:10px;flex-wrap:wrap;margin-bottom:14px;">
            <input type="text" id="user-search" placeholder="Search email or name..." style="max-width:280px;" />
          </div>
          <div style="overflow-x:auto;">
            <table>
              <thead>
                <tr>
                  <th>Driver</th>
                  <th>Vehicle / Apps</th>
                  <th>Orders</th>
                  <th>Plan</th>
                  <th>Status</th>
                  <th>Actions</th>
                </tr>
              </thead>
              <tbody id="users-tbody"></tbody>
            </table>
          </div>
        </div>
      `;
      const renderRows = (q = '') => {
        const filtered = state.users.filter(
          (u) => !q || u.email.toLowerCase().includes(q) || (u.display_name || '').toLowerCase().includes(q)
        );
        document.getElementById('users-tbody').innerHTML =
          filtered.length === 0
            ? '<tr><td colspan="6" style="color:var(--muted);text-align:center;">No drivers found</td></tr>'
            : filtered
                .map(
                  (u) => `<tr>
                    <td>
                      <div style="font-weight:800;">${esc(u.display_name || 'Driver')}</div>
                      <div style="font-size:11.5px;color:var(--muted);">${esc(u.email)}</div>
                    </td>
                    <td>
                      <div>${esc(u.vehicle_id)}</div>
                      <div style="font-size:11px;color:var(--muted);">${esc(u.selected_apps)}</div>
                    </td>
                    <td><strong>${u.total_accepted}</strong></td>
                    <td>
                      <select data-plan-user="${u.id}" style="width:125px;padding:6px;">
                        <option value="free" ${u.plan === 'free' ? 'selected' : ''}>Free</option>
                        <option value="trial" ${u.plan === 'trial' ? 'selected' : ''}>Trial (7d)</option>
                        <option value="vip" ${u.plan === 'vip' ? 'selected' : ''}>VIP (30d)</option>
                      </select>
                    </td>
                    <td>
                      <span class="pill ${u.status === 'active' ? 'ok' : 'warn'}">${esc(u.status)}</span>
                    </td>
                    <td>
                      <div style="display:flex;gap:6px;flex-wrap:wrap;">
                        <button class="btn btn-sm ${u.status === 'active' ? 'btn-red' : 'btn-green'}" data-toggle-block="${u.id}" data-cur="${u.status}">
                          ${u.status === 'active' ? 'Block' : 'Unblock'}
                        </button>
                        ${
                          u.has_fcm
                            ? `<button class="btn btn-sm btn-dark" data-quick-push="${u.id}" data-name="${esc(u.display_name || u.email)}">🔔 Push</button>`
                            : ''
                        }
                      </div>
                    </td>
                  </tr>`
                )
                .join('');

        document.querySelectorAll('[data-plan-user]').forEach((sel) => {
          sel.onchange = async () => {
            const plan = sel.value;
            const days = plan === 'trial' ? 7 : plan === 'vip' ? 30 : 0;
            await api(`/api/admin/users/${sel.dataset.planUser}`, {
              method: 'PATCH',
              body: JSON.stringify({ plan, planExpiresDays: days }),
            });
            showToast(`Updated plan to ${plan.toUpperCase()}`);
            loadAll();
          };
        });

        document.querySelectorAll('[data-toggle-block]').forEach((btn) => {
          btn.onclick = async () => {
            const nextStatus = btn.dataset.cur === 'active' ? 'blocked' : 'active';
            await api(`/api/admin/users/${btn.dataset.toggleBlock}`, {
              method: 'PATCH',
              body: JSON.stringify({ status: nextStatus }),
            });
            showToast(`User ${nextStatus}`);
            loadAll();
          };
        });

        document.querySelectorAll('[data-quick-push]').forEach((btn) => {
          btn.onclick = async () => {
            const title = prompt(`Push Title for ${btn.dataset.name}:`);
            if (!title) return;
            const msg = prompt('Push Message:');
            if (!msg) return;
            const res = await api('/api/admin/notifications/send', {
              method: 'POST',
              body: JSON.stringify({ title, body: msg, targetType: 'user', targetValue: btn.dataset.quickPush }),
            });
            showToast(`Push sent (${res.pushResult?.sentCount || 0} delivered)`);
            loadAll();
          };
        });
      };
      renderRows();
      document.getElementById('user-search').oninput = (e) => renderRows(e.target.value.trim().toLowerCase());
    } else if (state.section === 'config') {
      titleEl.textContent = 'Live App, OTA Updates & Announcements';
      const c = state.config || {};
      body.innerHTML = `
        <form id="config-form" class="grid-2">
          <div class="card">
            <h3 style="margin-top:0;">Live Status & APK Updater</h3>
            <div class="toggle-row"><span>Maintenance Mode</span><input type="checkbox" id="cfg-maint" ${c.maintenance_mode ? 'checked' : ''} /></div>
            <label class="field-lbl">Maintenance Message</label>
            <textarea id="cfg-maint-msg">${esc(c.maintenance_message)}</textarea>
            <label class="field-lbl">Live Web App URL (Optional Override)</label>
            <input type="url" id="cfg-web-url" placeholder="https://your-app.up.railway.app/app" value="${esc(c.live_web_url)}" />
            <div class="grid-2" style="gap:10px;">
              <div>
                <label class="field-lbl">Min Version Code</label>
                <input type="number" id="cfg-min-ver" value="${c.min_app_version_code || 1}" />
              </div>
              <div>
                <label class="field-lbl">Latest Version Code</label>
                <input type="number" id="cfg-lat-ver" value="${c.latest_app_version_code || 1}" />
              </div>
            </div>
            <label class="field-lbl">Latest Version Name</label>
            <input type="text" id="cfg-lat-name" value="${esc(c.latest_app_version_name || '1.0.0')}" />
            <label class="field-lbl">APK Download URL</label>
            <input type="url" id="cfg-apk-url" placeholder="https://github.com/.../app-release.apk" value="${esc(c.apk_download_url)}" />
            <div class="toggle-row"><span>Force Update Required</span><input type="checkbox" id="cfg-force" ${c.force_update ? 'checked' : ''} /></div>
          </div>

          <div class="card">
            <h3 style="margin-top:0;">Live Banner & Plan Gate</h3>
            <div class="toggle-row"><span>Show Live Announcement Banner</span><input type="checkbox" id="cfg-ann-on" ${c.announcement_enabled ? 'checked' : ''} /></div>
            <label class="field-lbl">Banner Style</label>
            <select id="cfg-ann-type">
              <option value="info" ${c.announcement_type === 'info' ? 'selected' : ''}>Info (Blue)</option>
              <option value="warning" ${c.announcement_type === 'warning' ? 'selected' : ''}>Warning (Orange)</option>
              <option value="promo" ${c.announcement_type === 'promo' ? 'selected' : ''}>Promo (Green)</option>
            </select>
            <label class="field-lbl">Announcement Title</label>
            <input type="text" id="cfg-ann-title" value="${esc(c.announcement_title)}" />
            <label class="field-lbl">Announcement Body</label>
            <textarea id="cfg-ann-body">${esc(c.announcement_body)}</textarea>
            <div class="toggle-row"><span>Require Subscription Plan</span><input type="checkbox" id="cfg-req-sub" ${c.require_subscription ? 'checked' : ''} /></div>
            <label class="field-lbl">Free Daily Auto-Accept Limit (0 = Unlimited)</label>
            <input type="number" id="cfg-free-limit" value="${c.free_daily_limit ?? 50}" />
            <button type="submit" class="btn btn-orange" style="width:100%;margin-top:16px;">Save & Push Live to All Apps</button>
          </div>
        </form>
      `;

      document.getElementById('config-form').onsubmit = async (e) => {
        e.preventDefault();
        await api('/api/admin/config', {
          method: 'PUT',
          body: JSON.stringify({
            maintenance_mode: document.getElementById('cfg-maint').checked,
            maintenance_message: document.getElementById('cfg-maint-msg').value,
            live_web_url: document.getElementById('cfg-web-url').value,
            min_app_version_code: Number(document.getElementById('cfg-min-ver').value),
            latest_app_version_code: Number(document.getElementById('cfg-lat-ver').value),
            latest_app_version_name: document.getElementById('cfg-lat-name').value,
            apk_download_url: document.getElementById('cfg-apk-url').value,
            force_update: document.getElementById('cfg-force').checked,
            announcement_enabled: document.getElementById('cfg-ann-on').checked,
            announcement_type: document.getElementById('cfg-ann-type').value,
            announcement_title: document.getElementById('cfg-ann-title').value,
            announcement_body: document.getElementById('cfg-ann-body').value,
            require_subscription: document.getElementById('cfg-req-sub').checked,
            free_daily_limit: Number(document.getElementById('cfg-free-limit').value),
          }),
        });
        showToast('Live config updated for all apps!');
        loadAll();
      };
    } else if (state.section === 'rules') {
      titleEl.textContent = 'Dynamic Driver App Rules (Remote Sync)';
      body.innerHTML = `<div class="grid-2">
        ${state.rules
          .map(
            (r) => `<form class="card" data-rule-form="${esc(r.key_name)}">
              <div style="display:flex;justify-content:space-between;align-items:center;">
                <h3 style="margin:0;">${esc(r.display_name)}</h3>
                <label style="font-size:12px;font-weight:700;"><input type="checkbox" name="globally_enabled" ${r.globally_enabled ? 'checked' : ''} /> Globally Active</label>
              </div>
              <label class="field-lbl">Default Package</label>
              <input type="text" name="default_package" value="${esc(r.default_package)}" />
              <label class="field-lbl">Accept Mode & Cooldown (ms)</label>
              <div class="grid-2" style="gap:8px;">
                <select name="accept_mode">
                  <option value="swipe" ${r.accept_mode === 'swipe' ? 'selected' : ''}>Swipe</option>
                  <option value="tap" ${r.accept_mode === 'tap' ? 'selected' : ''}>Tap</option>
                </select>
                <input type="number" name="cooldown_ms" value="${r.cooldown_ms || 2500}" />
              </div>
              <label class="field-lbl">Accept Button Keywords (comma-separated)</label>
              <input type="text" name="accept_keywords" value="${esc((r.accept_keywords || []).join(', '))}" />
              <label class="field-lbl">Ignore / Reject Keywords (comma-separated)</label>
              <input type="text" name="reject_keywords" value="${esc((r.reject_keywords || []).join(', '))}" />
              <button type="submit" class="btn btn-orange" style="width:100%;margin-top:12px;">Save ${esc(r.display_name)} Rule</button>
            </form>`
          )
          .join('')}
      </div>`;

      document.querySelectorAll('[data-rule-form]').forEach((f) => {
        f.onsubmit = async (e) => {
          e.preventDefault();
          const key = f.dataset.ruleForm;
          await api(`/api/admin/rules/${key}`, {
            method: 'PUT',
            body: JSON.stringify({
              globally_enabled: f.querySelector('[name="globally_enabled"]').checked,
              default_package: f.querySelector('[name="default_package"]').value,
              accept_mode: f.querySelector('[name="accept_mode"]').value,
              cooldown_ms: Number(f.querySelector('[name="cooldown_ms"]').value),
              accept_keywords: f.querySelector('[name="accept_keywords"]').value,
              reject_keywords: f.querySelector('[name="reject_keywords"]').value,
            }),
          });
          showToast(`${key.toUpperCase()} rule pushed live!`);
          loadAll();
        };
      });
    } else if (state.section === 'push') {
      titleEl.textContent = 'Push Notifications Studio (Firebase FCM)';
      body.innerHTML = `
        <div class="grid-2">
          <form class="card" id="push-form">
            <h3 style="margin-top:0;">Send Push Notification</h3>
            <label class="field-lbl">Target Audience</label>
            <select id="push-target-type">
              <option value="all">All Active Drivers</option>
              <option value="plan">Specific Plan</option>
              <option value="user">Specific User ID</option>
            </select>
            <label class="field-lbl">Target Value (Plan name or User ID if applicable)</label>
            <input type="text" id="push-target-val" placeholder="e.g. vip / trial / free or user id" />
            <label class="field-lbl">Notification Title</label>
            <input type="text" id="push-title" required placeholder="New Update Available!" />
            <label class="field-lbl">Message Body</label>
            <textarea id="push-body" required placeholder="Write notification message for drivers..."></textarea>
            <button type="submit" class="btn btn-orange" style="width:100%;margin-top:14px;">🚀 Send Push Notification</button>
          </form>

          <div class="card">
            <h3 style="margin-top:0;">Notification History</h3>
            ${
              state.notifications.length === 0
                ? '<div style="color:var(--muted);">No notifications sent yet.</div>'
                : state.notifications
                    .map(
                      (n) => `<div style="padding:10px 0;border-bottom:1px solid var(--border);">
                        <div style="display:flex;justify-content:space-between;">
                          <strong>${esc(n.title)}</strong>
                          <span class="pill ok">Sent: ${n.sent_count}</span>
                        </div>
                        <div style="font-size:12.5px;color:#cbd5e1;margin:4px 0;">${esc(n.body)}</div>
                        <div style="font-size:11px;color:var(--muted);">Target: ${esc(n.target_type)} ${esc(n.target_value)} • ${new Date(n.created_at).toLocaleString()}</div>
                      </div>`
                    )
                    .join('')
            }
          </div>
        </div>
      `;

      document.getElementById('push-form').onsubmit = async (e) => {
        e.preventDefault();
        const res = await api('/api/admin/notifications/send', {
          method: 'POST',
          body: JSON.stringify({
            targetType: document.getElementById('push-target-type').value,
            targetValue: document.getElementById('push-target-val').value,
            title: document.getElementById('push-title').value,
            body: document.getElementById('push-body').value,
          }),
        });
        showToast(`Notification recorded! FCM delivered: ${res.pushResult?.sentCount || 0}`);
        loadAll();
      };
    } else if (state.section === 'orders') {
      titleEl.textContent = 'Live Auto-Accepted Order Feed';
      body.innerHTML = `
        <div class="card" style="overflow-x:auto;">
          <table>
            <thead>
              <tr><th>Time</th><th>Driver</th><th>Platform</th><th>Fare</th><th>Pickup</th><th>Log</th></tr>
            </thead>
            <tbody>
              ${
                state.orders.length === 0
                  ? '<tr><td colspan="6" style="color:var(--muted);text-align:center;">No orders synced yet</td></tr>'
                  : state.orders
                      .map(
                        (o) => `<tr>
                          <td style="font-size:11.5px;">${new Date(o.created_at).toLocaleString()}</td>
                          <td>${esc(o.display_name || o.email || 'Driver')}</td>
                          <td><strong style="text-transform:uppercase;">${esc(o.platform)}</strong></td>
                          <td>${o.fare != null ? `₹${o.fare}` : '-'}</td>
                          <td>${o.pickup_km != null ? `${o.pickup_km}km` : '-'}</td>
                          <td style="font-size:11.5px;color:#cbd5e1;">${esc(o.log_text)}</td>
                        </tr>`
                      )
                      .join('')
              }
            </tbody>
          </table>
        </div>
      `;
    }
  }

  if (state.token) {
    document.getElementById('login-view').classList.add('hidden');
    document.getElementById('dashboard-view').classList.remove('hidden');
    loadAll();
  }
})();
