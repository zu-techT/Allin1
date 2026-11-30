'use strict';

const express = require('express');
const https = require('https');
const crypto = require('crypto');
const db = require('../db');
const config = require('../config');
const firebase = require('../firebase');
const { notifyDriver, notifyAdmin } = require('../notify');
const { evaluateUserPlan, buildAccessStatus } = require('../access');
const { requireDriverAuth, requireAdminAuth } = require('../middleware/auth');

const router = express.Router();

const EKQR_BASE = 'https://api.ekqr.in/api';

function httpJsonPost(fullUrl, body, label = 'Gateway') {
  return new Promise((resolve, reject) => {
    const payload = JSON.stringify(body);
    const url = new URL(fullUrl);
    const req = https.request(
      {
        hostname: url.hostname,
        path: url.pathname + url.search,
        method: 'POST',
        timeout: 15000,
        headers: {
          'Content-Type': 'application/json',
          'Content-Length': Buffer.byteLength(payload),
        },
      },
      (res) => {
        let raw = '';
        res.on('data', (chunk) => {
          raw += chunk;
        });
        res.on('end', () => {
          try {
            resolve(JSON.parse(raw));
          } catch (_) {
            resolve({
              status: false,
              success: false,
              msg: `${label} invalid response (${res.statusCode}): ${raw.slice(0, 180)}`,
            });
          }
        });
      }
    );
    req.on('timeout', () => {
      req.destroy(new Error(`${label} request timed out`));
    });
    req.on('error', reject);
    req.write(payload);
    req.end();
  });
}

function ekqrPost(endpointPath, body) {
  return httpJsonPost(EKQR_BASE + endpointPath, body, 'EkQR');
}

function eaglePaySign(params, keyOrSecret) {
  const items = Object.entries(params)
    .filter(([k, v]) => k !== 'sign' && v !== null && v !== undefined && String(v) !== '')
    .sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0));
  const raw = items.map(([k, v]) => `${k}=${v}`).join('&') + `&key=${keyOrSecret}`;
  return crypto.createHash('md5').update(raw).digest('hex').toUpperCase();
}

function eaglePayPost(endpoint, body) {
  return httpJsonPost(`${config.eaglePayBaseUrl}/${endpoint}`, body, 'EaglePay');
}

function isEaglePayConfigured() {
  return Boolean(config.eaglePayMchId && config.eaglePayMchKey);
}

function formatEkqrDate(dateInput) {
  const d = dateInput ? new Date(dateInput) : new Date();
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Asia/Kolkata',
    day: '2-digit',
    month: '2-digit',
    year: 'numeric',
  }).formatToParts(d);
  const map = Object.fromEntries(parts.map((p) => [p.type, p.value]));
  return `${map.day}-${map.month}-${map.year}`;
}

function formatAmount(val) {
  const n = Number(val);
  if (!Number.isFinite(n) || n <= 0) return '0';
  return Number.isInteger(n) ? String(n) : n.toFixed(2);
}

function sanitizeMobile(raw) {
  const digits = String(raw || '').replace(/\D/g, '');
  if (digits.length >= 10) return digits.slice(-10);
  return '9999999999';
}

function genTxnId(userId) {
  const rand = crypto.randomBytes(2).toString('hex').toUpperCase();
  return `RDX${userId}T${Date.now()}${rand}`;
}

function extractPaymentLinks(data) {
  const paymentUrl = (data?.payment_url || '').toString().trim();
  const rawIntent = data?.upi_intent;
  let upiIntent = '';
  let upiLinks = {};
  if (typeof rawIntent === 'string') {
    upiIntent = rawIntent.trim();
  } else if (rawIntent && typeof rawIntent === 'object') {
    upiLinks = {
      bhim: (rawIntent.bhim_link || '').toString().trim(),
      phonepe: (rawIntent.phonepe_link || '').toString().trim(),
      paytm: (rawIntent.paytm_link || '').toString().trim(),
      gpay: (rawIntent.gpay_link || '').toString().trim(),
    };
    upiIntent =
      upiLinks.bhim ||
      upiLinks.gpay ||
      upiLinks.phonepe ||
      upiLinks.paytm ||
      (rawIntent.upi_intent || '').toString().trim();
  }
  return { paymentUrl, upiIntent, upiLinks };
}

function serializePlan(row) {
  let features = row.features;
  if (typeof features === 'string') {
    try {
      features = JSON.parse(features);
    } catch (_) {
      features = [];
    }
  }
  if (!Array.isArray(features)) features = [];
  return {
    id: row.id,
    code: row.code,
    name: row.name,
    grant_plan: row.grant_plan,
    price_inr: Number(row.price_inr || 0),
    duration_days: Number(row.duration_days || 30),
    badge: row.badge || '',
    description: row.description || '',
    features: features.map((f) => String(f)).filter(Boolean),
    is_active: row.is_active !== false,
    sort_order: Number(row.sort_order || 0),
    created_at: row.created_at,
    updated_at: row.updated_at,
  };
}

async function fulfillSuccessfulPayment(
  clientTxnId,
  { ekqrTxnId = '', gatewayOrderId = '', paidAmount = null, note = '' } = {}
) {
  const result = await db.withTransaction(async (client) => {
    const payRes = await client.query(
      'SELECT * FROM payments WHERE client_txn_id = $1 FOR UPDATE',
      [clientTxnId]
    );
    const payment = payRes.rows[0];
    if (!payment) return null;

    if (payment.status === 'success') {
      const uRes = await client.query('SELECT * FROM users WHERE id = $1', [payment.user_id]);
      return { payment, user: uRes.rows[0] || null, alreadyProcessed: true };
    }

    if (paidAmount != null && Number.isFinite(Number(paidAmount))) {
      if (Number(paidAmount) + 0.01 < Number(payment.amount)) {
        await client.query(
          `UPDATE payments
           SET status = 'failed',
               ekqr_txn_id = COALESCE(NULLIF($2, ''), ekqr_txn_id),
               note = $3,
               updated_at = NOW()
           WHERE id = $1`,
          [
            payment.id,
            String(ekqrTxnId || ''),
            `Amount mismatch: paid ${paidAmount}, expected ${payment.amount}`,
          ]
        );
        return {
          payment: { ...payment, status: 'failed' },
          user: null,
          amountMismatch: true,
        };
      }
    }

    const updatedPay = await client.query(
      `UPDATE payments
       SET status = 'success',
           ekqr_txn_id = COALESCE(NULLIF($2, ''), ekqr_txn_id),
           gateway_order_id = COALESCE(NULLIF($3, ''), gateway_order_id),
           note = COALESCE(NULLIF($4, ''), note),
           updated_at = NOW()
       WHERE id = $1
       RETURNING *`,
      [payment.id, String(ekqrTxnId || ''), String(gatewayOrderId || ''), String(note || '')]
    );

    const effectivePlan = ['trial', 'vip'].includes(payment.plan) ? payment.plan : 'vip';
    const baseDays = Math.max(1, Number(payment.plan_days || 30));
    const bonusDays = Math.max(0, Number(payment.bonus_days || 0));
    const days = baseDays + bonusDays;
    const paySource = `${effectivePlan.toUpperCase()} UPI (${String(payment.gateway || 'UPI').toUpperCase()})${payment.coupon_code ? ` + ${payment.coupon_code}` : ''}`;

    const updatedUser = await client.query(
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
         active_key_code = '',
         last_expiry_reminder_stage = ''
       WHERE id = $3
       RETURNING *`,
      [effectivePlan, days, payment.user_id, paySource]
    );

    if (payment.coupon_code) {
      const cRes = await client.query(
        `SELECT * FROM coupons WHERE UPPER(code) = UPPER($1) FOR UPDATE`,
        [payment.coupon_code]
      );
      const couponRow = cRes.rows[0];
      if (couponRow) {
        const dupRed = await client.query(
          `SELECT 1 FROM coupon_redemptions WHERE payment_id = $1 LIMIT 1`,
          [payment.id]
        );
        if (dupRed.rowCount === 0) {
          await client.query(
            `UPDATE coupons SET used_count = used_count + 1, updated_at = NOW() WHERE id = $1`,
            [couponRow.id]
          );
          await client.query(
            `INSERT INTO coupon_redemptions (coupon_id, user_id, payment_id, discount_inr, bonus_days)
             VALUES ($1, $2, $3, $4, $5)`,
            [
              couponRow.id,
              payment.user_id,
              payment.id,
              Number(payment.discount_inr || 0),
              bonusDays,
            ]
          );
        }
      }
    }

    return {
      payment: updatedPay.rows[0],
      user: updatedUser.rows[0] || null,
      alreadyProcessed: false,
    };
  });

  if (result && !result.alreadyProcessed && !result.amountMismatch && result.user) {
    const pay = result.payment;
    const u = result.user;
    const totalDays = Number(pay.plan_days || 30) + Number(pay.bonus_days || 0);
    const couponTag = pay.coupon_code ? ` • Coupon ${pay.coupon_code}` : '';
    notifyDriver({
      userId: u.id,
      fcmToken: u.fcm_token,
      title: `${String(pay.plan || 'vip').toUpperCase()} Plan Activated (${totalDays}d)`,
      body: `Payment of ₹${pay.amount} verified!${pay.bonus_days > 0 ? ` Includes +${pay.bonus_days} bonus days.` : ''} Your RIDOVEXA plan is now active.`,
      actionType: 'open_plans',
      actionPayload: { paymentId: pay.id, plan: pay.plan },
      createdBy: 'payment',
    }).catch(() => {});

    notifyAdmin({
      type: 'new_plan_buy',
      title: `Plan Purchased: ₹${pay.amount} (${String(pay.plan || 'vip').toUpperCase()})`,
      body: `${u.display_name || u.email || 'Driver'} activated ${String(pay.plan || 'vip').toUpperCase()} for ${totalDays}d${couponTag}`,
      actionType: 'open_payment',
      actionPayload: { paymentId: pay.id, userId: u.id, amount: pay.amount },
    }).catch(() => {});
  }

  return result;
}

async function verifyPaymentWithEkqr(payment) {
  if (!payment || !config.ekqrApiKey) {
    return { checked: false, payment, user: null };
  }
  const txnDate = formatEkqrDate(payment.created_at);
  const ekqrRes = await ekqrPost('/check_order_status', {
    key: config.ekqrApiKey,
    client_txn_id: payment.client_txn_id,
    txn_date: txnDate,
  });

  if (!ekqrRes || !ekqrRes.status || !ekqrRes.data) {
    return { checked: true, ekqrRes, payment, user: null };
  }

  const data = ekqrRes.data;
  const gwStatus = String(data.status || '').trim().toLowerCase();
  const upiTxnId = String(data.upi_txn_id || data.utr || data.txn_id || '').trim();
  const gwOrderId = String(data.id || data.order_id || '').trim();
  const paidAmount = data.amount != null ? Number(data.amount) : null;
  const remark = String(data.remark || ekqrRes.msg || '').trim();

  if (gwStatus === 'success') {
    const fulfilled = await fulfillSuccessfulPayment(payment.client_txn_id, {
      ekqrTxnId: upiTxnId,
      gatewayOrderId: gwOrderId,
      paidAmount,
      note: remark || 'Verified via EkQR',
    });
    return {
      checked: true,
      ekqrRes,
      payment: fulfilled?.payment || payment,
      user: fulfilled?.user || null,
      activated: Boolean(fulfilled && !fulfilled.amountMismatch),
    };
  }

  if (['failure', 'failed', 'cancelled', 'expired'].includes(gwStatus) && payment.status === 'pending') {
    const upd = await db.query(
      `UPDATE payments
       SET status = 'failed',
           ekqr_txn_id = COALESCE(NULLIF($2, ''), ekqr_txn_id),
           gateway_order_id = COALESCE(NULLIF($3, ''), gateway_order_id),
           note = COALESCE(NULLIF($4, ''), note),
           updated_at = NOW()
       WHERE id = $1 AND status = 'pending'
       RETURNING *`,
      [payment.id, upiTxnId, gwOrderId, remark || `Gateway status: ${gwStatus}`]
    );
    return { checked: true, ekqrRes, payment: upd.rows[0] || payment, user: null };
  }

  return { checked: true, ekqrRes, payment, user: null };
}

async function verifyPaymentWithEaglePay(payment) {
  if (!payment || !isEaglePayConfigured()) {
    return { checked: false, payment, user: null };
  }
  const reqBody = {
    mchId: config.eaglePayMchId,
    mchOrderNo: payment.client_txn_id,
  };
  reqBody.sign = eaglePaySign(reqBody, config.eaglePayMchKey);

  const epRes = await eaglePayPost('check-order-status', reqBody);
  if (!epRes || epRes.success !== true) {
    return { checked: true, epRes, payment, user: null };
  }

  const ourStatus = String(epRes.our_status || '').trim().toLowerCase();
  const gwData = epRes.gateway_response?.data || {};
  const payStatus = String(gwData.payStatus ?? '').trim();
  const gwOrderNo = String(gwData.orderNo || epRes.order_no || '').trim();
  const gwMchOrderId = String(gwData.mchOrderId || payment.gateway_order_id || '').trim();
  const paidAmount = epRes.amount != null ? Number(epRes.amount) : (gwData.amount != null ? Number(gwData.amount) : null);

  const isSuccess =
    ourStatus === 'success' ||
    ourStatus === 'completed' ||
    ourStatus === 'paid' ||
    payStatus === '1' ||
    payStatus === '2';

  if (isSuccess) {
    const fulfilled = await fulfillSuccessfulPayment(payment.client_txn_id, {
      ekqrTxnId: gwOrderNo,
      gatewayOrderId: gwMchOrderId,
      paidAmount,
      note: 'Verified via Eagle Pay',
    });
    return {
      checked: true,
      epRes,
      payment: fulfilled?.payment || payment,
      user: fulfilled?.user || null,
      activated: Boolean(fulfilled && !fulfilled.amountMismatch),
    };
  }

  if (['failed', 'failure', 'cancelled', 'expired'].includes(ourStatus) && payment.status === 'pending') {
    const upd = await db.query(
      `UPDATE payments
       SET status = 'failed',
           ekqr_txn_id = COALESCE(NULLIF($2, ''), ekqr_txn_id),
           gateway_order_id = COALESCE(NULLIF($3, ''), gateway_order_id),
           note = COALESCE(NULLIF($4, ''), note),
           updated_at = NOW()
       WHERE id = $1 AND status = 'pending'
       RETURNING *`,
      [payment.id, gwOrderNo, gwMchOrderId, `Eagle Pay status: ${ourStatus}`]
    );
    return { checked: true, epRes, payment: upd.rows[0] || payment, user: null };
  }

  return { checked: true, epRes, payment, user: null };
}

async function verifyPaymentWithGateway(payment) {
  if (!payment) return { checked: false, payment: null, user: null };
  if (payment.gateway === 'eaglepay') {
    return verifyPaymentWithEaglePay(payment);
  }
  return verifyPaymentWithEkqr(payment);
}

// ── Public & Driver Endpoints ─────────────────────────────────────────────────

// GET /api/payment/plans — active plans + active gateway for Flutter app
router.get('/plans', async (_req, res) => {
  try {
    const [rows, remoteConfig] = await Promise.all([
      db.getSubscriptionPlans(),
      db.getRemoteConfig(),
    ]);
    const activeGateway = ['ekqr', 'eaglepay'].includes(remoteConfig.payment_gateway)
      ? remoteConfig.payment_gateway
      : 'eaglepay';
    res.json({
      ok: true,
      activeGateway,
      ekqrConfigured: Boolean(config.ekqrApiKey),
      eaglePayConfigured: isEaglePayConfigured(),
      plans: rows.map(serializePlan),
    });
  } catch (err) {
    res.status(500).json({ error: 'PLANS_FETCH_FAILED', message: err.message });
  }
});

// POST /api/payment/create — signed-in driver creates an order on active gateway (Eagle Pay or EkQR)
router.post('/create', requireDriverAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) {
      return res.status(503).json({ error: 'DB_NOT_READY', message: 'Database not ready.' });
    }

    const remoteConfig = await db.getRemoteConfig();
    const activeGateway = ['ekqr', 'eaglepay'].includes(remoteConfig.payment_gateway)
      ? remoteConfig.payment_gateway
      : 'eaglepay';

    if (activeGateway === 'eaglepay' && !isEaglePayConfigured()) {
      return res.status(503).json({
        error: 'PAYMENT_NOT_CONFIGURED',
        message: 'Eagle Pay gateway credentials are not configured on the server yet.',
      });
    }
    if (activeGateway === 'ekqr' && !config.ekqrApiKey) {
      return res.status(503).json({
        error: 'PAYMENT_NOT_CONFIGURED',
        message: 'EkQR payment gateway key is not configured on the server yet.',
      });
    }

    const body = req.body || {};
    const planCode = String(body.planCode || body.plan_code || body.plan || '').trim().toLowerCase();
    if (!planCode) {
      return res.status(400).json({ error: 'PLAN_REQUIRED', message: 'Please select a plan.' });
    }

    const planRes = await db.query(
      `SELECT * FROM subscription_plans WHERE code = $1 AND is_active = TRUE`,
      [planCode]
    );
    const planRow = planRes.rows[0];
    if (!planRow) {
      return res.status(404).json({ error: 'INVALID_PLAN', message: 'Selected plan is not available.' });
    }

    const baseAmountNum = Number(planRow.price_inr);
    if (!Number.isFinite(baseAmountNum) || baseAmountNum <= 0) {
      return res.status(400).json({ error: 'INVALID_AMOUNT', message: 'Plan price must be greater than 0.' });
    }

    const driver = req.driver;
    const rawCouponCode = String(body.couponCode || body.coupon_code || '').trim().toUpperCase();
    let finalAmountNum = baseAmountNum;
    let discountInr = 0;
    let bonusDays = 0;
    let appliedCoupon = '';

    if (rawCouponCode) {
      const cRes = await db.query('SELECT * FROM coupons WHERE UPPER(code) = $1 LIMIT 1', [rawCouponCode]);
      const coupon = cRes.rows[0];
      if (!coupon) {
        return res.status(400).json({ error: 'INVALID_COUPON', message: 'Invalid coupon code.' });
      }
      const usedRes = await db.query(
        'SELECT COUNT(*)::int AS cnt FROM coupon_redemptions WHERE coupon_id = $1 AND user_id = $2',
        [coupon.id, driver.id]
      );
      const calc = db.computeCouponDiscount(
        coupon,
        baseAmountNum,
        planRow.code,
        usedRes.rows[0]?.cnt || 0
      );
      if (!calc.valid) {
        return res.status(400).json({ error: 'INVALID_COUPON', message: calc.reason });
      }
      finalAmountNum = calc.finalPrice;
      discountInr = calc.discountInr;
      bonusDays = calc.bonusDays;
      appliedCoupon = calc.code;
    }

    const customerName = String(body.customerName || driver.display_name || 'RIDOVEXA Driver')
      .trim()
      .slice(0, 60);
    const customerEmail = String(driver.email || 'driver@ridovexa.com').trim();
    const customerMobile = sanitizeMobile(body.customerMobile || body.mobile);
    const clientTxnId = genTxnId(driver.id);
    const amountStr = formatAmount(finalAmountNum);

    const insertRes = await db.query(
      `INSERT INTO payments (
        user_id, gateway, client_txn_id, amount, plan, plan_code, plan_days,
        status, customer_name, customer_email, customer_mobile, note,
        coupon_code, discount_inr, bonus_days
      ) VALUES ($1, $2, $3, $4, $5, $6, $7, 'pending', $8, $9, $10, $11, $12, $13, $14)
      RETURNING *`,
      [
        driver.id,
        activeGateway,
        clientTxnId,
        finalAmountNum,
        planRow.grant_plan || 'vip',
        planRow.code,
        Number(planRow.duration_days || 30),
        customerName,
        customerEmail,
        customerMobile,
        `${activeGateway.toUpperCase()} checkout initiated for ${planRow.name}${appliedCoupon ? ` (Coupon ${appliedCoupon})` : ''}`,
        appliedCoupon,
        discountInr,
        bonusDays,
      ]
    );

    if (activeGateway === 'eaglepay') {
      const epPayload = {
        mchId: config.eaglePayMchId,
        mchOrderNo: clientTxnId,
        amount: amountStr,
        notifyUrl: `${config.publicBaseUrl}/api/payment/eaglepay/callback`,
      };
      epPayload.sign = eaglePaySign(epPayload, config.eaglePayMchKey);

      const epRes = await eaglePayPost('payin', epPayload);
      if (!epRes || epRes.success !== true || !epRes.data) {
        const errMsg = epRes?.message || epRes?.msg || 'Eagle Pay declined order creation.';
        await db.query(
          `UPDATE payments SET status = 'failed', note = $2, updated_at = NOW() WHERE id = $1`,
          [insertRes.rows[0].id, String(errMsg).slice(0, 250)]
        );
        notifyAdmin({
          type: 'payment_failed',
          title: `Payment Failed: ₹${amountStr}`,
          body: `${customerName} (${customerEmail}): ${errMsg}`.slice(0, 180),
          actionType: 'open_payment',
          actionPayload: { paymentId: insertRes.rows[0].id, userId: driver.id },
        }).catch(() => {});
        return res.status(502).json({ error: 'EAGLEPAY_ERROR', message: errMsg });
      }

      const paymentUrl = String(epRes.data.payment_url || epRes.data.pay_url || '').trim();
      const gatewayOrderId = String(epRes.data.order_no || '').trim();

      await db.query(
        `UPDATE payments
         SET payment_url = $2, gateway_order_id = $3, updated_at = NOW()
         WHERE id = $1`,
        [insertRes.rows[0].id, paymentUrl, gatewayOrderId]
      );

      return res.json({
        ok: true,
        gateway: 'eaglepay',
        client_txn_id: clientTxnId,
        gateway_order_id: gatewayOrderId,
        payment_url: paymentUrl,
        upi_intent: '',
        upi_links: {},
        amount: amountStr,
        original_amount: formatAmount(baseAmountNum),
        discount_inr: discountInr,
        bonus_days: bonusDays,
        coupon_code: appliedCoupon,
        plan: serializePlan(planRow),
      });
    }

    // EkQR flow
    const redirectUrl = `${config.publicBaseUrl}/api/payment/return`;
    const ekqrRes = await ekqrPost('/create_order', {
      key: config.ekqrApiKey,
      client_txn_id: clientTxnId,
      amount: amountStr,
      p_info: `RIDOVEXA ${planRow.name} (${planRow.duration_days} Days)`,
      customer_name: customerName || 'RIDOVEXA Driver',
      customer_email: customerEmail,
      customer_mobile: customerMobile,
      redirect_url: redirectUrl,
    });

    if (!ekqrRes || !ekqrRes.status || !ekqrRes.data) {
      const errMsg = ekqrRes?.msg || ekqrRes?.user_msg || 'Payment gateway declined order creation.';
      await db.query(
        `UPDATE payments SET status = 'failed', note = $2, updated_at = NOW() WHERE id = $1`,
        [insertRes.rows[0].id, String(errMsg).slice(0, 250)]
      );
      notifyAdmin({
        type: 'payment_failed',
        title: `Payment Failed: ₹${amountStr}`,
        body: `${customerName} (${customerEmail}): ${errMsg}`.slice(0, 180),
        actionType: 'open_payment',
        actionPayload: { paymentId: insertRes.rows[0].id, userId: driver.id },
      }).catch(() => {});
      return res.status(502).json({ error: 'EKQR_ERROR', message: errMsg });
    }

    const { paymentUrl, upiIntent, upiLinks } = extractPaymentLinks(ekqrRes.data);
    const gatewayOrderId = String(ekqrRes.data.order_id || ekqrRes.data.id || '').trim();

    await db.query(
      `UPDATE payments
       SET payment_url = $2, upi_intent = $3, gateway_order_id = $4, updated_at = NOW()
       WHERE id = $1`,
      [insertRes.rows[0].id, paymentUrl, upiIntent, gatewayOrderId]
    );

    return res.json({
      ok: true,
      gateway: 'ekqr',
      client_txn_id: clientTxnId,
      gateway_order_id: gatewayOrderId,
      payment_url: paymentUrl,
      upi_intent: upiIntent,
      upi_links: upiLinks,
      amount: amountStr,
      original_amount: formatAmount(baseAmountNum),
      discount_inr: discountInr,
      bonus_days: bonusDays,
      coupon_code: appliedCoupon,
      plan: serializePlan(planRow),
    });
  } catch (err) {
    return res.status(500).json({ error: 'CREATE_FAILED', message: err.message });
  }
});

// GET /api/payment/status/:txnId — driver checks status (actively verifies pending txn with active gateway)
router.get('/status/:txnId', requireDriverAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const txnId = String(req.params.txnId || '').trim();
    const payRes = await db.query(
      `SELECT * FROM payments WHERE client_txn_id = $1 AND user_id = $2`,
      [txnId, req.driver.id]
    );
    let payment = payRes.rows[0];
    if (!payment) return res.status(404).json({ error: 'NOT_FOUND', message: 'Order not found.' });

    let user = req.driver;
    if (payment.status === 'pending') {
      const checked = await verifyPaymentWithGateway(payment);
      payment = checked.payment || payment;
      if (checked.user) user = checked.user;
    } else if (payment.status === 'success') {
      const uRes = await db.query('SELECT * FROM users WHERE id = $1', [req.driver.id]);
      if (uRes.rows[0]) user = uRes.rows[0];
    }

    const remoteConfig = await db.getRemoteConfig();
    const evalUser = await evaluateUserPlan(user);
    const sanitized = db.sanitizeUser(evalUser);
    return res.json({
      ok: true,
      status: payment.status,
      payment,
      user: sanitized,
      access: buildAccessStatus(sanitized, remoteConfig),
    });
  } catch (err) {
    return res.status(500).json({ error: 'STATUS_CHECK_FAILED', message: err.message });
  }
});

// GET /api/payment/my-payments — driver's own recent payment history
router.get('/my-payments', requireDriverAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.json({ ok: true, payments: [] });
    const result = await db.query(
      `SELECT id, client_txn_id, ekqr_txn_id, amount, plan, plan_code, plan_days, status, note, created_at, updated_at
       FROM payments
       WHERE user_id = $1
       ORDER BY created_at DESC
       LIMIT 25`,
      [req.driver.id]
    );
    res.json({ ok: true, payments: result.rows });
  } catch (err) {
    res.status(500).json({ error: 'HISTORY_FAILED', message: err.message });
  }
});

// POST /api/payment/callback — EkQR Webhook
router.post('/callback', async (req, res) => {
  try {
    const raw = req.body || {};
    const payload = raw.data && typeof raw.data === 'object' ? raw.data : raw;
    const clientTxnId = String(payload.client_txn_id || raw.client_txn_id || '').trim();
    if (!clientTxnId) {
      return res.status(400).json({ status: false, message: 'client_txn_id missing' });
    }

    const payRes = await db.query('SELECT * FROM payments WHERE client_txn_id = $1', [clientTxnId]);
    const payment = payRes.rows[0];
    if (!payment) {
      return res.status(404).json({ status: false, message: 'Order not found' });
    }

    if (config.ekqrApiKey) {
      // Authoritative server-to-server verification with EkQR before trusting payload
      await verifyPaymentWithEkqr(payment);
    } else {
      const hookStatus = String(payload.status || '').trim().toLowerCase();
      if (hookStatus === 'success') {
        await fulfillSuccessfulPayment(clientTxnId, {
          ekqrTxnId: payload.upi_txn_id || payload.utr || '',
          gatewayOrderId: payload.order_id || payload.id || '',
          paidAmount: payload.amount,
          note: payload.remark || 'Webhook success',
        });
      } else if (['failed', 'failure', 'cancelled'].includes(hookStatus)) {
        await db.query(
          `UPDATE payments SET status = 'failed', note = $2, updated_at = NOW()
           WHERE client_txn_id = $1 AND status = 'pending'`,
          [clientTxnId, String(payload.remark || 'Webhook failed').slice(0, 250)]
        );
      }
    }

    return res.json({ status: true, message: 'Webhook processed' });
  } catch (err) {
    console.error('[PAYMENT] Callback error:', err.message);
    return res.status(500).json({ status: false, message: err.message });
  }
});

// POST /api/payment/eaglepay/callback — Eagle Pay Webhook (supports test=true verification)
router.post('/eaglepay/callback', async (req, res) => {
  try {
    const raw = req.body || {};
    const payload = raw.data && typeof raw.data === 'object' ? raw.data : raw;

    if (
      raw.test === true ||
      raw.test === 'true' ||
      payload.test === true ||
      payload.test === 'true'
    ) {
      return res.status(200).json({
        code: 200,
        success: true,
        test: true,
        message: 'RIDOVEXA Eagle Pay callback verified',
      });
    }

    const mchOrderNo = String(
      payload.mchOrderNo || payload.merchant_order_no || payload.order_no || raw.mchOrderNo || ''
    ).trim();

    if (!mchOrderNo) {
      return res.status(400).json({ code: 400, success: false, message: 'mchOrderNo missing' });
    }

    const payRes = await db.query(
      `SELECT * FROM payments WHERE client_txn_id = $1 OR gateway_order_id = $1 LIMIT 1`,
      [mchOrderNo]
    );
    const payment = payRes.rows[0];
    if (!payment) {
      return res.status(404).json({ code: 404, success: false, message: 'Order not found' });
    }

    if (isEaglePayConfigured()) {
      await verifyPaymentWithEaglePay(payment);
    } else {
      const st = String(payload.status || payload.our_status || '').trim().toLowerCase();
      if (st === 'success' || st === 'completed' || st === 'paid') {
        await fulfillSuccessfulPayment(payment.client_txn_id, {
          ekqrTxnId: payload.orderNo || payload.order_no || '',
          paidAmount: payload.amount,
          note: 'Eagle Pay webhook success',
        });
      }
    }

    return res.json({ code: 200, success: true, message: 'success' });
  } catch (err) {
    console.error('[EAGLEPAY] Callback error:', err.message);
    return res.status(500).json({ code: 500, success: false, message: err.message });
  }
});

// GET /api/payment/return & /api/payment/callback — browser redirect after UPI checkout
async function handleReturnPage(req, res) {
  const clientTxnId = String(req.query.client_txn_id || '').trim();
  let finalStatus = 'pending';
  let planLabel = '';
  let amountStr = '';

  if (clientTxnId && db.isDbReady()) {
    try {
      const payRes = await db.query('SELECT * FROM payments WHERE client_txn_id = $1', [clientTxnId]);
      let payment = payRes.rows[0];
      if (payment) {
        if (payment.status === 'pending' && config.ekqrApiKey) {
          const verified = await verifyPaymentWithEkqr(payment);
          payment = verified.payment || payment;
        }
        finalStatus = payment.status || 'pending';
        planLabel = String(payment.plan_code || payment.plan || '').toUpperCase();
        amountStr = formatAmount(payment.amount);
      }
    } catch (_) {}
  }

  const isSuccess = finalStatus === 'success';
  const isFailed = finalStatus === 'failed';
  const badgeColor = isSuccess ? '#16A34A' : isFailed ? '#DC2626' : '#F47B1E';
  const title = isSuccess
    ? 'Payment Successful!'
    : isFailed
    ? 'Payment Not Completed'
    : 'Checking Payment Status...';
  const subtitle = isSuccess
    ? `Your RIDOVEXA ${planLabel} plan (₹${amountStr}) is now active! Return to the RIDOVEXA app to use unlimited Auto Accept.`
    : isFailed
    ? 'The payment did not complete. Return to the RIDOVEXA app and try again.'
    : 'Please return to the RIDOVEXA app — your plan will activate automatically as soon as UPI confirms.';

  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  return res.send(`<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>RIDOVEXA Payment Status</title>
  <style>
    body { margin:0; font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif; background:#0F1E33; color:#F8FAFC; display:flex; align-items:center; justify-content:center; min-height:100vh; padding:20px; }
    .card { max-width:420px; width:100%; background:#162B49; border:1px solid rgba(244,123,30,0.45); border-radius:20px; padding:28px 22px; text-align:center; box-shadow:0 20px 50px rgba(0,0,0,0.4); }
    .badge { width:64px; height:64px; margin:0 auto 14px; border-radius:50%; background:${badgeColor}; display:flex; align-items:center; justify-content:center; font-size:30px; font-weight:900; }
    h2 { margin:0 0 8px; font-size:21px; }
    p { margin:0 0 18px; font-size:14px; color:#CBD5E1; line-height:1.5; }
    .txn { font-size:12px; color:#94A3B8; background:rgba(15,30,51,0.7); padding:8px 12px; border-radius:10px; word-break:break-all; margin-bottom:18px; }
    .hint { font-size:12.5px; color:#FBBF24; font-weight:700; }
  </style>
</head>
<body>
  <div class="card">
    <div class="badge">${isSuccess ? '✓' : isFailed ? '✕' : '⏳'}</div>
    <h2>${title}</h2>
    <p>${subtitle}</p>
    ${clientTxnId ? `<div class="txn">Ref: ${clientTxnId}</div>` : ''}
    <div class="hint">You can close this tab and switch back to the RIDOVEXA app.</div>
  </div>
</body>
</html>`);
}

router.get('/return', handleReturnPage);
router.get('/callback', handleReturnPage);

// ── Admin Payment & Plan Management Endpoints ─────────────────────────────────

// GET /api/payment/admin/payments
router.get('/admin/payments', requireAdminAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) {
      return res.json({
        payments: [],
        stats: { total_success: 0, total_pending: 0, total_failed: 0, total_admin_grants: 0, total_revenue: 0 },
      });
    }
    const limit = Math.min(250, Math.max(10, Number(req.query.limit || 120)));
    const statusFilter = String(req.query.status || '').trim();
    const params = [limit];
    let where = '';
    if (['pending', 'success', 'failed', 'admin_grant'].includes(statusFilter)) {
      params.push(statusFilter);
      where = `WHERE p.status = $2`;
    }

    const [rowsRes, statsRes] = await Promise.all([
      db.query(
        `SELECT p.*,
                COALESCE(NULLIF(u.display_name, ''), p.customer_name) AS user_name,
                COALESCE(NULLIF(u.email, ''), p.customer_email) AS user_email
         FROM payments p
         LEFT JOIN users u ON u.id = p.user_id
         ${where}
         ORDER BY p.created_at DESC
         LIMIT $1`,
        params
      ),
      db.query(`
        SELECT
          COUNT(*) FILTER (WHERE status = 'success')::int AS total_success,
          COUNT(*) FILTER (WHERE status = 'pending')::int AS total_pending,
          COUNT(*) FILTER (WHERE status = 'failed')::int AS total_failed,
          COUNT(*) FILTER (WHERE status = 'admin_grant')::int AS total_admin_grants,
          COALESCE(SUM(amount) FILTER (WHERE status = 'success'), 0)::float AS total_revenue
        FROM payments
      `),
    ]);

    res.json({ payments: rowsRes.rows, stats: statsRes.rows[0] });
  } catch (err) {
    res.status(500).json({ error: 'PAYMENTS_FETCH_FAILED', message: err.message });
  }
});

// POST /api/payment/admin/payments/:id/verify — manually re-check pending payment with its gateway
router.post('/admin/payments/:id/verify', requireAdminAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) return res.status(400).json({ error: 'INVALID_ID' });

    const payRes = await db.query('SELECT * FROM payments WHERE id = $1', [id]);
    const payment = payRes.rows[0];
    if (!payment) return res.status(404).json({ error: 'PAYMENT_NOT_FOUND' });

    const result = await verifyPaymentWithGateway(payment);
    res.json({
      ok: true,
      payment: result.payment,
      user: result.user,
      gatewayResponse: result.epRes || result.ekqrRes || null,
    });
  } catch (err) {
    res.status(500).json({ error: 'VERIFY_FAILED', message: err.message });
  }
});

// POST /api/payment/admin/grant — admin manually grants/extends/revokes plan by user ID or email
router.post('/admin/grant', requireAdminAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const { user_id, plan, days, reason, mode } = req.body || {};

    const targetRaw = String(user_id || '').trim();
    if (!targetRaw || !plan) {
      return res.status(400).json({ error: 'MISSING_FIELDS', message: 'User ID/Email and plan are required.' });
    }

    let userRow = null;
    if (/^\d+$/.test(targetRaw)) {
      const r = await db.query('SELECT * FROM users WHERE id = $1', [Number(targetRaw)]);
      userRow = r.rows[0];
    } else {
      const r = await db.query('SELECT * FROM users WHERE LOWER(email) = LOWER($1) LIMIT 1', [targetRaw]);
      userRow = r.rows[0];
    }
    if (!userRow) {
      return res.status(404).json({ error: 'USER_NOT_FOUND', message: `No driver found for "${targetRaw}"` });
    }

    let targetPlan = String(plan).trim().toLowerCase();
    let planDays = Number(days || 0);
    let planCode = targetPlan;

    // Allow passing a custom plan code from subscription_plans too
    if (!['free', 'trial', 'vip'].includes(targetPlan)) {
      const spRes = await db.query('SELECT * FROM subscription_plans WHERE code = $1', [targetPlan]);
      if (!spRes.rows[0]) {
        return res.status(400).json({ error: 'INVALID_PLAN', message: 'Invalid plan selected.' });
      }
      planCode = spRes.rows[0].code;
      targetPlan = spRes.rows[0].grant_plan;
      if (!Number.isFinite(planDays) || planDays <= 0) {
        planDays = Number(spRes.rows[0].duration_days || 30);
      }
    }

    if (targetPlan !== 'free' && (!Number.isFinite(planDays) || planDays < 1)) {
      return res.status(400).json({ error: 'INVALID_DAYS', message: 'Duration days must be >= 1.' });
    }

    const updatedUser = await db.withTransaction(async (client) => {
      const clientTxnId = `ADMIN${userRow.id}T${Date.now()}`;
      await client.query(
        `INSERT INTO payments (
          user_id, client_txn_id, ekqr_txn_id, amount, plan, plan_code, plan_days,
          status, customer_name, customer_email, note
        ) VALUES ($1, $2, $3, 0, $4, $5, $6, 'admin_grant', $7, $8, $9)`,
        [
          userRow.id,
          clientTxnId,
          `ADMIN:${req.admin?.email || 'admin'}`,
          targetPlan,
          planCode,
          targetPlan === 'free' ? 0 : Math.floor(planDays),
          userRow.display_name || 'Driver',
          userRow.email || '',
          String(reason || 'Manual admin grant').slice(0, 250),
        ]
      );

      if (targetPlan === 'free') {
        const uRes = await client.query(
          `UPDATE users
           SET plan = 'free', plan_expires_at = NULL, plan_started_at = NULL, plan_source = '', active_key_code = ''
           WHERE id = $1 RETURNING *`,
          [userRow.id]
        );
        return uRes.rows[0];
      }

      const grantLabel = String(reason || '').trim()
        ? String(reason).trim().slice(0, 80)
        : `Admin Grant (${targetPlan.toUpperCase()})`;

      if (mode === 'extend') {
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
             active_key_code = ''
           WHERE id = $3
           RETURNING *`,
          [targetPlan, Math.floor(planDays), userRow.id, grantLabel]
        );
        return uRes.rows[0];
      }

      const uRes = await client.query(
        `UPDATE users
         SET plan = $1,
             plan_started_at = NOW(),
             plan_expires_at = NOW() + ($2::int * INTERVAL '1 day'),
             plan_source = $4,
             active_key_code = ''
         WHERE id = $3
         RETURNING *`,
        [targetPlan, Math.floor(planDays), userRow.id, grantLabel]
      );
      return uRes.rows[0];
    });

    if (updatedUser) {
      const isRevoked = updatedUser.plan === 'free';
      await notifyDriver({
        userId: updatedUser.id,
        fcmToken: updatedUser.fcm_token,
        title: isRevoked ? 'Subscription Expired / Revoked' : `${updatedUser.plan.toUpperCase()} Plan Activated`,
        body: isRevoked
          ? 'Your plan has ended. Activate a plan or key to continue using auto-accept services.'
          : 'Your RIDOVEXA subscription has been updated by admin.',
        actionType: 'open_plans',
        actionPayload: { userId: updatedUser.id, plan: updatedUser.plan },
        createdBy: req.admin?.email || 'admin',
      });
    }

    res.json({ ok: true, user: db.sanitizeUser(updatedUser) });
  } catch (err) {
    res.status(500).json({ error: 'GRANT_FAILED', message: err.message });
  }
});

// DELETE /api/payment/admin/payments/:id
router.delete('/admin/payments/:id', requireAdminAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) return res.status(400).json({ error: 'INVALID_ID' });
    await db.query('DELETE FROM payments WHERE id = $1', [id]);
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: 'DELETE_FAILED', message: err.message });
  }
});

// ── Admin Plan Management CRUD ────────────────────────────────────────────────

// GET /api/payment/admin/plans — all plans (active + hidden) + breakdown
router.get('/admin/plans', requireAdminAuth, async (_req, res) => {
  try {
    const [plans, remoteConfig] = await Promise.all([
      db.getSubscriptionPlans({ includeInactive: true }),
      db.getRemoteConfig(),
    ]);
    let subscriberCounts = {};
    if (db.isDbReady()) {
      const countsRes = await db.query(
        `SELECT plan, COUNT(*)::int AS count FROM users GROUP BY plan`
      );
      for (const r of countsRes.rows) {
        subscriberCounts[r.plan] = r.count;
      }
    }
    const activeGateway = ['ekqr', 'eaglepay'].includes(remoteConfig.payment_gateway)
      ? remoteConfig.payment_gateway
      : 'eaglepay';
    res.json({
      ok: true,
      activeGateway,
      ekqrConfigured: Boolean(config.ekqrApiKey),
      eaglePayConfigured: isEaglePayConfigured(),
      plans: plans.map(serializePlan),
      subscriberCounts,
      subscriptionGate: {
        require_subscription: Boolean(remoteConfig.require_subscription),
        new_user_trial_days: Number(remoteConfig.new_user_trial_days || 0),
        payment_gateway: activeGateway,
      },
    });
  } catch (err) {
    res.status(500).json({ error: 'ADMIN_PLANS_FAILED', message: err.message });
  }
});

function parseFeaturesInput(raw) {
  if (Array.isArray(raw)) {
    return raw.map((x) => String(x).trim()).filter(Boolean);
  }
  if (typeof raw === 'string') {
    return raw
      .split(/\r?\n/)
      .map((x) => x.trim())
      .filter(Boolean);
  }
  return [];
}

// POST /api/payment/admin/plans — create a new plan
router.post('/admin/plans', requireAdminAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const body = req.body || {};
    const code = String(body.code || '')
      .trim()
      .toLowerCase()
      .replace(/[^a-z0-9_]+/g, '_')
      .replace(/^_+|_+$/g, '');
    const name = String(body.name || '').trim();
    const grantPlan = ['trial', 'vip'].includes(String(body.grant_plan || '').toLowerCase())
      ? String(body.grant_plan).toLowerCase()
      : 'vip';
    const priceInr = Number(body.price_inr);
    const durationDays = Number(body.duration_days);
    const badge = String(body.badge || '').trim().slice(0, 40);
    const description = String(body.description || '').trim();
    const features = parseFeaturesInput(body.features);
    const isActive = body.is_active !== false;
    const sortOrder = Number.isFinite(Number(body.sort_order)) ? Number(body.sort_order) : 10;

    if (!code || !name) {
      return res.status(400).json({ error: 'MISSING_FIELDS', message: 'Plan code and name are required.' });
    }
    if (!Number.isFinite(priceInr) || priceInr <= 0) {
      return res.status(400).json({ error: 'INVALID_PRICE', message: 'Price (INR) must be greater than 0.' });
    }
    if (!Number.isFinite(durationDays) || durationDays < 1) {
      return res.status(400).json({ error: 'INVALID_DURATION', message: 'Duration days must be >= 1.' });
    }

    const result = await db.query(
      `INSERT INTO subscription_plans (
        code, name, grant_plan, price_inr, duration_days,
        badge, description, features, is_active, sort_order
      ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8::jsonb, $9, $10)
      RETURNING *`,
      [
        code,
        name,
        grantPlan,
        priceInr,
        Math.floor(durationDays),
        badge,
        description,
        JSON.stringify(features),
        isActive,
        sortOrder,
      ]
    );
    res.status(201).json({ ok: true, plan: serializePlan(result.rows[0]) });
  } catch (err) {
    if (err.code === '23505') {
      return res.status(409).json({ error: 'DUPLICATE_CODE', message: 'A plan with this code already exists.' });
    }
    res.status(500).json({ error: 'PLAN_CREATE_FAILED', message: err.message });
  }
});

// PUT /api/payment/admin/plans/:id — update plan code, pricing, duration, status, features
router.put('/admin/plans/:id', requireAdminAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) return res.status(400).json({ error: 'INVALID_ID' });

    const body = req.body || {};
    const cleanCode =
      body.code !== undefined
        ? String(body.code)
            .trim()
            .toLowerCase()
            .replace(/[^a-z0-9_]+/g, '_')
            .replace(/^_+|_+$/g, '')
        : null;
    if (cleanCode !== null && !cleanCode) {
      return res.status(400).json({ error: 'INVALID_CODE', message: 'Plan code cannot be empty.' });
    }
    const features = body.features !== undefined ? JSON.stringify(parseFeaturesInput(body.features)) : null;
    const grantPlan =
      body.grant_plan !== undefined && ['trial', 'vip'].includes(String(body.grant_plan).toLowerCase())
        ? String(body.grant_plan).toLowerCase()
        : null;
    const priceInr = body.price_inr != null ? Number(body.price_inr) : null;
    const durationDays = body.duration_days != null ? Math.floor(Number(body.duration_days)) : null;

    if (priceInr !== null && (!Number.isFinite(priceInr) || priceInr <= 0)) {
      return res.status(400).json({ error: 'INVALID_PRICE', message: 'Price must be > 0.' });
    }
    if (durationDays !== null && (!Number.isFinite(durationDays) || durationDays < 1)) {
      return res.status(400).json({ error: 'INVALID_DURATION', message: 'Duration days must be >= 1.' });
    }

    const result = await db.query(
      `UPDATE subscription_plans SET
        code = COALESCE($1, code),
        name = COALESCE($2, name),
        grant_plan = COALESCE($3, grant_plan),
        price_inr = COALESCE($4, price_inr),
        duration_days = COALESCE($5, duration_days),
        badge = COALESCE($6, badge),
        description = COALESCE($7, description),
        features = COALESCE($8::jsonb, features),
        is_active = COALESCE($9, is_active),
        sort_order = COALESCE($10, sort_order),
        updated_at = NOW()
       WHERE id = $11
       RETURNING *`,
      [
        cleanCode,
        body.name !== undefined ? String(body.name).trim() : null,
        grantPlan,
        priceInr,
        durationDays,
        body.badge !== undefined ? String(body.badge).trim().slice(0, 40) : null,
        body.description !== undefined ? String(body.description).trim() : null,
        features,
        typeof body.is_active === 'boolean' ? body.is_active : null,
        body.sort_order != null && Number.isFinite(Number(body.sort_order))
          ? Number(body.sort_order)
          : null,
        id,
      ]
    );

    if (!result.rows[0]) return res.status(404).json({ error: 'PLAN_NOT_FOUND' });
    res.json({ ok: true, plan: serializePlan(result.rows[0]) });
  } catch (err) {
    if (err.code === '23505') {
      return res.status(409).json({ error: 'DUPLICATE_CODE', message: 'Another plan already uses this Plan Code.' });
    }
    res.status(500).json({ error: 'PLAN_UPDATE_FAILED', message: err.message });
  }
});

// DELETE /api/payment/admin/plans/:id
router.delete('/admin/plans/:id', requireAdminAuth, async (req, res) => {
  try {
    if (!db.isDbReady()) return res.status(503).json({ error: 'DB_NOT_READY' });
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) return res.status(400).json({ error: 'INVALID_ID' });

    const del = await db.query('DELETE FROM subscription_plans WHERE id = $1 RETURNING *', [id]);
    if (!del.rows[0]) return res.status(404).json({ error: 'PLAN_NOT_FOUND' });
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: 'PLAN_DELETE_FAILED', message: err.message });
  }
});

module.exports = router;
