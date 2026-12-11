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
    payments: [],
    paymentStats: {},
    paymentsFilter: 'all',
    plans: [],
    planSubscriberCounts: {},
    ekqrConfigured: false,
    keys: [],
    referrals: { topReferrers: [], recentReferrals: [], settings: {} },
    tickets: [],
    ticketFilter: 'all',
    cities: [],
    adminAlerts: [],
    coupons: [],
    reminderStatus: {},
    adminUnread: 0,
    lastAlertId: 0,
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
      const [ov, usr, cfg, rls, ntf, ord, pay, pln, kys, rfs, tkt, cts, alt, cpn, rem] = await Promise.all([
        api('/api/admin/overview'),
        api('/api/admin/users'),
        api('/api/admin/config'),
        api('/api/admin/rules'),
        api('/api/admin/notifications'),
        api('/api/admin/orders'),
        api('/api/payment/admin/payments').catch(() => ({ payments: [], stats: {} })),
        api('/api/payment/admin/plans').catch(() => ({ plans: [], subscriberCounts: {}, ekqrConfigured: false })),
        api('/api/admin/keys').catch(() => ({ keys: [] })),
        api('/api/admin/referrals').catch(() => ({ topReferrers: [], recentReferrals: [], settings: {} })),
        api('/api/admin/tickets').catch(() => ({ tickets: [] })),
        api('/api/admin/cities').catch(() => ({ cities: [] })),
        api('/api/admin/admin-notifications').catch(() => ({ notifications: [], unreadCount: 0 })),
        api('/api/admin/coupons').catch(() => ({ coupons: [] })),
        api('/api/admin/reminders/status').catch(() => ({ dueCount: 0, status: {} })),
      ]);
      state.overview = ov;
      state.users = usr.users || [];
      state.config = cfg.remoteConfig;
      try {
        let targetCode = 42;
        let targetName = '1.4.29';
        try {
          const relRes = await fetch(
            'https://api.github.com/repos/zu-techT/Allin1/releases/tags/latest',
            { cache: 'no-store' }
          );
          if (relRes.ok) {
            const relJson = await relRes.json();
            const relTitle = `${relJson?.name || ''} ${relJson?.body || ''}`;
            const m = relTitle.match(/v?([0-9]+\.[0-9]+\.[0-9]+)\+(\d+)/);
            if (m) {
              const parsedCode = Number(m[2]);
              if (parsedCode > targetCode) {
                targetCode = parsedCode;
                targetName = m[1];
              }
            }
          }
        } catch (_) {}
        const curCode = Number(state.config?.latest_app_version_code || 1);
        if (state.config && curCode < targetCode) {
          const updated = await api('/api/admin/config', {
            method: 'PUT',
            body: JSON.stringify({
              latest_app_version_code: targetCode,
              latest_app_version_name: targetName,
              apk_download_url:
                state.config.apk_download_url ||
                'https://github.com/zu-techT/Allin1/releases/download/latest/RIDOVEXA-release.apk',
            }),
          });
          if (updated?.remoteConfig) {
            state.config = updated.remoteConfig;
          } else {
            state.config.latest_app_version_code = targetCode;
            state.config.latest_app_version_name = targetName;
          }
          showToast(`OTA auto-synced to v${targetName} (Build ${targetCode})`);
        }
      } catch (_) {}
      state.rules = rls.platformRules || [];
      state.notifications = ntf.notifications || [];
      state.orders = ord.orders || [];
      state.payments = pay.payments || [];
      state.paymentStats = pay.stats || {};
      state.plans = pln.plans || [];
      state.planSubscriberCounts = pln.subscriberCounts || {};
      state.ekqrConfigured = Boolean(pln.ekqrConfigured);
      state.eaglePayConfigured = Boolean(pln.eaglePayConfigured);
      state.activeGateway = pln.activeGateway || state.config?.payment_gateway || 'eaglepay';
      state.keys = kys.keys || [];
      state.referrals = rfs || { topReferrers: [], recentReferrals: [], settings: {} };
      state.tickets = tkt.tickets || [];
      state.cities = cts.cities || [];
      state.adminAlerts = alt.notifications || [];
      state.coupons = cpn.coupons || [];
      state.reminderStatus = rem || { dueCount: 0, status: {} };
      state.adminUnread = Number(alt.unreadCount || 0);
      if (state.adminAlerts[0]?.id) {
        state.lastAlertId = Math.max(state.lastAlertId, Number(state.adminAlerts[0].id));
      }
      updateAlertsBadge();
      connectAdminEventStream();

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
          (u) =>
            !q ||
            (u.email || '').toLowerCase().includes(q) ||
            (u.display_name || '').toLowerCase().includes(q) ||
            (u.mobile || '').toLowerCase().includes(q) ||
            (u.city || '').toLowerCase().includes(q) ||
            (u.referral_code || '').toLowerCase().includes(q)
        );
        document.getElementById('users-tbody').innerHTML =
          filtered.length === 0
            ? '<tr><td colspan="6" style="color:var(--muted);text-align:center;">No drivers found</td></tr>'
            : filtered
                .map((u) => {
                  const pStat = u.photo_status || 'none';
                  const pCls = pStat === 'approved' ? 'ok' : pStat === 'rejected' ? 'err' : 'warn';
                  const platformList =
                    Array.isArray(state.rules) && state.rules.length > 0
                      ? state.rules
                      : [
                          { key_name: 'porter', display_name: 'Porter', globally_enabled: true },
                          { key_name: 'rapido', display_name: 'Rapido', globally_enabled: true },
                          { key_name: 'ola', display_name: 'Ola', globally_enabled: true },
                          { key_name: 'uber', display_name: 'Uber', globally_enabled: true },
                        ];
                  const disabledSet = new Set(
                    (Array.isArray(u.disabled_apps) ? u.disabled_apps : []).map((k) =>
                      String(k || '').trim().toLowerCase()
                    )
                  );
                  const appToggleHtml = platformList
                    .map((r) => {
                      const k = String(r.key_name || '').trim().toLowerCase();
                      const globalOff = r.globally_enabled === false;
                      const driverOn = !disabledSet.has(k);
                      const cls = !driverOn ? 'is-off' : globalOff ? 'global-off' : 'is-on';
                      const stateLabel = !driverOn ? 'OFF' : globalOff ? 'Global OFF' : 'ON';
                      const tip = globalOff
                        ? `${r.display_name || k} is globally OFF in Rules tab (click to toggle driver override)`
                        : driverOn
                        ? `Click to turn OFF ${r.display_name || k} only for this driver`
                        : `Click to turn ON ${r.display_name || k} for this driver`;
                      return `<button type="button" class="app-access-pill ${cls}" data-driver-app-user="${u.id}" data-driver-app-key="${esc(k)}" data-driver-app-on="${driverOn ? '1' : '0'}" title="${esc(tip)}">
                        <span class="dot"></span>
                        <span>${esc(r.display_name || k)}</span>
                        <span class="state">${stateLabel}</span>
                      </button>`;
                    })
                    .join('');
                  return `<tr>
                    <td>
                      <div style="display:flex;gap:10px;align-items:center;">
                        ${
                          u.photo_url
                            ? `<a href="${esc(u.photo_url)}" target="_blank" title="Open full photo"><img src="${esc(u.photo_url)}" style="width:42px;height:42px;border-radius:50%;object-fit:cover;border:2px solid var(--orange);" /></a>`
                            : `<div style="width:42px;height:42px;border-radius:50%;background:var(--surface-2);display:flex;align-items:center;justify-content:center;font-weight:900;">${esc((u.display_name || 'D')[0].toUpperCase())}</div>`
                        }
                        <div>
                          <div style="font-weight:800;">${esc(u.display_name || 'Driver')}</div>
                          <div style="font-size:11.5px;color:var(--muted);">${esc(u.email)}</div>
                          <div style="font-size:11px;color:#93c5fd;">
                            ${u.mobile ? `📱 ${esc(u.mobile)}` : 'No mobile'} • 📍 ${esc(u.city || 'No city')} ${u.referral_code ? `• Ref: <code>${esc(u.referral_code)}</code> (${u.referral_count || 0})` : ''}
                          </div>
                          ${
                            u.bound_device_name || u.device_brand || u.battery_ok !== null
                              ? `<div style="font-size:10.5px;color:var(--muted);margin-top:2px;">
                                   ${u.bound_device_name ? `🔐 ${esc(u.bound_device_name)}${u.device_switches_count ? ` (${u.device_switches_count} sw)` : ''}` : ''}
                                   ${u.battery_ok === true ? ' • <span style="color:#22c55e;">🔋OK</span>' : u.battery_ok === false ? ' • <span style="color:#f59e0b;">🔋Restricted</span>' : ''}
                                   ${u.device_lock_exempt ? ' • <span style="color:#22c55e;">Multi-Device OK</span>' : ''}
                                 </div>`
                              : ''
                          }
                        </div>
                      </div>
                    </td>
                    <td>
                      <div>${esc(u.vehicle_id)} • <span class="pill ${pCls}">Photo: ${esc(pStat)}</span>${u.photo_liveness_verified ? ` <span class="pill ok">🛡️ ${esc(u.photo_liveness_method === 'oval' ? 'Live Oval' : 'Live Blink')}</span>` : ''}</div>
                      <div style="font-size:11px;color:var(--muted);margin-top:4px;">Selected: ${esc(u.selected_apps)}</div>
                      <div style="font-size:10.5px;color:var(--muted);margin-top:6px;font-weight:700;">App Access (This Driver):</div>
                      <div class="app-access-grid">${appToggleHtml}</div>
                    </td>
                    <td>
                      <button type="button" class="btn btn-sm btn-dark" data-view-orders="${u.id}" data-name="${esc(u.display_name || u.email || 'Driver')}">
                        📦 ${u.total_accepted || 0} ↗
                      </button>
                    </td>
                    <td>
                      <select data-plan-user="${u.id}" style="width:125px;padding:6px;">
                        <option value="free" ${u.plan === 'free' ? 'selected' : ''}>No Plan (Locked)</option>
                        <option value="trial" ${u.plan === 'trial' ? 'selected' : ''}>Trial (30d)</option>
                        <option value="vip" ${u.plan === 'vip' ? 'selected' : ''}>VIP (90d)</option>
                      </select>
                      <div style="font-size:10.8px;margin-top:5px;line-height:1.4;">
                        ${
                          u.plan === 'free'
                            ? '<span style="color:var(--muted);">No active plan (Locked)</span>'
                            : `${
                                u.active_key_code
                                  ? `<div style="color:#fb923c;font-weight:700;">🔑 ${esc(u.active_key_code)}</div>`
                                  : u.plan_source
                                  ? `<div style="color:#93c5fd;font-weight:700;">📌 ${esc(u.plan_source)}</div>`
                                  : ''
                              }${
                                u.plan_expires_at
                                  ? `<div style="color:#cbd5e1;">Exp: ${new Date(u.plan_expires_at).toLocaleString([], { day: '2-digit', month: 'short', hour: '2-digit', minute: '2-digit' })}</div><div class="live-exp" data-exp="${esc(u.plan_expires_at)}" style="color:#22c55e;font-weight:800;font-variant-numeric:tabular-nums;"></div>`
                                  : '<span style="color:#22c55e;">Unlimited (No expiry)</span>'
                              }`
                        }
                      </div>
                    </td>
                    <td>
                      <span class="pill ${u.status === 'active' ? 'ok' : 'warn'}">${esc(u.status)}</span>
                    </td>
                    <td>
                      <div style="display:flex;gap:5px;flex-wrap:wrap;">
                        <button class="btn btn-sm btn-green" data-approve-photo="${u.id}">📷 Approve</button>
                        <button class="btn btn-sm btn-red" data-reject-photo="${u.id}">⚠️ Real Photo</button>
                        <button class="btn btn-sm btn-dark" data-delta-days="${u.id}">⏱ ±Days</button>
                        ${
                          u.plan !== 'free'
                            ? `<button class="btn btn-sm btn-red" data-expire-plan="${u.id}">⛔ Expire</button>`
                            : ''
                        }
                        <button class="btn btn-sm ${u.status === 'active' ? 'btn-red' : 'btn-green'}" data-toggle-block="${u.id}" data-cur="${u.status}">
                          ${u.status === 'active' ? 'Block' : 'Unblock'}
                        </button>
                        ${
                          u.has_fcm
                            ? `<button class="btn btn-sm btn-dark" data-quick-push="${u.id}" data-name="${esc(u.display_name || u.email)}">🔔 Push</button>`
                            : ''
                        }
                        ${
                          u.bound_device_id
                            ? `<button class="btn btn-sm btn-dark" data-reset-dev="${u.id}">📱 Reset Dev</button>`
                            : ''
                        }
                        <button class="btn btn-sm btn-dark" data-toggle-exempt="${u.id}" data-cur="${u.device_lock_exempt ? '1' : '0'}">
                          ${u.device_lock_exempt ? '🔒 Lock 1-Dev' : '🔓 Multi-Dev'}
                        </button>
                        <button class="btn btn-sm btn-orange" data-grant-user="${esc(u.id)}">🎁 Grant</button>
                      </div>
                    </td>
                  </tr>`;
                })
                .join('');

        document.querySelectorAll('[data-view-orders]').forEach((btn) => {
          btn.onclick = () => openDriverOrdersModal(btn.dataset.viewOrders, btn.dataset.name);
        });

        document.querySelectorAll('[data-plan-user]').forEach((sel) => {
          sel.onchange = async () => {
            const plan = sel.value;
            const days = plan === 'trial' ? 30 : plan === 'vip' ? 90 : 0;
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

        document.querySelectorAll('[data-grant-user]').forEach((btn) => {
          btn.onclick = () => openGrantModal(btn.dataset.grantUser);
        });

        document.querySelectorAll('[data-approve-photo]').forEach((btn) => {
          btn.onclick = async () => {
            await api(`/api/admin/users/${btn.dataset.approvePhoto}`, {
              method: 'PATCH',
              body: JSON.stringify({ photoStatus: 'approved' }),
            });
            showToast('Human selfie approved!');
            loadAll();
          };
        });

        document.querySelectorAll('[data-reject-photo]').forEach((btn) => {
          btn.onclick = async () => {
            const reason = prompt(
              'Reason / Message for driver (account will stay locked until real human photo is uploaded):',
              'Please upload a real human selfie photo to unlock your account.'
            );
            if (reason === null) return;
            await api(`/api/admin/users/${btn.dataset.rejectPhoto}`, {
              method: 'PATCH',
              body: JSON.stringify({ photoStatus: 'rejected', photoRejectReason: reason }),
            });
            showToast('User locked until real human photo uploaded!');
            loadAll();
          };
        });

        document.querySelectorAll('[data-delta-days]').forEach((btn) => {
          btn.onclick = async () => {
            const val = prompt('Adjust validity days (+7 to add 7 days, -5 to reduce 5 days):', '7');
            if (!val) return;
            const delta = Number(val);
            if (!Number.isFinite(delta) || delta === 0) return showToast('Enter non-zero days');
            await api(`/api/admin/users/${btn.dataset.deltaDays}`, {
              method: 'PATCH',
              body: JSON.stringify({ planExpiresDeltaDays: delta }),
            });
            showToast(`Validity adjusted by ${delta > 0 ? '+' : ''}${delta} days!`);
            loadAll();
          };
        });

        document.querySelectorAll('[data-expire-plan]').forEach((btn) => {
          btn.onclick = async () => {
            if (!confirm('Expire/Revoke this driver’s active plan immediately?')) return;
            await api(`/api/admin/users/${btn.dataset.expirePlan}`, {
              method: 'PATCH',
              body: JSON.stringify({ plan: 'free' }),
            });
            showToast('Driver plan expired/revoked! Services locked.');
            loadAll();
          };
        });

        document.querySelectorAll('[data-reset-dev]').forEach((btn) => {
          btn.onclick = async () => {
            await api(`/api/admin/users/${btn.dataset.resetDev}/reset-device`, { method: 'POST' });
            showToast('Device binding cleared for next login!');
            loadAll();
          };
        });

        document.querySelectorAll('[data-toggle-exempt]').forEach((btn) => {
          btn.onclick = async () => {
            const nextExempt = btn.dataset.cur !== '1';
            await api(`/api/admin/users/${btn.dataset.toggleExempt}/device-exempt`, {
              method: 'POST',
              body: JSON.stringify({ exempt: nextExempt }),
            });
            showToast(nextExempt ? 'Multi-device unlocked for driver' : 'Single-device lock enforced');
            loadAll();
          };
        });

        document.querySelectorAll('[data-driver-app-user]').forEach((btn) => {
          btn.onclick = async () => {
            const uid = btn.dataset.driverAppUser;
            const appKey = btn.dataset.driverAppKey;
            const nextOn = btn.dataset.driverAppOn !== '1';
            btn.disabled = true;
            try {
              await api(`/api/admin/users/${uid}`, {
                method: 'PATCH',
                body: JSON.stringify({ appAccess: { [appKey]: nextOn } }),
              });
              showToast(`${appKey.toUpperCase()} turned ${nextOn ? 'ON' : 'OFF'} for driver #${uid}`);
              loadAll();
            } catch (err) {
              btn.disabled = false;
              showToast(err?.message || 'Failed to update app access');
            }
          };
        });
        updateAdminLiveCountdowns();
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
            <div class="toggle-row"><span>Require Active Plan (Unlimited Plan Mode)</span><input type="checkbox" id="cfg-req-sub" ${c.require_subscription ? 'checked' : ''} /></div>
            <label class="field-lbl">New User Free Trial Days (0 = Off, auto-grants Trial on signup)</label>
            <input type="number" min="0" id="cfg-trial-days" value="${c.new_user_trial_days ?? 0}" />
            <hr style="border-color:var(--border);margin:12px 0;" />
            <div style="font-weight:800;font-size:13px;margin-bottom:6px;">Security &amp; UX Feature Toggles</div>
            <div class="toggle-row"><span>Floating Control HUD Bar (App Overlay)</span><input type="checkbox" id="cfg-hud-on" ${c.floating_hud_enabled !== false ? 'checked' : ''} /></div>
            <div class="toggle-row"><span>OEM Battery &amp; Autostart Guide</span><input type="checkbox" id="cfg-oem-on" ${c.oem_guide_enabled !== false ? 'checked' : ''} /></div>
            <div class="toggle-row"><span>Oval Live Face Verification (ML Kit)</span><input type="checkbox" id="cfg-face-live" ${c.face_liveness_enabled !== false ? 'checked' : ''} /></div>
            <div class="toggle-row"><span>Require Eye Blink Anti-Spoof</span><input type="checkbox" id="cfg-face-blink" ${c.face_liveness_blink_required !== false ? 'checked' : ''} /></div>
            <div class="toggle-row"><span>Auto-Approve Verified Live Face</span><input type="checkbox" id="cfg-face-auto" ${c.face_liveness_auto_approve !== false ? 'checked' : ''} /></div>
            <div class="toggle-row"><span>Single-Device Anti-Piracy Lock</span><input type="checkbox" id="cfg-dev-lock-on" ${c.single_device_lock_enabled !== false ? 'checked' : ''} /></div>
            <label class="field-lbl">Single-Device Mode</label>
            <select id="cfg-dev-lock-mode">
              <option value="kick_previous" ${(c.single_device_mode || 'kick_previous') === 'kick_previous' ? 'selected' : ''}>Kick Previous Device Out (Recommended)</option>
              <option value="strict" ${c.single_device_mode === 'strict' ? 'selected' : ''}>Strict Block New Phone Login</option>
            </select>
            <hr style="border-color:var(--border);margin:12px 0;" />
            <div style="font-weight:800;font-size:13px;margin-bottom:6px;">Admin App OTA &amp; Force Update</div>
            <div class="grid-2" style="gap:10px;">
              <div>
                <label class="field-lbl">Admin Min Code</label>
                <input type="number" id="cfg-adm-min" value="${c.min_admin_version_code || 1}" />
              </div>
              <div>
                <label class="field-lbl">Admin Latest Code</label>
                <input type="number" id="cfg-adm-lat" value="${c.latest_admin_version_code || 1}" />
              </div>
            </div>
            <label class="field-lbl">Admin Latest Version Name</label>
            <input type="text" id="cfg-adm-name" value="${esc(c.latest_admin_version_name || '1.0.0')}" />
            <label class="field-lbl">Admin APK Download URL</label>
            <input type="url" id="cfg-adm-url" value="${esc(c.admin_apk_download_url || '')}" />
            <div class="toggle-row"><span>Force Update Admin App</span><input type="checkbox" id="cfg-adm-force" ${c.admin_force_update ? 'checked' : ''} /></div>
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
            new_user_trial_days: Number(document.getElementById('cfg-trial-days').value || 0),
            floating_hud_enabled: document.getElementById('cfg-hud-on').checked,
            oem_guide_enabled: document.getElementById('cfg-oem-on').checked,
            face_liveness_enabled: document.getElementById('cfg-face-live').checked,
            face_liveness_blink_required: document.getElementById('cfg-face-blink').checked,
            face_liveness_auto_approve: document.getElementById('cfg-face-auto').checked,
            single_device_lock_enabled: document.getElementById('cfg-dev-lock-on').checked,
            single_device_mode: document.getElementById('cfg-dev-lock-mode').value,
            min_admin_version_code: Number(document.getElementById('cfg-adm-min').value || 1),
            latest_admin_version_code: Number(document.getElementById('cfg-adm-lat').value || 1),
            latest_admin_version_name: document.getElementById('cfg-adm-name').value.trim(),
            admin_apk_download_url: document.getElementById('cfg-adm-url').value.trim(),
            admin_force_update: document.getElementById('cfg-adm-force').checked,
          }),
        });
        showToast('Live config updated for all apps!');
        loadAll();
      };
    } else if (state.section === 'rules') {
      titleEl.textContent = 'Dynamic Driver App Rules (Remote Sync)';
      body.innerHTML = `
      <div class="card" style="margin-bottom:16px;">
        <h3 style="margin-top:0;">👁 Show / Hide Platforms in User App</h3>
        <div style="font-size:12px;color:var(--muted);margin-bottom:10px;">Toggle any app OFF to completely hide it from the RIDOVEXA User App (Direct Open, Tabs & Setup).</div>
        <div class="grid-4">
          ${state.rules
            .map(
              (r) => `<label class="toggle-row" style="margin-top:0;cursor:pointer;">
                <span style="font-weight:800;">${esc(r.display_name)}</span>
                <input type="checkbox" data-quick-vis="${esc(r.key_name)}" ${r.globally_enabled ? 'checked' : ''} />
              </label>`
            )
            .join('')}
        </div>
      </div>
      <div class="grid-2">
        ${state.rules
          .map(
            (r) => `<form class="card" data-rule-form="${esc(r.key_name)}">
              <div style="display:flex;justify-content:space-between;align-items:center;">
                <h3 style="margin:0;">${esc(r.display_name)}</h3>
                <label style="font-size:12px;font-weight:700;"><input type="checkbox" name="globally_enabled" ${r.globally_enabled ? 'checked' : ''} /> Show in App</label>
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

      document.querySelectorAll('[data-quick-vis]').forEach((cb) => {
        cb.onchange = async () => {
          const key = cb.dataset.quickVis;
          await api(`/api/admin/rules/${key}`, {
            method: 'PUT',
            body: JSON.stringify({ globally_enabled: cb.checked }),
          });
          showToast(`${key.toUpperCase()} is now ${cb.checked ? 'VISIBLE' : 'HIDDEN'} in User App!`);
          loadAll();
        };
      });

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
      titleEl.textContent = 'Notification Management & Push Studio';
      const as = (state.config && state.config.admin_alert_settings) || {};
      const chk = (k, def = true) => (as[k] === undefined ? def : Boolean(as[k])) ? 'checked' : '';
      body.innerHTML = `
        <form class="card" id="admin-alert-settings-form" style="margin-bottom:16px;">
          <h3 style="margin-top:0;">🔔 Admin Real-Time Push Management (On / Off Controls)</h3>
          <div style="font-size:12px;color:var(--muted);margin-bottom:12px;">
            Turn ON/OFF which driver events trigger instant push notifications to Admin App &amp; Web Admin.
          </div>
          <div class="grid-2" style="gap:10px;">
            <div class="toggle-row" style="margin-top:0;">
              <span>👤 New User Joined Alerts</span>
              <input type="checkbox" id="al-new-user" ${chk('new_user', true)} />
            </div>
            <div class="toggle-row" style="margin-top:0;">
              <span>💳 New Plan Buy / Key Redeem</span>
              <input type="checkbox" id="al-plan-buy" ${chk('new_plan_buy', true)} />
            </div>
            <div class="toggle-row" style="margin-top:0;">
              <span>💬 Support Ticket &amp; Reply Alerts</span>
              <input type="checkbox" id="al-ticket" ${chk('support_ticket', true)} />
            </div>
            <div class="toggle-row" style="margin-top:0;">
              <span>📷 Selfie / Photo Upload Alerts</span>
              <input type="checkbox" id="al-photo" ${chk('photo_upload', true)} />
            </div>
            <div class="toggle-row" style="margin-top:0;">
              <span>🚕 Real-Time Order Accepted Alerts</span>
              <input type="checkbox" id="al-order" ${chk('order_accepted', true)} />
            </div>
            <div class="toggle-row" style="margin-top:0;">
              <span>⚠️ Payment Failed / Attempt Alerts</span>
              <input type="checkbox" id="al-pay-fail" ${chk('payment_attempt', false)} />
            </div>
            <div class="toggle-row" style="margin-top:0;">
              <span>📱 Single-Device Switch / Lock Alerts</span>
              <input type="checkbox" id="al-dev-mismatch" ${chk('device_mismatch', true)} />
            </div>
          </div>
          <button type="submit" class="btn btn-orange" style="margin-top:12px;">💾 Save Admin Notification Rules</button>
        </form>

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
            <label class="field-lbl">Tap Action (What opens when driver taps)</label>
            <select id="push-action-type">
              <option value="none">Info Only (No redirect)</option>
              <option value="open_plans">Open Plans &amp; Buy Screen</option>
              <option value="open_ticket">Open Help &amp; Support Tickets</option>
              <option value="open_profile">Open Driver Profile</option>
              <option value="app_update">Open App Update Dialog</option>
              <option value="open_url">Open External Link (URL)</option>
            </select>
            <div id="push-url-wrap" class="hidden">
              <label class="field-lbl">External URL</label>
              <input type="url" id="push-action-url" placeholder="https://..." />
            </div>
            <button type="submit" class="btn btn-orange" style="width:100%;margin-top:14px;">🚀 Send Actionable Notification</button>
          </form>

          <div class="card">
            <h3 style="margin-top:0;">Notification History</h3>
            ${
              state.notifications.length === 0
                ? '<div style="color:var(--muted);">No notifications sent yet.</div>'
                : state.notifications
                    .map(
                      (n) => `<div style="padding:10px 0;border-bottom:1px solid var(--border);">
                        <div style="display:flex;justify-content:space-between;gap:8px;flex-wrap:wrap;">
                          <strong>${esc(n.title)}</strong>
                          <div style="display:flex;gap:6px;">
                            ${n.action_type && n.action_type !== 'none' ? `<span class="pill info">${esc(n.action_type)}</span>` : ''}
                            <span class="pill ok">Sent: ${n.sent_count}</span>
                          </div>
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

      document.getElementById('admin-alert-settings-form').onsubmit = async (e) => {
        e.preventDefault();
        try {
          await api('/api/admin/config', {
            method: 'PUT',
            body: JSON.stringify({
              admin_alert_settings: {
                new_user: document.getElementById('al-new-user').checked,
                new_plan_buy: document.getElementById('al-plan-buy').checked,
                support_ticket: document.getElementById('al-ticket').checked,
                photo_upload: document.getElementById('al-photo').checked,
                order_accepted: document.getElementById('al-order').checked,
                payment_attempt: document.getElementById('al-pay-fail').checked,
                device_mismatch: document.getElementById('al-dev-mismatch').checked,
              },
            }),
          });
          showToast('Admin notification rules saved!');
          loadAll();
        } catch (err) {
          showToast(err.message);
        }
      };

      document.getElementById('push-action-type').onchange = (e) => {
        document.getElementById('push-url-wrap').classList.toggle('hidden', e.target.value !== 'open_url');
      };

      document.getElementById('push-form').onsubmit = async (e) => {
        e.preventDefault();
        const res = await api('/api/admin/notifications/send', {
          method: 'POST',
          body: JSON.stringify({
            targetType: document.getElementById('push-target-type').value,
            targetValue: document.getElementById('push-target-val').value,
            title: document.getElementById('push-title').value,
            body: document.getElementById('push-body').value,
            actionType: document.getElementById('push-action-type').value,
            actionUrl: document.getElementById('push-action-url')?.value.trim() || '',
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
              <tr><th>Time</th><th>Driver</th><th>Platform</th><th>Fare</th><th>Pickup Address</th><th>Drop Address</th></tr>
            </thead>
            <tbody>
              ${
                state.orders.length === 0
                  ? '<tr><td colspan="6" style="color:var(--muted);text-align:center;">No orders synced yet</td></tr>'
                  : state.orders
                      .map(
                        (o) => `<tr>
                          <td style="font-size:11.5px;">${new Date(o.accepted_at || o.created_at).toLocaleString()}</td>
                          <td>${esc(o.display_name || o.email || 'Driver')}</td>
                          <td><strong style="text-transform:uppercase;">${esc(o.platform)}</strong>${o.sub_type ? `<div style="font-size:10.5px;color:var(--muted);">${esc(o.sub_type)}</div>` : ''}</td>
                          <td><strong>${o.fare != null ? `₹${o.fare}` : 'Any'}</strong></td>
                          <td style="font-size:11.5px;max-width:220px;">${esc(o.pickup_address || '-')} ${o.pickup_km != null ? `<span class="pill info">${o.pickup_km}km</span>` : ''}</td>
                          <td style="font-size:11.5px;max-width:220px;">${esc(o.drop_address || o.log_text || '-')} ${o.drop_km != null ? `<span class="pill ok">${o.drop_km}km</span>` : ''}</td>
                        </tr>`
                      )
                      .join('')
              }
            </tbody>
          </table>
        </div>
      `;
    } else if (state.section === 'plans') {
      titleEl.textContent = 'Plan & Subscription Management';
      const c = state.config || {};
      const counts = state.planSubscriberCounts || {};
      const activeCount = state.plans.filter(p => p.is_active).length;
      const activeGw = c.payment_gateway || state.activeGateway || 'eaglepay';
      const ekqrWebhookUrl = `${API_BASE || window.location.origin}/api/payment/callback`;
      const epWebhookUrl = `${API_BASE || window.location.origin}/api/payment/eaglepay/callback`;

      body.innerHTML = `
        <div class="grid-4">
          <div class="card">
            <div class="kpi-lbl">Active Plans</div>
            <div class="kpi-val" style="color:var(--orange);">${activeCount} / ${state.plans.length}</div>
          </div>
          <div class="card">
            <div class="kpi-lbl">VIP / Trial Drivers</div>
            <div class="kpi-val" style="color:#86efac;">${counts.vip || 0} / ${counts.trial || 0}</div>
          </div>
          <div class="card">
            <div class="kpi-lbl">Eagle Pay Gateway</div>
            <div class="kpi-val" style="font-size:17px;color:${state.eaglePayConfigured ? '#86efac' : '#fca5a5'};">
              ${state.eaglePayConfigured ? 'Connected ✓' : 'Key Missing'}
            </div>
          </div>
          <div class="card">
            <div class="kpi-lbl">EkQR UPI Gateway</div>
            <div class="kpi-val" style="font-size:17px;color:${state.ekqrConfigured ? '#86efac' : '#fca5a5'};">
              ${state.ekqrConfigured ? 'Connected ✓' : 'Key Missing'}
            </div>
          </div>
        </div>

        <div class="grid-2" style="margin-bottom:16px;">
          <form id="plan-gate-form" class="card">
            <h3 style="margin-top:0;">Active Gateway & Paywall Gate</h3>
            <label class="field-lbl">Active Payment Gateway (Used by User App)</label>
            <select id="pm-gateway">
              <option value="eaglepay" ${activeGw === 'eaglepay' ? 'selected' : ''}>🦅 Eagle Pay (Brand: RIDOVEXA)</option>
              <option value="ekqr" ${activeGw === 'ekqr' ? 'selected' : ''}>⚡ EkQR UPI (Direct Paytm QR)</option>
            </select>
            <div class="toggle-row">
              <span>Require Active Plan (Unlimited Orders Mode)</span>
              <input type="checkbox" id="pm-req-sub" ${c.require_subscription ? 'checked' : ''} />
            </div>
            <label class="field-lbl">New User Free Trial Days (0 = No free trial for new drivers)</label>
            <input type="number" id="pm-trial-days" min="0" value="${c.new_user_trial_days ?? 0}" />
            <button type="submit" class="btn btn-orange" style="margin-top:14px;width:100%;">💾 Save Gateway & Gate Live</button>
          </form>

          <div class="card">
            <h3 style="margin-top:0;">Gateway Webhooks & Quick Actions</h3>
            <label class="field-lbl">Eagle Pay Webhook URL (auto-sent in payin)</label>
            <div style="display:flex;gap:8px;align-items:center;">
              <input type="text" value="${esc(epWebhookUrl)}" readonly />
              <button type="button" class="btn btn-dark btn-sm" id="btn-copy-ep-webhook" style="white-space:nowrap;">📋 Copy</button>
            </div>
            <label class="field-lbl">EkQR Webhook URL (paste into portal.ekqr.in)</label>
            <div style="display:flex;gap:8px;align-items:center;">
              <input type="text" id="pm-webhook-url" value="${esc(ekqrWebhookUrl)}" readonly />
              <button type="button" class="btn btn-dark btn-sm" id="btn-copy-webhook" style="white-space:nowrap;">📋 Copy</button>
            </div>
            <div style="display:flex;gap:8px;flex-wrap:wrap;margin-top:14px;">
              <button type="button" class="btn btn-orange btn-sm" id="btn-new-plan">➕ Create New Plan</button>
              <button type="button" class="btn btn-dark btn-sm" id="btn-plans-grant">🎁 Grant Plan to User</button>
            </div>
          </div>
        </div>

        <div class="card">
          <div style="display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:10px;margin-bottom:14px;">
            <h3 style="margin:0;">App Subscription Plans (Shown Live in RIDOVEXA App)</h3>
            <button class="btn btn-orange btn-sm" id="btn-add-plan-top">➕ Add Plan</button>
          </div>
          <div class="plan-cards-grid">
            ${
              state.plans.length === 0
                ? '<div style="color:var(--muted);">No subscription plans configured yet.</div>'
                : state.plans.map(pl => {
                    const feats = Array.isArray(pl.features) ? pl.features : [];
                    return `<div class="plan-admin-card ${pl.grant_plan === 'vip' ? 'is-vip' : ''} ${pl.is_active ? '' : 'is-hidden'}">
                      <div style="display:flex;justify-content:space-between;align-items:flex-start;gap:8px;">
                        <div>
                          <div style="font-weight:900;font-size:16px;">${esc(pl.name)}</div>
                          <div style="font-size:11px;color:var(--muted);">code: <code>${esc(pl.code)}</code> • tier: <strong style="text-transform:uppercase;">${esc(pl.grant_plan)}</strong></div>
                        </div>
                        <div style="display:flex;flex-direction:column;align-items:flex-end;gap:4px;">
                          <span class="pill ${pl.is_active ? 'ok' : 'warn'}">${pl.is_active ? 'ACTIVE' : 'DEACTIVATED'}</span>
                          ${pl.badge ? `<span class="pill info">${esc(pl.badge)}</span>` : ''}
                        </div>
                      </div>
                      <div class="plan-price-row">
                        <span class="plan-price-big">₹${Number(pl.price_inr || 0).toLocaleString('en-IN')}</span>
                        <span style="color:var(--muted);font-size:13px;">/ ${pl.duration_days} days</span>
                      </div>
                      ${pl.description ? `<div style="font-size:12px;color:#cbd5e1;">${esc(pl.description)}</div>` : ''}
                      ${
                        feats.length > 0
                          ? `<ul class="plan-feat-list">${feats.map(f => `<li>${esc(f)}</li>`).join('')}</ul>`
                          : '<div style="flex:1;"></div>'
                      }
                      <div style="display:flex;gap:6px;flex-wrap:wrap;margin-top:6px;">
                        <button class="btn btn-sm btn-dark" data-edit-plan="${pl.id}">✏️ Edit</button>
                        <button class="btn btn-sm ${pl.is_active ? 'btn-red' : 'btn-green'}" data-toggle-plan="${pl.id}" data-active="${pl.is_active ? '1' : '0'}">
                          ${pl.is_active ? '⏸ Deactivate' : '▶️ Activate'}
                        </button>
                        <button class="btn btn-sm btn-red" data-del-plan="${pl.id}" data-name="${esc(pl.name)}">🗑</button>
                      </div>
                    </div>`;
                  }).join('')
            }
          </div>
        </div>
      `;

      document.getElementById('plan-gate-form').onsubmit = async (e) => {
        e.preventDefault();
        try {
          const gw = document.getElementById('pm-gateway').value;
          await api('/api/admin/config', {
            method: 'PUT',
            body: JSON.stringify({
              payment_gateway: gw,
              require_subscription: document.getElementById('pm-req-sub').checked,
              new_user_trial_days: Number(document.getElementById('pm-trial-days').value || 0),
            }),
          });
          showToast(`Active Gateway: ${gw.toUpperCase()} & gate settings saved!`);
          loadAll();
        } catch (err) {
          showToast(err.message);
        }
      };

      document.getElementById('btn-copy-webhook')?.addEventListener('click', () => {
        navigator.clipboard?.writeText(ekqrWebhookUrl);
        showToast('EkQR Webhook URL copied!');
      });

      document.getElementById('btn-copy-ep-webhook')?.addEventListener('click', () => {
        navigator.clipboard?.writeText(epWebhookUrl);
        showToast('Eagle Pay Webhook URL copied!');
      });

      document.getElementById('btn-new-plan')?.addEventListener('click', () => openPlanModal(null));
      document.getElementById('btn-add-plan-top')?.addEventListener('click', () => openPlanModal(null));
      document.getElementById('btn-plans-grant')?.addEventListener('click', () => openGrantModal(''));

      document.querySelectorAll('[data-edit-plan]').forEach((btn) => {
        btn.onclick = () => {
          const found = state.plans.find((x) => String(x.id) === String(btn.dataset.editPlan));
          if (found) openPlanModal(found);
        };
      });

      document.querySelectorAll('[data-toggle-plan]').forEach((btn) => {
        btn.onclick = async () => {
          try {
            const nextActive = btn.dataset.active !== '1';
            await api(`/api/payment/admin/plans/${btn.dataset.togglePlan}`, {
              method: 'PUT',
              body: JSON.stringify({ is_active: nextActive }),
            });
            showToast(nextActive ? 'Plan activated in app' : 'Plan hidden from app');
            loadAll();
          } catch (err) {
            showToast(err.message);
          }
        };
      });

      document.querySelectorAll('[data-del-plan]').forEach((btn) => {
        btn.onclick = async () => {
          if (!confirm(`Delete plan "${btn.dataset.name}"?`)) return;
          try {
            await api(`/api/payment/admin/plans/${btn.dataset.delPlan}`, { method: 'DELETE' });
            showToast('Plan deleted');
            loadAll();
          } catch (err) {
            showToast(err.message);
          }
        };
      });
    } else if (state.section === 'payments') {
      titleEl.textContent = 'Payments & Revenue';

      const all = state.payments;
      const st = state.paymentStats || {};
      const totalRevenue = st.total_revenue != null
        ? Number(st.total_revenue)
        : all.filter(p => p.status === 'success').reduce((s, p) => s + (Number(p.amount) || 0), 0);
      const countSuccess = st.total_success ?? all.filter(p => p.status === 'success').length;
      const countPending = st.total_pending ?? all.filter(p => p.status === 'pending').length;
      const countFailed  = st.total_failed  ?? all.filter(p => p.status === 'failed').length;

      const filtered = state.paymentsFilter === 'all' ? all : all.filter(p => p.status === state.paymentsFilter);

      const statusPill = (s) => {
        const cls = s === 'success' ? 'ok' : s === 'pending' ? 'warn' : s === 'admin_grant' ? 'info' : 'err';
        return `<span class="pill ${cls}">${esc(s)}</span>`;
      };

      body.innerHTML = `
        <div class="grid-4">
          <div class="card">
            <div class="kpi-lbl">Total Revenue (₹)</div>
            <div class="kpi-val" style="color:var(--orange);">₹${totalRevenue.toLocaleString('en-IN')}</div>
          </div>
          <div class="card">
            <div class="kpi-lbl">Successful Payments</div>
            <div class="kpi-val" style="color:#86efac;">${countSuccess}</div>
          </div>
          <div class="card">
            <div class="kpi-lbl">Pending</div>
            <div class="kpi-val" style="color:#fcd34d;">${countPending}</div>
          </div>
          <div class="card">
            <div class="kpi-lbl">Failed</div>
            <div class="kpi-val" style="color:#fca5a5;">${countFailed}</div>
          </div>
        </div>

        <div class="card">
          <div style="display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:10px;margin-bottom:14px;">
            <div class="filter-tabs">
              <button class="filter-tab ${state.paymentsFilter === 'all'         ? 'active' : ''}" data-pf="all">All</button>
              <button class="filter-tab ${state.paymentsFilter === 'success'     ? 'active' : ''}" data-pf="success">Success</button>
              <button class="filter-tab ${state.paymentsFilter === 'pending'     ? 'active' : ''}" data-pf="pending">Pending</button>
              <button class="filter-tab ${state.paymentsFilter === 'failed'      ? 'active' : ''}" data-pf="failed">Failed</button>
              <button class="filter-tab ${state.paymentsFilter === 'admin_grant' ? 'active' : ''}" data-pf="admin_grant">Admin Grants</button>
            </div>
            <button class="btn btn-orange btn-sm" id="btn-open-grant">🎁 Grant Plan</button>
          </div>
          <div style="overflow-x:auto;">
            <table>
              <thead>
                <tr>
                  <th>ID / Ref</th>
                  <th>User</th>
                  <th>Plan</th>
                  <th>Amount</th>
                  <th>Status</th>
                  <th>Date</th>
                  <th>Actions</th>
                </tr>
              </thead>
              <tbody id="payments-tbody">
                ${
                  filtered.length === 0
                    ? '<tr><td colspan="7" style="color:var(--muted);text-align:center;">No payment records found</td></tr>'
                    : filtered.map(p => `<tr>
                        <td>
                          <div style="font-weight:700;font-size:12px;">#${esc(p.id)}</div>
                          <div style="font-size:10.5px;color:var(--muted);">${esc(p.client_txn_id || '')}</div>
                          ${p.ekqr_txn_id ? `<div style="font-size:10.5px;color:#93c5fd;">UTR/Ref: ${esc(p.ekqr_txn_id)}</div>` : ''}
                        </td>
                        <td>
                          <div style="font-weight:700;">${esc(p.user_name || p.customer_name || p.user_id || '—')}</div>
                          <div style="font-size:11px;color:var(--muted);">${esc(p.user_email || p.customer_email || '')}</div>
                          ${p.note ? `<div style="font-size:10.5px;color:var(--muted);">${esc(p.note)}</div>` : ''}
                        </td>
                        <td>
                          <strong style="text-transform:uppercase;">${esc(p.plan_code || p.plan || '—')}</strong>
                          <div style="font-size:10.5px;color:var(--muted);">${p.plan_days || 0} days</div>
                        </td>
                        <td>${p.amount != null ? `₹${Number(p.amount).toLocaleString('en-IN')}` : '—'}</td>
                        <td>${statusPill(p.status)}</td>
                        <td style="font-size:11.5px;">${p.created_at ? new Date(p.created_at).toLocaleString() : '—'}</td>
                        <td>
                          <div style="display:flex;gap:6px;flex-wrap:wrap;">
                            ${
                              p.status === 'pending'
                                ? `<button class="btn btn-sm btn-dark" data-verify-payment="${esc(p.id)}">🔄 Verify</button>`
                                : ''
                            }
                            <button class="btn btn-sm btn-red" data-del-payment="${esc(p.id)}">🗑</button>
                          </div>
                        </td>
                      </tr>`).join('')
                }
              </tbody>
            </table>
          </div>
        </div>
      `;

      document.querySelectorAll('.filter-tab[data-pf]').forEach(btn => {
        btn.onclick = () => {
          state.paymentsFilter = btn.dataset.pf;
          renderSection();
        };
      });

      document.getElementById('btn-open-grant')?.addEventListener('click', () => openGrantModal(''));

      document.querySelectorAll('[data-verify-payment]').forEach(btn => {
        btn.onclick = async () => {
          try {
            const res = await api(`/api/payment/admin/payments/${btn.dataset.verifyPayment}/verify`, { method: 'POST' });
            showToast(`Status: ${(res.payment?.status || 'checked').toUpperCase()}`);
            loadAll();
          } catch (err) {
            showToast(err.message);
          }
        };
      });

      document.querySelectorAll('[data-del-payment]').forEach(btn => {
        btn.onclick = async () => {
          if (!confirm('Delete this payment record?')) return;
          try {
            await api(`/api/payment/admin/payments/${btn.dataset.delPayment}`, { method: 'DELETE' });
            showToast('Payment record deleted');
            loadAll();
          } catch (err) {
            showToast(err.message);
          }
        };
      });
    } else if (state.section === 'keys') {
      titleEl.textContent = 'Activation Keys (Key-Based Access)';
      const activeKeys = state.keys.filter(k => k.status === 'active' && k.used_count < k.max_uses).length;
      const redeemedCount = state.keys.reduce((s, k) => s + Number(k.used_count || 0), 0);

      body.innerHTML = `
        <div class="grid-4">
          <div class="card"><div class="kpi-lbl">Total Keys</div><div class="kpi-val">${state.keys.length}</div></div>
          <div class="card"><div class="kpi-lbl">Available Keys</div><div class="kpi-val" style="color:#86efac;">${activeKeys}</div></div>
          <div class="card"><div class="kpi-lbl">Total Redemptions</div><div class="kpi-val" style="color:var(--orange);">${redeemedCount}</div></div>
          <div class="card"><div class="kpi-lbl">Revoked Keys</div><div class="kpi-val" style="color:#fca5a5;">${state.keys.filter(k => k.status !== 'active').length}</div></div>
        </div>

        <form id="key-gen-form" class="card" style="margin-bottom:16px;">
          <h3 style="margin-top:0;">➕ Generate Activation Keys</h3>
          <div class="grid-4" style="gap:10px;">
            <div>
              <label class="field-lbl">Plan Tier</label>
              <select id="kg-plan">
                <option value="vip">VIP</option>
                <option value="trial">Trial</option>
              </select>
            </div>
            <div>
              <label class="field-lbl">Duration (Days)</label>
              <input type="number" id="kg-days" value="30" min="1" required />
            </div>
            <div>
              <label class="field-lbl">How Many Keys</label>
              <input type="number" id="kg-count" value="1" min="1" max="50" required />
            </div>
            <div>
              <label class="field-lbl">Max Uses per Key</label>
              <input type="number" id="kg-uses" value="1" min="1" required />
            </div>
          </div>
          <div class="grid-2" style="gap:10px;margin-top:4px;">
            <div>
              <label class="field-lbl">Custom Code (optional, only if 1 key)</label>
              <input type="text" id="kg-code" placeholder="Auto-generated e.g. RDX-A1B2-C3D4" />
            </div>
            <div>
              <label class="field-lbl">Note / Label</label>
              <input type="text" id="kg-note" placeholder="e.g. Reseller batch, Promo..." />
            </div>
          </div>
          <button type="submit" class="btn btn-orange" style="margin-top:12px;">🔑 Generate Key(s)</button>
        </form>

        <div class="card" style="overflow-x:auto;">
          <table>
            <thead>
              <tr>
                <th>Key Code</th>
                <th>Plan / Days</th>
                <th>Uses</th>
                <th>Status</th>
                <th>Redeemed By</th>
                <th>Actions</th>
              </tr>
            </thead>
            <tbody>
              ${
                state.keys.length === 0
                  ? '<tr><td colspan="6" style="color:var(--muted);text-align:center;">No activation keys yet</td></tr>'
                  : state.keys.map(k => {
                      const reds = Array.isArray(k.redemptions) ? k.redemptions : [];
                      const isDone = k.used_count >= k.max_uses;
                      const stCls = k.status !== 'active' ? 'err' : isDone ? 'info' : 'ok';
                      const stLbl = k.status !== 'active' ? 'REVOKED' : isDone ? 'REDEEMED' : 'AVAILABLE';
                      return `<tr>
                        <td>
                          <code style="font-size:13px;font-weight:900;color:var(--orange);">${esc(k.code)}</code>
                          ${k.note ? `<div style="font-size:11px;color:var(--muted);">${esc(k.note)}</div>` : ''}
                        </td>
                        <td><strong style="text-transform:uppercase;">${esc(k.plan)}</strong> • ${k.duration_days}d</td>
                        <td>${k.used_count} / ${k.max_uses}</td>
                        <td><span class="pill ${stCls}">${stLbl}</span></td>
                        <td style="font-size:11px;">${reds.length ? reds.map(r => esc(r.email || r.name)).join(', ') : '—'}</td>
                        <td>
                          <div style="display:flex;gap:6px;">
                            <button class="btn btn-sm btn-dark" data-copy-key="${esc(k.code)}">📋</button>
                            <button class="btn btn-sm ${k.status === 'active' ? 'btn-red' : 'btn-green'}" data-toggle-key="${k.id}" data-status="${k.status}">
                              ${k.status === 'active' ? 'Revoke' : 'Activate'}
                            </button>
                            <button class="btn btn-sm btn-red" data-del-key="${k.id}">🗑</button>
                          </div>
                        </td>
                      </tr>`;
                    }).join('')
              }
            </tbody>
          </table>
        </div>
      `;

      document.getElementById('key-gen-form').onsubmit = async (e) => {
        e.preventDefault();
        try {
          const res = await api('/api/admin/keys', {
            method: 'POST',
            body: JSON.stringify({
              plan: document.getElementById('kg-plan').value,
              duration_days: Number(document.getElementById('kg-days').value),
              count: Number(document.getElementById('kg-count').value),
              max_uses: Number(document.getElementById('kg-uses').value),
              code: document.getElementById('kg-code').value.trim(),
              note: document.getElementById('kg-note').value.trim(),
            }),
          });
          showToast(`Generated ${res.keys?.length || 1} key(s)!`);
          loadAll();
        } catch (err) {
          showToast(err.message);
        }
      };

      document.querySelectorAll('[data-copy-key]').forEach(b => {
        b.onclick = () => {
          navigator.clipboard?.writeText(b.dataset.copyKey);
          showToast(`Copied ${b.dataset.copyKey}`);
        };
      });
      document.querySelectorAll('[data-toggle-key]').forEach(b => {
        b.onclick = async () => {
          const next = b.dataset.status === 'active' ? 'revoked' : 'active';
          await api(`/api/admin/keys/${b.dataset.toggleKey}`, { method: 'PATCH', body: JSON.stringify({ status: next }) });
          showToast(`Key ${next}`);
          loadAll();
        };
      });
      document.querySelectorAll('[data-del-key]').forEach(b => {
        b.onclick = async () => {
          if (!confirm('Delete this key?')) return;
          await api(`/api/admin/keys/${b.dataset.delKey}`, { method: 'DELETE' });
          showToast('Key deleted');
          loadAll();
        };
      });
    } else if (state.section === 'referrals') {
      titleEl.textContent = 'Referral System & Bonus Settings';
      const rs = state.referrals.settings || {};
      const top = state.referrals.topReferrers || [];
      const rec = state.referrals.recentReferrals || [];

      body.innerHTML = `
        <form id="ref-cfg-form" class="card" style="margin-bottom:16px;">
          <h3 style="margin-top:0;">⚙️ Referral Program Settings</h3>
          <div class="toggle-row">
            <span>Enable Referral System in User App</span>
            <input type="checkbox" id="rf-enabled" ${rs.referral_enabled !== false ? 'checked' : ''} />
          </div>
          <div class="grid-3" style="gap:10px;margin-top:8px;">
            <div>
              <label class="field-lbl">Referrer Bonus (Days)</label>
              <input type="number" id="rf-ref-days" min="0" value="${rs.referral_referrer_days ?? 3}" />
            </div>
            <div>
              <label class="field-lbl">New User Bonus (Days)</label>
              <input type="number" id="rf-new-days" min="0" value="${rs.referral_referee_days ?? 2}" />
            </div>
            <div>
              <label class="field-lbl">Reward Trigger</label>
              <select id="rf-trigger">
                <option value="onboarding" ${rs.referral_reward_on !== 'first_payment' ? 'selected' : ''}>On Signup / Onboarding</option>
                <option value="first_payment" ${rs.referral_reward_on === 'first_payment' ? 'selected' : ''}>On First Paid Plan</option>
              </select>
            </div>
          </div>
          <button type="submit" class="btn btn-orange" style="margin-top:12px;">💾 Save Referral Settings</button>
        </form>

        <div class="grid-2">
          <div class="card">
            <h3 style="margin-top:0;">🏆 Top Referrers</h3>
            ${
              top.length === 0
                ? '<div style="color:var(--muted);">No referrals yet.</div>'
                : top.map(u => `<div style="display:flex;justify-content:space-between;padding:8px 0;border-bottom:1px solid var(--border);">
                    <div><strong>${esc(u.display_name || u.email)}</strong><div style="font-size:11px;color:var(--muted);"><code>${esc(u.referral_code)}</code></div></div>
                    <span class="pill ok">${u.referral_count} joined</span>
                  </div>`).join('')
            }
          </div>
          <div class="card">
            <h3 style="margin-top:0;">🆕 Recent Referrals</h3>
            ${
              rec.length === 0
                ? '<div style="color:var(--muted);">No referred users yet.</div>'
                : rec.map(r => `<div style="padding:8px 0;border-bottom:1px solid var(--border);">
                    <div><strong>${esc(r.display_name || r.email)}</strong> joined via <code>${esc(r.referrer_code)}</code></div>
                    <div style="font-size:11px;color:var(--muted);">Referrer: ${esc(r.referrer_name || r.referrer_email)} • ${r.referral_rewarded ? 'Rewarded ✓' : 'Pending'}</div>
                  </div>`).join('')
            }
          </div>
        </div>
      `;

      document.getElementById('ref-cfg-form').onsubmit = async (e) => {
        e.preventDefault();
        await api('/api/admin/config', {
          method: 'PUT',
          body: JSON.stringify({
            referral_enabled: document.getElementById('rf-enabled').checked,
            referral_referrer_days: Number(document.getElementById('rf-ref-days').value || 0),
            referral_referee_days: Number(document.getElementById('rf-new-days').value || 0),
            referral_reward_on: document.getElementById('rf-trigger').value,
          }),
        });
        showToast('Referral settings saved!');
        loadAll();
      };
    } else if (state.section === 'support') {
      titleEl.textContent = 'Support Channels & Tickets';
      const list = state.ticketFilter === 'all' ? state.tickets : state.tickets.filter(t => t.status === state.ticketFilter);
      const cfg = state.config || {};

      body.innerHTML = `
        <form class="card" id="support-channels-form" style="margin-bottom:14px;">
          <h3 style="margin-top:0;">🎧 User Support Channels (Call / WhatsApp / Ticket)</h3>
          <div class="grid-3" style="gap:10px;">
            <div class="toggle-row" style="margin-top:0;">
              <span>🎫 Ticket Support</span>
              <input type="checkbox" id="sup-tkt-on" ${cfg.ticket_support_enabled !== false ? 'checked' : ''} />
            </div>
            <div class="toggle-row" style="margin-top:0;">
              <span>📞 Call Support</span>
              <input type="checkbox" id="sup-call-on" ${cfg.call_support_enabled ? 'checked' : ''} />
            </div>
            <div class="toggle-row" style="margin-top:0;">
              <span>💬 WhatsApp Support</span>
              <input type="checkbox" id="sup-wa-on" ${cfg.whatsapp_support_enabled ? 'checked' : ''} />
            </div>
          </div>
          <div class="grid-3" style="gap:10px;margin-top:10px;">
            <div>
              <label class="field-lbl">Call Support Phone</label>
              <input type="text" id="sup-phone" value="${esc(cfg.support_phone || '')}" placeholder="+91 9876543210" />
            </div>
            <div>
              <label class="field-lbl">WhatsApp Number (with country code)</label>
              <input type="text" id="sup-wa" value="${esc(cfg.support_whatsapp || '')}" placeholder="919876543210" />
            </div>
            <div>
              <label class="field-lbl">WhatsApp Prefill Message</label>
              <input type="text" id="sup-wa-msg" value="${esc(cfg.whatsapp_prefill || 'Hello RIDOVEXA Support, I need help.')}" />
            </div>
          </div>
          <button type="submit" class="btn btn-orange" style="margin-top:12px;">💾 Save Support Settings Live</button>
        </form>

        <div class="card" style="margin-bottom:14px;">
          <div class="filter-tabs">
            <button class="filter-tab ${state.ticketFilter === 'all' ? 'active' : ''}" data-tf="all">All (${state.tickets.length})</button>
            <button class="filter-tab ${state.ticketFilter === 'open' ? 'active' : ''}" data-tf="open">Open (${state.tickets.filter(t => t.status === 'open').length})</button>
            <button class="filter-tab ${state.ticketFilter === 'replied' ? 'active' : ''}" data-tf="replied">Replied</button>
            <button class="filter-tab ${state.ticketFilter === 'closed' ? 'active' : ''}" data-tf="closed">Closed</button>
          </div>
        </div>
        ${
          list.length === 0
            ? '<div class="card" style="color:var(--muted);text-align:center;">No support tickets found.</div>'
            : list.map(t => {
                const msgs = Array.isArray(t.messages) ? t.messages : [];
                const stCls = t.status === 'open' ? 'warn' : t.status === 'replied' ? 'ok' : 'info';
                return `<div class="card" style="margin-bottom:12px;">
                  <div style="display:flex;justify-content:space-between;align-items:flex-start;gap:10px;flex-wrap:wrap;">
                    <div>
                      <div style="font-weight:900;font-size:15px;">#${t.id} • ${esc(t.subject)}</div>
                      <div style="font-size:11.5px;color:var(--muted);">
                        ${esc(t.display_name || 'Driver')} (${esc(t.email || '')}) ${t.mobile ? `• 📱 ${esc(t.mobile)}` : ''} • Category: ${esc(t.category)}
                      </div>
                    </div>
                    <div style="display:flex;gap:6px;align-items:center;flex-wrap:wrap;">
                      ${t.user_status === 'blocked' ? `<span class="pill err">BLOCKED</span><button class="btn btn-sm btn-green" data-tkt-unblock="${t.user_id}">Unblock</button>` : ''}
                      <span class="pill ${stCls}">${esc(t.status.toUpperCase())}</span>
                      <button class="btn btn-sm btn-dark" data-tkt-status="${t.id}" data-next="${t.status === 'closed' ? 'open' : 'closed'}">
                        ${t.status === 'closed' ? 'Reopen' : 'Close'}
                      </button>
                    </div>
                  </div>
                  <div style="margin-top:10px;display:flex;flex-direction:column;gap:6px;">
                    ${msgs.map(m => `<div style="padding:8px 10px;border-radius:10px;background:${m.sender_role === 'admin' ? 'rgba(244,123,30,0.14)' : 'var(--bg)'};border:1px solid var(--border);">
                      <div style="font-size:10.5px;font-weight:800;color:${m.sender_role === 'admin' ? 'var(--orange)' : '#93c5fd'};">
                        ${esc(m.sender_role.toUpperCase())} • ${esc(m.sender_name)} • ${new Date(m.created_at).toLocaleString()}
                      </div>
                      <div style="font-size:12.5px;margin-top:2px;">${esc(m.message)}</div>
                    </div>`).join('')}
                  </div>
                  <div style="display:flex;gap:8px;margin-top:10px;">
                    <input type="text" id="tkt-reply-${t.id}" placeholder="Write reply to driver (auto-sends push alert)..." />
                    <button class="btn btn-orange btn-sm" data-tkt-reply="${t.id}">Send Reply</button>
                  </div>
                </div>`;
              }).join('')
        }
      `;

      document.getElementById('support-channels-form').onsubmit = async (e) => {
        e.preventDefault();
        try {
          await api('/api/admin/config', {
            method: 'PUT',
            body: JSON.stringify({
              ticket_support_enabled: document.getElementById('sup-tkt-on').checked,
              call_support_enabled: document.getElementById('sup-call-on').checked,
              support_phone: document.getElementById('sup-phone').value.trim(),
              whatsapp_support_enabled: document.getElementById('sup-wa-on').checked,
              support_whatsapp: document.getElementById('sup-wa').value.trim(),
              whatsapp_prefill: document.getElementById('sup-wa-msg').value.trim(),
            }),
          });
          showToast('Support channels updated live in User App!');
          loadAll();
        } catch (err) {
          showToast(err.message);
        }
      };

      document.querySelectorAll('.filter-tab[data-tf]').forEach(b => {
        b.onclick = () => { state.ticketFilter = b.dataset.tf; renderSection(); };
      });
      document.querySelectorAll('[data-tkt-reply]').forEach(b => {
        b.onclick = async () => {
          const id = b.dataset.tktReply;
          const msg = document.getElementById(`tkt-reply-${id}`).value.trim();
          if (!msg) return;
          await api(`/api/admin/tickets/${id}/reply`, { method: 'POST', body: JSON.stringify({ message: msg }) });
          showToast('Reply sent & driver notified!');
          loadAll();
        };
      });
      document.querySelectorAll('[data-tkt-unblock]').forEach(b => {
        b.onclick = async () => {
          await api(`/api/admin/users/${b.dataset.tktUnblock}`, { method: 'PATCH', body: JSON.stringify({ status: 'active' }) });
          showToast('Driver unblocked & notified!');
          loadAll();
        };
      });
      document.querySelectorAll('[data-tkt-status]').forEach(b => {
        b.onclick = async () => {
          await api(`/api/admin/tickets/${b.dataset.tktStatus}`, { method: 'PATCH', body: JSON.stringify({ status: b.dataset.next }) });
          showToast(`Ticket ${b.dataset.next}`);
          loadAll();
        };
      });
    } else if (state.section === 'cities') {
      titleEl.textContent = 'Operating Cities Manager (Driver App Dropdown)';
      body.innerHTML = `
        <form id="city-add-form" class="card" style="margin-bottom:16px;">
          <h3 style="margin-top:0;">➕ Add Operating City</h3>
          <div class="grid-3" style="gap:10px;align-items:end;">
            <div>
              <label class="field-lbl">City Name</label>
              <input type="text" id="city-name" placeholder="e.g. Vadodara, Rajkot, Bengaluru" required />
            </div>
            <div>
              <label class="field-lbl">Sort Order</label>
              <input type="number" id="city-sort" value="${state.cities.length + 1}" />
            </div>
            <div style="display:flex;gap:8px;align-items:center;">
              <button type="submit" class="btn btn-orange" style="width:100%;">➕ Add City</button>
            </div>
          </div>
        </form>

        <div class="card">
          <h3 style="margin-top:0;">All Cities (${state.cities.length})</h3>
          <div class="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>Sort</th>
                  <th>City Name</th>
                  <th>Drivers</th>
                  <th>Status</th>
                  <th>Actions</th>
                </tr>
              </thead>
              <tbody>
                ${
                  state.cities.length === 0
                    ? '<tr><td colspan="5" style="color:var(--muted);text-align:center;">No cities added yet.</td></tr>'
                    : state.cities.map((c) => `<tr>
                        <td>#${c.sort_order ?? 1}</td>
                        <td><strong>📍 ${esc(c.name)}</strong></td>
                        <td>${c.driver_count || 0} drivers</td>
                        <td><span class="pill ${c.is_active ? 'ok' : 'warn'}">${c.is_active ? 'ACTIVE' : 'HIDDEN'}</span></td>
                        <td>
                          <div style="display:flex;gap:6px;flex-wrap:wrap;">
                            <button class="btn btn-sm btn-dark" data-edit-city="${c.id}" data-name="${esc(c.name)}" data-sort="${c.sort_order ?? 1}">✏️ Edit</button>
                            <button class="btn btn-sm ${c.is_active ? 'btn-red' : 'btn-green'}" data-toggle-city="${c.id}" data-active="${c.is_active ? '1' : '0'}">${c.is_active ? 'Deactivate' : 'Activate'}</button>
                            <button class="btn btn-sm btn-red" data-del-city="${c.id}" data-name="${esc(c.name)}">🗑 Delete</button>
                          </div>
                        </td>
                      </tr>`).join('')
                }
              </tbody>
            </table>
          </div>
        </div>
      `;

      document.getElementById('city-add-form').onsubmit = async (e) => {
        e.preventDefault();
        try {
          await api('/api/admin/cities', {
            method: 'POST',
            body: JSON.stringify({
              name: document.getElementById('city-name').value.trim(),
              sort_order: Number(document.getElementById('city-sort').value || 1),
              is_active: true,
            }),
          });
          showToast('City added live!');
          loadAll();
        } catch (err) {
          showToast(err.message);
        }
      };

      document.querySelectorAll('[data-edit-city]').forEach((b) => {
        b.onclick = async () => {
          const nextName = prompt('City Name:', b.dataset.name);
          if (!nextName || !nextName.trim()) return;
          const nextSort = prompt('Sort Order:', b.dataset.sort);
          try {
            await api(`/api/admin/cities/${b.dataset.editCity}`, {
              method: 'PUT',
              body: JSON.stringify({
                name: nextName.trim(),
                sort_order: nextSort != null && nextSort !== '' ? Number(nextSort) : undefined,
              }),
            });
            showToast('City updated!');
            loadAll();
          } catch (err) {
            showToast(err.message);
          }
        };
      });

      document.querySelectorAll('[data-toggle-city]').forEach((b) => {
        b.onclick = async () => {
          const nextActive = b.dataset.active !== '1';
          await api(`/api/admin/cities/${b.dataset.toggleCity}`, {
            method: 'PUT',
            body: JSON.stringify({ is_active: nextActive }),
          });
          showToast(nextActive ? 'City activated in app' : 'City hidden from app');
          loadAll();
        };
      });

      document.querySelectorAll('[data-del-city]').forEach((b) => {
        b.onclick = async () => {
          if (!confirm(`Delete city "${b.dataset.name}" from dropdown?`)) return;
          await api(`/api/admin/cities/${b.dataset.delCity}`, { method: 'DELETE' });
          showToast('City deleted');
          loadAll();
        };
      });
    } else if (state.section === 'coupons') {
      titleEl.textContent = 'Promo / Coupon Codes Manager';
      body.innerHTML = `
        <div class="grid-2">
          <form class="card" id="coupon-create-form">
            <h3 style="margin-top:0;">🎟️ Create Promo / Coupon Code</h3>
            <label class="field-lbl">Coupon Code (UPPERCASE)</label>
            <input type="text" id="cpn-code" required placeholder="e.g. SAVE50, MONSOON20" style="text-transform:uppercase;" />
            <label class="field-lbl">Description (Optional)</label>
            <input type="text" id="cpn-desc" placeholder="Monsoon special ₹50 discount" />
            <div class="grid-2" style="gap:10px;">
              <div>
                <label class="field-lbl">Discount Type</label>
                <select id="cpn-type">
                  <option value="flat">Flat (₹ Off)</option>
                  <option value="percent">Percent (% Off)</option>
                </select>
              </div>
              <div>
                <label class="field-lbl">Discount Value (₹ or %)</label>
                <input type="number" id="cpn-val" min="0" value="50" />
              </div>
            </div>
            <div class="grid-2" style="gap:10px;">
              <div>
                <label class="field-lbl">Extra Bonus Days (0+)</label>
                <input type="number" id="cpn-bonus" min="0" value="0" />
              </div>
              <div>
                <label class="field-lbl">Min Plan Price (₹)</label>
                <input type="number" id="cpn-min" min="0" value="0" />
              </div>
            </div>
            <div class="grid-2" style="gap:10px;">
              <div>
                <label class="field-lbl">Max Total Uses (0 = Unlimited)</label>
                <input type="number" id="cpn-max" min="0" value="0" />
              </div>
              <div>
                <label class="field-lbl">Per Driver Limit (0 = Unlimited)</label>
                <input type="number" id="cpn-per-user" min="0" value="1" />
              </div>
            </div>
            <label class="field-lbl">Eligible Plan Codes (comma-separated, blank = all plans)</label>
            <input type="text" id="cpn-plans" placeholder="e.g. vip,vip_yearly" />
            <button type="submit" class="btn btn-orange" style="width:100%;margin-top:14px;">➕ Create Coupon Code</button>
          </form>

          <div class="card" style="overflow-x:auto;">
            <h3 style="margin-top:0;">Active &amp; Past Coupons (${state.coupons.length})</h3>
            <table>
              <thead>
                <tr><th>Code</th><th>Offer</th><th>Usage</th><th>Status</th><th>Actions</th></tr>
              </thead>
              <tbody>
                ${
                  state.coupons.length === 0
                    ? '<tr><td colspan="5" style="color:var(--muted);text-align:center;">No coupons created yet</td></tr>'
                    : state.coupons
                        .map((c) => {
                          const offerParts = [];
                          if (Number(c.discount_value) > 0) {
                            offerParts.push(c.discount_type === 'percent' ? `${c.discount_value}% OFF` : `₹${c.discount_value} OFF`);
                          }
                          if (Number(c.bonus_days) > 0) offerParts.push(`+${c.bonus_days}d`);
                          return `<tr>
                            <td>
                              <strong><code>${esc(c.code)}</code></strong>
                              ${c.description ? `<div style="font-size:11px;color:var(--muted);">${esc(c.description)}</div>` : ''}
                            </td>
                            <td><span class="pill ok">${esc(offerParts.join(' + ') || '—')}</span>${Number(c.min_plan_amount) > 0 ? `<div style="font-size:10.5px;color:var(--muted);">Min ₹${c.min_plan_amount}</div>` : ''}</td>
                            <td>${c.used_count || 0} / ${Number(c.max_uses) > 0 ? c.max_uses : '∞'}<div style="font-size:10.5px;color:var(--muted);">Max/user: ${Number(c.per_user_limit) > 0 ? c.per_user_limit : '∞'}</div></td>
                            <td><span class="pill ${c.is_active ? 'ok' : 'warn'}">${c.is_active ? 'ACTIVE' : 'PAUSED'}</span></td>
                            <td>
                              <div style="display:flex;gap:5px;">
                                <button class="btn btn-sm ${c.is_active ? 'btn-dark' : 'btn-green'}" data-toggle-cpn="${c.id}" data-active="${c.is_active ? '1' : '0'}">${c.is_active ? 'Pause' : 'Enable'}</button>
                                <button class="btn btn-sm btn-red" data-del-cpn="${c.id}">🗑</button>
                              </div>
                            </td>
                          </tr>`;
                        })
                        .join('')
                }
              </tbody>
            </table>
          </div>
        </div>
      `;

      document.getElementById('coupon-create-form').onsubmit = async (e) => {
        e.preventDefault();
        try {
          await api('/api/admin/coupons', {
            method: 'POST',
            body: JSON.stringify({
              code: document.getElementById('cpn-code').value.trim().toUpperCase(),
              description: document.getElementById('cpn-desc').value.trim(),
              discount_type: document.getElementById('cpn-type').value,
              discount_value: Number(document.getElementById('cpn-val').value || 0),
              bonus_days: Number(document.getElementById('cpn-bonus').value || 0),
              min_plan_amount: Number(document.getElementById('cpn-min').value || 0),
              max_uses: Number(document.getElementById('cpn-max').value || 0),
              per_user_limit: Number(document.getElementById('cpn-per-user').value || 1),
              applicable_plans: document.getElementById('cpn-plans').value.trim(),
              is_active: true,
            }),
          });
          showToast('Coupon created!');
          loadAll();
        } catch (err) {
          showToast(err.message);
        }
      };

      document.querySelectorAll('[data-toggle-cpn]').forEach((b) => {
        b.onclick = async () => {
          await api(`/api/admin/coupons/${b.dataset.toggleCpn}`, {
            method: 'PUT',
            body: JSON.stringify({ is_active: b.dataset.active !== '1' }),
          });
          showToast('Coupon status updated');
          loadAll();
        };
      });

      document.querySelectorAll('[data-del-cpn]').forEach((b) => {
        b.onclick = async () => {
          if (!confirm('Delete this coupon permanently?')) return;
          await api(`/api/admin/coupons/${b.dataset.delCpn}`, { method: 'DELETE' });
          showToast('Coupon deleted');
          loadAll();
        };
      });
    } else if (state.section === 'reminders') {
      titleEl.textContent = 'Auto Expiry Reminder Scheduler';
      const c = state.config || {};
      const rs = state.reminderStatus || {};
      const st = rs.status || {};
      body.innerHTML = `
        <div class="grid-2">
          <form class="card" id="rem-cfg-form">
            <h3 style="margin-top:0;">⏳ Reminder Cron Schedule &amp; Message</h3>
            <div class="toggle-row" style="margin-top:0;">
              <span>Hourly Auto Expiry Reminder ON</span>
              <input type="checkbox" id="rem-on" ${c.auto_expiry_reminder_enabled !== false ? 'checked' : ''} />
            </div>
            <label class="field-lbl">Reminder Stages (hours left, comma-separated)</label>
            <input type="text" id="rem-hours" value="${esc(c.expiry_reminder_hours || '72,24')}" placeholder="72,24" />
            <label class="field-lbl">Push Title ({plan}, {time_left}, {name})</label>
            <input type="text" id="rem-title" value="${esc(c.expiry_reminder_title || '⏳ Your RIDOVEXA {plan} Plan Expires Soon!')}" />
            <label class="field-lbl">Push Message ({plan}, {time_left}, {name})</label>
            <textarea id="rem-body">${esc(c.expiry_reminder_body || 'Only {time_left} remaining. Renew now to keep unlimited auto-accept running.')}</textarea>
            <button type="submit" class="btn btn-orange" style="width:100%;margin-top:12px;">💾 Save Reminder Config</button>
          </form>

          <div class="card">
            <h3 style="margin-top:0;">Live Scheduler Monitor</h3>
            <div class="kpi-grid" style="grid-template-columns:repeat(2,1fr);margin-bottom:14px;">
              <div class="kpi"><div class="kpi-lbl">Due In Window</div><div class="kpi-val" style="color:var(--orange);">${rs.dueCount ?? 0}</div></div>
              <div class="kpi"><div class="kpi-lbl">Last Run Sent</div><div class="kpi-val" style="color:var(--green);">${st.sentCount ?? 0}</div></div>
            </div>
            <div style="font-size:12px;color:var(--muted);line-height:1.6;">
              <div><strong>Last Run:</strong> ${st.lastRunAt ? new Date(st.lastRunAt).toLocaleString() : 'Not run yet'}</div>
              <div><strong>Checked Users:</strong> ${st.checkedUsers ?? 0} • <strong>Mode:</strong> ${st.manual ? 'Manual' : 'Hourly Cron'}</div>
              ${st.error ? `<div style="color:#fca5a5;"><strong>Error:</strong> ${esc(st.error)}</div>` : ''}
            </div>
            <button type="button" class="btn btn-dark" id="btn-run-reminders-now" style="width:100%;margin-top:16px;">🚀 Run Due Expiry Reminders Now</button>
          </div>
        </div>
      `;

      document.getElementById('rem-cfg-form').onsubmit = async (e) => {
        e.preventDefault();
        await api('/api/admin/config', {
          method: 'PUT',
          body: JSON.stringify({
            auto_expiry_reminder_enabled: document.getElementById('rem-on').checked,
            expiry_reminder_hours: document.getElementById('rem-hours').value.trim(),
            expiry_reminder_title: document.getElementById('rem-title').value.trim(),
            expiry_reminder_body: document.getElementById('rem-body').value.trim(),
          }),
        });
        showToast('Expiry reminder schedule saved!');
        loadAll();
      };

      document.getElementById('btn-run-reminders-now').onclick = async () => {
        const res = await api('/api/admin/reminders/run-now', { method: 'POST' });
        const r = res.result || {};
        showToast(`Sent ${r.sentCount ?? 0} expiry reminders (checked ${r.checkedUsers ?? 0})`);
        loadAll();
      };
    } else if (state.section === 'locations') {
      titleEl.textContent = 'Smart OpenStreetMap, Hubs, Hotspots, Packs & Analytics';
      const c = state.config || {};
      const plats = (c.smart_location_platforms && typeof c.smart_location_platforms === 'object')
        ? c.smart_location_platforms
        : { porter: true, rapido: true, ola: true, uber: true };
      body.innerHTML = `
        <div style="display:grid;gap:16px;max-width:960px;">
          <form class="card" id="smart-loc-form">
            <h3 style="margin-top:0;">📍 OpenStreetMap Radius, Apps &amp; Smart Features Control</h3>
            <div style="font-size:12px;color:var(--muted);margin-bottom:12px;">
              Control OpenStreetMap autocomplete, nearby radius expansion, Go-Home mode, Pincodes/Aliases, Hub Presets, Demand Hotspots &amp; City Packs live across all driver apps.
            </div>
            <div class="toggle-row" style="margin-top:0;">
              <span>Smart Map Autocomplete + Nearby Radius Enabled</span>
              <input type="checkbox" id="sl-enabled" ${c.smart_location_enabled !== false ? 'checked' : ''} />
            </div>
            <hr style="border-color:var(--border);margin:14px 0;" />
            <div style="font-weight:800;font-size:13px;margin-bottom:8px;">Per-App Control (Enable Only for Specific Apps)</div>
            <div class="grid-4" style="gap:10px;margin-bottom:12px;">
              <label class="toggle-row" style="margin-top:0;"><span>🚚 Porter</span><input type="checkbox" id="sl-porter" ${plats.porter !== false ? 'checked' : ''} /></label>
              <label class="toggle-row" style="margin-top:0;"><span>⚡ Rapido</span><input type="checkbox" id="sl-rapido" ${plats.rapido !== false ? 'checked' : ''} /></label>
              <label class="toggle-row" style="margin-top:0;"><span>🚖 Ola</span><input type="checkbox" id="sl-ola" ${plats.ola !== false ? 'checked' : ''} /></label>
              <label class="toggle-row" style="margin-top:0;"><span>🚗 Uber</span><input type="checkbox" id="sl-uber" ${plats.uber !== false ? 'checked' : ''} /></label>
            </div>
            <hr style="border-color:var(--border);margin:14px 0;" />
            <div style="font-weight:800;font-size:13px;margin-bottom:8px;">Smart Mobility Feature Switches</div>
            <div class="grid-2" style="gap:8px;margin-bottom:12px;">
              <label class="toggle-row" style="margin-top:0;"><span>🏠 Go-Home Mode (Ghar Wapsi)</span><input type="checkbox" id="sl-go-home" ${c.go_home_enabled !== false ? 'checked' : ''} /></label>
              <label class="toggle-row" style="margin-top:0;"><span>📮 Pincode + Spelling Alias Sync</span><input type="checkbox" id="sl-pin-alias" ${c.pincode_alias_enabled !== false ? 'checked' : ''} /></label>
              <label class="toggle-row" style="margin-top:0;"><span>🏢 1-Tap Hubs (Tech Parks, Metro, Malls)</span><input type="checkbox" id="sl-hubs" ${c.hub_presets_enabled !== false ? 'checked' : ''} /></label>
              <label class="toggle-row" style="margin-top:0;"><span>📍 Demand Hotspots Finder</span><input type="checkbox" id="sl-hotspots" ${c.hotspot_finder_enabled !== false ? 'checked' : ''} /></label>
              <label class="toggle-row" style="margin-top:0;"><span>⭐ Admin City Preset Packs</span><input type="checkbox" id="sl-packs" ${c.city_packs_enabled !== false ? 'checked' : ''} /></label>
            </div>
            <div class="grid-2" style="gap:10px;">
              <div>
                <label class="field-lbl">Default / Fixed Radius (km)</label>
                <input type="number" step="0.5" min="1" max="25" id="sl-def-km" value="${c.location_default_radius_km ?? 5}" />
              </div>
              <div>
                <label class="field-lbl">Max Nearby Areas Cap</label>
                <input type="number" min="5" max="50" id="sl-max-areas" value="${c.location_max_areas ?? 20}" />
              </div>
            </div>
            <div class="toggle-row">
              <span>Allow Drivers to Select Radius Presets (OFF = Strict Admin Fixed km)</span>
              <input type="checkbox" id="sl-allow-driver" ${c.location_allow_driver_radius !== false ? 'checked' : ''} />
            </div>
            <label class="field-lbl">Driver Radius Presets (km, comma separated)</label>
            <input type="text" id="sl-presets" value="${esc(c.location_radius_presets || '2,5,6,10')}" placeholder="2,5,6,10" />
            <button type="submit" class="btn btn-orange" style="width:100%;margin-top:16px;">💾 Save Smart Location &amp; Feature Controls</button>
          </form>

          <div class="card">
            <h3 style="margin-top:0;">⭐ City Preset Packs (Push 1-Tap Area Packs to Drivers)</h3>
            <form id="new-pack-form" style="margin-bottom:14px;padding:12px;border:1px solid var(--border);border-radius:12px;">
              <div class="grid-3" style="gap:8px;">
                <div><label class="field-lbl">City</label><input type="text" id="pk-city" value="Bengaluru" placeholder="Bengaluru / Mumbai / Delhi" required /></div>
                <div><label class="field-lbl">Pack Title</label><input type="text" id="pk-name" placeholder="e.g. North Bengaluru Airport Belt" required /></div>
                <div><label class="field-lbl">Badge</label><input type="text" id="pk-badge" value="🔥 Popular" /></div>
              </div>
              <div class="grid-3" style="gap:8px;margin-top:8px;">
                <div><label class="field-lbl">Center Area (for OSM Auto-Build)</label><input type="text" id="pk-center" placeholder="e.g. Hebbal or Koramangala" /></div>
                <div><label class="field-lbl">Radius (km)</label><input type="number" id="pk-radius" value="6" min="1" max="25" /></div>
                <div><label class="field-lbl">Platform Scope</label>
                  <select id="pk-scope">
                    <option value="all">All Enabled Apps</option>
                    <option value="porter">Porter Only</option>
                    <option value="rapido">Rapido Only</option>
                    <option value="ola">Ola Only</option>
                    <option value="uber">Uber Only</option>
                  </select>
                </div>
              </div>
              <div style="margin-top:8px;">
                <label class="field-lbl">Extra Custom Areas (optional, comma separated)</label>
                <input type="text" id="pk-areas" placeholder="Leave blank if using OSM Auto-Build below, or add areas manually" />
              </div>
              <div class="toggle-row" style="margin-top:8px;">
                <span>🗺️ Auto-Expand Nearby Areas &amp; Pincodes from OpenStreetMap Center</span>
                <input type="checkbox" id="pk-auto-osm" checked />
              </div>
              <button type="submit" class="btn btn-dark" style="margin-top:10px;">➕ Create &amp; Publish City Pack</button>
            </form>
            <div id="loc-packs-list"><div style="font-size:12px;color:var(--muted);">Loading City Preset Packs...</div></div>
          </div>

          <div class="card">
            <h3 style="margin-top:0;">📊 OpenStreetMap Driver Search Analytics</h3>
            <div id="loc-analytics-box"><div style="font-size:12px;color:var(--muted);">Loading Location Analytics...</div></div>
          </div>
        </div>
      `;

      document.getElementById('smart-loc-form').onsubmit = async (e) => {
        e.preventDefault();
        try {
          await api('/api/admin/config', {
            method: 'PUT',
            body: JSON.stringify({
              smart_location_enabled: document.getElementById('sl-enabled').checked,
              go_home_enabled: document.getElementById('sl-go-home').checked,
              pincode_alias_enabled: document.getElementById('sl-pin-alias').checked,
              hub_presets_enabled: document.getElementById('sl-hubs').checked,
              hotspot_finder_enabled: document.getElementById('sl-hotspots').checked,
              city_packs_enabled: document.getElementById('sl-packs').checked,
              location_default_radius_km: Number(document.getElementById('sl-def-km').value || 5),
              location_allow_driver_radius: document.getElementById('sl-allow-driver').checked,
              location_radius_presets: document.getElementById('sl-presets').value.trim(),
              location_max_areas: Number(document.getElementById('sl-max-areas').value || 20),
              smart_location_platforms: {
                porter: document.getElementById('sl-porter').checked,
                rapido: document.getElementById('sl-rapido').checked,
                ola: document.getElementById('sl-ola').checked,
                uber: document.getElementById('sl-uber').checked,
              },
            }),
          });
          showToast('Smart OpenStreetMap rules saved live!');
          loadAll();
        } catch (err) {
          showToast(err.message);
        }
      };

      const loadLocationExtras = async () => {
        try {
          const [packsRes, analyticsRes] = await Promise.all([
            api('/api/admin/location-packs'),
            api('/api/admin/location-analytics'),
          ]);
          const packsEl = document.getElementById('loc-packs-list');
          if (packsEl) {
            const packs = packsRes.packs || [];
            packsEl.innerHTML = packs.length === 0
              ? '<div style="color:var(--muted);font-size:12px;">No City Preset Packs yet.</div>'
              : packs.map((p) => {
                  const aLen = Array.isArray(p.areas) ? p.areas.length : 0;
                  const pinLen = Array.isArray(p.pincodes) ? p.pincodes.length : 0;
                  return `
                    <div style="display:flex;justify-content:space-between;align-items:center;gap:10px;padding:10px 0;border-top:1px solid var(--border);">
                      <div>
                        <div style="font-weight:800;font-size:13px;">${esc(p.badge || '⭐')} ${esc(p.pack_name)} <span class="pill ${p.is_active ? 'ok' : 'warn'}">${esc(p.city)} • ${esc(p.platform_scope || 'all').toUpperCase()}</span></div>
                        <div style="font-size:11.5px;color:var(--muted);margin-top:2px;">${aLen} areas + ${pinLen} pincodes • ${esc(p.description || '')}</div>
                      </div>
                      <div style="display:flex;gap:6px;">
                        <button class="btn btn-sm ${p.is_active ? 'btn-dark' : 'btn-orange'}" data-toggle-pack="${p.id}" data-active="${p.is_active ? '1' : '0'}">${p.is_active ? 'Disable' : 'Enable'}</button>
                        <button class="btn btn-sm" style="background:#fee2e2;color:#b91c1c;" data-del-pack="${p.id}">Delete</button>
                      </div>
                    </div>
                  `;
                }).join('');
            packsEl.querySelectorAll('[data-toggle-pack]').forEach((btn) => {
              btn.onclick = async () => {
                await api(`/api/admin/location-packs/${btn.dataset.togglePack}`, {
                  method: 'PUT',
                  body: JSON.stringify({ is_active: btn.dataset.active !== '1' }),
                });
                loadLocationExtras();
              };
            });
            packsEl.querySelectorAll('[data-del-pack]').forEach((btn) => {
              btn.onclick = async () => {
                await api(`/api/admin/location-packs/${btn.dataset.delPack}`, { method: 'DELETE' });
                loadLocationExtras();
              };
            });
          }

          const anEl = document.getElementById('loc-analytics-box');
          if (anEl) {
            const topAreas = (analyticsRes.topAreas || []).map((a) => `<span class="pill ok">${esc(a.name)} (${a.count} • ${a.avg_radius}km)</span>`).join(' ');
            const radii = (analyticsRes.radiusBreakdown || []).map((r) => `<span class="pill">${r.radius_km} km: <b>${r.count}</b></span>`).join(' ');
            const actions = (analyticsRes.actionBreakdown || []).map((a) => `<span class="pill">${esc(a.action_type)}: <b>${a.count}</b></span>`).join(' ');
            const recent = (analyticsRes.recentLogs || []).slice(0, 8).map((l) =>
              `<div style="font-size:11.5px;padding:4px 0;border-top:1px solid var(--border);">• <b>${esc(l.selected_name)}</b> (${l.radius_km}km, ${esc(l.action_type)}, ${esc(l.platform)}) — ${esc(l.display_name || l.city || 'Driver')}</div>`
            ).join('');
            anEl.innerHTML = `
              <div style="font-weight:800;font-size:14px;margin-bottom:8px;">Total Map Actions Logged: ${analyticsRes.totalSearches || 0}</div>
              <div style="margin-bottom:8px;"><b>🔥 Top Searched Areas:</b><div style="display:flex;flex-wrap:wrap;gap:6px;margin-top:4px;">${topAreas || '<span style="color:var(--muted);font-size:12px;">No searches yet</span>'}</div></div>
              <div style="margin-bottom:8px;"><b>📏 Popular Radius:</b><div style="display:flex;flex-wrap:wrap;gap:6px;margin-top:4px;">${radii || '—'}</div></div>
              <div style="margin-bottom:8px;"><b>⚙️ Usage by Type:</b><div style="display:flex;flex-wrap:wrap;gap:6px;margin-top:4px;">${actions || '—'}</div></div>
              <div><b>🕒 Recent Activity:</b>${recent || '<div style="color:var(--muted);font-size:12px;">Waiting for driver searches...</div>'}</div>
            `;
          }
        } catch (err) {
          showToast(err.message);
        }
      };

      document.getElementById('new-pack-form').onsubmit = async (e) => {
        e.preventDefault();
        try {
          await api('/api/admin/location-packs', {
            method: 'POST',
            body: JSON.stringify({
              city: document.getElementById('pk-city').value.trim(),
              pack_name: document.getElementById('pk-name').value.trim(),
              badge: document.getElementById('pk-badge').value.trim(),
              center_name: document.getElementById('pk-center').value.trim(),
              radius_km: Number(document.getElementById('pk-radius').value || 6),
              platform_scope: document.getElementById('pk-scope').value,
              areas_text: document.getElementById('pk-areas').value.trim(),
              autoExpandFromOsm: document.getElementById('pk-auto-osm').checked,
            }),
          });
          document.getElementById('pk-name').value = '';
          document.getElementById('pk-areas').value = '';
          showToast('City Preset Pack created live!');
          loadLocationExtras();
        } catch (err) {
          showToast(err.message);
        }
      };

      loadLocationExtras();
    }
  }

  if (state.token) {
    document.getElementById('login-view').classList.add('hidden');
    document.getElementById('dashboard-view').classList.remove('hidden');
    loadAll();
  }

  // ── Grant Plan Modal ──────────────────────────────────────────────────
  function openGrantModal(prefillUserId) {
    const overlay = document.getElementById('grant-modal-overlay');
    if (!overlay) return;
    document.getElementById('grant-user-id').value = prefillUserId || '';
    document.getElementById('grant-plan').value = 'vip';
    document.getElementById('grant-days').value = '30';
    const modeEl = document.getElementById('grant-mode');
    if (modeEl) modeEl.value = 'replace';
    document.getElementById('grant-reason').value = '';
    document.querySelectorAll('.grant-day-btn').forEach(b => b.classList.remove('btn-orange'));
    overlay.classList.remove('hidden');
  }

  document.getElementById('grant-modal-close')?.addEventListener('click', () => {
    document.getElementById('grant-modal-overlay').classList.add('hidden');
  });

  document.getElementById('grant-modal-overlay')?.addEventListener('click', (e) => {
    if (e.target === e.currentTarget) e.currentTarget.classList.add('hidden');
  });

  document.querySelectorAll('.grant-day-btn').forEach(btn => {
    btn.addEventListener('click', () => {
      if (btn.dataset.days === 'custom') {
        document.getElementById('grant-days').focus();
      } else {
        document.getElementById('grant-days').value = btn.dataset.days;
      }
      document.querySelectorAll('.grant-day-btn').forEach(b => b.classList.remove('btn-orange'));
      btn.classList.add('btn-orange');
    });
  });

  document.getElementById('grant-plan-form')?.addEventListener('submit', async (e) => {
    e.preventDefault();
    const user_id = document.getElementById('grant-user-id').value.trim();
    const plan    = document.getElementById('grant-plan').value;
    const days    = Number(document.getElementById('grant-days').value);
    const mode    = document.getElementById('grant-mode')?.value || 'replace';
    const reason  = document.getElementById('grant-reason').value.trim();
    if (!user_id || (plan !== 'free' && (!days || days < 1))) {
      return showToast('User ID/Email and valid days are required');
    }
    try {
      await api('/api/payment/admin/grant', {
        method: 'POST',
        body: JSON.stringify({ user_id, plan, days: plan === 'free' ? 0 : days, reason, mode }),
      });
      showToast(plan === 'free' ? 'User reverted to FREE tier' : `Plan granted: ${plan.toUpperCase()} (${days}d)`);
      document.getElementById('grant-modal-overlay').classList.add('hidden');
      loadAll();
    } catch (err) {
      showToast(err.message);
    }
  });

  // ── Plan Editor Modal (Create / Edit Subscription Plans) ──────────────
  function openPlanModal(planObj) {
    const overlay = document.getElementById('plan-modal-overlay');
    if (!overlay) return;
    const isEdit = Boolean(planObj);
    document.getElementById('plan-modal-title').textContent = isEdit
      ? `📦 Edit Plan: ${planObj.name}`
      : '➕ Create New Subscription Plan';
    document.getElementById('pe-id').value = isEdit ? String(planObj.id) : '';
    const codeInput = document.getElementById('pe-code');
    codeInput.value = isEdit ? planObj.code : '';
    codeInput.readOnly = false;
    document.getElementById('pe-name').value = isEdit ? planObj.name : '';
    document.getElementById('pe-price').value = isEdit ? String(planObj.price_inr) : '99';
    document.getElementById('pe-days').value = isEdit ? String(planObj.duration_days) : '30';
    document.getElementById('pe-grant-plan').value = isEdit ? (planObj.grant_plan || 'vip') : 'vip';
    document.getElementById('pe-badge').value = isEdit ? (planObj.badge || '') : '';
    document.getElementById('pe-sort').value = isEdit ? String(planObj.sort_order ?? 1) : String(state.plans.length + 1);
    document.getElementById('pe-active').checked = isEdit ? planObj.is_active !== false : true;
    document.getElementById('pe-desc').value = isEdit ? (planObj.description || '') : '';
    document.getElementById('pe-features').value = isEdit && Array.isArray(planObj.features)
      ? planObj.features.join('\n')
      : '';
    overlay.classList.remove('hidden');
  }

  document.getElementById('plan-modal-close')?.addEventListener('click', () => {
    document.getElementById('plan-modal-overlay').classList.add('hidden');
  });

  document.getElementById('plan-modal-overlay')?.addEventListener('click', (e) => {
    if (e.target === e.currentTarget) e.currentTarget.classList.add('hidden');
  });

  document.getElementById('plan-editor-form')?.addEventListener('submit', async (e) => {
    e.preventDefault();
    const id = document.getElementById('pe-id').value.trim();
    const payload = {
      code: document.getElementById('pe-code').value.trim(),
      name: document.getElementById('pe-name').value.trim(),
      price_inr: Number(document.getElementById('pe-price').value),
      duration_days: Number(document.getElementById('pe-days').value),
      grant_plan: document.getElementById('pe-grant-plan').value,
      badge: document.getElementById('pe-badge').value.trim(),
      sort_order: Number(document.getElementById('pe-sort').value || 0),
      is_active: document.getElementById('pe-active').checked,
      description: document.getElementById('pe-desc').value.trim(),
      features: document.getElementById('pe-features').value
        .split(/\r?\n/)
        .map(s => s.trim())
        .filter(Boolean),
    };
    try {
      if (id) {
        await api(`/api/payment/admin/plans/${id}`, { method: 'PUT', body: JSON.stringify(payload) });
        showToast('Plan updated & pushed live to app!');
      } else {
        await api('/api/payment/admin/plans', { method: 'POST', body: JSON.stringify(payload) });
        showToast('New plan created & pushed live to app!');
      }
      document.getElementById('plan-modal-overlay').classList.add('hidden');
      loadAll();
    } catch (err) {
      showToast(err.message);
    }
  });

  function updateAdminLiveCountdowns() {
    const now = Date.now();
    document.querySelectorAll('.live-exp[data-exp]').forEach((el) => {
      const ts = new Date(el.dataset.exp).getTime();
      if (!Number.isFinite(ts)) return;
      const diff = ts - now;
      if (diff <= 0) {
        el.textContent = 'EXPIRED';
        el.style.color = '#ef4444';
        return;
      }
      const totalSec = Math.floor(diff / 1000);
      const d = Math.floor(totalSec / 86400);
      const h = Math.floor((totalSec % 86400) / 3600);
      const m = Math.floor((totalSec % 3600) / 60);
      const s = totalSec % 60;
      const pad = (n) => String(n).padStart(2, '0');
      el.textContent = d > 0
        ? `⏳ ${d}d ${pad(h)}h ${pad(m)}m ${pad(s)}s left`
        : `⚠️ ${pad(h)}h ${pad(m)}m ${pad(s)}s left`;
      el.style.color = d === 0 ? '#f59e0b' : '#22c55e';
    });
  }

  function updateAlertsBadge() {
    const b = document.getElementById('admin-alerts-badge');
    if (!b) return;
    if (state.adminUnread > 0) {
      b.textContent = state.adminUnread > 99 ? '99+' : String(state.adminUnread);
      b.style.display = 'inline-block';
    } else {
      b.style.display = 'none';
    }
  }

  function jumpToSection(sec) {
    state.section = sec;
    document.querySelectorAll('.nav-btn[data-section]').forEach((x) => x.classList.toggle('active', x.dataset.section === sec));
    renderSection();
  }

  function renderAdminAlertsList() {
    const el = document.getElementById('admin-alerts-list');
    if (!el) return;
    if (!state.adminAlerts.length) {
      el.innerHTML = '<div style="color:var(--muted);text-align:center;padding:24px;">No admin alerts yet.</div>';
      return;
    }
    el.innerHTML = state.adminAlerts.map((a) => {
      const p = a.action_payload && typeof a.action_payload === 'object' ? a.action_payload : {};
      const unread = !a.is_read;
      const ticketId = p.ticketId || '';
      const userId = p.userId || '';
      const paymentId = p.paymentId || '';
      const actions = [];
      if (a.action_type === 'open_ticket' && ticketId) {
        actions.push(`<button class="btn btn-orange btn-sm" data-alert-nav="support" data-aid="${a.id}">💬 Open Ticket</button>`);
        actions.push(`<button class="btn btn-dark btn-sm" data-alert-reply="${ticketId}" data-aid="${a.id}">✍️ Quick Reply</button>`);
        if (p.userStatus === 'blocked' && userId) {
          actions.push(`<button class="btn btn-green btn-sm" data-alert-unblock="${userId}" data-aid="${a.id}">✅ Unblock User</button>`);
        }
      } else if (a.action_type === 'open_driver' && userId) {
        actions.push(`<button class="btn btn-orange btn-sm" data-alert-nav="users" data-aid="${a.id}">👤 View Driver</button>`);
        actions.push(`<button class="btn btn-green btn-sm" data-alert-approve-photo="${userId}" data-aid="${a.id}">✓ Approve Photo</button>`);
      } else if (a.action_type === 'open_driver_orders' && userId) {
        actions.push(`<button class="btn btn-orange btn-sm" data-alert-orders="${userId}" data-name="${esc(p.driverName || p.userEmail || 'Driver')}" data-aid="${a.id}">📦 View Order Details</button>`);
      } else if (a.action_type === 'open_payment') {
        actions.push(`<button class="btn btn-orange btn-sm" data-alert-nav="payments" data-aid="${a.id}">💳 View Payment #${paymentId}</button>`);
      }
      if (unread) {
        actions.push(`<button class="btn btn-dark btn-sm" data-alert-read="${a.id}">Mark Read</button>`);
      }
      return `<div style="padding:12px;border-radius:12px;background:${unread ? 'rgba(244,123,30,0.12)' : 'var(--bg)'};border:1px solid ${unread ? 'var(--orange)' : 'var(--border)'};">
        <div style="display:flex;justify-content:space-between;gap:8px;align-items:center;">
          <strong style="font-size:13.5px;">${unread ? '🟠 ' : ''}${esc(a.title)}</strong>
          <span style="font-size:10.5px;color:var(--muted);">${new Date(a.created_at).toLocaleString()}</span>
        </div>
        <div style="font-size:12px;color:#cbd5e1;margin:4px 0 8px;">${esc(a.body)}</div>
        <div style="display:flex;gap:6px;flex-wrap:wrap;">${actions.join('')}</div>
      </div>`;
    }).join('');

    el.querySelectorAll('[data-alert-read]').forEach((b) => {
      b.onclick = async () => {
        await api(`/api/admin/admin-notifications/${b.dataset.alertRead}/read`, { method: 'POST' });
        await loadAll();
        renderAdminAlertsList();
      };
    });
    el.querySelectorAll('[data-alert-nav]').forEach((b) => {
      b.onclick = async () => {
        await api(`/api/admin/admin-notifications/${b.dataset.aid}/read`, { method: 'POST' }).catch(() => {});
        document.getElementById('admin-alerts-overlay')?.classList.add('hidden');
        jumpToSection(b.dataset.alertNav);
        loadAll();
      };
    });
    el.querySelectorAll('[data-alert-reply]').forEach((b) => {
      b.onclick = async () => {
        const msg = prompt(`Reply to Ticket #${b.dataset.alertReply}:`);
        if (!msg || !msg.trim()) return;
        await api(`/api/admin/tickets/${b.dataset.alertReply}/reply`, { method: 'POST', body: JSON.stringify({ message: msg.trim() }) });
        await api(`/api/admin/admin-notifications/${b.dataset.aid}/read`, { method: 'POST' }).catch(() => {});
        showToast('Reply sent & user notified!');
        await loadAll();
        renderAdminAlertsList();
      };
    });
    el.querySelectorAll('[data-alert-unblock]').forEach((b) => {
      b.onclick = async () => {
        await api(`/api/admin/users/${b.dataset.alertUnblock}`, { method: 'PATCH', body: JSON.stringify({ status: 'active' }) });
        await api(`/api/admin/admin-notifications/${b.dataset.aid}/read`, { method: 'POST' }).catch(() => {});
        showToast('Driver unblocked & notified!');
        await loadAll();
        renderAdminAlertsList();
      };
    });
    el.querySelectorAll('[data-alert-orders]').forEach((b) => {
      b.onclick = async () => {
        await api(`/api/admin/admin-notifications/${b.dataset.aid}/read`, { method: 'POST' }).catch(() => {});
        document.getElementById('admin-alerts-overlay')?.classList.add('hidden');
        openDriverOrdersModal(b.dataset.alertOrders, b.dataset.name);
        loadAll();
      };
    });
    el.querySelectorAll('[data-alert-approve-photo]').forEach((b) => {
      b.onclick = async () => {
        await api(`/api/admin/users/${b.dataset.alertApprovePhoto}`, { method: 'PATCH', body: JSON.stringify({ photoStatus: 'approved' }) });
        await api(`/api/admin/admin-notifications/${b.dataset.aid}/read`, { method: 'POST' }).catch(() => {});
        showToast('Photo approved!');
        await loadAll();
        renderAdminAlertsList();
      };
    });
  }

  async function openDriverOrdersModal(userId, driverName) {
    const overlay = document.getElementById('driver-orders-overlay');
    const titleEl = document.getElementById('driver-orders-title');
    const listEl = document.getElementById('driver-orders-list');
    if (!overlay || !listEl) return;
    titleEl.textContent = `📦 Accepted Orders — ${driverName || 'Driver #' + userId}`;
    listEl.innerHTML = '<div style="color:var(--muted);padding:18px;text-align:center;">Loading orders...</div>';
    overlay.classList.remove('hidden');
    try {
      const data = await api(`/api/admin/users/${userId}/orders`);
      const orders = data.orders || [];
      if (!orders.length) {
        listEl.innerHTML = '<div style="color:var(--muted);padding:20px;text-align:center;">No accepted orders synced for this driver yet.</div>';
        return;
      }
      listEl.innerHTML = orders.map((o) => `
        <div style="padding:12px;border-radius:12px;background:var(--bg);border:1px solid var(--border);">
          <div style="display:flex;justify-content:space-between;align-items:center;gap:8px;flex-wrap:wrap;">
            <div>
              <strong style="text-transform:uppercase;color:var(--orange);">${esc(o.platform)}</strong>
              ${o.sub_type ? `<span class="pill info" style="margin-left:6px;">${esc(o.sub_type)}</span>` : ''}
            </div>
            <div style="display:flex;gap:6px;align-items:center;">
              <span class="pill ok" style="font-size:12px;">${o.fare != null ? `₹${o.fare}` : 'Fare Any'}</span>
              <span style="font-size:11px;color:var(--muted);">${new Date(o.accepted_at || o.created_at).toLocaleString()}</span>
            </div>
          </div>
          <div style="margin-top:8px;font-size:12.5px;display:flex;flex-direction:column;gap:4px;">
            <div>📍 <strong>Pickup:</strong> ${esc(o.pickup_address || 'Not captured on screen')}${o.pickup_km != null ? ` <span class="pill info">${o.pickup_km} km</span>` : ''}</div>
            <div>🏁 <strong>Drop:</strong> ${esc(o.drop_address || 'Not captured on screen')}${o.drop_km != null ? ` <span class="pill ok">${o.drop_km} km</span>` : ''}</div>
          </div>
          ${o.log_text ? `<div style="margin-top:6px;font-size:11px;color:var(--muted);">${esc(o.log_text)}</div>` : ''}
        </div>
      `).join('');
    } catch (err) {
      listEl.innerHTML = `<div style="color:#fca5a5;padding:18px;">${esc(err.message)}</div>`;
    }
  }

  document.getElementById('driver-orders-close')?.addEventListener('click', () => {
    document.getElementById('driver-orders-overlay')?.classList.add('hidden');
  });

  function connectAdminEventStream() {
    if (!state.token || typeof EventSource === 'undefined') return;
    if (window._ridovexaAdminEs && window._ridovexaAdminEs.readyState !== 2) {
      return;
    }
    const url = `${API_BASE}/api/admin/alerts/stream?token=${encodeURIComponent(state.token)}&sinceId=${state.lastAlertId || 0}`;
    const es = new EventSource(url);
    es.addEventListener('alert', (e) => {
      try {
        const a = JSON.parse(e.data || '{}');
        if (!a || !a.id) return;
        const nid = Number(a.id);
        if (nid > state.lastAlertId) {
          state.lastAlertId = nid;
          state.adminAlerts = [a, ...state.adminAlerts.filter((x) => Number(x.id) !== nid)].slice(0, 60);
          state.adminUnread = (state.adminUnread || 0) + (a.is_read ? 0 : 1);
          updateAlertsBadge();
          showToast(`🔔 ${a.title}`);
        }
      } catch (_) {}
    });
    window._ridovexaAdminEs = es;
  }

  document.getElementById('btn-admin-alerts')?.addEventListener('click', async () => {
    renderAdminAlertsList();
    document.getElementById('admin-alerts-overlay')?.classList.remove('hidden');
    await loadAll();
    renderAdminAlertsList();
  });
  document.getElementById('admin-alerts-close')?.addEventListener('click', () => {
    document.getElementById('admin-alerts-overlay')?.classList.add('hidden');
  });
  document.getElementById('btn-alerts-read-all')?.addEventListener('click', async () => {
    await api('/api/admin/admin-notifications/read-all', { method: 'POST' });
    await loadAll();
    renderAdminAlertsList();
    showToast('All alerts marked read');
  });

  setInterval(async () => {
    if (!state.token) return;
    try {
      const alt = await api('/api/admin/admin-notifications');
      const list = alt.notifications || [];
      const newestId = Number(list[0]?.id || 0);
      if (state.lastAlertId > 0 && newestId > state.lastAlertId && !list[0].is_read) {
        showToast(`🔔 ${list[0].title}`);
      }
      if (newestId > state.lastAlertId) state.lastAlertId = newestId;
      state.adminAlerts = list;
      state.adminUnread = Number(alt.unreadCount || 0);
      updateAlertsBadge();
    } catch (_) {}
  }, 10000);

  setInterval(updateAdminLiveCountdowns, 1000);
})();
