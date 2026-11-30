'use strict';

const { EventEmitter } = require('events');
const db = require('./db');
const firebase = require('./firebase');

const alertEmitter = new EventEmitter();
alertEmitter.setMaxListeners(100);

const ALERT_TYPE_SETTING_KEY = {
  new_user: 'new_user',
  new_plan_buy: 'new_plan_buy',
  payment_success: 'new_plan_buy',
  key_redeemed: 'new_plan_buy',
  ticket_created: 'support_ticket',
  ticket_reply: 'support_ticket',
  support_ticket: 'support_ticket',
  photo_review: 'photo_upload',
  photo_upload: 'photo_upload',
  order_accepted: 'order_accepted',
  payment_attempt: 'payment_attempt',
  payment_failed: 'payment_attempt',
  device_mismatch: 'device_mismatch',
};

/**
 * Sends a notification to a specific driver: records it in `push_notifications`
 * so it appears inside the in-app actionable Bell feed even if FCM is skipped/blocked,
 * and dispatches an FCM push if the device token is registered.
 */
async function notifyDriver({
  userId,
  fcmToken = '',
  title,
  body = '',
  actionType = 'none',
  actionPayload = {},
  createdBy = 'system',
}) {
  let pushResult = { ok: false, sentCount: 0, failedCount: 0 };
  const flatData = {
    type: String(actionType || 'none'),
    actionType: String(actionType || 'none'),
  };
  for (const [k, v] of Object.entries(actionPayload || {})) {
    if (v !== undefined && v !== null) flatData[k] = String(v);
  }

  if (fcmToken && firebase.isFirebaseReady()) {
    try {
      pushResult = await firebase.sendPush({
        tokens: [fcmToken],
        title: String(title || 'RIDOVEXA'),
        body: String(body || ''),
        data: flatData,
      });
    } catch (_) {}
  }

  const saved = await db.recordUserNotification({
    title,
    body,
    targetType: 'user',
    targetValue: String(userId || ''),
    actionType,
    actionPayload,
    sentCount: pushResult.sentCount || 0,
    failedCount: pushResult.failedCount || 0,
    createdBy,
  });

  return { saved, pushResult };
}

/**
 * Checks admin alert toggle in `remote_config.admin_alert_settings`, persists into
 * `admin_notifications`, and emits immediately over SSE to connected Admin Apps & Web Admin.
 */
async function notifyAdmin({
  type = 'system',
  title,
  body = '',
  actionType = 'none',
  actionPayload = {},
}) {
  try {
    const settingKey = ALERT_TYPE_SETTING_KEY[String(type || '')] || null;
    if (settingKey) {
      const cfg = await db.getRemoteConfig();
      const toggles =
        cfg?.admin_alert_settings && typeof cfg.admin_alert_settings === 'object'
          ? cfg.admin_alert_settings
          : {};
      if (toggles[settingKey] === false) {
        return null;
      }
    }
  } catch (_) {}

  const saved = await db.createAdminNotification({
    type,
    title,
    body,
    actionType,
    actionPayload,
  });

  if (saved) {
    alertEmitter.emit('alert', saved);
  }
  return saved;
}

module.exports = {
  alertEmitter,
  ALERT_TYPE_SETTING_KEY,
  notifyDriver,
  notifyAdmin,
};
