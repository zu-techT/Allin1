'use strict';

const crypto = require('crypto');
const jwt = require('jsonwebtoken');
const config = require('../config');
const db = require('../db');
const firebase = require('../firebase');

function signSessionToken(payload, expiresIn = '30d') {
  return jwt.sign(payload, config.jwtSecret, { expiresIn });
}

function verifySessionToken(token) {
  return jwt.verify(token, config.jwtSecret);
}

function safeEqual(a, b) {
  const bufA = Buffer.from(String(a), 'utf8');
  const bufB = Buffer.from(String(b), 'utf8');
  if (bufA.length !== bufB.length) return false;
  return crypto.timingSafeEqual(bufA, bufB);
}

function extractBearer(req) {
  const auth = req.headers.authorization || '';
  if (auth.startsWith('Bearer ')) return auth.slice(7).trim();
  if (req.query && typeof req.query.token === 'string' && req.query.token.trim()) {
    return req.query.token.trim();
  }
  return '';
}

async function resolveDriverFromToken(token) {
  if (!token) return null;

  // 1. Try RIDOVEXA backend JWT first
  try {
    const decoded = verifySessionToken(token);
    if (decoded && decoded.userId && db.isDbReady()) {
      const res = await db.query('SELECT * FROM users WHERE id = $1', [decoded.userId]);
      if (res.rows[0]) return res.rows[0];
    }
  } catch (_) {}

  // 2. Fallback: verify Firebase ID Token directly
  if (firebase.isFirebaseReady()) {
    const fbUser = await firebase.verifyIdToken(token);
    if (fbUser && db.isDbReady()) {
      const upsert = await db.query(
        `INSERT INTO users (firebase_uid, email, display_name, photo_url, last_active_at)
         VALUES ($1, $2, $3, $4, NOW())
         ON CONFLICT (firebase_uid) DO UPDATE SET
           email = EXCLUDED.email,
           display_name = COALESCE(NULLIF(EXCLUDED.display_name, ''), users.display_name),
           photo_url = COALESCE(NULLIF(EXCLUDED.photo_url, ''), users.photo_url),
           last_active_at = NOW()
         RETURNING *`,
        [
          fbUser.uid,
          fbUser.email || '',
          fbUser.name || '',
          fbUser.picture || '',
        ]
      );
      return upsert.rows[0];
    }
  }

  return null;
}

function getIncomingDeviceId(req) {
  const h = req?.headers?.['x-device-id'] || req?.query?.deviceId || '';
  return String(h || '').trim().slice(0, 120);
}

function isDeviceMismatch(driver, incomingDeviceId, remoteConfig) {
  if (!driver || !remoteConfig || remoteConfig.single_device_lock_enabled === false) {
    return false;
  }
  if (driver.device_lock_exempt === true) return false;
  const bound = String(driver.bound_device_id || '').trim();
  const incoming = String(incomingDeviceId || '').trim();
  if (!bound || !incoming) return false;
  return bound !== incoming;
}

async function optionalDriverAuth(req, res, next) {
  const token = extractBearer(req);
  req.driverDeviceReplaced = false;
  req.boundDeviceName = '';
  if (!token) {
    req.driver = null;
    return next();
  }
  try {
    const driver = await resolveDriverFromToken(token);
    if (driver) {
      const remoteConfig = await db.getRemoteConfig().catch(() => null);
      if (isDeviceMismatch(driver, getIncomingDeviceId(req), remoteConfig)) {
        req.driver = null;
        req.driverDeviceReplaced = true;
        req.boundDeviceName = driver.bound_device_name || '';
        return next();
      }
    }
    req.driver = driver;
  } catch (_) {
    req.driver = null;
  }
  return next();
}

function createRequireDriverAuth({ allowBlocked = false } = {}) {
  return async function driverAuthMiddleware(req, res, next) {
    const token = extractBearer(req);
    if (!token) {
      return res.status(401).json({ error: 'AUTH_REQUIRED', message: 'Google sign-in token required' });
    }
    try {
      const driver = await resolveDriverFromToken(token);
      if (!driver) {
        return res.status(401).json({ error: 'INVALID_TOKEN', message: 'Session expired. Please sign in again.' });
      }
      if (!allowBlocked && driver.status === 'blocked') {
        return res.status(403).json({
          error: 'ACCOUNT_BLOCKED',
          message: 'Your account has been suspended by admin.',
        });
      }
      const remoteConfig = await db.getRemoteConfig().catch(() => null);
      if (isDeviceMismatch(driver, getIncomingDeviceId(req), remoteConfig)) {
        return res.status(401).json({
          error: 'DEVICE_SESSION_REPLACED',
          message: `This account is active on another device (${driver.bound_device_name || 'another phone'}). Sign in again or ask Admin to reset device lock.`,
          boundDeviceName: driver.bound_device_name || '',
        });
      }
      req.driver = driver;
      return next();
    } catch (err) {
      return res.status(401).json({ error: 'AUTH_FAILED', message: err.message });
    }
  };
}

const requireDriverAuth = createRequireDriverAuth({ allowBlocked: false });
const requireDriverAuthAllowBlocked = createRequireDriverAuth({ allowBlocked: true });

async function requireAdminAuth(req, res, next) {
  const token = extractBearer(req);
  if (!token) {
    return res.status(401).json({ error: 'ADMIN_AUTH_REQUIRED', message: 'Admin token required' });
  }

  try {
    const decoded = verifySessionToken(token);
    if (decoded && decoded.role === 'admin') {
      req.admin = decoded;
      return next();
    }
  } catch (_) {}

  if (firebase.isFirebaseReady()) {
    try {
      const fbUser = await firebase.verifyIdToken(token);
      const email = (fbUser.email || '').toLowerCase();
      if (email && config.adminEmails.includes(email)) {
        req.admin = { email, uid: fbUser.uid, role: 'admin' };
        return next();
      }
    } catch (_) {}
  }

  return res.status(401).json({ error: 'INVALID_ADMIN_TOKEN', message: 'Admin authentication failed' });
}

module.exports = {
  signSessionToken,
  verifySessionToken,
  safeEqual,
  getIncomingDeviceId,
  isDeviceMismatch,
  optionalDriverAuth,
  requireDriverAuth,
  requireDriverAuthAllowBlocked,
  requireAdminAuth,
};
