'use strict';

const express = require('express');
const config = require('../config');
const db = require('../db');
const firebase = require('../firebase');
const { notifyDriver, alertEmitter } = require('../notify');
const { expireStalePlans, evaluateUserPlan } = require('../access');
const { runExpiryReminderJob, getReminderStatus, parseReminderStagesAsc } = require('../reminders');
const { parseRadiusPresets, suggestLocations, expandNearbyLocations } = require('../locations');
const {
  signSessionToken,
  safeEqual,
  requireAdminAuth,
} = require('../middleware/auth');

const router = express.Router();

router.post('/login', async (req, res) => {
  try {
    const { email, password, firebaseIdToken } = req.body || {};

    if (firebaseIdToken) {
      if (!firebase.isFirebaseReady()) {
        return res.status(503).json({ error: 'FIREBASE_NOT_READY', message: 'Firebase Admin not configured.' });
      }
      const fbUser = await firebase.verifyIdToken(firebaseIdToken);
      const fbEmail = (fbUser.email || '').toLowerCase();
      if (!fbEmail || !config.adminEmails.includes(fbEmail)) {
        return res.status(403).json({ error: 'NOT_ADMIN', message: 'This Google account is not an admin.' });
      }
      const token = signSessionToken({ email: fbEmail, uid: fbUser.uid, role: 'admin' }, '7d');
      return res.json({ token, admin: { email: fbEmail, name: fbUser.name || 'Admin' } });
    }

    const inputEmail = String(email || '').trim().toLowerCase();
    const expectedEmail = config.adminEmail.toLowerCase();
    const inputPass = String(password || '');

    if (!safeEqual(inputEmail, expectedEmail) || !safeEqual(inputPass, config.adminPassword)) {
      return res.status(401).json({ error: 'INVALID_CREDENTIALS', message: 'Invalid admin email or password.' });
    }

    const token = signSessionToken({ email: expectedEmail, role: 'admin' }, '7d');
    return res.json({ token, admin: { email: expectedEmail, name: 'RIDOVEXA Admin' } });
  } catch (err) {
    return res.status(401).json({ error: 'LOGIN_FAILED', message: err.message });
  }
});

router.get('/version', async (_req, res) => {
  try {
    const c = await db.getRemoteConfig();
    res.json({
      ok: true,
      min_admin_version_code: Number(c.min_admin_version_code || 1),
      latest_admin_version_code: Number(c.latest_admin_version_code || 1),
      latest_admin_version_name: String(c.latest_admin_version_name || '1.0.0'),
      admin_force_update: c.admin_force_update === true,
      admin_apk_download_url: String(c.admin_apk_download_url || ''),
    });
  } catch (err) {
    res.status(500).json({ error: 'ADMIN_VERSION_FAILED', message: err.message });
  }
});

router.use(requireAdminAuth);

router.get('/overview', async (_req, res) => {
  try {
    if (!db.isDbReady()) {
      return res.json({
        dbReady: false,
        firebaseReady: firebase.isFirebaseReady(),
        stats: {
          totalUsers: 0,
          active24h: 0,
          blockedUsers: 0,
          fcmReadyUsers: 0,
          totalAccepted: 0,
          ordersToday: 0,
        },
        platformBreakdown: [],
        planBreakdown: [],
        recentOrders: [],
      });
    }

    await expireStalePlans();

    const [
      userCounts,
      orderCounts,
      platformBreakdown,
      planBreakdown,
      recentOrders,
    ] = await Promise.all([
      db.query(`
        SELECT
          COUNT(*)::int AS total_users,
          COUNT(*) FILTER (WHERE last_active_at >= NOW() - INTERVAL '24 hours')::int AS active_24h,
          COUNT(*) FILTER (WHERE status = 'blocked')::int AS blocked_users,
          COUNT(*) FILTER (WHERE fcm_token <> '')::int AS fcm_ready_users,
          COALESCE(SUM(total_accepted), 0)::int AS sum_user_accepted
        FROM users
      `),
      db.query(`
        SELECT
          COUNT(*) FILTER (WHERE action = 'ACCEPTED' AND COALESCE(log_text, '') !~* '(WAIT:|SKIP:|RETRY:)')::int AS total_events_accepted,
          COUNT(*) FILTER (WHERE action = 'ACCEPTED' AND COALESCE(log_text, '') !~* '(WAIT:|SKIP:|RETRY:)' AND created_at >= CURRENT_DATE)::int AS orders_today
        FROM order_events
      `),
      db.query(`
        SELECT platform, COUNT(*)::int AS count
        FROM order_events
        WHERE action = 'ACCEPTED' AND COALESCE(log_text, '') !~* '(WAIT:|SKIP:|RETRY:)'
        GROUP BY platform
        ORDER BY count DESC
      `),
      db.query(`
        SELECT plan, COUNT(*)::int AS count
        FROM users
        GROUP BY plan
        ORDER BY count DESC
      `),
      db.query(`
        SELECT oe.*, u.display_name, u.email
        FROM order_events oe
        LEFT JOIN users u ON u.id = oe.user_id
        WHERE oe.action = 'ACCEPTED' AND COALESCE(oe.log_text, '') !~* '(WAIT:|SKIP:|RETRY:)'
        ORDER BY oe.created_at DESC
        LIMIT 15
      `),
    ]);

    const uc = userCounts.rows[0] || {};
    const oc = orderCounts.rows[0] || {};

    res.json({
      dbReady: true,
      firebaseReady: firebase.isFirebaseReady(),
      stats: {
        totalUsers: uc.total_users || 0,
        active24h: uc.active_24h || 0,
        blockedUsers: uc.blocked_users || 0,
        fcmReadyUsers: uc.fcm_ready_users || 0,
        totalAccepted: Math.max(uc.sum_user_accepted || 0, oc.total_events_accepted || 0),
        ordersToday: oc.orders_today || 0,
      },
      platformBreakdown: platformBreakdown.rows,
      planBreakdown: planBreakdown.rows,
      recentOrders: recentOrders.rows,
    });
  } catch (err) {
    res.status(500).json({ error: 'OVERVIEW_FAILED', message: err.message });
  }
});

router.get('/users', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.json({ users: [] });
    await expireStalePlans();
    const q = String(req.query.q || '').trim().toLowerCase();
    const status = String(req.query.status || '').trim();
    const plan = String(req.query.plan || '').trim();

    const conditions = [];
    const params = [];

    if (q) {
      params.push(`%${q}%`);
      conditions.push(
        `(LOWER(email) LIKE $${params.length} OR LOWER(display_name) LIKE $${params.length} OR LOWER(city) LIKE $${params.length} OR mobile LIKE $${params.length})`
      );
    }
    if (status && ['active', 'blocked'].includes(status)) {
      params.push(status);
      conditions.push(`status = $${params.length}`);
    }
    if (plan && ['free', 'trial', 'vip'].includes(plan)) {
      params.push(plan);
      conditions.push(`plan = $${params.length}`);
    }

    const where = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';
    const result = await db.query(
      `SELECT id, firebase_uid, email, display_name, mobile, city, photo_url,
              (photo_data <> '') AS has_selfie,
              onboarding_completed, photo_status, photo_reject_reason,
              photo_liveness_verified, photo_liveness_method,
              referral_code, referred_by, referral_count,
              role, status, plan, plan_expires_at, plan_started_at,
              plan_source, active_key_code, welcome_trial_granted,
              vehicle_id, selected_apps, disabled_apps, lang,
              (fcm_token <> '') AS has_fcm, app_version,
              GREATEST(
                total_accepted,
                COALESCE((SELECT COUNT(*)::int FROM order_events oe WHERE oe.user_id = users.id AND oe.action = 'ACCEPTED' AND COALESCE(oe.log_text, '') !~* '(WAIT:|SKIP:|RETRY:)'), 0)
              ) AS total_accepted,
              last_active_at, created_at
       FROM users ${where}
       ORDER BY last_active_at DESC
       LIMIT 200`,
      params
    );
    const users = result.rows.map((u) => {
      const normalized = {
        ...u,
        disabled_apps: db.normalizeDisabledApps(u.disabled_apps),
      };
      if (normalized.has_selfie && !String(normalized.photo_url || '').includes('/api/media/user-photo/')) {
        const ver = normalized.last_active_at ? new Date(normalized.last_active_at).getTime() : Date.now();
        return { ...normalized, photo_url: `${config.publicBaseUrl}/api/media/user-photo/${normalized.id}?v=${ver}` };
      }
      return normalized;
    });
    res.json({ users });
  } catch (err) {
    res.status(500).json({ error: 'USERS_FETCH_FAILED', message: err.message });
  }
});

router.get('/users/:id/orders', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.json({ ok: true, orders: [] });
    const userId = Number(req.params.id);
    if (!Number.isInteger(userId) || userId <= 0) return res.status(400).json({ error: 'INVALID_ID' });

    const [uRes, ordRes] = await Promise.all([
      db.query(
        `SELECT id, display_name, email, mobile, city, vehicle_id, total_accepted
         FROM users WHERE id = $1`,
        [userId]
      ),
      db.query(
        `SELECT *
         FROM order_events
         WHERE user_id = $1
           AND action = 'ACCEPTED'
           AND COALESCE(log_text, '') !~* '(WAIT:|SKIP:|RETRY:)'
         ORDER BY COALESCE(accepted_at, created_at) DESC, id DESC
         LIMIT 200`,
        [userId]
      ),
    ]);
    if (!uRes.rows[0]) return res.status(404).json({ error: 'USER_NOT_FOUND' });
    res.json({ ok: true, user: uRes.rows[0], orders: ordRes.rows });
  } catch (err) {
    res.status(500).json({ error: 'USER_ORDERS_FAILED', message: err.message });
  }
});

router.get('/users/:id/diagnostics', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.json({ ok: true, diagnostics: [] });
    const userId = Number(req.params.id);
    if (!Number.isInteger(userId) || userId <= 0) return res.status(400).json({ error: 'INVALID_ID' });
    const q = await db.query(
      `SELECT id, display_name, email, app_version, selected_apps, vehicle_id, diagnostic_logs
       FROM users WHERE id = $1`,
      [userId]
    );
    if (!q.rows[0]) return res.status(404).json({ error: 'USER_NOT_FOUND' });
    res.json({
      ok: true,
      user: {
        id: q.rows[0].id,
        display_name: q.rows[0].display_name,
        email: q.rows[0].email,
        app_version: q.rows[0].app_version,
        selected_apps: q.rows[0].selected_apps,
        vehicle_id: q.rows[0].vehicle_id,
      },
      diagnostics: Array.isArray(q.rows[0].diagnostic_logs) ? q.rows[0].diagnostic_logs : [],
    });
  } catch (err) {
    res.status(500).json({ error: 'DIAGNOSTICS_FAILED', message: err.message });
  }
});

router.patch('/users/:id', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const userId = Number(req.params.id);
    if (!Number.isInteger(userId) || userId <= 0) {
      return res.status(400).json({ error: 'INVALID_ID' });
    }

    const {
      status,
      plan,
      planExpiresDays,
      planExpiresDeltaDays,
      resetAccepted,
      photoStatus,
      photoRejectReason,
      city,
      disabledApps,
      appAccess,
    } = req.body || {};
    const updates = [];
    const params = [];

    if (disabledApps !== undefined) {
      const cleanDisabled = db.normalizeDisabledApps(disabledApps);
      params.push(JSON.stringify(cleanDisabled));
      updates.push(`disabled_apps = $${params.length}::jsonb`);
    } else if (appAccess && typeof appAccess === 'object' && !Array.isArray(appAccess)) {
      const curRes = await db.query('SELECT disabled_apps FROM users WHERE id = $1', [userId]);
      if (!curRes.rows[0]) {
        return res.status(404).json({ error: 'USER_NOT_FOUND' });
      }
      const disabledSet = new Set(db.normalizeDisabledApps(curRes.rows[0].disabled_apps));
      let touched = false;
      for (const [rawKey, rawVal] of Object.entries(appAccess)) {
        const key = String(rawKey || '').trim().toLowerCase();
        if (!['porter', 'rapido', 'ola', 'uber'].includes(key) || typeof rawVal !== 'boolean') {
          continue;
        }
        touched = true;
        if (rawVal) {
          disabledSet.delete(key);
        } else {
          disabledSet.add(key);
        }
      }
      if (touched) {
        const cleanDisabled = db.normalizeDisabledApps(Array.from(disabledSet));
        params.push(JSON.stringify(cleanDisabled));
        updates.push(`disabled_apps = $${params.length}::jsonb`);
      }
    }

    if (city !== undefined) {
      params.push(String(city || '').trim().slice(0, 80));
      updates.push(`city = $${params.length}`);
    }
    if (status && ['active', 'blocked'].includes(status)) {
      params.push(status);
      updates.push(`status = $${params.length}`);
    }
    if (plan && ['free', 'trial', 'vip'].includes(plan)) {
      params.push(plan);
      updates.push(`plan = $${params.length}`);
      if (plan === 'free') {
        updates.push(`plan_expires_at = NULL`);
        updates.push(`plan_started_at = NULL`);
        updates.push(`plan_source = ''`);
        updates.push(`active_key_code = ''`);
      } else {
        updates.push(`plan_started_at = NOW()`);
        updates.push(`active_key_code = ''`);
        updates.push(`last_expiry_reminder_stage = ''`);
        params.push(`Admin Update (${plan.toUpperCase()})`);
        updates.push(`plan_source = $${params.length}`);
        if (planExpiresDays !== undefined) {
          const days = Number(planExpiresDays);
          if (Number.isFinite(days) && days > 0) {
            params.push(days);
            updates.push(`plan_expires_at = NOW() + ($${params.length}::int * INTERVAL '1 day')`);
          } else {
            updates.push(`plan_expires_at = NULL`);
          }
        }
      }
    }
    if (planExpiresDeltaDays !== undefined) {
      const delta = Math.trunc(Number(planExpiresDeltaDays));
      if (Number.isFinite(delta) && delta !== 0) {
        if (!plan && delta > 0) {
          updates.push(`plan = CASE WHEN plan = 'free' THEN 'trial' ELSE plan END`);
          updates.push(`plan_started_at = COALESCE(plan_started_at, NOW())`);
          updates.push(`plan_source = CASE WHEN COALESCE(plan_source, '') = '' THEN 'Admin Grant' ELSE plan_source END`);
        }
        if (delta > 0) {
          updates.push(`last_expiry_reminder_stage = ''`);
        }
        params.push(delta);
        updates.push(
          `plan_expires_at = (CASE WHEN plan_expires_at IS NOT NULL AND plan_expires_at > NOW() THEN plan_expires_at ELSE NOW() END) + ($${params.length}::int * INTERVAL '1 day')`
        );
      }
    }
    if (photoStatus && ['pending', 'approved', 'rejected'].includes(photoStatus)) {
      params.push(photoStatus);
      updates.push(`photo_status = $${params.length}`);
      if (photoStatus === 'rejected') {
        const reason = String(
          photoRejectReason || 'Please upload a real human selfie photo to continue using RIDOVEXA.'
        ).trim();
        params.push(reason);
        updates.push(`photo_reject_reason = $${params.length}`);
        updates.push(`photo_liveness_verified = FALSE`);
        updates.push(`photo_liveness_method = ''`);
      } else {
        updates.push(`photo_reject_reason = ''`);
      }
    }
    if (resetAccepted === true) {
      updates.push(`total_accepted = 0`);
    }

    if (updates.length === 0) {
      return res.status(400).json({ error: 'NO_VALID_FIELDS' });
    }

    params.push(userId);
    const result = await db.query(
      `UPDATE users SET ${updates.join(', ')} WHERE id = $${params.length} RETURNING *`,
      params
    );
    let updatedUser = result.rows[0];
    if (!updatedUser) {
      return res.status(404).json({ error: 'USER_NOT_FOUND' });
    }

    // Immediately downgrade to free if plan_expires_at fell into the past
    updatedUser = await evaluateUserPlan(updatedUser);

    // Notify driver via FCM on important account/plan/photo changes
    if (updatedUser) {
      if (photoStatus === 'rejected') {
        await notifyDriver({
          userId: updatedUser.id,
          fcmToken: updatedUser.fcm_token,
          title: 'Real Human Photo Required',
          body: updatedUser.photo_reject_reason || 'Please upload a real human selfie to unlock your account.',
          actionType: 'photo_rejected',
          actionPayload: { userId: updatedUser.id, reason: updatedUser.photo_reject_reason || '' },
          createdBy: req.admin?.email || 'admin',
        });
      } else if (photoStatus === 'approved') {
        await notifyDriver({
          userId: updatedUser.id,
          fcmToken: updatedUser.fcm_token,
          title: 'Selfie Photo Approved ✓',
          body: 'Your driver KYC photo has been verified by admin.',
          actionType: 'open_profile',
          actionPayload: { userId: updatedUser.id },
          createdBy: req.admin?.email || 'admin',
        });
      } else if (plan !== undefined || planExpiresDeltaDays !== undefined || status !== undefined) {
        const isBlocked = status === 'blocked';
        const isUnblocked = status === 'active';
        const title = isBlocked
          ? 'Account Suspended'
          : isUnblocked
          ? 'Account Activated ✓'
          : updatedUser.plan === 'free'
          ? 'Plan Expired / Revoked'
          : `${String(updatedUser.plan).toUpperCase()} Plan Updated`;
        const body = isBlocked
          ? 'Your RIDOVEXA account has been suspended by admin. Tap to contact support.'
          : isUnblocked
          ? 'Your RIDOVEXA account has been reactivated. You can use all services now.'
          : updatedUser.plan === 'free'
          ? 'Your plan is now inactive. Activate a plan or key to use RIDOVEXA services.'
          : 'Your subscription validity has been updated by admin.';
        const actionType = isBlocked
          ? 'open_ticket'
          : isUnblocked
          ? 'account_unblocked'
          : 'open_plans';
        await notifyDriver({
          userId: updatedUser.id,
          fcmToken: updatedUser.fcm_token,
          title,
          body,
          actionType,
          actionPayload: { userId: updatedUser.id, plan: updatedUser.plan, status: updatedUser.status },
          createdBy: req.admin?.email || 'admin',
        });
      }
    }

    res.json({ ok: true, user: db.sanitizeUser(updatedUser) });
  } catch (err) {
    res.status(500).json({ error: 'USER_UPDATE_FAILED', message: err.message });
  }
});

router.get('/config', async (_req, res) => {
  try {
    const remoteConfig = await db.getRemoteConfig();
    res.json({ remoteConfig });
  } catch (err) {
    res.status(500).json({ error: 'CONFIG_FETCH_FAILED', message: err.message });
  }
});

router.put('/config', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const body = req.body || {};

    const result = await db.query(
      `UPDATE remote_config SET
        maintenance_mode = COALESCE($1, maintenance_mode),
        maintenance_message = COALESCE($2, maintenance_message),
        min_app_version_code = COALESCE($3, min_app_version_code),
        latest_app_version_code = COALESCE($4, latest_app_version_code),
        latest_app_version_name = COALESCE($5, latest_app_version_name),
        force_update = COALESCE($6, force_update),
        apk_download_url = COALESCE($7, apk_download_url),
        live_web_url = COALESCE($8, live_web_url),
        announcement_enabled = COALESCE($9, announcement_enabled),
        announcement_title = COALESCE($10, announcement_title),
        announcement_body = COALESCE($11, announcement_body),
        announcement_type = COALESCE($12, announcement_type),
        require_subscription = COALESCE($13, require_subscription),
        free_daily_limit = COALESCE($14, 0),
        payment_gateway = COALESCE($15, payment_gateway),
        referral_enabled = COALESCE($16, referral_enabled),
        referral_referrer_days = COALESCE($17, referral_referrer_days),
        referral_referee_days = COALESCE($18, referral_referee_days),
        referral_reward_on = COALESCE($19, referral_reward_on),
        new_user_trial_days = COALESCE($20, new_user_trial_days),
        admin_alert_settings = COALESCE($21::jsonb, admin_alert_settings),
        ticket_support_enabled = COALESCE($22, ticket_support_enabled),
        call_support_enabled = COALESCE($23, call_support_enabled),
        support_phone = COALESCE($24, support_phone),
        whatsapp_support_enabled = COALESCE($25, whatsapp_support_enabled),
        support_whatsapp = COALESCE($26, support_whatsapp),
        whatsapp_prefill = COALESCE($27, whatsapp_prefill),
        floating_hud_enabled = COALESCE($28, floating_hud_enabled),
        single_device_lock_enabled = COALESCE($29, single_device_lock_enabled),
        single_device_mode = COALESCE($30, single_device_mode),
        auto_expiry_reminder_enabled = COALESCE($31, auto_expiry_reminder_enabled),
        expiry_reminder_hours = COALESCE($32, expiry_reminder_hours),
        expiry_reminder_title = COALESCE($33, expiry_reminder_title),
        expiry_reminder_body = COALESCE($34, expiry_reminder_body),
        oem_guide_enabled = COALESCE($35, oem_guide_enabled),
        min_admin_version_code = COALESCE($36, min_admin_version_code),
        latest_admin_version_code = COALESCE($37, latest_admin_version_code),
        latest_admin_version_name = COALESCE($38, latest_admin_version_name),
        admin_force_update = COALESCE($39, admin_force_update),
        admin_apk_download_url = COALESCE($40, admin_apk_download_url),
        smart_location_enabled = COALESCE($41, smart_location_enabled),
        location_default_radius_km = COALESCE($42, location_default_radius_km),
        location_allow_driver_radius = COALESCE($43, location_allow_driver_radius),
        location_radius_presets = COALESCE($44, location_radius_presets),
        location_max_areas = COALESCE($45, location_max_areas),
        smart_location_platforms = COALESCE($46::jsonb, smart_location_platforms),
        go_home_enabled = COALESCE($47, go_home_enabled),
        pincode_alias_enabled = COALESCE($48, pincode_alias_enabled),
        hub_presets_enabled = COALESCE($49, hub_presets_enabled),
        hotspot_finder_enabled = COALESCE($50, hotspot_finder_enabled),
        city_packs_enabled = COALESCE($51, city_packs_enabled),
        face_liveness_enabled = COALESCE($52, face_liveness_enabled),
        face_liveness_blink_required = COALESCE($53, face_liveness_blink_required),
        face_liveness_auto_approve = COALESCE($54, face_liveness_auto_approve),
        updated_at = NOW()
       WHERE id = 1
       RETURNING *`,
      [
        typeof body.maintenance_mode === 'boolean' ? body.maintenance_mode : null,
        body.maintenance_message !== undefined ? String(body.maintenance_message) : null,
        body.min_app_version_code != null ? Math.max(1, Number(body.min_app_version_code)) : null,
        body.latest_app_version_code != null ? Math.max(1, Number(body.latest_app_version_code)) : null,
        body.latest_app_version_name !== undefined ? String(body.latest_app_version_name) : null,
        typeof body.force_update === 'boolean' ? body.force_update : null,
        body.apk_download_url !== undefined ? String(body.apk_download_url).trim() : null,
        body.live_web_url !== undefined ? String(body.live_web_url).trim() : null,
        typeof body.announcement_enabled === 'boolean' ? body.announcement_enabled : null,
        body.announcement_title !== undefined ? String(body.announcement_title) : null,
        body.announcement_body !== undefined ? String(body.announcement_body) : null,
        ['info', 'warning', 'promo'].includes(body.announcement_type) ? body.announcement_type : null,
        typeof body.require_subscription === 'boolean' ? body.require_subscription : null,
        0,
        ['ekqr', 'eaglepay'].includes(String(body.payment_gateway || '').toLowerCase())
          ? String(body.payment_gateway).toLowerCase()
          : null,
        typeof body.referral_enabled === 'boolean' ? body.referral_enabled : null,
        body.referral_referrer_days != null ? Math.max(0, Number(body.referral_referrer_days)) : null,
        body.referral_referee_days != null ? Math.max(0, Number(body.referral_referee_days)) : null,
        ['onboarding', 'first_payment'].includes(String(body.referral_reward_on || ''))
          ? String(body.referral_reward_on)
          : null,
        body.new_user_trial_days != null
          ? Math.max(0, Math.min(365, Math.trunc(Number(body.new_user_trial_days) || 0)))
          : null,
        body.admin_alert_settings && typeof body.admin_alert_settings === 'object'
          ? JSON.stringify(body.admin_alert_settings)
          : null,
        typeof body.ticket_support_enabled === 'boolean' ? body.ticket_support_enabled : null,
        typeof body.call_support_enabled === 'boolean' ? body.call_support_enabled : null,
        body.support_phone !== undefined ? String(body.support_phone).trim().slice(0, 40) : null,
        typeof body.whatsapp_support_enabled === 'boolean' ? body.whatsapp_support_enabled : null,
        body.support_whatsapp !== undefined ? String(body.support_whatsapp).trim().slice(0, 40) : null,
        body.whatsapp_prefill !== undefined ? String(body.whatsapp_prefill).trim().slice(0, 300) : null,
        typeof body.floating_hud_enabled === 'boolean' ? body.floating_hud_enabled : null,
        typeof body.single_device_lock_enabled === 'boolean' ? body.single_device_lock_enabled : null,
        ['kick_previous', 'strict'].includes(String(body.single_device_mode || '').toLowerCase())
          ? String(body.single_device_mode).toLowerCase()
          : null,
        typeof body.auto_expiry_reminder_enabled === 'boolean' ? body.auto_expiry_reminder_enabled : null,
        body.expiry_reminder_hours !== undefined
          ? parseReminderStagesAsc(body.expiry_reminder_hours).reverse().join(',')
          : null,
        body.expiry_reminder_title !== undefined
          ? String(body.expiry_reminder_title).trim().slice(0, 180)
          : null,
        body.expiry_reminder_body !== undefined
          ? String(body.expiry_reminder_body).trim().slice(0, 400)
          : null,
        typeof body.oem_guide_enabled === 'boolean' ? body.oem_guide_enabled : null,
        body.min_admin_version_code != null ? Math.max(1, Number(body.min_admin_version_code)) : null,
        body.latest_admin_version_code != null ? Math.max(1, Number(body.latest_admin_version_code)) : null,
        body.latest_admin_version_name !== undefined ? String(body.latest_admin_version_name).trim() : null,
        typeof body.admin_force_update === 'boolean' ? body.admin_force_update : null,
        body.admin_apk_download_url !== undefined ? String(body.admin_apk_download_url).trim() : null,
        typeof body.smart_location_enabled === 'boolean' ? body.smart_location_enabled : null,
        body.location_default_radius_km != null
          ? Math.max(1, Math.min(25, Math.round(Number(body.location_default_radius_km) * 10) / 10))
          : null,
        typeof body.location_allow_driver_radius === 'boolean' ? body.location_allow_driver_radius : null,
        body.location_radius_presets !== undefined
          ? parseRadiusPresets(body.location_radius_presets).join(',')
          : null,
        body.location_max_areas != null
          ? Math.max(5, Math.min(50, Math.trunc(Number(body.location_max_areas) || 20)))
          : null,
        body.smart_location_platforms && typeof body.smart_location_platforms === 'object'
          ? JSON.stringify({
              porter: body.smart_location_platforms.porter !== false,
              rapido: body.smart_location_platforms.rapido !== false,
              ola: body.smart_location_platforms.ola !== false,
              uber: body.smart_location_platforms.uber !== false,
            })
          : null,
        typeof body.go_home_enabled === 'boolean' ? body.go_home_enabled : null,
        typeof body.pincode_alias_enabled === 'boolean' ? body.pincode_alias_enabled : null,
        typeof body.hub_presets_enabled === 'boolean' ? body.hub_presets_enabled : null,
        typeof body.hotspot_finder_enabled === 'boolean' ? body.hotspot_finder_enabled : null,
        typeof body.city_packs_enabled === 'boolean' ? body.city_packs_enabled : null,
        typeof body.face_liveness_enabled === 'boolean' ? body.face_liveness_enabled : null,
        typeof body.face_liveness_blink_required === 'boolean' ? body.face_liveness_blink_required : null,
        typeof body.face_liveness_auto_approve === 'boolean' ? body.face_liveness_auto_approve : null,
      ]
    );
    res.json({ ok: true, remoteConfig: result.rows[0] });
  } catch (err) {
    res.status(500).json({ error: 'CONFIG_UPDATE_FAILED', message: err.message });
  }
});

router.get('/rules', async (_req, res) => {
  try {
    const platformRules = await db.getPlatformRules();
    res.json({ platformRules });
  } catch (err) {
    res.status(500).json({ error: 'RULES_FETCH_FAILED', message: err.message });
  }
});

router.put('/rules/:key', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const key = String(req.params.key || '').toLowerCase();
    if (!['porter', 'rapido', 'ola', 'uber'].includes(key)) {
      return res.status(400).json({ error: 'INVALID_PLATFORM_KEY' });
    }

    const body = req.body || {};
    const toList = (val) => {
      if (Array.isArray(val)) return val.map((x) => String(x).trim()).filter(Boolean);
      if (typeof val === 'string') return val.split(',').map((x) => x.trim()).filter(Boolean);
      return null;
    };

    const altPkgs = toList(body.alt_packages);
    const acceptKws = toList(body.accept_keywords);
    const rejectKws = toList(body.reject_keywords);

    const result = await db.query(
      `UPDATE platform_rules SET
        display_name = COALESCE($1, display_name),
        default_package = COALESCE($2, default_package),
        alt_packages = COALESCE($3::jsonb, alt_packages),
        accept_keywords = COALESCE($4::jsonb, accept_keywords),
        reject_keywords = COALESCE($5::jsonb, reject_keywords),
        accept_mode = COALESCE($6, accept_mode),
        globally_enabled = COALESCE($7, globally_enabled),
        cooldown_ms = COALESCE($8, cooldown_ms),
        updated_at = NOW()
       WHERE key_name = $9
       RETURNING *`,
      [
        body.display_name ? String(body.display_name).trim() : null,
        body.default_package ? String(body.default_package).trim() : null,
        altPkgs ? JSON.stringify(altPkgs) : null,
        acceptKws ? JSON.stringify(acceptKws) : null,
        rejectKws ? JSON.stringify(rejectKws) : null,
        ['swipe', 'tap'].includes(body.accept_mode) ? body.accept_mode : null,
        typeof body.globally_enabled === 'boolean' ? body.globally_enabled : null,
        body.cooldown_ms != null ? Math.max(800, Number(body.cooldown_ms)) : null,
        key,
      ]
    );
    res.json({ ok: true, rule: result.rows[0] });
  } catch (err) {
    res.status(500).json({ error: 'RULE_UPDATE_FAILED', message: err.message });
  }
});

router.get('/orders', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.json({ orders: [] });
    const limit = Math.min(200, Math.max(10, Number(req.query.limit || 80)));
    const result = await db.query(
      `SELECT oe.*, u.display_name, u.email
       FROM order_events oe
       LEFT JOIN users u ON u.id = oe.user_id
       WHERE oe.action = 'ACCEPTED'
         AND COALESCE(oe.log_text, '') !~* '(WAIT:|SKIP:|RETRY:)'
       ORDER BY oe.created_at DESC
       LIMIT $1`,
      [limit]
    );
    res.json({ orders: result.rows });
  } catch (err) {
    res.status(500).json({ error: 'ORDERS_FETCH_FAILED', message: err.message });
  }
});

router.post('/orders/cleanup', async (_req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const summary = await db.cleanPollutedOrderData();
    res.json({ ok: true, ...summary });
  } catch (err) {
    res.status(500).json({ error: 'CLEANUP_FAILED', message: err.message });
  }
});

router.get('/notifications', async (_req, res) => {
  try {
    if (!db.isDbReady()) return res.json({ notifications: [] });
    const result = await db.query(
      `SELECT * FROM push_notifications ORDER BY created_at DESC LIMIT 50`
    );
    res.json({ notifications: result.rows });
  } catch (err) {
    res.status(500).json({ error: 'NOTIF_HISTORY_FAILED', message: err.message });
  }
});

router.post('/notifications/send', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const {
      title,
      body,
      targetType = 'all',
      targetValue = '',
      actionType = 'none',
      actionUrl = '',
      actionPayload = {},
    } = req.body || {};

    if (!title || !body) {
      return res.status(400).json({ error: 'MISSING_FIELDS', message: 'Title and body are required.' });
    }
    if (!['all', 'plan', 'user'].includes(targetType)) {
      return res.status(400).json({ error: 'INVALID_TARGET' });
    }
    const validActions = ['none', 'open_plans', 'open_ticket', 'open_profile', 'app_update', 'open_url'];
    const safeAction = validActions.includes(String(actionType || 'none')) ? String(actionType) : 'none';
    const payloadObj =
      actionPayload && typeof actionPayload === 'object' ? { ...actionPayload } : {};
    if (actionUrl && String(actionUrl).trim()) {
      payloadObj.url = String(actionUrl).trim();
    }

    let tokenQuery = `SELECT id, fcm_token FROM users WHERE fcm_token <> '' AND status = 'active'`;
    const params = [];

    if (targetType === 'plan') {
      params.push(String(targetValue || 'free'));
      tokenQuery += ` AND plan = $1`;
    } else if (targetType === 'user') {
      params.push(Number(targetValue || 0));
      tokenQuery += ` AND id = $1`;
    }

    const tokenRes = await db.query(tokenQuery, params);
    const tokens = tokenRes.rows.map((r) => r.fcm_token);

    let pushResult = { ok: false, sentCount: 0, failedCount: 0, error: 'No devices with FCM token' };
    if (tokens.length > 0) {
      const fcmData = {
        type: safeAction === 'none' ? 'admin_broadcast' : safeAction,
        actionType: safeAction,
        targetType,
        targetValue: String(targetValue || ''),
      };
      if (payloadObj.url) fcmData.url = String(payloadObj.url);
      pushResult = await firebase.sendPush({
        tokens,
        title: String(title).trim(),
        body: String(body).trim(),
        data: fcmData,
      });

      if (Array.isArray(pushResult.invalidTokens) && pushResult.invalidTokens.length > 0) {
        await db.query(
          `UPDATE users SET fcm_token = '' WHERE fcm_token = ANY($1::text[])`,
          [pushResult.invalidTokens]
        );
      }
    }

    const savedRow = await db.recordUserNotification({
      title: String(title).trim(),
      body: String(body).trim(),
      targetType,
      targetValue: String(targetValue || ''),
      actionType: safeAction,
      actionPayload: payloadObj,
      sentCount: pushResult.sentCount || 0,
      failedCount: pushResult.failedCount || 0,
      createdBy: req.admin?.email || 'admin',
    });

    res.json({
      ok: true,
      notification: savedRow,
      targetedDevices: tokens.length,
      pushResult,
    });
  } catch (err) {
    res.status(500).json({ error: 'PUSH_SEND_FAILED', message: err.message });
  }
});

// ── Admin Operating Cities CRUD ──────────────────────────────────────────────

router.get('/cities', async (_req, res) => {
  try {
    if (!db.isDbReady()) return res.json({ ok: true, cities: [] });
    const result = await db.query(
      `SELECT c.*,
              COUNT(u.id)::int AS driver_count
       FROM cities c
       LEFT JOIN users u ON LOWER(TRIM(u.city)) = LOWER(TRIM(c.name))
       GROUP BY c.id
       ORDER BY c.sort_order ASC, c.name ASC, c.id ASC`
    );
    res.json({ ok: true, cities: result.rows });
  } catch (err) {
    res.status(500).json({ error: 'CITIES_FETCH_FAILED', message: err.message });
  }
});

router.post('/cities', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const body = req.body || {};
    const name = String(body.name || '').trim().slice(0, 80);
    if (name.length < 2) {
      return res.status(400).json({ error: 'INVALID_CITY', message: 'City name must be at least 2 characters.' });
    }
    const isActive = body.is_active !== false;
    const sortOrder = Number.isFinite(Number(body.sort_order)) ? Math.trunc(Number(body.sort_order)) : 10;

    const existing = await db.query(
      `SELECT id FROM cities WHERE LOWER(TRIM(name)) = LOWER($1) LIMIT 1`,
      [name]
    );
    if (existing.rows[0]) {
      return res.status(409).json({ error: 'DUPLICATE_CITY', message: `"${name}" already exists.` });
    }

    const inserted = await db.query(
      `INSERT INTO cities (name, is_active, sort_order) VALUES ($1, $2, $3) RETURNING *`,
      [name, isActive, sortOrder]
    );
    res.status(201).json({ ok: true, city: inserted.rows[0] });
  } catch (err) {
    res.status(500).json({ error: 'CITY_CREATE_FAILED', message: err.message });
  }
});

router.put('/cities/:id', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) return res.status(400).json({ error: 'INVALID_ID' });

    const curRes = await db.query(`SELECT * FROM cities WHERE id = $1`, [id]);
    const current = curRes.rows[0];
    if (!current) return res.status(404).json({ error: 'CITY_NOT_FOUND' });

    const body = req.body || {};
    const nextName = body.name !== undefined ? String(body.name).trim().slice(0, 80) : null;
    if (nextName !== null && nextName.length < 2) {
      return res.status(400).json({ error: 'INVALID_CITY', message: 'City name cannot be empty.' });
    }
    if (nextName && nextName.toLowerCase() !== current.name.toLowerCase()) {
      const dup = await db.query(
        `SELECT id FROM cities WHERE LOWER(TRIM(name)) = LOWER($1) AND id <> $2 LIMIT 1`,
        [nextName, id]
      );
      if (dup.rows[0]) {
        return res.status(409).json({ error: 'DUPLICATE_CITY', message: `"${nextName}" already exists.` });
      }
    }

    const updated = await db.query(
      `UPDATE cities SET
         name = COALESCE($1, name),
         is_active = COALESCE($2, is_active),
         sort_order = COALESCE($3, sort_order)
       WHERE id = $4
       RETURNING *`,
      [
        nextName,
        typeof body.is_active === 'boolean' ? body.is_active : null,
        body.sort_order != null && Number.isFinite(Number(body.sort_order))
          ? Math.trunc(Number(body.sort_order))
          : null,
        id,
      ]
    );

    if (nextName && nextName !== current.name) {
      await db.query(`UPDATE users SET city = $1 WHERE LOWER(TRIM(city)) = LOWER($2)`, [nextName, current.name]);
    }

    res.json({ ok: true, city: updated.rows[0] });
  } catch (err) {
    res.status(500).json({ error: 'CITY_UPDATE_FAILED', message: err.message });
  }
});

router.delete('/cities/:id', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) return res.status(400).json({ error: 'INVALID_ID' });

    const del = await db.query(`DELETE FROM cities WHERE id = $1 RETURNING *`, [id]);
    if (!del.rows[0]) return res.status(404).json({ error: 'CITY_NOT_FOUND' });
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: 'CITY_DELETE_FAILED', message: err.message });
  }
});

// ── Actionable Admin Notifications Feed ──────────────────────────────────────

router.get('/admin-notifications', async (_req, res) => {
  try {
    if (!db.isDbReady()) return res.json({ ok: true, notifications: [], unreadCount: 0 });
    const [listRes, cntRes] = await Promise.all([
      db.query(`SELECT * FROM admin_notifications ORDER BY created_at DESC LIMIT 60`),
      db.query(`SELECT COUNT(*)::int AS cnt FROM admin_notifications WHERE is_read = FALSE`),
    ]);
    res.json({
      ok: true,
      notifications: listRes.rows,
      unreadCount: cntRes.rows[0]?.cnt || 0,
    });
  } catch (err) {
    res.status(500).json({ error: 'ADMIN_NOTIF_FETCH_FAILED', message: err.message });
  }
});

router.post('/admin-notifications/:id/read', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) return res.status(400).json({ error: 'INVALID_ID' });
    await db.query(`UPDATE admin_notifications SET is_read = TRUE WHERE id = $1`, [id]);
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: 'ADMIN_NOTIF_READ_FAILED', message: err.message });
  }
});

router.post('/admin-notifications/read-all', async (_req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    await db.query(`UPDATE admin_notifications SET is_read = TRUE WHERE is_read = FALSE`);
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: 'ADMIN_NOTIF_READ_ALL_FAILED', message: err.message });
  }
});

router.get('/alerts/stream', async (req, res) => {
  res.setHeader('Content-Type', 'text/event-stream');
  res.setHeader('Cache-Control', 'no-cache, no-transform');
  res.setHeader('Connection', 'keep-alive');
  res.setHeader('X-Accel-Buffering', 'no');
  if (typeof res.flushHeaders === 'function') res.flushHeaders();

  const sendEvent = (eventName, payload) => {
    try {
      const idPart = payload && payload.id ? `id: ${payload.id}\n` : '';
      res.write(`${idPart}event: ${eventName}\ndata: ${JSON.stringify(payload)}\n\n`);
    } catch (_) {}
  };

  sendEvent('connected', { ts: Date.now() });

  const sinceId = Number(req.query.sinceId || req.headers['last-event-id'] || 0);
  if (db.isDbReady() && sinceId > 0) {
    try {
      const missed = await db.query(
        `SELECT * FROM admin_notifications WHERE id > $1 AND is_read = FALSE ORDER BY id ASC LIMIT 20`,
        [sinceId]
      );
      for (const row of missed.rows) {
        sendEvent('alert', row);
      }
    } catch (_) {}
  }

  const onAlert = (alertRow) => sendEvent('alert', alertRow);
  alertEmitter.on('alert', onAlert);

  const keepAlive = setInterval(() => {
    try {
      res.write(': ping\n\n');
    } catch (_) {}
  }, 25000);

  req.on('close', () => {
    clearInterval(keepAlive);
    alertEmitter.off('alert', onAlert);
  });
});

// ── Single-Device Lock Admin Controls ────────────────────────────────────────

router.post('/users/:id/reset-device', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const userId = Number(req.params.id);
    if (!Number.isInteger(userId) || userId <= 0) return res.status(400).json({ error: 'INVALID_ID' });

    const upd = await db.query(
      `UPDATE users
       SET bound_device_id = '', bound_device_name = '', device_bound_at = NULL
       WHERE id = $1
       RETURNING *`,
      [userId]
    );
    const user = upd.rows[0];
    if (!user) return res.status(404).json({ error: 'USER_NOT_FOUND' });

    await notifyDriver({
      userId: user.id,
      fcmToken: user.fcm_token,
      title: 'Device Lock Reset ✓',
      body: 'Admin cleared your previous phone binding. You can now sign in cleanly on your new device.',
      actionType: 'open_profile',
      actionPayload: { userId: user.id },
      createdBy: req.admin?.email || 'admin',
    });

    res.json({ ok: true, user: db.sanitizeUser(user) });
  } catch (err) {
    res.status(500).json({ error: 'RESET_DEVICE_FAILED', message: err.message });
  }
});

router.post('/users/:id/device-exempt', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const userId = Number(req.params.id);
    if (!Number.isInteger(userId) || userId <= 0) return res.status(400).json({ error: 'INVALID_ID' });
    const exempt = req.body?.exempt === true;

    const upd = await db.query(
      `UPDATE users SET device_lock_exempt = $1 WHERE id = $2 RETURNING *`,
      [exempt, userId]
    );
    const user = upd.rows[0];
    if (!user) return res.status(404).json({ error: 'USER_NOT_FOUND' });
    res.json({ ok: true, user: db.sanitizeUser(user) });
  } catch (err) {
    res.status(500).json({ error: 'DEVICE_EXEMPT_FAILED', message: err.message });
  }
});

// ── Admin Promo / Coupon Codes CRUD ──────────────────────────────────────────

router.get('/coupons', async (_req, res) => {
  try {
    if (!db.isDbReady()) return res.json({ ok: true, coupons: [] });
    const result = await db.query(
      `SELECT * FROM coupons ORDER BY is_active DESC, created_at DESC, id DESC`
    );
    res.json({ ok: true, coupons: result.rows });
  } catch (err) {
    res.status(500).json({ error: 'COUPONS_FETCH_FAILED', message: err.message });
  }
});

router.post('/coupons', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const b = req.body || {};
    const code = String(b.code || '').trim().toUpperCase().replace(/[^A-Z0-9_-]/g, '').slice(0, 32);
    if (code.length < 3) {
      return res.status(400).json({ error: 'INVALID_CODE', message: 'Coupon code must be at least 3 alphanumeric characters.' });
    }
    const discountType = ['flat', 'percent'].includes(String(b.discount_type || '').toLowerCase())
      ? String(b.discount_type).toLowerCase()
      : 'flat';
    const discountValue = Math.max(0, Number(b.discount_value || 0));
    const bonusDays = Math.max(0, Math.min(365, Number.parseInt(b.bonus_days || 0, 10) || 0));
    if (discountValue <= 0 && bonusDays <= 0) {
      return res.status(400).json({ error: 'INVALID_REWARD', message: 'Set a discount amount/% or bonus days.' });
    }
    const minPlanAmount = Math.max(0, Number(b.min_plan_amount || 0));
    const maxUses = Math.max(0, Number.parseInt(b.max_uses || 0, 10) || 0);
    const perUserLimit = Math.max(0, Number.parseInt(b.per_user_limit ?? 1, 10) || 0);
    const applicablePlans = String(b.applicable_plans || '').trim().slice(0, 200);
    const description = String(b.description || '').trim().slice(0, 240);
    const isActive = b.is_active !== false;
    const expiresAt = b.expires_at ? new Date(b.expires_at) : null;
    const validExpires = expiresAt && !Number.isNaN(expiresAt.getTime()) ? expiresAt : null;

    const dup = await db.query(`SELECT id FROM coupons WHERE UPPER(code) = $1 LIMIT 1`, [code]);
    if (dup.rows[0]) {
      return res.status(409).json({ error: 'DUPLICATE_COUPON', message: `Coupon "${code}" already exists.` });
    }

    const ins = await db.query(
      `INSERT INTO coupons (
        code, description, discount_type, discount_value, bonus_days,
        min_plan_amount, applicable_plans, max_uses, per_user_limit, expires_at, is_active
      ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
      RETURNING *`,
      [
        code,
        description,
        discountType,
        discountValue,
        bonusDays,
        minPlanAmount,
        applicablePlans,
        maxUses,
        perUserLimit,
        validExpires,
        isActive,
      ]
    );
    res.status(201).json({ ok: true, coupon: ins.rows[0] });
  } catch (err) {
    res.status(500).json({ error: 'COUPON_CREATE_FAILED', message: err.message });
  }
});

router.put('/coupons/:id', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) return res.status(400).json({ error: 'INVALID_ID' });

    const b = req.body || {};
    const curRes = await db.query('SELECT * FROM coupons WHERE id = $1', [id]);
    const current = curRes.rows[0];
    if (!current) return res.status(404).json({ error: 'COUPON_NOT_FOUND' });

    const nextCode = b.code !== undefined
      ? String(b.code).trim().toUpperCase().replace(/[^A-Z0-9_-]/g, '').slice(0, 32)
      : null;
    if (nextCode !== null && nextCode.length < 3) {
      return res.status(400).json({ error: 'INVALID_CODE', message: 'Coupon code too short.' });
    }
    const nextType = ['flat', 'percent'].includes(String(b.discount_type || '').toLowerCase())
      ? String(b.discount_type).toLowerCase()
      : null;
    const validExpires = b.expires_at === '' || b.expires_at === null
      ? null
      : b.expires_at !== undefined && !Number.isNaN(new Date(b.expires_at).getTime())
      ? new Date(b.expires_at)
      : undefined;

    const upd = await db.query(
      `UPDATE coupons SET
         code = COALESCE($1, code),
         description = COALESCE($2, description),
         discount_type = COALESCE($3, discount_type),
         discount_value = COALESCE($4, discount_value),
         bonus_days = COALESCE($5, bonus_days),
         min_plan_amount = COALESCE($6, min_plan_amount),
         applicable_plans = COALESCE($7, applicable_plans),
         max_uses = COALESCE($8, max_uses),
         per_user_limit = COALESCE($9, per_user_limit),
         expires_at = ${validExpires === undefined ? 'expires_at' : '$11'},
         is_active = COALESCE($10, is_active),
         updated_at = NOW()
       WHERE id = ${validExpires === undefined ? '$11' : '$12'}
       RETURNING *`,
      validExpires === undefined
        ? [
            nextCode,
            b.description !== undefined ? String(b.description).trim().slice(0, 240) : null,
            nextType,
            b.discount_value != null ? Math.max(0, Number(b.discount_value)) : null,
            b.bonus_days != null ? Math.max(0, Math.min(365, Number.parseInt(b.bonus_days, 10) || 0)) : null,
            b.min_plan_amount != null ? Math.max(0, Number(b.min_plan_amount)) : null,
            b.applicable_plans !== undefined ? String(b.applicable_plans).trim().slice(0, 200) : null,
            b.max_uses != null ? Math.max(0, Number.parseInt(b.max_uses, 10) || 0) : null,
            b.per_user_limit != null ? Math.max(0, Number.parseInt(b.per_user_limit, 10) || 0) : null,
            typeof b.is_active === 'boolean' ? b.is_active : null,
            id,
          ]
        : [
            nextCode,
            b.description !== undefined ? String(b.description).trim().slice(0, 240) : null,
            nextType,
            b.discount_value != null ? Math.max(0, Number(b.discount_value)) : null,
            b.bonus_days != null ? Math.max(0, Math.min(365, Number.parseInt(b.bonus_days, 10) || 0)) : null,
            b.min_plan_amount != null ? Math.max(0, Number(b.min_plan_amount)) : null,
            b.applicable_plans !== undefined ? String(b.applicable_plans).trim().slice(0, 200) : null,
            b.max_uses != null ? Math.max(0, Number.parseInt(b.max_uses, 10) || 0) : null,
            b.per_user_limit != null ? Math.max(0, Number.parseInt(b.per_user_limit, 10) || 0) : null,
            typeof b.is_active === 'boolean' ? b.is_active : null,
            validExpires,
            id,
          ]
    );
    res.json({ ok: true, coupon: upd.rows[0] });
  } catch (err) {
    res.status(500).json({ error: 'COUPON_UPDATE_FAILED', message: err.message });
  }
});

router.delete('/coupons/:id', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) return res.status(400).json({ error: 'INVALID_ID' });
    const del = await db.query('DELETE FROM coupons WHERE id = $1 RETURNING id', [id]);
    if (!del.rows[0]) return res.status(404).json({ error: 'COUPON_NOT_FOUND' });
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: 'COUPON_DELETE_FAILED', message: err.message });
  }
});

// ── Admin Expiry Reminder Controls ───────────────────────────────────────────

router.get('/reminders/status', async (_req, res) => {
  try {
    const cfg = await db.getRemoteConfig();
    const stagesAsc = parseReminderStagesAsc(cfg.expiry_reminder_hours || '72,24');
    const maxHours = stagesAsc[stagesAsc.length - 1] || 72;
    let dueCount = 0;
    if (db.isDbReady()) {
      const cntRes = await db.query(
        `SELECT COUNT(*)::int AS cnt
         FROM users
         WHERE status = 'active'
           AND plan IN ('trial', 'vip')
           AND plan_expires_at IS NOT NULL
           AND plan_expires_at > NOW()
           AND plan_expires_at <= NOW() + ($1::int * INTERVAL '1 hour')`,
        [maxHours]
      );
      dueCount = cntRes.rows[0]?.cnt || 0;
    }
    res.json({
      ok: true,
      dueCount,
      stagesHours: stagesAsc,
      status: getReminderStatus(),
    });
  } catch (err) {
    res.status(500).json({ error: 'REMINDER_STATUS_FAILED', message: err.message });
  }
});

router.post('/reminders/run-now', async (_req, res) => {
  try {
    const result = await runExpiryReminderJob({ manual: true });
    res.json({ ok: true, result });
  } catch (err) {
    res.status(500).json({ error: 'REMINDER_RUN_FAILED', message: err.message });
  }
});

// ── Feature 8: Smart OSM Analytics & City Preset Packs ───────────────────────

router.get('/location-analytics', async (_req, res) => {
  try {
    if (!db.isDbReady()) {
      return res.json({
        ok: true,
        totalSearches: 0,
        topAreas: [],
        radiusBreakdown: [],
        cityBreakdown: [],
        platformBreakdown: [],
        actionBreakdown: [],
        recentLogs: [],
      });
    }

    const [totR, areasR, radR, cityR, platR, actR, recR] = await Promise.all([
      db.query(`SELECT COUNT(*)::int AS total FROM location_search_logs`),
      db.query(
        `SELECT LOWER(selected_name) AS key_name, MAX(selected_name) AS name, MAX(city) AS city,
                COUNT(*)::int AS count, ROUND(AVG(radius_km), 1) AS avg_radius
         FROM location_search_logs
         WHERE selected_name <> ''
         GROUP BY LOWER(selected_name)
         ORDER BY count DESC
         LIMIT 15`
      ),
      db.query(
        `SELECT radius_km, COUNT(*)::int AS count
         FROM location_search_logs
         GROUP BY radius_km
         ORDER BY count DESC
         LIMIT 8`
      ),
      db.query(
        `SELECT CASE WHEN city = '' THEN 'All/Auto' ELSE city END AS city, COUNT(*)::int AS count
         FROM location_search_logs
         GROUP BY 1
         ORDER BY count DESC
         LIMIT 10`
      ),
      db.query(
        `SELECT CASE WHEN platform = '' THEN 'all' ELSE platform END AS platform, COUNT(*)::int AS count
         FROM location_search_logs
         GROUP BY 1
         ORDER BY count DESC`
      ),
      db.query(
        `SELECT action_type, COUNT(*)::int AS count
         FROM location_search_logs
         GROUP BY action_type
         ORDER BY count DESC`
      ),
      db.query(
        `SELECT l.id, l.city, l.selected_name, l.radius_km, l.action_type, l.platform, l.areas_count, l.created_at,
                u.display_name, u.email
         FROM location_search_logs l
         LEFT JOIN users u ON u.id = l.user_id
         ORDER BY l.id DESC
         LIMIT 25`
      ),
    ]);

    res.json({
      ok: true,
      totalSearches: totR.rows[0]?.total || 0,
      topAreas: areasR.rows || [],
      radiusBreakdown: radR.rows || [],
      cityBreakdown: cityR.rows || [],
      platformBreakdown: platR.rows || [],
      actionBreakdown: actR.rows || [],
      recentLogs: recR.rows || [],
    });
  } catch (err) {
    res.status(500).json({ error: 'LOC_ANALYTICS_FAILED', message: err.message });
  }
});

router.get('/location-packs', async (_req, res) => {
  try {
    if (!db.isDbReady()) return res.json({ ok: true, packs: [] });
    const result = await db.query(
      `SELECT * FROM city_preset_packs ORDER BY sort_order ASC, id DESC`
    );
    res.json({ ok: true, packs: result.rows || [] });
  } catch (err) {
    res.status(500).json({ error: 'PACKS_LIST_FAILED', message: err.message });
  }
});

router.post('/location-packs', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const b = req.body || {};
    const city = String(b.city || 'Bengaluru').trim().slice(0, 80);
    const packName = String(b.pack_name || '').trim().slice(0, 120);
    if (!packName) {
      return res.status(400).json({ error: 'INVALID_PACK', message: 'Pack name is required.' });
    }
    const radiusKm = Math.max(1, Math.min(25, Number(b.radius_km || 5)));
    let centerName = String(b.center_name || '').trim().slice(0, 80);
    let areas = Array.isArray(b.areas)
      ? b.areas.map((e) => String(e).trim()).filter(Boolean)
      : String(b.areas_text || b.areas || '')
          .split(',')
          .map((e) => e.trim())
          .filter(Boolean);
    let pincodes = Array.isArray(b.pincodes)
      ? b.pincodes.map((e) => String(e).trim()).filter(Boolean)
      : String(b.pincodes_text || b.pincodes || '')
          .split(',')
          .map((e) => e.trim())
          .filter(Boolean);

    // Optional Admin magic: auto-build areas & pincodes straight from OpenStreetMap center!
    if (b.autoExpandFromOsm === true && (centerName || packName)) {
      const targetQuery = centerName || packName;
      const hits = await suggestLocations(targetQuery, city);
      if (hits.length > 0) {
        const exp = await expandNearbyLocations({
          lat: hits[0].lat,
          lng: hits[0].lng,
          radiusKm,
          centerName: hits[0].name,
          maxAreas: 25,
        });
        centerName = hits[0].name;
        if (exp.areas.length > 0) {
          areas = Array.from(new Set([...areas, ...exp.areas.map((a) => a.name)]));
        }
        if (exp.pincodes.length > 0) {
          pincodes = Array.from(new Set([...pincodes, ...exp.pincodes]));
        }
      }
    }

    const description =
      String(b.description || '').trim() || areas.slice(0, 8).join(', ');
    const badge = String(b.badge || '⭐ Admin Pack').trim().slice(0, 40);
    const platformScope = ['all', 'porter', 'rapido', 'ola', 'uber'].includes(String(b.platform_scope || '').toLowerCase())
      ? String(b.platform_scope).toLowerCase()
      : 'all';
    const isActive = b.is_active !== false;
    const sortOrder = Number.parseInt(b.sort_order ?? 10, 10) || 10;

    const inserted = await db.query(
      `INSERT INTO city_preset_packs (city, pack_name, badge, description, center_name, radius_km, areas, pincodes, platform_scope, is_active, sort_order)
       VALUES ($1, $2, $3, $4, $5, $6, $7::jsonb, $8::jsonb, $9, $10, $11)
       RETURNING *`,
      [
        city,
        packName,
        badge,
        description,
        centerName,
        radiusKm,
        JSON.stringify(areas),
        JSON.stringify(pincodes),
        platformScope,
        isActive,
        sortOrder,
      ]
    );
    res.json({ ok: true, pack: inserted.rows[0] });
  } catch (err) {
    res.status(500).json({ error: 'PACK_CREATE_FAILED', message: err.message });
  }
});

router.put('/location-packs/:id', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const id = Number(req.params.id);
    const b = req.body || {};
    const areas = b.areas !== undefined
      ? (Array.isArray(b.areas) ? b.areas : String(b.areas).split(',').map((e) => e.trim()).filter(Boolean))
      : null;
    const pincodes = b.pincodes !== undefined
      ? (Array.isArray(b.pincodes) ? b.pincodes : String(b.pincodes).split(',').map((e) => e.trim()).filter(Boolean))
      : null;
    const updated = await db.query(
      `UPDATE city_preset_packs SET
        city = COALESCE($1, city),
        pack_name = COALESCE($2, pack_name),
        badge = COALESCE($3, badge),
        description = COALESCE($4, description),
        areas = COALESCE($5::jsonb, areas),
        pincodes = COALESCE($6::jsonb, pincodes),
        platform_scope = COALESCE($7, platform_scope),
        is_active = COALESCE($8, is_active),
        updated_at = NOW()
       WHERE id = $9
       RETURNING *`,
      [
        b.city !== undefined ? String(b.city).trim() : null,
        b.pack_name !== undefined ? String(b.pack_name).trim() : null,
        b.badge !== undefined ? String(b.badge).trim() : null,
        b.description !== undefined ? String(b.description).trim() : null,
        areas ? JSON.stringify(areas) : null,
        pincodes ? JSON.stringify(pincodes) : null,
        b.platform_scope !== undefined ? String(b.platform_scope).toLowerCase() : null,
        typeof b.is_active === 'boolean' ? b.is_active : null,
        id,
      ]
    );
    res.json({ ok: true, pack: updated.rows[0] });
  } catch (err) {
    res.status(500).json({ error: 'PACK_UPDATE_FAILED', message: err.message });
  }
});

router.delete('/location-packs/:id', async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    await db.query(`DELETE FROM city_preset_packs WHERE id = $1`, [Number(req.params.id)]);
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: 'PACK_DELETE_FAILED', message: err.message });
  }
});

module.exports = router;
