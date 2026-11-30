'use strict';

const express = require('express');
const config = require('../config');
const db = require('../db');
const firebase = require('../firebase');
const {
  signSessionToken,
  optionalDriverAuth,
  requireDriverAuth,
} = require('../middleware/auth');

const router = express.Router();

async function evaluateUserPlan(user) {
  if (!user) return null;
  if (
    user.plan &&
    user.plan !== 'free' &&
    user.plan_expires_at &&
    new Date(user.plan_expires_at).getTime() < Date.now()
  ) {
    if (db.isDbReady()) {
      const updated = await db.query(
        `UPDATE users SET plan = 'free', plan_expires_at = NULL WHERE id = $1 RETURNING *`,
        [user.id]
      );
      if (updated.rows[0]) return updated.rows[0];
    }
    return { ...user, plan: 'free', plan_expires_at: null };
  }
  return user;
}

async function getTodayOrderCount(userId) {
  if (!db.isDbReady() || !userId) return 0;
  const res = await db.query(
    `SELECT COUNT(*)::int AS cnt FROM order_events
     WHERE user_id = $1 AND action = 'ACCEPTED' AND created_at >= CURRENT_DATE`,
    [userId]
  );
  return res.rows[0]?.cnt || 0;
}

function buildAccessStatus(user, remoteConfig, todayCount = 0) {
  const limit = Number(remoteConfig.free_daily_limit || 0);
  if (!user) {
    return {
      hasAccess: !remoteConfig.require_subscription,
      reason: 'guest',
      todayCount,
      freeDailyLimit: limit,
    };
  }
  if (user.status === 'blocked') {
    return { hasAccess: false, reason: 'blocked', todayCount, freeDailyLimit: limit };
  }
  if (user.photo_status === 'rejected') {
    return { hasAccess: false, reason: 'photo_rejected', todayCount, freeDailyLimit: limit };
  }
  if (!user.onboarding_completed) {
    return { hasAccess: false, reason: 'onboarding_required', todayCount, freeDailyLimit: limit };
  }
  if (!remoteConfig.require_subscription) {
    return { hasAccess: true, reason: 'free_global', todayCount, freeDailyLimit: limit };
  }
  if (user.plan && user.plan !== 'free') {
    return { hasAccess: true, reason: user.plan, todayCount, freeDailyLimit: limit };
  }
  if (limit > 0 && todayCount < limit) {
    return {
      hasAccess: true,
      reason: 'free_quota',
      remaining: limit - todayCount,
      todayCount,
      freeDailyLimit: limit,
    };
  }
  return { hasAccess: false, reason: 'upgrade_required', todayCount, freeDailyLimit: limit };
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

router.get('/bootstrap', optionalDriverAuth, async (req, res) => {
  try {
    const [remoteConfig, platformRules, subscriptionPlans] = await Promise.all([
      db.getRemoteConfig(),
      db.getPlatformRules(),
      db.getSubscriptionPlans(),
    ]);

    let user = await evaluateUserPlan(req.driver);
    let todayCount = 0;
    let notifications = [];

    if (user && db.isDbReady()) {
      await db.query('UPDATE users SET last_active_at = NOW() WHERE id = $1', [user.id]);
      todayCount = await getTodayOrderCount(user.id);
    }

    if (db.isDbReady()) {
      const notifRes = await db.query(
        `SELECT id, title, body, target_type, target_value, created_at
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
      user: db.sanitizeUser(user),
      access: buildAccessStatus(user, remoteConfig, todayCount),
      notifications,
    });
  } catch (err) {
    res.status(500).json({ error: 'BOOTSTRAP_ERROR', message: err.message });
  }
});

router.post('/auth/google', async (req, res) => {
  try {
    const { idToken, vehicleId, selectedApps, lang, appVersion, fcmToken } = req.body || {};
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

    const upsert = await db.query(
      `INSERT INTO users (
        firebase_uid, email, display_name, photo_url, role,
        vehicle_id, selected_apps, lang, app_version, fcm_token, last_active_at
      ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, NOW())
      ON CONFLICT (firebase_uid) DO UPDATE SET
        email = EXCLUDED.email,
        display_name = COALESCE(NULLIF(EXCLUDED.display_name, ''), users.display_name),
        photo_url = COALESCE(NULLIF(EXCLUDED.photo_url, ''), users.photo_url),
        vehicle_id = COALESCE(NULLIF($6, ''), users.vehicle_id),
        selected_apps = COALESCE(NULLIF($7, ''), users.selected_apps),
        lang = COALESCE(NULLIF($8, ''), users.lang),
        app_version = COALESCE(NULLIF($9, ''), users.app_version),
        fcm_token = COALESCE(NULLIF($10, ''), users.fcm_token),
        last_active_at = NOW()
      RETURNING *`,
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
      ]
    );

    let user = await evaluateUserPlan(upsert.rows[0]);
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

    const [remoteConfig, platformRules, todayCount] = await Promise.all([
      db.getRemoteConfig(),
      db.getPlatformRules(),
      getTodayOrderCount(user.id),
    ]);

    res.json({
      token,
      user: db.sanitizeUser(user),
      access: buildAccessStatus(user, remoteConfig, todayCount),
      remoteConfig,
      platformRules,
    });
  } catch (err) {
    res.status(401).json({ error: 'GOOGLE_AUTH_FAILED', message: err.message });
  }
});

router.post('/driver/fcm-token', requireDriverAuth, async (req, res) => {
  try {
    const { fcmToken, appVersion, lang, vehicleId, selectedApps } = req.body || {};
    const updated = await db.query(
      `UPDATE users SET
        fcm_token = COALESCE(NULLIF($1, ''), fcm_token),
        app_version = COALESCE(NULLIF($2, ''), app_version),
        lang = COALESCE(NULLIF($3, ''), lang),
        vehicle_id = COALESCE(NULLIF($4, ''), vehicle_id),
        selected_apps = COALESCE(NULLIF($5, ''), selected_apps),
        last_active_at = NOW()
       WHERE id = $6
       RETURNING *`,
      [fcmToken || '', appVersion || '', lang || '', vehicleId || '', selectedApps || '', req.driver.id]
    );
    res.json({ ok: true, user: updated.rows[0] });
  } catch (err) {
    res.status(500).json({ error: 'FCM_UPDATE_FAILED', message: err.message });
  }
});

router.post('/driver/sync', requireDriverAuth, async (req, res) => {
  try {
    const { vehicleId, selectedApps, lang, appVersion, totalAccepted, orderEvents } = req.body || {};

    const updated = await db.query(
      `UPDATE users SET
        vehicle_id = COALESCE(NULLIF($1, ''), vehicle_id),
        selected_apps = COALESCE(NULLIF($2, ''), selected_apps),
        lang = COALESCE(NULLIF($3, ''), lang),
        app_version = COALESCE(NULLIF($4, ''), app_version),
        total_accepted = GREATEST(total_accepted, $5::int),
        last_active_at = NOW()
       WHERE id = $6
       RETURNING *`,
      [
        vehicleId || '',
        selectedApps || '',
        lang || '',
        appVersion || '',
        Number.isFinite(Number(totalAccepted)) ? Math.max(0, Math.floor(Number(totalAccepted))) : 0,
        req.driver.id,
      ]
    );

    let inserted = 0;
    if (Array.isArray(orderEvents) && orderEvents.length > 0) {
      for (const ev of orderEvents.slice(0, 30)) {
        const logText = String(ev.logText || '').trim();
        const platform = String(ev.platform || 'unknown').toLowerCase().slice(0, 32);
        const action = String(ev.action || 'ACCEPTED').toUpperCase().slice(0, 24);
        if (!logText) continue;

        const exists = await db.query(
          `SELECT 1 FROM order_events
           WHERE user_id = $1 AND log_text = $2 AND created_at > NOW() - INTERVAL '24 hours'
           LIMIT 1`,
          [req.driver.id, logText]
        );
        if (exists.rowCount === 0) {
          await db.query(
            `INSERT INTO order_events (user_id, platform, action, fare, pickup_km, drop_km, sub_type, log_text)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8)`,
            [
              req.driver.id,
              platform,
              action,
              ev.fare != null ? Number(ev.fare) : null,
              ev.pickupKm != null ? Number(ev.pickupKm) : null,
              ev.dropKm != null ? Number(ev.dropKm) : null,
              String(ev.subType || '').slice(0, 64),
              logText.slice(0, 500),
            ]
          );
          inserted++;
        }
      }
    }

    const user = await evaluateUserPlan(updated.rows[0]);
    const [remoteConfig, platformRules, todayCount] = await Promise.all([
      db.getRemoteConfig(),
      db.getPlatformRules(),
      getTodayOrderCount(user.id),
    ]);

    res.json({
      ok: true,
      insertedEvents: inserted,
      user: db.sanitizeUser(user),
      access: buildAccessStatus(user, remoteConfig, todayCount),
      remoteConfig,
      platformRules,
    });
  } catch (err) {
    res.status(500).json({ error: 'SYNC_FAILED', message: err.message });
  }
});

router.get('/driver/me', requireDriverAuth, async (req, res) => {
  try {
    const user = await evaluateUserPlan(req.driver);
    const [remoteConfig, platformRules, todayCount] = await Promise.all([
      db.getRemoteConfig(),
      db.getPlatformRules(),
      getTodayOrderCount(user.id),
    ]);
    res.json({
      user: db.sanitizeUser(user),
      access: buildAccessStatus(user, remoteConfig, todayCount),
      remoteConfig,
      platformRules,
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
      `SELECT id, title, body, target_type, target_value, created_at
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

module.exports = router;
