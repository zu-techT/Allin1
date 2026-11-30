'use strict';

const db = require('./db');
const firebase = require('./firebase');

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
 * Records an actionable notification for Admins (visible in Admin App + Web Admin).
 */
async function notifyAdmin({
  type = 'system',
  title,
  body = '',
  actionType = 'none',
  actionPayload = {},
}) {
  return db.createAdminNotification({
    type,
    title,
    body,
    actionType,
    actionPayload,
  });
}

module.exports = {
  notifyDriver,
  notifyAdmin,
};
