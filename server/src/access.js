'use strict';

const db = require('./db');

async function expireStalePlans() {
  if (!db.isDbReady()) return;
  await db.query(
    `UPDATE users
     SET plan = 'free',
         plan_expires_at = NULL,
         plan_started_at = NULL,
         plan_source = '',
         active_key_code = ''
     WHERE plan <> 'free'
       AND plan_expires_at IS NOT NULL
       AND plan_expires_at <= NOW()`
  );
}

async function evaluateUserPlan(user) {
  if (!user) return null;
  if (
    user.plan &&
    user.plan !== 'free' &&
    user.plan_expires_at &&
    new Date(user.plan_expires_at).getTime() <= Date.now()
  ) {
    if (db.isDbReady()) {
      const updated = await db.query(
        `UPDATE users
         SET plan = 'free',
             plan_expires_at = NULL,
             plan_started_at = NULL,
             plan_source = '',
             active_key_code = ''
         WHERE id = $1
         RETURNING *`,
        [user.id]
      );
      if (updated.rows[0]) return updated.rows[0];
    }
    return {
      ...user,
      plan: 'free',
      plan_expires_at: null,
      plan_started_at: null,
      plan_source: '',
      active_key_code: '',
    };
  }
  return user;
}

function buildAccessStatus(user, remoteConfig, todayCount = 0) {
  const cfg = remoteConfig || {};
  const requireSub = cfg.require_subscription !== false;

  if (!user) {
    return {
      hasAccess: !requireSub,
      reason: 'guest',
      todayCount,
      unlimited: !requireSub,
    };
  }
  if (user.status === 'blocked') {
    return { hasAccess: false, reason: 'blocked', todayCount, unlimited: false };
  }
  if (user.photo_status === 'rejected') {
    return { hasAccess: false, reason: 'photo_rejected', todayCount, unlimited: false };
  }
  if (!user.onboarding_completed) {
    return { hasAccess: false, reason: 'onboarding_required', todayCount, unlimited: false };
  }
  if (!requireSub) {
    return { hasAccess: true, reason: 'free_global', todayCount, unlimited: true };
  }
  const hasActivePaidPlan =
    user.plan &&
    user.plan !== 'free' &&
    (!user.plan_expires_at || new Date(user.plan_expires_at).getTime() > Date.now());
  if (hasActivePaidPlan) {
    return { hasAccess: true, reason: user.plan, todayCount, unlimited: true };
  }
  return { hasAccess: false, reason: 'upgrade_required', todayCount, unlimited: false };
}

module.exports = {
  expireStalePlans,
  evaluateUserPlan,
  buildAccessStatus,
};
