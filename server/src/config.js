'use strict';

require('dotenv').config();

function parseFirebaseWebConfig() {
  if (process.env.FIREBASE_WEB_CONFIG_JSON) {
    try {
      const parsed = JSON.parse(process.env.FIREBASE_WEB_CONFIG_JSON);
      if (parsed && parsed.apiKey && parsed.projectId) return parsed;
    } catch (_) {}
  }

  const apiKey = process.env.FIREBASE_API_KEY || '';
  const authDomain = process.env.FIREBASE_AUTH_DOMAIN || '';
  const projectId = process.env.FIREBASE_PROJECT_ID || '';
  const storageBucket = process.env.FIREBASE_STORAGE_BUCKET || '';
  const messagingSenderId = process.env.FIREBASE_MESSAGING_SENDER_ID || '';
  const appId = process.env.FIREBASE_APP_ID || '';

  if (!apiKey || !projectId) return null;
  return {
    apiKey,
    authDomain: authDomain || `${projectId}.firebaseapp.com`,
    projectId,
    storageBucket: storageBucket || `${projectId}.firebasestorage.app`,
    messagingSenderId,
    appId,
  };
}

const adminEmails = (process.env.ADMIN_EMAILS || process.env.ADMIN_EMAIL || 'admin@ridovexa.com')
  .split(',')
  .map((e) => e.trim().toLowerCase())
  .filter(Boolean);

module.exports = {
  port: Number(process.env.PORT || 3000),
  databaseUrl: (process.env.DATABASE_URL || '').trim(),
  jwtSecret: process.env.JWT_SECRET || 'ridovexa-dev-secret-change-in-railway',
  adminEmail: (process.env.ADMIN_EMAIL || 'admin@ridovexa.com').trim(),
  adminPassword: process.env.ADMIN_PASSWORD || 'Ridovexa@2026',
  adminEmails,
  firebaseServiceAccountJson: (process.env.FIREBASE_SERVICE_ACCOUNT_JSON || '').trim(),
  firebaseProjectId: (process.env.FIREBASE_PROJECT_ID || '').trim(),
  firebaseClientEmail: (process.env.FIREBASE_CLIENT_EMAIL || '').trim(),
  firebasePrivateKey: (process.env.FIREBASE_PRIVATE_KEY || '').replace(/\\n/g, '\n'),
  firebaseWebConfig: parseFirebaseWebConfig(),
  ekqrApiKey: (process.env.EKQR_API_KEY || '').trim(),
  eaglePayBaseUrl: (process.env.EAGLEPAY_BASE_URL || 'https://xgxbscfgfhtiizzxipog.supabase.co/functions/v1')
    .trim()
    .replace(/\/+$/, ''),
  eaglePayMchId: (process.env.EAGLEPAY_MCH_ID || '').trim(),
  eaglePayMchKey: (process.env.EAGLEPAY_MCH_KEY || '').trim(),
  eaglePayMchSecret: (process.env.EAGLEPAY_MCH_SECRET || '').trim(),
  publicBaseUrl: (
    process.env.PUBLIC_BASE_URL ||
    process.env.RAILWAY_STATIC_URL ||
    'https://allin1-production-66cf2f2e.up.railway.app'
  )
    .trim()
    .replace(/\/+$/, ''),
  serverVersion: '1.4.28',
};
