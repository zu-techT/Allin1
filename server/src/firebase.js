'use strict';

const admin = require('firebase-admin');
const config = require('./config');

let firebaseReady = false;
let firebaseError = null;

function parseServiceAccount() {
  const raw = config.firebaseServiceAccountJson;
  if (raw) {
    try {
      return JSON.parse(raw);
    } catch (_) {
      try {
        const decoded = Buffer.from(raw, 'base64').toString('utf8');
        return JSON.parse(decoded);
      } catch (err) {
        throw new Error(`Invalid FIREBASE_SERVICE_ACCOUNT_JSON: ${err.message}`);
      }
    }
  }

  if (config.firebaseProjectId && config.firebaseClientEmail && config.firebasePrivateKey) {
    return {
      projectId: config.firebaseProjectId,
      clientEmail: config.firebaseClientEmail,
      privateKey: config.firebasePrivateKey,
    };
  }
  return null;
}

function initFirebase() {
  try {
    if (admin.apps.length > 0) {
      firebaseReady = true;
      return true;
    }

    const serviceAccount = parseServiceAccount();
    if (!serviceAccount) {
      firebaseReady = false;
      firebaseError = 'Firebase Service Account credentials not configured yet';
      console.warn('[Firebase] Not configured yet (set FIREBASE_SERVICE_ACCOUNT_JSON).');
      return false;
    }

    admin.initializeApp({
      credential: admin.credential.cert(serviceAccount),
    });

    firebaseReady = true;
    firebaseError = null;
    console.log('[Firebase] Admin SDK initialized for project:', serviceAccount.project_id || serviceAccount.projectId);
    return true;
  } catch (err) {
    firebaseReady = false;
    firebaseError = err.message;
    console.error('[Firebase] Init failed:', err.message);
    return false;
  }
}

async function verifyIdToken(idToken) {
  if (!firebaseReady) {
    throw new Error(firebaseError || 'Firebase Auth not configured on server');
  }
  return admin.auth().verifyIdToken(idToken);
}

async function sendPush({ tokens = [], topic = null, title, body, data = {} }) {
  if (!firebaseReady) {
    return {
      ok: false,
      sentCount: 0,
      failedCount: tokens.length,
      error: firebaseError || 'Firebase Admin SDK not configured',
    };
  }

  const stringData = {};
  for (const [k, v] of Object.entries(data || {})) {
    stringData[k] = String(v ?? '');
  }

  if (topic) {
    try {
      const msgId = await admin.messaging().send({
        topic,
        notification: { title, body },
        data: stringData,
        android: {
          priority: 'high',
          notification: {
            channelId: 'ridovexa_alerts',
            sound: 'default',
          },
        },
      });
      return { ok: true, sentCount: 1, failedCount: 0, messageId: msgId };
    } catch (err) {
      return { ok: false, sentCount: 0, failedCount: 1, error: err.message };
    }
  }

  const cleanTokens = [...new Set(tokens.map((t) => String(t || '').trim()).filter(Boolean))];
  if (cleanTokens.length === 0) {
    return { ok: true, sentCount: 0, failedCount: 0, invalidTokens: [] };
  }

  let sentCount = 0;
  let failedCount = 0;
  const invalidTokens = [];

  for (let i = 0; i < cleanTokens.length; i += 500) {
    const batch = cleanTokens.slice(i, i + 500);
    const resp = await admin.messaging().sendEachForMulticast({
      tokens: batch,
      notification: { title, body },
      data: stringData,
      android: {
        priority: 'high',
        notification: {
          channelId: 'ridovexa_alerts',
          sound: 'default',
        },
      },
    });
    sentCount += resp.successCount;
    failedCount += resp.failureCount;
    resp.responses.forEach((r, idx) => {
      if (!r.success) {
        const code = r.error?.code || '';
        if (
          code === 'messaging/registration-token-not-registered' ||
          code === 'messaging/invalid-registration-token'
        ) {
          invalidTokens.push(batch[idx]);
        }
      }
    });
  }

  return { ok: true, sentCount, failedCount, invalidTokens };
}

module.exports = {
  initFirebase,
  isFirebaseReady: () => firebaseReady,
  getFirebaseError: () => firebaseError,
  verifyIdToken,
  sendPush,
};
