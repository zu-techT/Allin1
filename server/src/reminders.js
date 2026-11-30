'use strict';

const db = require('./db');
const { notifyDriver } = require('./notify');

let schedulerTimer = null;
let jobRunning = false;
let lastRunStats = {
  lastRunAt: null,
  manual: false,
  enabled: true,
  checkedUsers: 0,
  sentCount: 0,
  skippedCount: 0,
  error: null,
};

function parseReminderStagesAsc(raw) {
  const nums = String(raw || '72,24')
    .split(',')
    .map((s) => Number.parseInt(s.trim(), 10))
    .filter((n) => Number.isFinite(n) && n >= 1 && n <= 720);
  const uniq = Array.from(new Set(nums));
  if (uniq.length === 0) return [24, 72];
  return uniq.sort((a, b) => a - b);
}

function formatTimeLeft(msRemaining) {
  const totalMinutes = Math.max(1, Math.floor(msRemaining / 60000));
  const days = Math.floor(totalMinutes / (60 * 24));
  const hours = Math.floor((totalMinutes % (60 * 24)) / 60);
  const mins = totalMinutes % 60;
  if (days > 0) return hours > 0 ? `${days}d ${hours}h` : `${days}d`;
  if (hours > 0) return mins > 0 ? `${hours}h ${mins}m` : `${hours}h`;
  return `${mins}m`;
}

function pickReminderStage({ plan, planExpiresAt, lastStage, stagesAsc, nowMs = Date.now() }) {
  if (!['trial', 'vip'].includes(String(plan || '').toLowerCase()) || !planExpiresAt) {
    return null;
  }
  const expMs = new Date(planExpiresAt).getTime();
  if (!Number.isFinite(expMs)) return null;
  const remainingMs = expMs - nowMs;
  if (remainingMs <= 0) return null;

  const remainingHours = remainingMs / (1000 * 60 * 60);
  const sortedAsc = Array.isArray(stagesAsc) && stagesAsc.length > 0
    ? [...stagesAsc].sort((a, b) => a - b)
    : [24, 72];

  // Smallest stage whose hour threshold >= remainingHours is the active urgency window.
  let matchedHours = null;
  for (const h of sortedAsc) {
    if (remainingHours <= h) {
      matchedHours = h;
      break;
    }
  }
  if (matchedHours == null) return null;

  const stageKey = `${matchedHours}h`;
  if (String(lastStage || '').trim() === stageKey) {
    return null;
  }
  return {
    stageKey,
    thresholdHours: matchedHours,
    remainingMs,
    timeLeftText: formatTimeLeft(remainingMs),
  };
}

function renderReminderTemplate(template, vars) {
  return String(template || '')
    .replace(/\{plan\}/gi, vars.plan || 'VIP')
    .replace(/\{time_left\}/gi, vars.timeLeft || '')
    .replace(/\{name\}/gi, vars.name || 'Driver')
    .trim();
}

async function runExpiryReminderJob({ manual = false } = {}) {
  if (jobRunning) {
    return { ...lastRunStats, skippedRunning: true };
  }
  if (!db.isDbReady()) {
    return { ...lastRunStats, error: 'DB_NOT_READY' };
  }

  jobRunning = true;
  const startedAt = new Date().toISOString();
  try {
    const cfg = await db.getRemoteConfig();
    const enabled = cfg.auto_expiry_reminder_enabled !== false;
    if (!manual && !enabled) {
      lastRunStats = {
        lastRunAt: startedAt,
        manual: false,
        enabled: false,
        checkedUsers: 0,
        sentCount: 0,
        skippedCount: 0,
        error: null,
      };
      return lastRunStats;
    }

    const stagesAsc = parseReminderStagesAsc(cfg.expiry_reminder_hours || '72,24');
    const maxHours = stagesAsc[stagesAsc.length - 1] || 72;

    const usersRes = await db.query(
      `SELECT id, display_name, email, plan, plan_expires_at, fcm_token, last_expiry_reminder_stage
       FROM users
       WHERE status = 'active'
         AND plan IN ('trial', 'vip')
         AND plan_expires_at IS NOT NULL
         AND plan_expires_at > NOW()
         AND plan_expires_at <= NOW() + ($1::int * INTERVAL '1 hour')`,
      [maxHours]
    );

    const titleTpl =
      String(cfg.expiry_reminder_title || '').trim() ||
      '⏳ Your RIDOVEXA {plan} Plan Expires Soon!';
    const bodyTpl =
      String(cfg.expiry_reminder_body || '').trim() ||
      'Only {time_left} remaining. Renew now to keep unlimited auto-accept running.';

    let sentCount = 0;
    let skippedCount = 0;
    const nowMs = Date.now();

    for (const u of usersRes.rows) {
      const pick = pickReminderStage({
        plan: u.plan,
        planExpiresAt: u.plan_expires_at,
        lastStage: u.last_expiry_reminder_stage,
        stagesAsc,
        nowMs,
      });
      if (!pick) {
        skippedCount++;
        continue;
      }

      const vars = {
        plan: String(u.plan || 'VIP').toUpperCase(),
        timeLeft: pick.timeLeftText,
        name: u.display_name || u.email || 'Driver',
      };
      const title = renderReminderTemplate(titleTpl, vars);
      const body = renderReminderTemplate(bodyTpl, vars);

      await notifyDriver({
        userId: u.id,
        fcmToken: u.fcm_token || '',
        title,
        body,
        actionType: 'open_plans',
        actionPayload: {
          userId: u.id,
          plan: u.plan,
          stage: pick.stageKey,
          expiresAt: u.plan_expires_at,
        },
        createdBy: manual ? 'admin_reminder' : 'auto_reminder',
      });

      await db.query(
        `UPDATE users
         SET last_expiry_reminder_stage = $1, last_expiry_reminder_at = NOW()
         WHERE id = $2`,
        [pick.stageKey, u.id]
      );
      sentCount++;
    }

    lastRunStats = {
      lastRunAt: startedAt,
      manual,
      enabled,
      checkedUsers: usersRes.rows.length,
      sentCount,
      skippedCount,
      error: null,
    };
    return lastRunStats;
  } catch (err) {
    lastRunStats = {
      ...lastRunStats,
      lastRunAt: startedAt,
      manual,
      error: err.message,
    };
    return lastRunStats;
  } finally {
    jobRunning = false;
  }
}

function getReminderStatus() {
  return { ...lastRunStats, running: jobRunning };
}

function startReminderScheduler() {
  if (schedulerTimer) return;
  // Initial check 45 seconds after startup, then hourly.
  setTimeout(() => {
    runExpiryReminderJob({ manual: false }).catch((err) => {
      console.warn('[REMINDERS] Startup check failed:', err.message);
    });
  }, 45000);

  schedulerTimer = setInterval(() => {
    runExpiryReminderJob({ manual: false }).catch((err) => {
      console.warn('[REMINDERS] Scheduled run failed:', err.message);
    });
  }, 60 * 60 * 1000);
}

module.exports = {
  parseReminderStagesAsc,
  formatTimeLeft,
  pickReminderStage,
  renderReminderTemplate,
  runExpiryReminderJob,
  getReminderStatus,
  startReminderScheduler,
};
