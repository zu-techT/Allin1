'use strict';

const express = require('express');
const crypto = require('crypto');
const db = require('../db');
const config = require('../config');
const firebase = require('../firebase');
const { notifyDriver, notifyAdmin } = require('../notify');
const { evaluateUserPlan, buildAccessStatus } = require('../access');
const { requireDriverAuth, requireDriverAuthAllowBlocked, requireAdminAuth } = require('../middleware/auth');

const router = express.Router();

function cleanMobile(raw) {
  const digits = String(raw || '').replace(/\D/g, '');
  if (digits.length === 10) return digits;
  if (digits.length > 10) return digits.slice(-10);
  return '';
}

function cleanPhotoBase64(raw) {
  const s = String(raw || '').trim();
  if (!s) return '';
  const b64 = s.includes(',') ? s.split(',').pop().trim() : s;
  if (b64.length < 100 || b64.length > 900000) return '';
  return b64;
}

function generateKeyCode() {
  const part = () => crypto.randomBytes(2).toString('hex').toUpperCase();
  return `RDX-${part()}-${part()}-${part()}`;
}

async function grantBonusDays(client, userId, planTier, days, sourceLabel = 'Bonus Days', keyCode = '') {
  if (!days || days <= 0) return;
  await client.query(
    `UPDATE users
     SET
       plan = CASE WHEN plan = 'vip' THEN 'vip' ELSE $1 END,
       plan_started_at = CASE
         WHEN plan IN ('trial', 'vip') AND plan_expires_at IS NOT NULL AND plan_expires_at > NOW()
         THEN COALESCE(plan_started_at, NOW())
         ELSE NOW()
       END,
       plan_expires_at = (
         CASE
           WHEN plan IN ('trial', 'vip') AND plan_expires_at IS NOT NULL AND plan_expires_at > NOW()
           THEN plan_expires_at
           ELSE NOW()
         END
       ) + ($2::int * INTERVAL '1 day'),
       plan_source = $4,
       active_key_code = CASE WHEN $5 <> '' THEN $5 ELSE active_key_code END,
       last_expiry_reminder_stage = ''
     WHERE id = $3`,
    [planTier, Math.floor(days), userId, String(sourceLabel || 'Bonus Days'), String(keyCode || '')]
  );
}

// ── Driver Onboarding, Real Human Photo & Referral ───────────────────────────

function resolveSelfieVerification(body, remoteConfig) {
  const livenessVerified = body?.livenessVerified === true;
  const rawMethod = String(body?.livenessMethod || '').trim().toLowerCase().slice(0, 40);
  const livenessMethod = livenessVerified ? (rawMethod || 'blink_oval') : 'manual_camera';
  const autoApprove = remoteConfig?.face_liveness_auto_approve !== false;
  const nextPhotoStatus = livenessVerified && autoApprove ? 'approved' : 'pending';
  return { livenessVerified, livenessMethod, nextPhotoStatus };
}

router.post('/driver/onboarding', requireDriverAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const body = req.body || {};
    const displayName = String(body.displayName || '').trim();
    const mobile = cleanMobile(body.mobile);
    const photoB64 = cleanPhotoBase64(body.photoBase64);
    const refCodeInput = String(body.referralCode || '').trim().toUpperCase();
    const city = String(body.city || '').trim().slice(0, 80);

    if (displayName.length < 2) {
      return res.status(400).json({ error: 'INVALID_NAME', message: 'Please enter your full name.' });
    }
    if (mobile.length !== 10) {
      return res.status(400).json({ error: 'INVALID_MOBILE', message: 'Please enter a valid 10-digit mobile number.' });
    }
    if (!photoB64) {
      return res.status(400).json({ error: 'PHOTO_REQUIRED', message: 'Please capture a real-time selfie photo.' });
    }

    const remoteConfig = await db.getRemoteConfig();
    const { livenessVerified, livenessMethod, nextPhotoStatus } = resolveSelfieVerification(body, remoteConfig);
    const driver = req.driver;
    const photoUrl = `${config.publicBaseUrl}/api/media/user-photo/${driver.id}?v=${Date.now()}`;

    const updated = await db.withTransaction(async (client) => {
      let referrerId = driver.referred_by || null;

      if (!referrerId && refCodeInput && refCodeInput !== driver.referral_code) {
        const refRes = await client.query(
          `SELECT id FROM users WHERE UPPER(referral_code) = $1 AND id <> $2 LIMIT 1`,
          [refCodeInput, driver.id]
        );
        if (refRes.rows[0]) {
          referrerId = refRes.rows[0].id;
        }
      }

      const uRes = await client.query(
        `UPDATE users SET
           display_name = $1,
           mobile = $2,
           photo_data = $3,
           photo_url = $4,
           photo_status = $8,
           photo_reject_reason = '',
           photo_liveness_verified = $9,
           photo_liveness_method = $10,
           onboarding_completed = TRUE,
           referred_by = COALESCE(referred_by, $5),
           city = COALESCE(NULLIF($7, ''), city),
           last_active_at = NOW()
         WHERE id = $6
         RETURNING *`,
        [displayName, mobile, photoB64, photoUrl, referrerId, driver.id, city, nextPhotoStatus, livenessVerified, livenessMethod]
      );
      let userRow = uRes.rows[0];

      // Apply New User Welcome Free Trial (configured from Admin Panel)
      const welcomeDays = Math.max(0, Math.trunc(Number(remoteConfig.new_user_trial_days || 0)));
      if (welcomeDays > 0 && !userRow.welcome_trial_granted) {
        await grantBonusDays(
          client,
          driver.id,
          'trial',
          welcomeDays,
          `Welcome Free Trial (${welcomeDays}d)`
        );
        await client.query(
          `INSERT INTO payments (
            user_id, gateway, client_txn_id, ekqr_txn_id, amount, plan, plan_code, plan_days,
            status, customer_name, customer_email, note
          ) VALUES ($1, 'trial', $2, 'WELCOME_TRIAL', 0, 'trial', 'welcome_trial', $3, 'admin_grant', $4, $5, $6)`,
          [
            driver.id,
            `TRIAL${driver.id}T${Date.now()}`,
            welcomeDays,
            displayName,
            driver.email || '',
            `New User Free Trial (${welcomeDays} days)`,
          ]
        );
        const wtRes = await client.query(
          `UPDATE users SET welcome_trial_granted = TRUE WHERE id = $1 RETURNING *`,
          [driver.id]
        );
        if (wtRes.rows[0]) userRow = wtRes.rows[0];
      }

      // Apply referral bonus if enabled & reward triggers on onboarding
      if (
        remoteConfig.referral_enabled !== false &&
        remoteConfig.referral_reward_on !== 'first_payment' &&
        referrerId &&
        !userRow.referral_rewarded
      ) {
        const referrerDays = Math.max(0, Number(remoteConfig.referral_referrer_days || 0));
        const refereeDays = Math.max(0, Number(remoteConfig.referral_referee_days || 0));

        if (referrerDays > 0) {
          await grantBonusDays(client, referrerId, 'trial', referrerDays, 'Referral Bonus');
        }
        await client.query(
          `UPDATE users SET referral_count = referral_count + 1 WHERE id = $1`,
          [referrerId]
        );
        if (refereeDays > 0) {
          await grantBonusDays(client, driver.id, 'trial', refereeDays, 'Referral Bonus');
        }
        const finalRes = await client.query(
          `UPDATE users SET referral_rewarded = TRUE WHERE id = $1 RETURNING *`,
          [driver.id]
        );
        if (finalRes.rows[0]) userRow = finalRes.rows[0];
      }

      return userRow;
    });

    const evalUser = await evaluateUserPlan(updated);
    const sanitized = db.sanitizeUser(evalUser);
    notifyAdmin({
      type: 'photo_review',
      title: nextPhotoStatus === 'approved'
        ? `Live Human Verified: ${displayName}`
        : `Selfie Verification Needed: ${displayName}`,
      body: `${driver.email || ''} • 📱 ${mobile}${city ? ' • 📍 ' + city : ''}${livenessVerified ? ` • 🛡️ ${livenessMethod}` : ''}`,
      actionType: 'open_driver',
      actionPayload: { userId: driver.id, userEmail: driver.email, driverName: displayName },
    }).catch(() => {});
    res.json({
      ok: true,
      user: sanitized,
      access: buildAccessStatus(sanitized, remoteConfig),
    });
  } catch (err) {
    res.status(500).json({ error: 'ONBOARDING_FAILED', message: err.message });
  }
});

router.post('/driver/reupload-photo', requireDriverAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const body = req.body || {};
    const photoB64 = cleanPhotoBase64(body.photoBase64);
    if (!photoB64) {
      return res.status(400).json({ error: 'PHOTO_REQUIRED', message: 'Please capture a clear real-time human selfie.' });
    }
    const remoteConfig = await db.getRemoteConfig();
    const { livenessVerified, livenessMethod, nextPhotoStatus } = resolveSelfieVerification(body, remoteConfig);
    const photoUrl = `${config.publicBaseUrl}/api/media/user-photo/${req.driver.id}?v=${Date.now()}`;
    const upd = await db.query(
      `UPDATE users
       SET photo_data = $1,
           photo_url = $2,
           photo_status = $4,
           photo_reject_reason = '',
           photo_liveness_verified = $5,
           photo_liveness_method = $6,
           onboarding_completed = TRUE,
           last_active_at = NOW()
       WHERE id = $3
       RETURNING *`,
      [photoB64, photoUrl, req.driver.id, nextPhotoStatus, livenessVerified, livenessMethod]
    );
    const evalUser = await evaluateUserPlan(upd.rows[0]);
    const sanitized = db.sanitizeUser(evalUser);
    notifyAdmin({
      type: 'photo_review',
      title: nextPhotoStatus === 'approved'
        ? `Driver Re-Verified Live Face: ${req.driver.display_name || req.driver.email || 'Driver'}`
        : `Driver Re-Uploaded Selfie: ${req.driver.display_name || req.driver.email || 'Driver'}`,
      body: livenessVerified
        ? `Live Oval/Blink check passed (${livenessMethod}) — status: ${nextPhotoStatus}.`
        : 'New live photo uploaded — tap to approve or reject.',
      actionType: 'open_driver',
      actionPayload: { userId: req.driver.id, userEmail: req.driver.email, driverName: req.driver.display_name },
    }).catch(() => {});
    res.json({
      ok: true,
      user: sanitized,
      access: buildAccessStatus(sanitized, remoteConfig),
    });
  } catch (err) {
    res.status(500).json({ error: 'PHOTO_UPLOAD_FAILED', message: err.message });
  }
});

// ── Driver Activation Key Redeem ─────────────────────────────────────────────

router.post('/driver/redeem-key', requireDriverAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const code = String(req.body?.code || '').trim().toUpperCase();
    if (!code) {
      return res.status(400).json({ error: 'KEY_REQUIRED', message: 'Please enter an activation key.' });
    }

    const result = await db.withTransaction(async (client) => {
      const kRes = await client.query(
        `SELECT * FROM activation_keys WHERE UPPER(code) = $1 FOR UPDATE`,
        [code]
      );
      const keyRow = kRes.rows[0];
      if (!keyRow) {
        return { error: 'INVALID_KEY', message: 'Activation key not found.' };
      }
      if (keyRow.status !== 'active') {
        return { error: 'KEY_REVOKED', message: 'This activation key has been revoked.' };
      }
      if (keyRow.used_count >= keyRow.max_uses) {
        return { error: 'KEY_EXHAUSTED', message: 'This activation key has already been used.' };
      }

      const dup = await client.query(
        `SELECT 1 FROM key_redemptions WHERE key_id = $1 AND user_id = $2`,
        [keyRow.id, req.driver.id]
      );
      if (dup.rowCount > 0) {
        return { error: 'ALREADY_REDEEMED', message: 'You have already redeemed this key.' };
      }

      await client.query(
        `INSERT INTO key_redemptions (key_id, user_id) VALUES ($1, $2)`,
        [keyRow.id, req.driver.id]
      );
      await client.query(
        `UPDATE activation_keys SET used_count = used_count + 1 WHERE id = $1`,
        [keyRow.id]
      );

      const planTier = ['trial', 'vip'].includes(keyRow.plan) ? keyRow.plan : 'vip';
      const days = Math.max(1, Number(keyRow.duration_days || 30));

      const uRes = await client.query(
        `UPDATE users
         SET
           plan = $1,
           plan_started_at = CASE
             WHEN plan IN ('trial', 'vip') AND plan_expires_at IS NOT NULL AND plan_expires_at > NOW()
             THEN COALESCE(plan_started_at, NOW())
             ELSE NOW()
           END,
           plan_expires_at = (
             CASE
               WHEN plan IN ('trial', 'vip') AND plan_expires_at IS NOT NULL AND plan_expires_at > NOW()
               THEN plan_expires_at
               ELSE NOW()
             END
           ) + ($2::int * INTERVAL '1 day'),
           plan_source = $4,
           active_key_code = $5,
           last_expiry_reminder_stage = ''
         WHERE id = $3
         RETURNING *`,
        [planTier, days, req.driver.id, `Key: ${keyRow.code}`, keyRow.code]
      );

      await client.query(
        `INSERT INTO payments (
          user_id, gateway, client_txn_id, ekqr_txn_id, amount, plan, plan_code, plan_days,
          status, customer_name, customer_email, note
        ) VALUES ($1, 'key', $2, $3, 0, $4, $5, $6, 'admin_grant', $7, $8, $9)`,
        [
          req.driver.id,
          `KEY${req.driver.id}T${Date.now()}`,
          keyRow.code,
          planTier,
          `key_${planTier}`,
          days,
          req.driver.display_name || 'Driver',
          req.driver.email || '',
          `Redeemed activation key ${keyRow.code}`,
        ]
      );

      return { ok: true, key: keyRow, user: uRes.rows[0] };
    });

    if (result.error) {
      return res.status(400).json(result);
    }

    const remoteConfig = await db.getRemoteConfig();
    const evalUser = await evaluateUserPlan(result.user);
    const sanitized = db.sanitizeUser(evalUser);
    notifyAdmin({
      type: 'new_plan_buy',
      title: `Key Redeemed: ${result.key.code} (${result.key.plan.toUpperCase()} • ${result.key.duration_days}d)`,
      body: `${sanitized.display_name || sanitized.email || 'Driver'} activated via Activation Key.`,
      actionType: 'open_driver',
      actionPayload: { userId: sanitized.id, userEmail: sanitized.email, driverName: sanitized.display_name },
    }).catch(() => {});
    return res.json({
      ok: true,
      message: `${result.key.plan.toUpperCase()} (${result.key.duration_days} days) activated!`,
      user: sanitized,
      access: buildAccessStatus(sanitized, remoteConfig),
      remoteConfig,
    });
  } catch (err) {
    res.status(500).json({ error: 'REDEEM_FAILED', message: err.message });
  }
});

// ── Driver Referral Info ─────────────────────────────────────────────────────

router.get('/driver/referral', requireDriverAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.json({ ok: true, referralCode: '', referrals: [] });
    const [remoteConfig, refsRes] = await Promise.all([
      db.getRemoteConfig(),
      db.query(
        `SELECT id, display_name, email, plan, referral_rewarded, created_at
         FROM users
         WHERE referred_by = $1
         ORDER BY created_at DESC
         LIMIT 50`,
        [req.driver.id]
      ),
    ]);
    res.json({
      ok: true,
      referralCode: req.driver.referral_code || '',
      referralCount: req.driver.referral_count || refsRes.rows.length,
      referralEnabled: remoteConfig.referral_enabled !== false,
      referrerDays: Number(remoteConfig.referral_referrer_days || 3),
      refereeDays: Number(remoteConfig.referral_referee_days || 2),
      referrals: refsRes.rows,
    });
  } catch (err) {
    res.status(500).json({ error: 'REFERRAL_FETCH_FAILED', message: err.message });
  }
});

// ── Driver Support Tickets ───────────────────────────────────────────────────

router.get('/driver/tickets', requireDriverAuthAllowBlocked, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.json({ ok: true, tickets: [] });
    const tRes = await db.query(
      `SELECT * FROM support_tickets WHERE user_id = $1 ORDER BY updated_at DESC LIMIT 30`,
      [req.driver.id]
    );
    const tickets = tRes.rows;
    if (tickets.length > 0) {
      const ids = tickets.map((t) => t.id);
      const mRes = await db.query(
        `SELECT * FROM support_messages WHERE ticket_id = ANY($1::int[]) ORDER BY created_at ASC`,
        [ids]
      );
      const byTicket = {};
      for (const m of mRes.rows) {
        if (!byTicket[m.ticket_id]) byTicket[m.ticket_id] = [];
        byTicket[m.ticket_id].push(m);
      }
      for (const t of tickets) {
        t.messages = byTicket[t.id] || [];
      }
    }
    res.json({ ok: true, tickets });
  } catch (err) {
    res.status(500).json({ error: 'TICKETS_FETCH_FAILED', message: err.message });
  }
});

router.post('/driver/tickets', requireDriverAuthAllowBlocked, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const category = String(req.body?.category || 'general').trim().slice(0, 40);
    const subject = String(req.body?.subject || '').trim().slice(0, 140);
    const message = String(req.body?.message || '').trim().slice(0, 1500);
    if (!subject || !message) {
      return res.status(400).json({ error: 'MISSING_FIELDS', message: 'Subject and message are required.' });
    }

    const ticket = await db.withTransaction(async (client) => {
      const tRes = await client.query(
        `INSERT INTO support_tickets (user_id, category, subject, status)
         VALUES ($1, $2, $3, 'open') RETURNING *`,
        [req.driver.id, category, subject]
      );
      const t = tRes.rows[0];
      const mRes = await client.query(
        `INSERT INTO support_messages (ticket_id, sender_role, sender_name, message)
         VALUES ($1, 'user', $2, $3) RETURNING *`,
        [t.id, req.driver.display_name || req.driver.email || 'Driver', message]
      );
      t.messages = [mRes.rows[0]];
      return t;
    });

    const driverLabel = req.driver.display_name || req.driver.email || `User #${req.driver.id}`;
    const blockedTag = req.driver.status === 'blocked' ? ' [BLOCKED]' : '';
    notifyAdmin({
      type: 'ticket_created',
      title: `New Ticket #${ticket.id}: ${subject}`,
      body: `${driverLabel}${blockedTag} (${category}): ${message.slice(0, 120)}`,
      actionType: 'open_ticket',
      actionPayload: {
        ticketId: ticket.id,
        userId: req.driver.id,
        driverName: req.driver.display_name || '',
        userEmail: req.driver.email || '',
        userStatus: req.driver.status || 'active',
        category,
      },
    }).catch(() => {});

    res.status(201).json({ ok: true, ticket });
  } catch (err) {
    res.status(500).json({ error: 'TICKET_CREATE_FAILED', message: err.message });
  }
});

router.post('/driver/tickets/:id/reply', requireDriverAuthAllowBlocked, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const ticketId = Number(req.params.id);
    const message = String(req.body?.message || '').trim().slice(0, 1500);
    if (!Number.isInteger(ticketId) || !message) {
      return res.status(400).json({ error: 'INVALID_INPUT' });
    }
    const check = await db.query(
      `SELECT * FROM support_tickets WHERE id = $1 AND user_id = $2`,
      [ticketId, req.driver.id]
    );
    if (!check.rows[0]) return res.status(404).json({ error: 'TICKET_NOT_FOUND' });

    const mRes = await db.query(
      `INSERT INTO support_messages (ticket_id, sender_role, sender_name, message)
       VALUES ($1, 'user', $2, $3) RETURNING *`,
      [ticketId, req.driver.display_name || 'Driver', message]
    );
    await db.query(
      `UPDATE support_tickets SET status = 'open', updated_at = NOW() WHERE id = $1`,
      [ticketId]
    );

    const driverLabel = req.driver.display_name || req.driver.email || `User #${req.driver.id}`;
    notifyAdmin({
      type: 'ticket_reply',
      title: `Ticket #${ticketId} Reply: ${check.rows[0].subject}`,
      body: `${driverLabel}: ${message.slice(0, 120)}`,
      actionType: 'open_ticket',
      actionPayload: {
        ticketId,
        userId: req.driver.id,
        driverName: req.driver.display_name || '',
        userEmail: req.driver.email || '',
        userStatus: req.driver.status || 'active',
      },
    }).catch(() => {});

    res.json({ ok: true, message: mRes.rows[0] });
  } catch (err) {
    res.status(500).json({ error: 'REPLY_FAILED', message: err.message });
  }
});

// ── Admin Activation Keys ────────────────────────────────────────────────────

router.get('/admin/keys', requireAdminAuth, async (_req, res) => {
  try {
    if (!db.isDbReady()) return res.json({ keys: [] });
    const keysRes = await db.query(
      `SELECT ak.*,
              COALESCE(
                (SELECT json_agg(json_build_object('email', u.email, 'name', u.display_name, 'redeemed_at', kr.redeemed_at))
                 FROM key_redemptions kr
                 JOIN users u ON u.id = kr.user_id
                 WHERE kr.key_id = ak.id),
                '[]'::json
              ) AS redemptions
       FROM activation_keys ak
       ORDER BY ak.created_at DESC
       LIMIT 200`
    );
    res.json({ ok: true, keys: keysRes.rows });
  } catch (err) {
    res.status(500).json({ error: 'KEYS_FETCH_FAILED', message: err.message });
  }
});

router.post('/admin/keys', requireAdminAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const body = req.body || {};
    const count = Math.min(50, Math.max(1, Number(body.count || 1)));
    const plan = ['trial', 'vip'].includes(String(body.plan || '').toLowerCase())
      ? String(body.plan).toLowerCase()
      : 'vip';
    const durationDays = Math.max(1, Number(body.duration_days || 30));
    const maxUses = Math.max(1, Number(body.max_uses || 1));
    const customCode = count === 1 && body.code ? String(body.code).trim().toUpperCase() : '';
    const note = String(body.note || '').trim().slice(0, 200);

    const created = [];
    for (let i = 0; i < count; i++) {
      const code = customCode || generateKeyCode();
      const ins = await db.query(
        `INSERT INTO activation_keys (code, plan, duration_days, max_uses, note, created_by)
         VALUES ($1, $2, $3, $4, $5, $6)
         RETURNING *`,
        [code, plan, durationDays, maxUses, note, req.admin?.email || 'admin']
      );
      created.push(ins.rows[0]);
    }
    res.status(201).json({ ok: true, keys: created });
  } catch (err) {
    if (err.code === '23505') {
      return res.status(409).json({ error: 'DUPLICATE_KEY', message: 'Key code already exists.' });
    }
    res.status(500).json({ error: 'KEY_CREATE_FAILED', message: err.message });
  }
});

router.patch('/admin/keys/:id', requireAdminAuth, async (req, res) => {
  try {
    const id = Number(req.params.id);
    const status = ['active', 'revoked'].includes(req.body?.status) ? req.body.status : null;
    if (!Number.isInteger(id) || !status) return res.status(400).json({ error: 'INVALID_INPUT' });
    const r = await db.query(
      `UPDATE activation_keys SET status = $1 WHERE id = $2 RETURNING *`,
      [status, id]
    );
    if (!r.rows[0]) return res.status(404).json({ error: 'KEY_NOT_FOUND' });
    res.json({ ok: true, key: r.rows[0] });
  } catch (err) {
    res.status(500).json({ error: 'KEY_UPDATE_FAILED', message: err.message });
  }
});

router.delete('/admin/keys/:id', requireAdminAuth, async (req, res) => {
  try {
    const id = Number(req.params.id);
    if (!Number.isInteger(id)) return res.status(400).json({ error: 'INVALID_ID' });
    await db.query(`DELETE FROM activation_keys WHERE id = $1`, [id]);
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: 'KEY_DELETE_FAILED', message: err.message });
  }
});

// ── Admin Referrals Overview ─────────────────────────────────────────────────

router.get('/admin/referrals', requireAdminAuth, async (_req, res) => {
  try {
    if (!db.isDbReady()) return res.json({ topReferrers: [], recentReferrals: [], settings: {} });
    const [remoteConfig, topRes, recentRes] = await Promise.all([
      db.getRemoteConfig(),
      db.query(
        `SELECT id, display_name, email, referral_code, referral_count, plan
         FROM users
         WHERE referral_count > 0
         ORDER BY referral_count DESC
         LIMIT 50`
      ),
      db.query(
        `SELECT u.id, u.display_name, u.email, u.plan, u.referral_rewarded, u.created_at,
                ref.display_name AS referrer_name, ref.email AS referrer_email, ref.referral_code AS referrer_code
         FROM users u
         JOIN users ref ON ref.id = u.referred_by
         ORDER BY u.created_at DESC
         LIMIT 80`
      ),
    ]);
    res.json({
      ok: true,
      topReferrers: topRes.rows,
      recentReferrals: recentRes.rows,
      settings: {
        referral_enabled: remoteConfig.referral_enabled !== false,
        referral_referrer_days: Number(remoteConfig.referral_referrer_days || 3),
        referral_referee_days: Number(remoteConfig.referral_referee_days || 2),
        referral_reward_on: remoteConfig.referral_reward_on || 'onboarding',
      },
    });
  } catch (err) {
    res.status(500).json({ error: 'REFERRALS_FETCH_FAILED', message: err.message });
  }
});

// ── Admin Support Tickets ────────────────────────────────────────────────────

router.get('/admin/tickets', requireAdminAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.json({ tickets: [] });
    const statusFilter = String(req.query.status || '').trim();
    const params = [];
    let where = '';
    if (['open', 'replied', 'closed'].includes(statusFilter)) {
      params.push(statusFilter);
      where = `WHERE st.status = $1`;
    }
    const tRes = await db.query(
      `SELECT st.*, u.display_name, u.email, u.mobile, u.plan, u.status AS user_status, u.fcm_token
       FROM support_tickets st
       LEFT JOIN users u ON u.id = st.user_id
       ${where}
       ORDER BY st.updated_at DESC
       LIMIT 100`,
      params
    );
    const tickets = tRes.rows;
    if (tickets.length > 0) {
      const ids = tickets.map((t) => t.id);
      const mRes = await db.query(
        `SELECT * FROM support_messages WHERE ticket_id = ANY($1::int[]) ORDER BY created_at ASC`,
        [ids]
      );
      const byTicket = {};
      for (const m of mRes.rows) {
        if (!byTicket[m.ticket_id]) byTicket[m.ticket_id] = [];
        byTicket[m.ticket_id].push(m);
      }
      for (const t of tickets) {
        t.messages = byTicket[t.id] || [];
      }
    }
    res.json({ ok: true, tickets });
  } catch (err) {
    res.status(500).json({ error: 'ADMIN_TICKETS_FAILED', message: err.message });
  }
});

router.post('/admin/tickets/:id/reply', requireAdminAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const ticketId = Number(req.params.id);
    const message = String(req.body?.message || '').trim().slice(0, 1500);
    if (!Number.isInteger(ticketId) || !message) {
      return res.status(400).json({ error: 'INVALID_INPUT' });
    }
    const tRes = await db.query(
      `SELECT st.*, u.fcm_token
       FROM support_tickets st
       LEFT JOIN users u ON u.id = st.user_id
       WHERE st.id = $1`,
      [ticketId]
    );
    const ticket = tRes.rows[0];
    if (!ticket) return res.status(404).json({ error: 'TICKET_NOT_FOUND' });

    const mRes = await db.query(
      `INSERT INTO support_messages (ticket_id, sender_role, sender_name, message)
       VALUES ($1, 'admin', $2, $3) RETURNING *`,
      [ticketId, req.admin?.email || 'RIDOVEXA Support', message]
    );
    await db.query(
      `UPDATE support_tickets SET status = 'replied', updated_at = NOW() WHERE id = $1`,
      [ticketId]
    );

    await notifyDriver({
      userId: ticket.user_id,
      fcmToken: ticket.fcm_token,
      title: `Support Reply #${ticketId}: ${ticket.subject}`,
      body: message.slice(0, 140),
      actionType: 'open_ticket',
      actionPayload: { ticketId, status: 'replied' },
      createdBy: req.admin?.email || 'support',
    });

    res.json({ ok: true, message: mRes.rows[0] });
  } catch (err) {
    res.status(500).json({ error: 'ADMIN_REPLY_FAILED', message: err.message });
  }
});

router.patch('/admin/tickets/:id', requireAdminAuth, async (req, res) => {
  try {
    const ticketId = Number(req.params.id);
    const status = ['open', 'replied', 'closed'].includes(req.body?.status) ? req.body.status : null;
    if (!Number.isInteger(ticketId) || !status) return res.status(400).json({ error: 'INVALID_INPUT' });
    const r = await db.query(
      `UPDATE support_tickets SET status = $1, updated_at = NOW() WHERE id = $2 RETURNING *`,
      [status, ticketId]
    );
    const ticket = r.rows[0];
    if (!ticket) return res.status(404).json({ error: 'TICKET_NOT_FOUND' });

    const uRes = await db.query(`SELECT fcm_token FROM users WHERE id = $1`, [ticket.user_id]);
    await notifyDriver({
      userId: ticket.user_id,
      fcmToken: uRes.rows[0]?.fcm_token || '',
      title: `Ticket #${ticketId} ${status === 'closed' ? 'Closed' : 'Reopened'}`,
      body: `Subject: ${ticket.subject}`,
      actionType: 'open_ticket',
      actionPayload: { ticketId, status },
      createdBy: req.admin?.email || 'support',
    });

    res.json({ ok: true, ticket });
  } catch (err) {
    res.status(500).json({ error: 'TICKET_UPDATE_FAILED', message: err.message });
  }
});

module.exports = router;
