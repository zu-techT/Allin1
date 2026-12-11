'use strict';

const express = require('express');
const config = require('../config');
const db = require('../db');
const firebase = require('../firebase');
const { notifyAdmin } = require('../notify');
const { evaluateUserPlan, buildAccessStatus } = require('../access');
const locations = require('../locations');
const {
  signSessionToken,
  getIncomingDeviceId,
  optionalDriverAuth,
  requireDriverAuth,
} = require('../middleware/auth');

const router = express.Router();

function isNonOrderLogText(text) {
  return /(WAIT:|SKIP:|RETRY:|BLOCKED:|DIAG:)/i.test(String(text || ''));
}

async function getTodayOrderCount(userId) {
  if (!db.isDbReady() || !userId) return 0;
  const res = await db.query(
    `SELECT COUNT(*)::int AS cnt FROM order_events
     WHERE user_id = $1
       AND action = 'ACCEPTED'
       AND COALESCE(log_text, '') !~* '(WAIT:|SKIP:|RETRY:)'
       AND created_at >= CURRENT_DATE`,
    [userId]
  );
  return res.rows[0]?.cnt || 0;
}

router.get('/media/user-photo/:id', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(404).end();
    const userId = Number(req.params.id);
    if (!Number.isInteger(userId) || userId <= 0) return res.status(400).end();
    const r = await db.query('SELECT photo_data FROM users WHERE id = $1', [userId]);
    const raw = String(r.rows[0]?.photo_data || '').trim();
    if (!raw) return res.status(404).end();
    const cleanB64 = raw.includes(',') ? raw.split(',').pop() : raw;
    const buf = Buffer.from(cleanB64, 'base64');
    res.setHeader('Content-Type', 'image/jpeg');
    res.setHeader('Cache-Control', 'public, max-age=60');
    return res.send(buf);
  } catch (_) {
    return res.status(404).end();
  }
});

router.get('/health', async (_req, res) => {
  res.json({
    ok: true,
    service: 'RIDOVEXA Backend',
    version: config.serverVersion,
    dbReady: db.isDbReady(),
    dbError: db.getDbError(),
    firebaseReady: firebase.isFirebaseReady(),
    firebaseError: firebase.getFirebaseError(),
    timestamp: new Date().toISOString(),
  });
});

router.get('/cities', async (_req, res) => {
  try {
    const cities = await db.getCities();
    res.json({ ok: true, cities });
  } catch (err) {
    res.status(500).json({ error: 'CITIES_FETCH_FAILED', message: err.message });
  }
});

router.get('/bootstrap', optionalDriverAuth, async (req, res) => {
  try {
    const [remoteConfig, rawPlatformRules, subscriptionPlans, cities, user] = await Promise.all([
      db.getRemoteConfig(),
      db.getPlatformRules(),
      db.getSubscriptionPlans(),
      db.getCities(),
      evaluateUserPlan(req.driver),
    ]);
    if (remoteConfig && Number(remoteConfig.latest_app_version_code || 1) < 42) {
      remoteConfig.latest_app_version_code = 42;
      remoteConfig.latest_app_version_name = '1.4.29';
      if (!remoteConfig.apk_download_url) {
        remoteConfig.apk_download_url =
          'https://github.com/zu-techT/Allin1/releases/download/latest/RIDOVEXA-release.apk';
      }
      if (db.isDbReady()) {
        db.query(
          `UPDATE remote_config SET latest_app_version_code = 42, latest_app_version_name = '1.4.29', updated_at = NOW() WHERE id = 1 AND latest_app_version_code < 42`
        ).catch(() => {});
      }
    }
    const platformRules = db.applyUserPlatformOverrides(rawPlatformRules, user);
    let todayCount = 0;
    let notifications = [];

    if (user && db.isDbReady()) {
      await db.query('UPDATE users SET last_active_at = NOW() WHERE id = $1', [user.id]);
      todayCount = await getTodayOrderCount(user.id);
    }

    if (db.isDbReady()) {
      const notifRes = await db.query(
        `SELECT id, title, body, target_type, target_value, action_type, action_payload, created_at
         FROM push_notifications
         WHERE target_type = 'all'
            OR ($1::text <> '' AND target_type = 'plan' AND target_value = $1)
            OR ($2::int > 0 AND target_type = 'user' AND target_value = $2::text)
         ORDER BY created_at DESC
         LIMIT 20`,
        [user?.plan || '', user?.id || 0]
      );
      notifications = notifRes.rows;
    }

    res.json({
      serverVersion: config.serverVersion,
      dbReady: db.isDbReady(),
      firebaseReady: firebase.isFirebaseReady(),
      firebaseWebConfig: config.firebaseWebConfig,
      remoteConfig,
      platformRules,
      subscriptionPlans,
      cities,
      user: db.sanitizeUser(user),
      access: buildAccessStatus(user, remoteConfig, todayCount),
      notifications,
      deviceReplaced: Boolean(req.driverDeviceReplaced),
      boundDeviceName: req.boundDeviceName || '',
    });
  } catch (err) {
    res.status(500).json({ error: 'BOOTSTRAP_ERROR', message: err.message });
  }
});

router.post('/auth/google', async (req, res) => {
  try {
    const {
      idToken,
      vehicleId,
      selectedApps,
      lang,
      appVersion,
      fcmToken,
      city,
      deviceId,
      deviceName,
      deviceBrand,
      deviceModel,
      androidVersion,
    } = req.body || {};
    if (!idToken || typeof idToken !== 'string') {
      return res.status(400).json({ error: 'MISSING_TOKEN', message: 'Firebase idToken is required' });
    }
    if (!firebase.isFirebaseReady()) {
      return res.status(503).json({
        error: 'FIREBASE_NOT_CONFIGURED',
        message: 'Firebase Admin SDK is not configured on Railway yet.',
      });
    }
    if (!db.isDbReady()) {
      return res.status(503).json({
        error: 'DB_NOT_CONFIGURED',
        message: 'PostgreSQL DATABASE_URL is not configured on Railway yet.',
      });
    }

    const decoded = await firebase.verifyIdToken(idToken);
    const uid = decoded.uid;
    const email = (decoded.email || '').trim();
    const displayName = (decoded.name || '').trim();
    const photoUrl = (decoded.picture || '').trim();
    const isAdminEmail = email && config.adminEmails.includes(email.toLowerCase());
    const cleanCity = String(city || '').trim().slice(0, 80);
    const cleanDeviceId = String(deviceId || getIncomingDeviceId(req) || '').trim().slice(0, 120);
    const cleanDeviceName = String(deviceName || '').trim().slice(0, 100);
    const cleanBrand = String(deviceBrand || '').trim().slice(0, 50);
    const cleanModel = String(deviceModel || '').trim().slice(0, 60);
    const cleanAndroidVer = String(androidVersion || '').trim().slice(0, 30);

    const [remoteConfig, existingRes] = await Promise.all([
      db.getRemoteConfig(),
      db.query('SELECT * FROM users WHERE firebase_uid = $1 LIMIT 1', [uid]),
    ]);
    const existing = existingRes.rows[0] || null;
    let switchIncrement = 0;

    if (
      existing &&
      remoteConfig.single_device_lock_enabled !== false &&
      existing.device_lock_exempt !== true &&
      cleanDeviceId &&
      existing.bound_device_id &&
      existing.bound_device_id !== cleanDeviceId
    ) {
      const mode = String(remoteConfig.single_device_mode || 'kick_previous').toLowerCase();
      const drvLabel = existing.display_name || existing.email || `Driver #${existing.id}`;
      if (mode === 'strict') {
        notifyAdmin({
          type: 'device_mismatch',
          title: `Blocked New Device Login: ${drvLabel}`,
          body: `Locked to "${existing.bound_device_name || 'Primary Device'}". Blocked login attempt from "${cleanDeviceName || 'New Device'}".`,
          actionType: 'open_driver',
          actionPayload: { userId: existing.id, userEmail: existing.email, driverName: existing.display_name },
        }).catch(() => {});
        return res.status(403).json({
          error: 'DEVICE_LOCKED',
          message: `Account is locked to "${existing.bound_device_name || 'your previous phone'}". Ask Admin to reset Device Lock before signing in on a new phone.`,
          boundDeviceName: existing.bound_device_name || '',
        });
      }
      switchIncrement = 1;
      notifyAdmin({
        type: 'device_mismatch',
        title: `Device Switched: ${drvLabel}`,
        body: `Moved "${existing.bound_device_name || 'Old Device'}" → "${cleanDeviceName || 'New Device'}" (previous session logged out)`,
        actionType: 'open_driver',
        actionPayload: { userId: existing.id, userEmail: existing.email, driverName: existing.display_name },
      }).catch(() => {});
    }

    const upsert = await db.query(
      `INSERT INTO users (
        firebase_uid, email, display_name, photo_url, role,
        vehicle_id, selected_apps, lang, app_version, fcm_token, city,
        bound_device_id, bound_device_name, device_bound_at,
        device_brand, device_model, android_version, last_active_at
      ) VALUES (
        $1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11,
        $12, $13, CASE WHEN $12 <> '' THEN NOW() ELSE NULL END,
        $14, $15, $16, NOW()
      )
      ON CONFLICT (firebase_uid) DO UPDATE SET
        email = EXCLUDED.email,
        display_name = COALESCE(NULLIF(EXCLUDED.display_name, ''), users.display_name),
        photo_url = COALESCE(NULLIF(EXCLUDED.photo_url, ''), users.photo_url),
        vehicle_id = COALESCE(NULLIF($6, ''), users.vehicle_id),
        selected_apps = COALESCE(NULLIF($7, ''), users.selected_apps),
        lang = COALESCE(NULLIF($8, ''), users.lang),
        app_version = COALESCE(NULLIF($9, ''), users.app_version),
        fcm_token = COALESCE(NULLIF($10, ''), users.fcm_token),
        city = COALESCE(NULLIF($11, ''), users.city),
        bound_device_id = CASE WHEN $12 <> '' THEN $12 ELSE users.bound_device_id END,
        bound_device_name = CASE WHEN $12 <> '' AND $13 <> '' THEN $13 ELSE users.bound_device_name END,
        device_bound_at = CASE WHEN $12 <> '' AND (users.bound_device_id IS DISTINCT FROM $12) THEN NOW() ELSE users.device_bound_at END,
        device_switches_count = users.device_switches_count + $17,
        device_brand = COALESCE(NULLIF($14, ''), users.device_brand),
        device_model = COALESCE(NULLIF($15, ''), users.device_model),
        android_version = COALESCE(NULLIF($16, ''), users.android_version),
        last_active_at = NOW()
      RETURNING *, (xmax = 0) AS is_new_user`,
      [
        uid,
        email,
        displayName,
        photoUrl,
        isAdminEmail ? 'admin' : 'driver',
        vehicleId || '2w',
        selectedApps || 'porter,rapido,ola,uber',
        lang || 'en',
        appVersion || '1.0.0',
        fcmToken || '',
        cleanCity,
        cleanDeviceId,
        cleanDeviceName,
        cleanBrand,
        cleanModel,
        cleanAndroidVer,
        switchIncrement,
      ]
    );

    const isNewUser = upsert.rows[0]?.is_new_user === true;
    let user = await evaluateUserPlan(upsert.rows[0]);
    if (isNewUser && user) {
      notifyAdmin({
        type: 'new_user',
        title: `New Driver Joined: ${user.display_name || user.email || 'Driver'}`,
        body: `${user.email || ''}${cleanCity ? ' • 📍 ' + cleanCity : ''}`,
        actionType: 'open_driver',
        actionPayload: { userId: user.id, userEmail: user.email, driverName: user.display_name, city: cleanCity },
      }).catch(() => {});
    }
    if (user && !user.referral_code) {
      const crypto = require('crypto');
      const code = `RDX${user.id}${crypto.randomBytes(2).toString('hex').toUpperCase().slice(0, 3)}`;
      const rcUpd = await db.query(
        'UPDATE users SET referral_code = $1 WHERE id = $2 RETURNING *',
        [code, user.id]
      );
      if (rcUpd.rows[0]) user = rcUpd.rows[0];
    }
    if (user.status === 'blocked') {
      return res.status(403).json({
        error: 'ACCOUNT_BLOCKED',
        message: 'Your RIDOVEXA account has been suspended by admin.',
      });
    }

    const token = signSessionToken({
      userId: user.id,
      uid: user.firebase_uid,
      email: user.email,
      role: user.role,
    });

    const [platformRules, todayCount, cities] = await Promise.all([
      db.getPlatformRulesForUser(user),
      getTodayOrderCount(user.id),
      db.getCities(),
    ]);

    res.json({
      token,
      user: db.sanitizeUser(user),
      access: buildAccessStatus(user, remoteConfig, todayCount),
      remoteConfig,
      platformRules,
      cities,
    });
  } catch (err) {
    res.status(401).json({ error: 'GOOGLE_AUTH_FAILED', message: err.message });
  }
});

router.post('/driver/fcm-token', requireDriverAuth, async (req, res) => {
  try {
    const { fcmToken, appVersion, lang, vehicleId, selectedApps, city } = req.body || {};
    const cleanCity = String(city || '').trim().slice(0, 80);
    const updated = await db.query(
      `UPDATE users SET
        fcm_token = COALESCE(NULLIF($1, ''), fcm_token),
        app_version = COALESCE(NULLIF($2, ''), app_version),
        lang = COALESCE(NULLIF($3, ''), lang),
        vehicle_id = COALESCE(NULLIF($4, ''), vehicle_id),
        selected_apps = COALESCE(NULLIF($5, ''), selected_apps),
        city = COALESCE(NULLIF($6, ''), city),
        last_active_at = NOW()
       WHERE id = $7
       RETURNING *`,
      [fcmToken || '', appVersion || '', lang || '', vehicleId || '', selectedApps || '', cleanCity, req.driver.id]
    );
    res.json({ ok: true, user: updated.rows[0] });
  } catch (err) {
    res.status(500).json({ error: 'FCM_UPDATE_FAILED', message: err.message });
  }
});

async function insertOrderEventAndNotify(driver, ev) {
  if (!driver || !ev) return null;
  const logText = String(ev.logText || '').trim();
  const platform = String(ev.platform || 'unknown').toLowerCase().slice(0, 32);
  const action = String(ev.action || 'ACCEPTED').toUpperCase().slice(0, 24);
  if (action !== 'ACCEPTED' || isNonOrderLogText(logText)) return null;
  const clientEventId = String(ev.clientEventId || '').trim().slice(0, 100);
  const pickupAddress = db.sanitizeOrderAddress(ev.pickupAddress);
  const dropAddress = db.sanitizeOrderAddress(ev.dropAddress);
  const subType = String(ev.subType || '').trim().slice(0, 64);
  if (
    platform === 'uber' &&
    (/^ocr\b/i.test(subType) || /\[OCR\s*\|/i.test(logText) || /^close$/i.test(pickupAddress.trim()))
  ) {
    return null;
  }
  const fareVal = ev.fare != null && Number.isFinite(Number(ev.fare)) ? Number(ev.fare) : null;
  const pickupKmVal = ev.pickupKm != null && Number.isFinite(Number(ev.pickupKm)) ? Number(ev.pickupKm) : null;
  const dropKmVal = ev.dropKm != null && Number.isFinite(Number(ev.dropKm)) ? Number(ev.dropKm) : null;
  const acceptedAtRaw = ev.acceptedAt ? new Date(ev.acceptedAt) : null;
  const acceptedAt = acceptedAtRaw && !Number.isNaN(acceptedAtRaw.getTime()) ? acceptedAtRaw : new Date();

  const fallbackLog =
    logText ||
    `${platform.toUpperCase()} ${action}${fareVal != null ? ` ₹${fareVal}` : ''}${pickupAddress ? ` | Pick: ${pickupAddress}` : ''}`;
  if (!fallbackLog) return null;

  if (clientEventId) {
    const dupClient = await db.query(
      `SELECT id FROM order_events WHERE user_id = $1 AND client_event_id = $2 LIMIT 1`,
      [driver.id, clientEventId]
    );
    if (dupClient.rowCount > 0) return null;
  } else {
    const dupLog = await db.query(
      `SELECT id FROM order_events
       WHERE user_id = $1 AND log_text = $2 AND created_at > NOW() - INTERVAL '24 hours'
       LIMIT 1`,
      [driver.id, fallbackLog]
    );
    if (dupLog.rowCount > 0) return null;
  }

  const ins = await db.query(
    `INSERT INTO order_events (
       user_id, platform, action, fare, pickup_km, drop_km, sub_type,
       pickup_address, drop_address, client_event_id, accepted_at, log_text
     ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
     RETURNING *`,
    [
      driver.id,
      platform,
      action,
      fareVal,
      pickupKmVal,
      dropKmVal,
      subType,
      pickupAddress,
      dropAddress,
      clientEventId,
      acceptedAt,
      fallbackLog.slice(0, 500),
    ]
  );

  const row = ins.rows[0];
  if (row && action === 'ACCEPTED') {
    const drvName = driver.display_name || driver.email || `Driver #${driver.id}`;
    const fareLabel = fareVal != null ? `₹${Math.round(fareVal)}` : 'Fare Any';
    const routeParts = [];
    if (pickupAddress) routeParts.push(`Pick: ${pickupAddress}`);
    if (dropAddress) routeParts.push(`Drop: ${dropAddress}`);
    const routeSummary = routeParts.join(' → ') || fallbackLog;
    notifyAdmin({
      type: 'order_accepted',
      title: `Order Accepted (${platform.toUpperCase()} • ${fareLabel})`,
      body: `${drvName}: ${routeSummary}`.slice(0, 220),
      actionType: 'open_driver_orders',
      actionPayload: {
        userId: driver.id,
        driverName: drvName,
        userEmail: driver.email || '',
        orderId: row.id,
        platform,
        fare: fareVal,
        pickupAddress,
        dropAddress,
        pickupKm: pickupKmVal,
        dropKm: dropKmVal,
        acceptedAt: acceptedAt.toISOString(),
      },
    }).catch(() => {});
  }
  return row;
}

router.post('/driver/order-event', requireDriverAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const row = await insertOrderEventAndNotify(req.driver, req.body || {});
    if (row && String(row.action).toUpperCase() === 'ACCEPTED') {
      await db.query(
        `UPDATE users
         SET total_accepted = COALESCE(
           (SELECT COUNT(*)::int FROM order_events oe
            WHERE oe.user_id = $1 AND oe.action = 'ACCEPTED'
              AND COALESCE(oe.log_text, '') !~* '(WAIT:|SKIP:|RETRY:|BLOCKED:|DIAG:)'),
           0
         ),
         last_active_at = NOW()
         WHERE id = $1`,
        [req.driver.id]
      );
    }
    res.json({ ok: true, inserted: Boolean(row), order: row });
  } catch (err) {
    res.status(500).json({ error: 'ORDER_EVENT_FAILED', message: err.message });
  }
});

router.get('/driver/orders', requireDriverAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.json({ ok: true, orders: [] });
    const result = await db.query(
      `SELECT *
       FROM order_events
       WHERE user_id = $1
         AND action = 'ACCEPTED'
         AND COALESCE(log_text, '') !~* '(WAIT:|SKIP:|RETRY:)'
       ORDER BY COALESCE(accepted_at, created_at) DESC, id DESC
       LIMIT 100`,
      [req.driver.id]
    );
    res.json({ ok: true, orders: result.rows });
  } catch (err) {
    res.status(500).json({ error: 'DRIVER_ORDERS_FAILED', message: err.message });
  }
});

router.post('/driver/sync', requireDriverAuth, async (req, res) => {
  try {
    const {
      vehicleId,
      selectedApps,
      lang,
      appVersion,
      totalAccepted,
      orderEvents,
      city,
      deviceBrand,
      deviceModel,
      androidVersion,
      batteryOk,
      overlayOk,
    } = req.body || {};
    const cleanCity = String(city || '').trim().slice(0, 80);
    const cleanBrand = String(deviceBrand || '').trim().slice(0, 50);
    const cleanModel = String(deviceModel || '').trim().slice(0, 60);
    const cleanAndroid = String(androidVersion || '').trim().slice(0, 30);
    const batVal = typeof batteryOk === 'boolean' ? batteryOk : null;
    const ovlVal = typeof overlayOk === 'boolean' ? overlayOk : null;

    let inserted = 0;
    if (Array.isArray(orderEvents) && orderEvents.length > 0) {
      for (const ev of orderEvents.slice(0, 30)) {
        const created = await insertOrderEventAndNotify(req.driver, ev);
        if (created) inserted++;
      }
    }

    const updated = await db.query(
      `UPDATE users SET
        vehicle_id = COALESCE(NULLIF($1, ''), vehicle_id),
        selected_apps = COALESCE(NULLIF($2, ''), selected_apps),
        lang = COALESCE(NULLIF($3, ''), lang),
        app_version = COALESCE(NULLIF($4, ''), app_version),
        total_accepted = COALESCE(
          (SELECT COUNT(*)::int FROM order_events oe
           WHERE oe.user_id = $5 AND oe.action = 'ACCEPTED'
             AND COALESCE(oe.log_text, '') !~* '(WAIT:|SKIP:|RETRY:|BLOCKED:|DIAG:)'),
          0
        ),
        city = COALESCE(NULLIF($6, ''), city),
        device_brand = COALESCE(NULLIF($7, ''), device_brand),
        device_model = COALESCE(NULLIF($8, ''), device_model),
        android_version = COALESCE(NULLIF($9, ''), android_version),
        battery_ok = COALESCE($10::boolean, battery_ok),
        overlay_ok = COALESCE($11::boolean, overlay_ok),
        last_active_at = NOW()
       WHERE id = $5
       RETURNING *`,
      [
        vehicleId || '',
        selectedApps || '',
        lang || '',
        appVersion || '',
        req.driver.id,
        cleanCity,
        cleanBrand,
        cleanModel,
        cleanAndroid,
        batVal,
        ovlVal,
      ]
    );

    const user = await evaluateUserPlan(updated.rows[0]);
    const [remoteConfig, platformRules, todayCount, cities, myOrdersRes] = await Promise.all([
      db.getRemoteConfig(),
      db.getPlatformRulesForUser(user),
      getTodayOrderCount(user.id),
      db.getCities(),
      db.isDbReady()
        ? db.query(
            `SELECT * FROM order_events
             WHERE user_id = $1
               AND action = 'ACCEPTED'
               AND COALESCE(log_text, '') !~* '(WAIT:|SKIP:|RETRY:)'
             ORDER BY COALESCE(accepted_at, created_at) DESC, id DESC LIMIT 60`,
            [user.id]
          )
        : Promise.resolve({ rows: [] }),
    ]);

    res.json({
      ok: true,
      insertedEvents: inserted,
      user: db.sanitizeUser(user),
      access: buildAccessStatus(user, remoteConfig, todayCount),
      remoteConfig,
      platformRules,
      cities,
      myOrders: myOrdersRes.rows || [],
    });
  } catch (err) {
    res.status(500).json({ error: 'SYNC_FAILED', message: err.message });
  }
});

router.get('/driver/me', requireDriverAuth, async (req, res) => {
  try {
    const user = await evaluateUserPlan(req.driver);
    const [remoteConfig, platformRules, todayCount, cities] = await Promise.all([
      db.getRemoteConfig(),
      db.getPlatformRulesForUser(user),
      getTodayOrderCount(user.id),
      db.getCities(),
    ]);
    res.json({
      user: db.sanitizeUser(user),
      access: buildAccessStatus(user, remoteConfig, todayCount),
      remoteConfig,
      platformRules,
      cities,
    });
  } catch (err) {
    res.status(500).json({ error: 'PROFILE_ERROR', message: err.message });
  }
});

router.get('/driver/notifications', optionalDriverAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) {
      return res.json({ notifications: [] });
    }
    const user = req.driver;
    const notifRes = await db.query(
      `SELECT id, title, body, target_type, target_value, action_type, action_payload, created_at
       FROM push_notifications
       WHERE target_type = 'all'
          OR ($1::text <> '' AND target_type = 'plan' AND target_value = $1)
          OR ($2::int > 0 AND target_type = 'user' AND target_value = $2::text)
       ORDER BY created_at DESC
       LIMIT 30`,
      [user?.plan || '', user?.id || 0]
    );
    res.json({ notifications: notifRes.rows });
  } catch (err) {
    res.status(500).json({ error: 'NOTIF_FETCH_FAILED', message: err.message });
  }
});

router.post('/driver/coupons/validate', requireDriverAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) {
      return res.status(503).json({ error: 'DB_NOT_READY', message: 'Database not connected' });
    }
    const code = String(req.body?.code || '').trim().toUpperCase();
    const planCode = String(req.body?.planCode || req.body?.plan_code || '').trim().toLowerCase();
    if (!code) {
      return res.status(400).json({ error: 'COUPON_REQUIRED', message: 'Please enter a coupon code.' });
    }
    if (!planCode) {
      return res.status(400).json({ error: 'PLAN_REQUIRED', message: 'Please select a plan first.' });
    }
    const [couponRes, planRes] = await Promise.all([
      db.query('SELECT * FROM coupons WHERE UPPER(code) = $1 LIMIT 1', [code]),
      db.query('SELECT * FROM subscription_plans WHERE LOWER(code) = $1 AND is_active = TRUE LIMIT 1', [planCode]),
    ]);
    const coupon = couponRes.rows[0];
    const planRow = planRes.rows[0];
    if (!coupon) {
      return res.status(404).json({ error: 'COUPON_NOT_FOUND', message: 'Invalid coupon code.' });
    }
    if (!planRow) {
      return res.status(404).json({ error: 'PLAN_NOT_FOUND', message: 'Selected plan not found.' });
    }
    const usedRes = await db.query(
      'SELECT COUNT(*)::int AS cnt FROM coupon_redemptions WHERE coupon_id = $1 AND user_id = $2',
      [coupon.id, req.driver.id]
    );
    const calc = db.computeCouponDiscount(
      coupon,
      Number(planRow.price_inr),
      planRow.code,
      usedRes.rows[0]?.cnt || 0
    );
    if (!calc.valid) {
      return res.status(400).json({ error: 'COUPON_INVALID', message: calc.reason });
    }
    return res.json({
      ok: true,
      ...calc,
      planCode: planRow.code,
      planPrice: Number(planRow.price_inr),
      planDays: Number(planRow.duration_days || 30),
      description: coupon.description || '',
    });
  } catch (err) {
    res.status(500).json({ error: 'COUPON_CHECK_FAILED', message: err.message });
  }
});

// ── Free OpenStreetMap Smart Location Suggest & Nearby Radius Expander ───────

router.get('/locations/suggest', optionalDriverAuth, async (req, res) => {
  try {
    const q = String(req.query.q || '').trim();
    const city = String(req.query.city || req.driver?.city || '').trim();
    const platform = String(req.query.platform || '').trim().toLowerCase();
    const cfg = await db.getRemoteConfig();
    if (cfg.smart_location_enabled === false) {
      return res.json({ ok: true, enabled: false, suggestions: [] });
    }
    if (platform && cfg.smart_location_platforms && cfg.smart_location_platforms[platform] === false) {
      return res.json({ ok: true, enabled: false, suggestions: [] });
    }
    if (q.length < 2) {
      return res.json({ ok: true, enabled: true, suggestions: [] });
    }
    const suggestions = await locations.suggestLocations(q, city);
    res.json({ ok: true, enabled: true, suggestions });
  } catch (err) {
    res.status(500).json({ error: 'LOCATION_SUGGEST_FAILED', message: err.message });
  }
});

router.get('/locations/nearby', optionalDriverAuth, async (req, res) => {
  try {
    const lat = Number(req.query.lat);
    const lng = Number(req.query.lng);
    const centerName = String(req.query.name || '').trim().slice(0, 80);
    const platform = String(req.query.platform || '').trim().toLowerCase();
    if (!Number.isFinite(lat) || !Number.isFinite(lng) || Math.abs(lat) > 90 || Math.abs(lng) > 180) {
      return res.status(400).json({ error: 'INVALID_COORDS', message: 'Valid lat & lng required.' });
    }

    const cfg = await db.getRemoteConfig();
    if (cfg.smart_location_enabled === false) {
      return res.status(403).json({
        error: 'SMART_LOCATION_DISABLED',
        message: 'Smart nearby map selection is disabled by Admin.',
      });
    }
    if (platform === 'home' && cfg.go_home_enabled === false) {
      return res.status(403).json({
        error: 'GO_HOME_DISABLED',
        message: 'Go-Home Mode is disabled by Admin.',
      });
    }
    if (platform && platform !== 'home' && cfg.smart_location_platforms && cfg.smart_location_platforms[platform] === false) {
      return res.status(403).json({
        error: 'SMART_LOCATION_PLATFORM_DISABLED',
        message: `Smart nearby map selection is disabled for ${platform.toUpperCase()} by Admin.`,
      });
    }

    const allowDriverRadius = cfg.location_allow_driver_radius !== false;
    const defaultRadius = Math.max(1, Math.min(25, Number(cfg.location_default_radius_km || 5)));
    const presets = locations.parseRadiusPresets(cfg.location_radius_presets || '2,5,6,10');
    const maxPresetKm = presets.length > 0 ? Math.max(...presets, defaultRadius) : defaultRadius;

    let effectiveRadius = defaultRadius;
    if (allowDriverRadius && req.query.radiusKm != null) {
      const requested = Number(req.query.radiusKm);
      if (Number.isFinite(requested) && requested >= 1) {
        effectiveRadius = Math.min(requested, maxPresetKm, 25);
      }
    }

    const expanded = await locations.expandNearbyLocations({
      lat,
      lng,
      radiusKm: effectiveRadius,
      centerName,
      maxAreas: Number(cfg.location_max_areas || 20),
    });

    const includePinAlias = cfg.pincode_alias_enabled !== false;
    const pincodes = includePinAlias ? expanded.pincodes || [] : [];
    const aliases = includePinAlias ? expanded.aliases || [] : [];

    if (db.isDbReady() && centerName) {
      db.query(
        `INSERT INTO location_search_logs (user_id, city, query_text, selected_name, lat, lng, radius_km, action_type, platform, areas_count)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)`,
        [
          req.driver?.id || null,
          String(req.query.city || req.driver?.city || '').trim().slice(0, 60),
          centerName,
          centerName,
          lat,
          lng,
          effectiveRadius,
          platform === 'home' ? 'home' : 'expand',
          platform || 'all',
          expanded.areas.length,
        ]
      ).catch(() => {});
    }

    return res.json({
      ok: true,
      radiusKm: effectiveRadius,
      allowDriverRadius,
      pincodeAliasEnabled: includePinAlias,
      center: { name: centerName, lat, lng },
      areas: expanded.areas,
      pincodes,
      aliases,
      count: expanded.areas.length,
      cached: expanded.cached,
      source: expanded.source,
    });
  } catch (err) {
    res.status(500).json({ error: 'NEARBY_EXPAND_FAILED', message: err.message });
  }
});

router.get('/locations/hubs', optionalDriverAuth, async (req, res) => {
  try {
    const city = String(req.query.city || req.driver?.city || 'Bengaluru').trim();
    const category = String(req.query.category || 'tech_parks').trim().toLowerCase();
    const platform = String(req.query.platform || '').trim().toLowerCase();
    const lat = req.query.lat != null ? Number(req.query.lat) : undefined;
    const lng = req.query.lng != null ? Number(req.query.lng) : undefined;
    const radiusKm = Math.max(2, Math.min(25, Number(req.query.radiusKm || 12)));

    const cfg = await db.getRemoteConfig();
    if (cfg.smart_location_enabled === false || cfg.hub_presets_enabled === false) {
      return res.status(403).json({
        error: 'HUB_PRESETS_DISABLED',
        message: '1-Tap Hub Presets feature is currently disabled by Admin.',
      });
    }
    if (platform && cfg.smart_location_platforms && cfg.smart_location_platforms[platform] === false) {
      return res.status(403).json({
        error: 'SMART_LOCATION_PLATFORM_DISABLED',
        message: `Smart Location is disabled for ${platform.toUpperCase()} by Admin.`,
      });
    }

    const result = await locations.getOsmHubs({ lat, lng, city, category, radiusKm, maxItems: 25 });

    if (db.isDbReady()) {
      db.query(
        `INSERT INTO location_search_logs (user_id, city, query_text, selected_name, lat, lng, radius_km, action_type, platform, areas_count)
         VALUES ($1, $2, $3, $4, $5, $6, $7, 'hub', $8, $9)`,
        [
          req.driver?.id || null,
          city.slice(0, 60),
          category,
          result.label || category,
          result.center?.lat || 0,
          result.center?.lng || 0,
          radiusKm,
          platform || 'all',
          result.hubs.length,
        ]
      ).catch(() => {});
    }

    res.json({ ok: true, ...result });
  } catch (err) {
    res.status(500).json({ error: 'HUBS_FETCH_FAILED', message: err.message });
  }
});

router.get('/locations/reverse', optionalDriverAuth, async (req, res) => {
  try {
    const lat = Number(req.query.lat);
    const lng = Number(req.query.lng);
    if (!Number.isFinite(lat) || !Number.isFinite(lng) || Math.abs(lat) > 90 || Math.abs(lng) > 180) {
      return res.status(400).json({ error: 'INVALID_COORDS', message: 'Valid lat & lng required.' });
    }
    const loc = await locations.reverseGeocodePoint(lat, lng);
    res.json({ ok: true, location: loc });
  } catch (err) {
    res.status(500).json({ error: 'REVERSE_GEOCODE_FAILED', message: err.message });
  }
});

router.get('/locations/hotspots', optionalDriverAuth, async (req, res) => {
  try {
    const city = String(req.query.city || req.driver?.city || 'Bengaluru').trim();
    const label = String(req.query.label || '').trim().slice(0, 80);
    const lat = req.query.lat != null ? Number(req.query.lat) : undefined;
    const lng = req.query.lng != null ? Number(req.query.lng) : undefined;
    const radiusKm = Math.max(2, Math.min(20, Number(req.query.radiusKm || 8)));

    const cfg = await db.getRemoteConfig();
    if (cfg.hotspot_finder_enabled === false) {
      return res.status(403).json({
        error: 'HOTSPOT_FINDER_DISABLED',
        message: 'Demand Hotspot Finder is disabled by Admin.',
      });
    }

    const result = await locations.findDemandHotspots({ lat, lng, city, label, radiusKm, maxItems: 15 });

    if (db.isDbReady()) {
      db.query(
        `INSERT INTO location_search_logs (user_id, city, query_text, selected_name, lat, lng, radius_km, action_type, platform, areas_count)
         VALUES ($1, $2, $3, $4, $5, $6, $7, 'hotspot', 'all', $8)`,
        [
          req.driver?.id || null,
          city.slice(0, 60),
          city,
          result.center?.label || city,
          result.center?.lat || 0,
          result.center?.lng || 0,
          radiusKm,
          result.hotspots.length,
        ]
      ).catch(() => {});
    }

    res.json({ ok: true, ...result });
  } catch (err) {
    res.status(500).json({ error: 'HOTSPOTS_FETCH_FAILED', message: err.message });
  }
});

router.get('/locations/packs', optionalDriverAuth, async (req, res) => {
  try {
    const city = String(req.query.city || req.driver?.city || '').trim().toLowerCase();
    const platform = String(req.query.platform || '').trim().toLowerCase();
    const cfg = await db.getRemoteConfig();
    if (cfg.city_packs_enabled === false || !db.isDbReady()) {
      return res.json({ ok: true, enabled: cfg.city_packs_enabled !== false, packs: [] });
    }
    const resDb = await db.query(
      `SELECT id, city, pack_name, badge, description, center_name, radius_km, areas, pincodes, platform_scope
       FROM city_preset_packs
       WHERE is_active = TRUE
       ORDER BY sort_order ASC, id DESC`
    );
    let packs = resDb.rows || [];
    if (city) {
      const cityMatched = packs.filter(
        (p) =>
          String(p.city || '').toLowerCase().includes(city) ||
          city.includes(String(p.city || '').toLowerCase())
      );
      if (cityMatched.length > 0) {
        packs = cityMatched;
      }
    }
    if (platform) {
      packs = packs.filter((p) => !p.platform_scope || p.platform_scope === 'all' || p.platform_scope === platform);
    }
    res.json({ ok: true, enabled: true, packs });
  } catch (err) {
    res.status(500).json({ error: 'PACKS_FETCH_FAILED', message: err.message });
  }
});

router.post('/driver/diagnostic', requireDriverAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const entry = String(req.body?.entry || '').trim().slice(0, 420);
    if (!entry) return res.json({ ok: true });
    const row = await db.query(`SELECT diagnostic_logs FROM users WHERE id = $1`, [req.driver.id]);
    const existing = Array.isArray(row.rows[0]?.diagnostic_logs) ? row.rows[0].diagnostic_logs : [];
    const next = [{ ts: new Date().toISOString(), entry }, ...existing].slice(0, 50);
    await db.query(
      `UPDATE users SET diagnostic_logs = $1::jsonb, last_active_at = NOW() WHERE id = $2`,
      [JSON.stringify(next), req.driver.id]
    );
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: 'DIAGNOSTIC_FAILED', message: err.message });
  }
});

module.exports = router;
