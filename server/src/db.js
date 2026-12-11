'use strict';

const { Pool } = require('pg');
const config = require('./config');

const DEFAULT_REMOTE_CONFIG = {
  id: 1,
  maintenance_mode: false,
  maintenance_message: 'RIDOVEXA is currently undergoing scheduled maintenance. Please check back shortly.',
  min_app_version_code: 1,
  latest_app_version_code: 42,
  latest_app_version_name: '1.4.29',
  force_update: false,
  apk_download_url: 'https://github.com/zu-techT/Allin1/releases/download/latest/RIDOVEXA-release.apk',
  live_web_url: '',
  announcement_enabled: false,
  announcement_title: 'Welcome to RIDOVEXA Live',
  announcement_body: 'Automatic Accept is synced live with cloud rules & instant alerts.',
  announcement_type: 'info',
  require_subscription: true,
  free_daily_limit: 0,
  new_user_trial_days: 0,
  payment_gateway: 'eaglepay',
  referral_enabled: true,
  referral_referrer_days: 3,
  referral_referee_days: 2,
  referral_reward_on: 'onboarding',
  admin_alert_settings: {
    new_user: true,
    new_plan_buy: true,
    support_ticket: true,
    photo_upload: true,
    order_accepted: true,
    payment_attempt: false,
    device_mismatch: true,
  },
  ticket_support_enabled: true,
  call_support_enabled: false,
  support_phone: '',
  whatsapp_support_enabled: false,
  support_whatsapp: '',
  whatsapp_prefill: 'Hello RIDOVEXA Support, I need help.',
  floating_hud_enabled: true,
  single_device_lock_enabled: true,
  single_device_mode: 'kick_previous',
  auto_expiry_reminder_enabled: true,
  expiry_reminder_hours: '72,24',
  expiry_reminder_title: '⏳ Your RIDOVEXA {plan} Plan Expires Soon!',
  expiry_reminder_body: 'Only {time_left} remaining. Renew now to keep unlimited auto-accept running.',
  oem_guide_enabled: true,
  min_admin_version_code: 1,
  latest_admin_version_code: 1,
  latest_admin_version_name: '1.0.0',
  admin_force_update: false,
  admin_apk_download_url: '',
  smart_location_enabled: true,
  location_default_radius_km: 5,
  location_allow_driver_radius: true,
  location_radius_presets: '2,5,6,10',
  location_max_areas: 20,
  smart_location_platforms: {
    porter: true,
    rapido: true,
    ola: true,
    uber: true,
  },
  go_home_enabled: true,
  pincode_alias_enabled: true,
  hub_presets_enabled: true,
  hotspot_finder_enabled: false,
  city_packs_enabled: true,
  face_liveness_enabled: true,
  face_liveness_blink_required: true,
  face_liveness_auto_approve: true,
  updated_at: new Date().toISOString(),
};

const DEFAULT_PLATFORM_RULES = [
  {
    key_name: 'porter',
    display_name: 'Porter',
    default_package: 'com.theporter.android.driverapp',
    alt_packages: ['com.theporter.android.driverapp', 'com.theporter.android.partnerapp', 'in.theporter.driverapp'],
    accept_keywords: ['swipe to accept', 'slide to accept', 'drag to accept', 'accept in', 'accept order', 'accept booking', 'accept delivery', 'accept'],
    reject_keywords: ['accepted', 'auto accept', 'accepting', 'accept and earn', 'accept & earn', 'available orders', 'go online', 'go offline', 'on duty', 'off duty', 'skip'],
    accept_mode: 'swipe',
    globally_enabled: true,
    cooldown_ms: 2000,
  },
  {
    key_name: 'rapido',
    display_name: 'Rapido',
    default_package: 'com.rapido.rider',
    alt_packages: ['com.rapido.rider'],
    accept_keywords: ['accept ride', 'accept order', 'accept delivery', 'accept', 'slide to accept'],
    reject_keywords: ['accepted', 'auto accept'],
    accept_mode: 'tap',
    globally_enabled: true,
    cooldown_ms: 2500,
  },
  {
    key_name: 'ola',
    display_name: 'Ola',
    default_package: 'com.olacabs.oladriver',
    alt_packages: ['com.olacabs.oladriver'],
    accept_keywords: ['accept ride', 'accept trip', 'accept booking', 'accept'],
    reject_keywords: ['accepted', 'auto accept'],
    accept_mode: 'tap',
    globally_enabled: true,
    cooldown_ms: 2500,
  },
  {
    key_name: 'uber',
    display_name: 'Uber',
    default_package: 'com.ubercab.driver',
    alt_packages: ['com.ubercab.driver', 'com.ubercab.uberdriver'],
    accept_keywords: ['confirm', 'match', 'confirm trip', 'confirm ride', 'confirm delivery', 'confirm order', 'accept trip', 'accept ride', 'accept delivery', 'accept', 'tap to accept'],
    reject_keywords: ['accepted', 'auto accept'],
    accept_mode: 'tap',
    globally_enabled: true,
    cooldown_ms: 2500,
  },
];

const DEFAULT_SUBSCRIPTION_PLANS = [
  {
    code: 'trial',
    name: 'Trial Pass',
    grant_plan: 'trial',
    price_inr: 99,
    duration_days: 30,
    badge: 'STARTER',
    description: 'Best to start 24x7 automatic accept on all apps',
    features: [
      'Auto accept for Porter, Rapido, Ola & Uber',
      'Minimum fare, pickup & drop range filters',
      'Live cloud sync & instant push alerts',
    ],
    is_active: true,
    sort_order: 1,
  },
  {
    code: 'vip',
    name: 'VIP Pro',
    grant_plan: 'vip',
    price_inr: 199,
    duration_days: 90,
    badge: 'POPULAR',
    description: '3 months unlimited auto accept + priority updates',
    features: [
      'Unlimited daily auto accepts (no quota limit)',
      'All 4 driver platforms unlocked for 90 days',
      'Priority cloud rule updates & background alerts',
    ],
    is_active: true,
    sort_order: 2,
  },
  {
    code: 'vip_yearly',
    name: 'VIP Annual',
    grant_plan: 'vip',
    price_inr: 599,
    duration_days: 365,
    badge: 'BEST VALUE',
    description: 'Full 1 year VIP access with maximum savings',
    features: [
      '365 days non-stop VIP unlimited orders',
      'All upcoming features & updates included',
      'Lowest effective monthly cost',
    ],
    is_active: true,
    sort_order: 3,
  },
];

const DEFAULT_CITIES = [
  'Delhi NCR',
  'Mumbai',
  'Bengaluru',
  'Hyderabad',
  'Pune',
  'Chennai',
  'Kolkata',
  'Ahmedabad',
  'Surat',
  'Jaipur',
  'Lucknow',
  'Indore',
];

let pool = null;
let dbReady = false;
let dbError = null;

function createPool() {
  if (!config.databaseUrl) {
    dbError = 'DATABASE_URL not configured';
    return null;
  }
  const isLocal =
    config.databaseUrl.includes('localhost') ||
    config.databaseUrl.includes('127.0.0.1');

  return new Pool({
    connectionString: config.databaseUrl,
    ssl: isLocal ? false : { rejectUnauthorized: false },
    max: 15,
    idleTimeoutMillis: 30000,
    connectionTimeoutMillis: 8000,
  });
}

async function initDb() {
  pool = createPool();
  if (!pool) {
    console.warn('[DB] Running in memory-fallback mode (DATABASE_URL missing).');
    return false;
  }

  try {
    await pool.query('SELECT 1');
    await pool.query(`
      CREATE TABLE IF NOT EXISTS users (
        id SERIAL PRIMARY KEY,
        firebase_uid TEXT UNIQUE NOT NULL,
        email TEXT NOT NULL,
        display_name TEXT DEFAULT '',
        photo_url TEXT DEFAULT '',
        role TEXT NOT NULL DEFAULT 'driver',
        status TEXT NOT NULL DEFAULT 'active',
        plan TEXT NOT NULL DEFAULT 'free',
        plan_expires_at TIMESTAMPTZ NULL,
        vehicle_id TEXT NOT NULL DEFAULT '2w',
        selected_apps TEXT NOT NULL DEFAULT 'porter,rapido,ola,uber',
        lang TEXT NOT NULL DEFAULT 'en',
        fcm_token TEXT DEFAULT '',
        app_version TEXT DEFAULT '1.0.0',
        total_accepted INTEGER NOT NULL DEFAULT 0,
        last_active_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      );

      CREATE TABLE IF NOT EXISTS remote_config (
        id INTEGER PRIMARY KEY,
        maintenance_mode BOOLEAN NOT NULL DEFAULT FALSE,
        maintenance_message TEXT NOT NULL DEFAULT '',
        min_app_version_code INTEGER NOT NULL DEFAULT 1,
        latest_app_version_code INTEGER NOT NULL DEFAULT 1,
        latest_app_version_name TEXT NOT NULL DEFAULT '1.0.0',
        force_update BOOLEAN NOT NULL DEFAULT FALSE,
        apk_download_url TEXT NOT NULL DEFAULT '',
        live_web_url TEXT NOT NULL DEFAULT '',
        announcement_enabled BOOLEAN NOT NULL DEFAULT FALSE,
        announcement_title TEXT NOT NULL DEFAULT '',
        announcement_body TEXT NOT NULL DEFAULT '',
        announcement_type TEXT NOT NULL DEFAULT 'info',
        require_subscription BOOLEAN NOT NULL DEFAULT FALSE,
        free_daily_limit INTEGER NOT NULL DEFAULT 50,
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      );

      CREATE TABLE IF NOT EXISTS platform_rules (
        key_name TEXT PRIMARY KEY,
        display_name TEXT NOT NULL,
        default_package TEXT NOT NULL,
        alt_packages JSONB NOT NULL DEFAULT '[]'::jsonb,
        accept_keywords JSONB NOT NULL DEFAULT '[]'::jsonb,
        reject_keywords JSONB NOT NULL DEFAULT '[]'::jsonb,
        accept_mode TEXT NOT NULL DEFAULT 'tap',
        globally_enabled BOOLEAN NOT NULL DEFAULT TRUE,
        cooldown_ms INTEGER NOT NULL DEFAULT 2500,
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      );

      CREATE TABLE IF NOT EXISTS order_events (
        id SERIAL PRIMARY KEY,
        user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
        platform TEXT NOT NULL,
        action TEXT NOT NULL DEFAULT 'ACCEPTED',
        fare NUMERIC(10, 2) NULL,
        pickup_km NUMERIC(6, 2) NULL,
        drop_km NUMERIC(6, 2) NULL,
        sub_type TEXT DEFAULT '',
        log_text TEXT NOT NULL,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      );

      CREATE TABLE IF NOT EXISTS push_notifications (
        id SERIAL PRIMARY KEY,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        target_type TEXT NOT NULL DEFAULT 'all',
        target_value TEXT DEFAULT '',
        sent_count INTEGER NOT NULL DEFAULT 0,
        failed_count INTEGER NOT NULL DEFAULT 0,
        created_by TEXT DEFAULT 'admin',
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      );

      CREATE INDEX IF NOT EXISTS idx_users_email ON users(email);
      CREATE INDEX IF NOT EXISTS idx_users_last_active ON users(last_active_at DESC);
      CREATE INDEX IF NOT EXISTS idx_order_events_created ON order_events(created_at DESC);
      CREATE INDEX IF NOT EXISTS idx_order_events_user_log ON order_events(user_id, log_text);

      CREATE TABLE IF NOT EXISTS payments (
        id SERIAL PRIMARY KEY,
        user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
        client_txn_id VARCHAR(120) UNIQUE NOT NULL,
        ekqr_txn_id VARCHAR(120) DEFAULT '',
        amount DECIMAL(10,2) NOT NULL DEFAULT 0,
        plan VARCHAR(30) NOT NULL DEFAULT 'trial',
        plan_days INTEGER NOT NULL DEFAULT 30,
        status VARCHAR(30) NOT NULL DEFAULT 'pending',
        customer_name TEXT DEFAULT '',
        customer_email TEXT DEFAULT '',
        customer_mobile TEXT DEFAULT '',
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      );

      CREATE INDEX IF NOT EXISTS idx_payments_user ON payments(user_id);
      CREATE INDEX IF NOT EXISTS idx_payments_status ON payments(status);
      CREATE INDEX IF NOT EXISTS idx_payments_created ON payments(created_at DESC);

      ALTER TABLE payments ADD COLUMN IF NOT EXISTS gateway VARCHAR(30) NOT NULL DEFAULT 'ekqr';
      ALTER TABLE payments ADD COLUMN IF NOT EXISTS plan_code VARCHAR(40) DEFAULT '';
      ALTER TABLE payments ADD COLUMN IF NOT EXISTS payment_url TEXT DEFAULT '';
      ALTER TABLE payments ADD COLUMN IF NOT EXISTS upi_intent TEXT DEFAULT '';
      ALTER TABLE payments ADD COLUMN IF NOT EXISTS gateway_order_id TEXT DEFAULT '';
      ALTER TABLE payments ADD COLUMN IF NOT EXISTS note TEXT DEFAULT '';
      ALTER TABLE payments ADD COLUMN IF NOT EXISTS coupon_code VARCHAR(40) DEFAULT '';
      ALTER TABLE payments ADD COLUMN IF NOT EXISTS discount_inr NUMERIC(10, 2) NOT NULL DEFAULT 0;
      ALTER TABLE payments ADD COLUMN IF NOT EXISTS bonus_days INTEGER NOT NULL DEFAULT 0;

      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS payment_gateway TEXT NOT NULL DEFAULT 'eaglepay';
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS referral_enabled BOOLEAN NOT NULL DEFAULT TRUE;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS referral_referrer_days INTEGER NOT NULL DEFAULT 3;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS referral_referee_days INTEGER NOT NULL DEFAULT 2;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS referral_reward_on TEXT NOT NULL DEFAULT 'onboarding';
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS new_user_trial_days INTEGER NOT NULL DEFAULT 0;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS admin_alert_settings JSONB NOT NULL DEFAULT '{"new_user":true,"new_plan_buy":true,"support_ticket":true,"photo_upload":true,"order_accepted":true,"payment_attempt":false,"device_mismatch":true}'::jsonb;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS ticket_support_enabled BOOLEAN NOT NULL DEFAULT TRUE;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS call_support_enabled BOOLEAN NOT NULL DEFAULT FALSE;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS support_phone TEXT DEFAULT '';
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS whatsapp_support_enabled BOOLEAN NOT NULL DEFAULT FALSE;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS support_whatsapp TEXT DEFAULT '';
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS whatsapp_prefill TEXT DEFAULT 'Hello RIDOVEXA Support, I need help.';
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS floating_hud_enabled BOOLEAN NOT NULL DEFAULT TRUE;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS single_device_lock_enabled BOOLEAN NOT NULL DEFAULT TRUE;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS single_device_mode TEXT NOT NULL DEFAULT 'kick_previous';
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS auto_expiry_reminder_enabled BOOLEAN NOT NULL DEFAULT TRUE;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS expiry_reminder_hours TEXT NOT NULL DEFAULT '72,24';
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS expiry_reminder_title TEXT DEFAULT '⏳ Your RIDOVEXA {plan} Plan Expires Soon!';
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS expiry_reminder_body TEXT DEFAULT 'Only {time_left} remaining. Renew now to keep unlimited auto-accept running.';
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS oem_guide_enabled BOOLEAN NOT NULL DEFAULT TRUE;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS min_admin_version_code INTEGER NOT NULL DEFAULT 1;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS latest_admin_version_code INTEGER NOT NULL DEFAULT 1;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS latest_admin_version_name TEXT NOT NULL DEFAULT '1.0.0';
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS admin_force_update BOOLEAN NOT NULL DEFAULT FALSE;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS admin_apk_download_url TEXT NOT NULL DEFAULT '';
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS smart_location_enabled BOOLEAN NOT NULL DEFAULT TRUE;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS location_default_radius_km NUMERIC(5,1) NOT NULL DEFAULT 5;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS location_allow_driver_radius BOOLEAN NOT NULL DEFAULT TRUE;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS location_radius_presets TEXT NOT NULL DEFAULT '2,5,6,10';
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS location_max_areas INTEGER NOT NULL DEFAULT 20;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS smart_location_platforms JSONB NOT NULL DEFAULT '{"porter":true,"rapido":true,"ola":true,"uber":true}'::jsonb;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS go_home_enabled BOOLEAN NOT NULL DEFAULT TRUE;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS pincode_alias_enabled BOOLEAN NOT NULL DEFAULT TRUE;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS hub_presets_enabled BOOLEAN NOT NULL DEFAULT TRUE;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS hotspot_finder_enabled BOOLEAN NOT NULL DEFAULT TRUE;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS city_packs_enabled BOOLEAN NOT NULL DEFAULT TRUE;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS face_liveness_enabled BOOLEAN NOT NULL DEFAULT TRUE;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS face_liveness_blink_required BOOLEAN NOT NULL DEFAULT TRUE;
      ALTER TABLE remote_config ADD COLUMN IF NOT EXISTS face_liveness_auto_approve BOOLEAN NOT NULL DEFAULT TRUE;

      ALTER TABLE order_events ADD COLUMN IF NOT EXISTS pickup_address TEXT DEFAULT '';
      ALTER TABLE order_events ADD COLUMN IF NOT EXISTS drop_address TEXT DEFAULT '';
      ALTER TABLE order_events ADD COLUMN IF NOT EXISTS client_event_id TEXT DEFAULT '';
      ALTER TABLE order_events ADD COLUMN IF NOT EXISTS accepted_at TIMESTAMPTZ NULL;
      CREATE INDEX IF NOT EXISTS idx_order_events_user_client ON order_events(user_id, client_event_id);

      ALTER TABLE users ADD COLUMN IF NOT EXISTS mobile TEXT DEFAULT '';
      ALTER TABLE users ADD COLUMN IF NOT EXISTS onboarding_completed BOOLEAN NOT NULL DEFAULT FALSE;
      ALTER TABLE users ADD COLUMN IF NOT EXISTS photo_data TEXT DEFAULT '';
      ALTER TABLE users ADD COLUMN IF NOT EXISTS photo_status TEXT NOT NULL DEFAULT 'none';
      ALTER TABLE users ADD COLUMN IF NOT EXISTS photo_reject_reason TEXT DEFAULT '';
      ALTER TABLE users ADD COLUMN IF NOT EXISTS photo_liveness_verified BOOLEAN NOT NULL DEFAULT FALSE;
      ALTER TABLE users ADD COLUMN IF NOT EXISTS photo_liveness_method TEXT DEFAULT '';
      ALTER TABLE users ADD COLUMN IF NOT EXISTS referral_code VARCHAR(24);
      ALTER TABLE users ADD COLUMN IF NOT EXISTS referred_by INTEGER REFERENCES users(id) ON DELETE SET NULL;
      ALTER TABLE users ADD COLUMN IF NOT EXISTS referral_rewarded BOOLEAN NOT NULL DEFAULT FALSE;
      ALTER TABLE users ADD COLUMN IF NOT EXISTS referral_count INTEGER NOT NULL DEFAULT 0;
      ALTER TABLE users ADD COLUMN IF NOT EXISTS welcome_trial_granted BOOLEAN NOT NULL DEFAULT FALSE;
      ALTER TABLE users ADD COLUMN IF NOT EXISTS plan_source TEXT DEFAULT '';
      ALTER TABLE users ADD COLUMN IF NOT EXISTS active_key_code TEXT DEFAULT '';
      ALTER TABLE users ADD COLUMN IF NOT EXISTS diagnostic_logs JSONB NOT NULL DEFAULT '[]'::jsonb;
      ALTER TABLE users ADD COLUMN IF NOT EXISTS plan_started_at TIMESTAMPTZ NULL;
      ALTER TABLE users ADD COLUMN IF NOT EXISTS city TEXT DEFAULT '';
      ALTER TABLE users ADD COLUMN IF NOT EXISTS bound_device_id TEXT DEFAULT '';
      ALTER TABLE users ADD COLUMN IF NOT EXISTS bound_device_name TEXT DEFAULT '';
      ALTER TABLE users ADD COLUMN IF NOT EXISTS device_bound_at TIMESTAMPTZ NULL;
      ALTER TABLE users ADD COLUMN IF NOT EXISTS device_switches_count INTEGER NOT NULL DEFAULT 0;
      ALTER TABLE users ADD COLUMN IF NOT EXISTS device_lock_exempt BOOLEAN NOT NULL DEFAULT FALSE;
      ALTER TABLE users ADD COLUMN IF NOT EXISTS device_brand TEXT DEFAULT '';
      ALTER TABLE users ADD COLUMN IF NOT EXISTS device_model TEXT DEFAULT '';
      ALTER TABLE users ADD COLUMN IF NOT EXISTS android_version TEXT DEFAULT '';
      ALTER TABLE users ADD COLUMN IF NOT EXISTS battery_ok BOOLEAN NULL;
      ALTER TABLE users ADD COLUMN IF NOT EXISTS overlay_ok BOOLEAN NULL;
      ALTER TABLE users ADD COLUMN IF NOT EXISTS last_expiry_reminder_stage TEXT DEFAULT '';
      ALTER TABLE users ADD COLUMN IF NOT EXISTS last_expiry_reminder_at TIMESTAMPTZ NULL;
      ALTER TABLE users ADD COLUMN IF NOT EXISTS disabled_apps JSONB NOT NULL DEFAULT '[]'::jsonb;

      CREATE UNIQUE INDEX IF NOT EXISTS idx_users_referral_code ON users(referral_code) WHERE referral_code IS NOT NULL;

      CREATE TABLE IF NOT EXISTS activation_keys (
        id SERIAL PRIMARY KEY,
        code VARCHAR(40) UNIQUE NOT NULL,
        plan VARCHAR(20) NOT NULL DEFAULT 'vip',
        duration_days INTEGER NOT NULL DEFAULT 30,
        max_uses INTEGER NOT NULL DEFAULT 1,
        used_count INTEGER NOT NULL DEFAULT 0,
        status VARCHAR(20) NOT NULL DEFAULT 'active',
        note TEXT DEFAULT '',
        created_by TEXT DEFAULT 'admin',
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      );

      CREATE TABLE IF NOT EXISTS key_redemptions (
        id SERIAL PRIMARY KEY,
        key_id INTEGER REFERENCES activation_keys(id) ON DELETE CASCADE,
        user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
        redeemed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        UNIQUE (key_id, user_id)
      );

      CREATE TABLE IF NOT EXISTS support_tickets (
        id SERIAL PRIMARY KEY,
        user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
        category VARCHAR(40) NOT NULL DEFAULT 'general',
        subject TEXT NOT NULL,
        status VARCHAR(20) NOT NULL DEFAULT 'open',
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      );

      CREATE TABLE IF NOT EXISTS support_messages (
        id SERIAL PRIMARY KEY,
        ticket_id INTEGER REFERENCES support_tickets(id) ON DELETE CASCADE,
        sender_role VARCHAR(16) NOT NULL DEFAULT 'user',
        sender_name TEXT DEFAULT '',
        message TEXT NOT NULL,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      );

      CREATE INDEX IF NOT EXISTS idx_tickets_user ON support_tickets(user_id);
      CREATE INDEX IF NOT EXISTS idx_tickets_status ON support_tickets(status);
      CREATE INDEX IF NOT EXISTS idx_ticket_msgs_ticket ON support_messages(ticket_id, created_at ASC);

      CREATE TABLE IF NOT EXISTS subscription_plans (
        id SERIAL PRIMARY KEY,
        code VARCHAR(40) UNIQUE NOT NULL,
        name VARCHAR(80) NOT NULL,
        grant_plan VARCHAR(20) NOT NULL DEFAULT 'vip',
        price_inr NUMERIC(10, 2) NOT NULL DEFAULT 0,
        duration_days INTEGER NOT NULL DEFAULT 30,
        badge VARCHAR(40) DEFAULT '',
        description TEXT DEFAULT '',
        features JSONB NOT NULL DEFAULT '[]'::jsonb,
        is_active BOOLEAN NOT NULL DEFAULT TRUE,
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      );

      CREATE INDEX IF NOT EXISTS idx_sub_plans_sort ON subscription_plans(sort_order ASC, id ASC);

      CREATE TABLE IF NOT EXISTS cities (
        id SERIAL PRIMARY KEY,
        name TEXT UNIQUE NOT NULL,
        is_active BOOLEAN NOT NULL DEFAULT TRUE,
        sort_order INTEGER NOT NULL DEFAULT 1,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      );
      CREATE INDEX IF NOT EXISTS idx_cities_sort ON cities(sort_order ASC, name ASC);

      ALTER TABLE push_notifications ADD COLUMN IF NOT EXISTS action_type TEXT DEFAULT 'none';
      ALTER TABLE push_notifications ADD COLUMN IF NOT EXISTS action_payload JSONB NOT NULL DEFAULT '{}'::jsonb;

      CREATE TABLE IF NOT EXISTS admin_notifications (
        id SERIAL PRIMARY KEY,
        type VARCHAR(40) NOT NULL DEFAULT 'system',
        title TEXT NOT NULL,
        body TEXT DEFAULT '',
        action_type VARCHAR(40) NOT NULL DEFAULT 'none',
        action_payload JSONB NOT NULL DEFAULT '{}'::jsonb,
        is_read BOOLEAN NOT NULL DEFAULT FALSE,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      );
      CREATE INDEX IF NOT EXISTS idx_admin_notif_read ON admin_notifications(is_read, created_at DESC);

      CREATE TABLE IF NOT EXISTS coupons (
        id SERIAL PRIMARY KEY,
        code VARCHAR(40) UNIQUE NOT NULL,
        description TEXT DEFAULT '',
        discount_type VARCHAR(16) NOT NULL DEFAULT 'flat',
        discount_value NUMERIC(10, 2) NOT NULL DEFAULT 0,
        bonus_days INTEGER NOT NULL DEFAULT 0,
        min_plan_amount NUMERIC(10, 2) NOT NULL DEFAULT 0,
        applicable_plans TEXT DEFAULT '',
        max_uses INTEGER NOT NULL DEFAULT 0,
        used_count INTEGER NOT NULL DEFAULT 0,
        per_user_limit INTEGER NOT NULL DEFAULT 1,
        expires_at TIMESTAMPTZ NULL,
        is_active BOOLEAN NOT NULL DEFAULT TRUE,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      );
      CREATE INDEX IF NOT EXISTS idx_coupons_active ON coupons(is_active, code);

      CREATE TABLE IF NOT EXISTS coupon_redemptions (
        id SERIAL PRIMARY KEY,
        coupon_id INTEGER REFERENCES coupons(id) ON DELETE CASCADE,
        user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
        payment_id INTEGER REFERENCES payments(id) ON DELETE SET NULL,
        discount_inr NUMERIC(10, 2) NOT NULL DEFAULT 0,
        bonus_days INTEGER NOT NULL DEFAULT 0,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      );
      CREATE INDEX IF NOT EXISTS idx_coupon_redemptions_user ON coupon_redemptions(coupon_id, user_id);

      CREATE TABLE IF NOT EXISTS location_radius_cache (
        cache_key TEXT PRIMARY KEY,
        center_name TEXT DEFAULT '',
        lat DOUBLE PRECISION NOT NULL DEFAULT 0,
        lng DOUBLE PRECISION NOT NULL DEFAULT 0,
        radius_km NUMERIC(5,1) NOT NULL DEFAULT 5,
        areas JSONB NOT NULL DEFAULT '[]'::jsonb,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      );

      CREATE TABLE IF NOT EXISTS location_search_logs (
        id SERIAL PRIMARY KEY,
        user_id INTEGER REFERENCES users(id) ON DELETE SET NULL,
        city TEXT DEFAULT '',
        query_text TEXT DEFAULT '',
        selected_name TEXT DEFAULT '',
        lat DOUBLE PRECISION NOT NULL DEFAULT 0,
        lng DOUBLE PRECISION NOT NULL DEFAULT 0,
        radius_km NUMERIC(5,1) NOT NULL DEFAULT 5,
        action_type TEXT DEFAULT 'expand',
        platform TEXT DEFAULT '',
        areas_count INTEGER NOT NULL DEFAULT 0,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      );
      CREATE INDEX IF NOT EXISTS idx_loc_logs_created ON location_search_logs(created_at DESC);
      CREATE INDEX IF NOT EXISTS idx_loc_logs_city ON location_search_logs(city);

      CREATE TABLE IF NOT EXISTS city_preset_packs (
        id SERIAL PRIMARY KEY,
        city TEXT NOT NULL DEFAULT 'Bengaluru',
        pack_name TEXT NOT NULL,
        badge TEXT DEFAULT '⭐ Popular',
        description TEXT DEFAULT '',
        center_name TEXT DEFAULT '',
        radius_km NUMERIC(5,1) NOT NULL DEFAULT 5,
        areas JSONB NOT NULL DEFAULT '[]'::jsonb,
        pincodes JSONB NOT NULL DEFAULT '[]'::jsonb,
        platform_scope TEXT NOT NULL DEFAULT 'all',
        is_active BOOLEAN NOT NULL DEFAULT TRUE,
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      );
    `);

    await cleanPollutedOrderData(pool);

    const packCountRes = await pool.query(`SELECT COUNT(*)::int AS cnt FROM city_preset_packs`);
    if ((packCountRes.rows[0]?.cnt || 0) === 0) {
      const starterPacks = [
        {
          city: 'Bengaluru',
          pack_name: 'IT & East Corridor (Whitefield - Indiranagar)',
          badge: '🔥 High Demand',
          description: 'Whitefield, Hoodi, Mahadevapura, Brookefield, Marathahalli, Kundalahalli, Bellandur, Indiranagar',
          center_name: 'Hoodi',
          radius_km: 6,
          areas: ['Whitefield', 'Hoodi', 'Mahadevapura', 'Brookefield', 'Marathahalli', 'Kundalahalli', 'Doddanekundi', 'Garudacharpalya', 'Indiranagar', 'KR Puram', 'Bellandur'],
          pincodes: ['560048', '560066', '560037', '560038', '560103'],
          sort_order: 1,
        },
        {
          city: 'Bengaluru',
          pack_name: 'South & Central Prime Hubs',
          badge: '⭐ Popular',
          description: 'Koramangala, HSR Layout, BTM Layout, Indiranagar, Jayanagar, JP Nagar, Domlur, Ulsoor',
          center_name: 'Koramangala',
          radius_km: 5,
          areas: ['Koramangala', 'HSR Layout', 'BTM Layout', 'Indiranagar', 'Domlur', 'Ulsoor', 'Jayanagar', 'JP Nagar', 'Ejipura', 'Madiwala'],
          pincodes: ['560034', '560095', '560102', '560076', '560068'],
          sort_order: 2,
        },
        {
          city: 'Mumbai',
          pack_name: 'Western & BKC Express Belt',
          badge: '🚀 Fast Orders',
          description: 'Andheri East, Andheri West, Bandra, BKC, Goregaon, Malad, Powai, Kurla, Dadar',
          center_name: 'Andheri',
          radius_km: 6,
          areas: ['Andheri East', 'Andheri West', 'Bandra', 'BKC', 'Powai', 'Goregaon', 'Malad', 'Kurla', 'Dadar', 'Vile Parle'],
          pincodes: ['400069', '400053', '400050', '400051', '400076'],
          sort_order: 3,
        },
        {
          city: 'Delhi',
          pack_name: 'Central & South NCR Hubs',
          badge: '⭐ Popular',
          description: 'Connaught Place, Karol Bagh, Lajpat Nagar, Saket, Hauz Khas, Okhla, Nehru Place, Dwarka',
          center_name: 'Connaught Place',
          radius_km: 6,
          areas: ['Connaught Place', 'Karol Bagh', 'Lajpat Nagar', 'Saket', 'Hauz Khas', 'Okhla', 'Nehru Place', 'South Extension'],
          pincodes: ['110001', '110024', '110017', '110020', '110019'],
          sort_order: 4,
        },
      ];
      for (const sp of starterPacks) {
        await pool.query(
          `INSERT INTO city_preset_packs (city, pack_name, badge, description, center_name, radius_km, areas, pincodes, sort_order)
           VALUES ($1, $2, $3, $4, $5, $6, $7::jsonb, $8::jsonb, $9)`,
          [sp.city, sp.pack_name, sp.badge, sp.description, sp.center_name, sp.radius_km, JSON.stringify(sp.areas), JSON.stringify(sp.pincodes), sp.sort_order]
        );
      }
    }

    const cityCountRes = await pool.query(`SELECT COUNT(*)::int AS cnt FROM cities`);
    if ((cityCountRes.rows[0]?.cnt || 0) === 0) {
      for (let i = 0; i < DEFAULT_CITIES.length; i++) {
        await pool.query(
          `INSERT INTO cities (name, is_active, sort_order) VALUES ($1, TRUE, $2) ON CONFLICT (name) DO NOTHING`,
          [DEFAULT_CITIES[i], i + 1]
        );
      }
    }

    for (const p of DEFAULT_SUBSCRIPTION_PLANS) {
      await pool.query(
        `INSERT INTO subscription_plans (
          code, name, grant_plan, price_inr, duration_days,
          badge, description, features, is_active, sort_order
        ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8::jsonb, $9, $10)
        ON CONFLICT (code) DO NOTHING`,
        [
          p.code,
          p.name,
          p.grant_plan,
          p.price_inr,
          p.duration_days,
          p.badge,
          p.description,
          JSON.stringify(p.features),
          p.is_active,
          p.sort_order,
        ]
      );
    }

    // Backfill referral_code for any existing users
    await pool.query(
      `UPDATE users
       SET referral_code = 'RDX' || id || UPPER(SUBSTRING(MD5(id::text || COALESCE(email, '')) FROM 1 FOR 3))
       WHERE referral_code IS NULL OR referral_code = ''`
    );

    await pool.query(
      `INSERT INTO remote_config (
        id, maintenance_mode, maintenance_message, min_app_version_code,
        latest_app_version_code, latest_app_version_name, force_update,
        apk_download_url, live_web_url, announcement_enabled,
        announcement_title, announcement_body, announcement_type,
        require_subscription, free_daily_limit
      ) VALUES (1, $1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14)
      ON CONFLICT (id) DO NOTHING`,
      [
        DEFAULT_REMOTE_CONFIG.maintenance_mode,
        DEFAULT_REMOTE_CONFIG.maintenance_message,
        DEFAULT_REMOTE_CONFIG.min_app_version_code,
        DEFAULT_REMOTE_CONFIG.latest_app_version_code,
        DEFAULT_REMOTE_CONFIG.latest_app_version_name,
        DEFAULT_REMOTE_CONFIG.force_update,
        DEFAULT_REMOTE_CONFIG.apk_download_url,
        DEFAULT_REMOTE_CONFIG.live_web_url,
        DEFAULT_REMOTE_CONFIG.announcement_enabled,
        DEFAULT_REMOTE_CONFIG.announcement_title,
        DEFAULT_REMOTE_CONFIG.announcement_body,
        DEFAULT_REMOTE_CONFIG.announcement_type,
        DEFAULT_REMOTE_CONFIG.require_subscription,
        DEFAULT_REMOTE_CONFIG.free_daily_limit,
      ]
    );

    for (const rule of DEFAULT_PLATFORM_RULES) {
      await pool.query(
        `INSERT INTO platform_rules (
          key_name, display_name, default_package, alt_packages,
          accept_keywords, reject_keywords, accept_mode, globally_enabled, cooldown_ms
        ) VALUES ($1, $2, $3, $4::jsonb, $5::jsonb, $6::jsonb, $7, $8, $9)
        ON CONFLICT (key_name) DO NOTHING`,
        [
          rule.key_name,
          rule.display_name,
          rule.default_package,
          JSON.stringify(rule.alt_packages),
          JSON.stringify(rule.accept_keywords),
          JSON.stringify(rule.reject_keywords),
          rule.accept_mode,
          rule.globally_enabled,
          rule.cooldown_ms,
        ]
      );
    }

    // Ensure existing Uber rules include "confirm" (used by Bike/Parcel direct offer popups in India)
    await pool.query(
      `UPDATE platform_rules
       SET accept_keywords = (
         SELECT jsonb_agg(DISTINCT kw)
         FROM jsonb_array_elements_text(
           COALESCE(accept_keywords, '[]'::jsonb) || '["confirm","confirm trip","confirm ride","confirm delivery","confirm order","match"]'::jsonb
         ) AS t(kw)
       ),
       updated_at = NOW()
       WHERE key_name = 'uber'
         AND NOT (COALESCE(accept_keywords, '[]'::jsonb) ? 'confirm')`
    );

    // Ensure remote_config points to latest v1.4.29+42 OTA APK release
    await pool.query(
      `UPDATE remote_config
       SET latest_app_version_code = GREATEST(COALESCE(latest_app_version_code, 1), 42),
           latest_app_version_name = CASE
             WHEN COALESCE(latest_app_version_code, 1) <= 42 THEN '1.4.29'
             ELSE latest_app_version_name
           END,
           apk_download_url = COALESCE(
             NULLIF(TRIM(apk_download_url), ''),
             'https://github.com/zu-techT/Allin1/releases/download/latest/RIDOVEXA-release.apk'
           ),
           updated_at = NOW()
       WHERE id = 1`
    );

    dbReady = true;
    dbError = null;
    console.log('[DB] PostgreSQL connected & schema ready.');
    return true;
  } catch (err) {
    dbReady = false;
    dbError = err.message;
    console.error('[DB] Initialization error:', err.message);
    return false;
  }
}

async function query(text, params = []) {
  if (!pool || !dbReady) {
    throw new Error(dbError || 'Database not connected');
  }
  return pool.query(text, params);
}

async function getRemoteConfig() {
  if (!dbReady) return { ...DEFAULT_REMOTE_CONFIG };
  const res = await query('SELECT * FROM remote_config WHERE id = 1');
  const row = res.rows[0];
  if (!row) return { ...DEFAULT_REMOTE_CONFIG };
  const rawAlerts =
    row.admin_alert_settings && typeof row.admin_alert_settings === 'object'
      ? row.admin_alert_settings
      : {};
  const rawLocPlatforms =
    row.smart_location_platforms && typeof row.smart_location_platforms === 'object'
      ? row.smart_location_platforms
      : {};
  return {
    ...DEFAULT_REMOTE_CONFIG,
    ...row,
    admin_alert_settings: {
      ...DEFAULT_REMOTE_CONFIG.admin_alert_settings,
      ...rawAlerts,
    },
    smart_location_platforms: {
      ...DEFAULT_REMOTE_CONFIG.smart_location_platforms,
      ...rawLocPlatforms,
    },
  };
}

const VALID_PLATFORM_KEYS = ['porter', 'rapido', 'ola', 'uber'];

/**
 * Normalizes a per-driver disabled platform list into canonical lowercase platform keys.
 */
function normalizeDisabledApps(raw) {
  let list = [];
  if (Array.isArray(raw)) {
    list = raw;
  } else if (typeof raw === 'string') {
    const trimmed = raw.trim();
    if (trimmed.startsWith('[')) {
      try {
        const parsed = JSON.parse(trimmed);
        if (Array.isArray(parsed)) list = parsed;
      } catch (_) {}
    } else if (trimmed) {
      list = trimmed.split(',');
    }
  }
  const set = new Set();
  for (const item of list) {
    const key = String(item || '').trim().toLowerCase();
    if (VALID_PLATFORM_KEYS.includes(key)) set.add(key);
  }
  return VALID_PLATFORM_KEYS.filter((k) => set.has(k));
}

/**
 * Merges global platform rules with a specific driver's per-app disabled overrides.
 */
function applyUserPlatformOverrides(rules, user) {
  const disabled = new Set(normalizeDisabledApps(user?.disabled_apps));
  return (Array.isArray(rules) ? rules : []).map((r) => {
    const key = String(r?.key_name || '').trim().toLowerCase();
    const adminGloballyEnabled = r?.globally_enabled !== false;
    const driverDisabled = disabled.has(key);
    return {
      ...r,
      admin_globally_enabled: adminGloballyEnabled,
      driver_enabled: !driverDisabled,
      globally_enabled: adminGloballyEnabled && !driverDisabled,
    };
  });
}

async function getPlatformRules() {
  if (!dbReady) return DEFAULT_PLATFORM_RULES.map((r) => ({ ...r }));
  const res = await query(
    `SELECT * FROM platform_rules
     ORDER BY CASE key_name
       WHEN 'porter' THEN 1
       WHEN 'rapido' THEN 2
       WHEN 'ola' THEN 3
       WHEN 'uber' THEN 4
       ELSE 5 END`
  );
  return res.rows;
}

async function getPlatformRulesForUser(user) {
  const rules = await getPlatformRules();
  return applyUserPlatformOverrides(rules, user);
}

async function getSubscriptionPlans({ includeInactive = false } = {}) {
  if (!dbReady) {
    return DEFAULT_SUBSCRIPTION_PLANS.filter((p) => includeInactive || p.is_active).map((p, idx) => ({
      id: idx + 1,
      ...p,
    }));
  }
  const where = includeInactive ? '' : 'WHERE is_active = TRUE';
  const res = await query(
    `SELECT * FROM subscription_plans ${where} ORDER BY sort_order ASC, id ASC`
  );
  return res.rows;
}

async function getCities({ includeInactive = false } = {}) {
  if (!dbReady) {
    return DEFAULT_CITIES.map((name, idx) => ({
      id: idx + 1,
      name,
      is_active: true,
      sort_order: idx + 1,
    }));
  }
  const where = includeInactive ? '' : 'WHERE is_active = TRUE';
  const res = await query(
    `SELECT * FROM cities ${where} ORDER BY sort_order ASC, name ASC, id ASC`
  );
  return res.rows;
}

async function createAdminNotification({
  type = 'system',
  title,
  body = '',
  actionType = 'none',
  actionPayload = {},
}) {
  if (!dbReady || !title) return null;
  try {
    const res = await query(
      `INSERT INTO admin_notifications (type, title, body, action_type, action_payload)
       VALUES ($1, $2, $3, $4, $5::jsonb)
       RETURNING *`,
      [
        String(type).slice(0, 40),
        String(title).slice(0, 200),
        String(body || '').slice(0, 500),
        String(actionType || 'none').slice(0, 40),
        JSON.stringify(actionPayload || {}),
      ]
    );
    return res.rows[0] || null;
  } catch (err) {
    console.warn('[DB] createAdminNotification failed:', err.message);
    return null;
  }
}

async function recordUserNotification({
  title,
  body = '',
  targetType = 'all',
  targetValue = '',
  actionType = 'none',
  actionPayload = {},
  sentCount = 0,
  failedCount = 0,
  createdBy = 'system',
}) {
  if (!dbReady || !title) return null;
  try {
    const res = await query(
      `INSERT INTO push_notifications (
         title, body, target_type, target_value, action_type, action_payload, sent_count, failed_count, created_by
       ) VALUES ($1, $2, $3, $4, $5, $6::jsonb, $7, $8, $9)
       RETURNING *`,
      [
        String(title).trim().slice(0, 200),
        String(body || '').trim().slice(0, 600),
        String(targetType || 'all').slice(0, 30),
        String(targetValue || '').slice(0, 80),
        String(actionType || 'none').slice(0, 40),
        JSON.stringify(actionPayload || {}),
        Number(sentCount || 0),
        Number(failedCount || 0),
        String(createdBy || 'system').slice(0, 80),
      ]
    );
    return res.rows[0] || null;
  } catch (err) {
    console.warn('[DB] recordUserNotification failed:', err.message);
    return null;
  }
}

async function withTransaction(fn) {
  if (!pool || !dbReady) {
    throw new Error(dbError || 'Database not connected');
  }
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const result = await fn(client);
    await client.query('COMMIT');
    return result;
  } catch (err) {
    try {
      await client.query('ROLLBACK');
    } catch (_) {}
    throw err;
  } finally {
    client.release();
  }
}

function sanitizeUser(u) {
  if (!u) return null;
  const copy = { ...u };
  const hasSelfie = Boolean(copy.photo_data && String(copy.photo_data).length > 30);
  delete copy.photo_data;
  copy.has_selfie = hasSelfie;
  copy.disabled_apps = normalizeDisabledApps(copy.disabled_apps);
  if (hasSelfie && copy.id) {
    const ver = copy.last_active_at ? new Date(copy.last_active_at).getTime() : Date.now();
    if (!String(copy.photo_url || '').includes('/api/media/user-photo/')) {
      copy.photo_url = `${config.publicBaseUrl}/api/media/user-photo/${copy.id}?v=${ver}`;
    }
  }
  return copy;
}

function computeCouponDiscount(coupon, planPrice, planCode = '', userRedemptionCount = 0) {
  if (!coupon || coupon.is_active === false) {
    return { valid: false, reason: 'Coupon is inactive or not found' };
  }
  if (coupon.expires_at && new Date(coupon.expires_at).getTime() <= Date.now()) {
    return { valid: false, reason: 'Coupon has expired' };
  }
  const maxUses = Number(coupon.max_uses || 0);
  const usedCount = Number(coupon.used_count || 0);
  if (maxUses > 0 && usedCount >= maxUses) {
    return { valid: false, reason: 'Coupon usage limit reached' };
  }
  const perUserLimit = Number(coupon.per_user_limit || 0);
  if (perUserLimit > 0 && Number(userRedemptionCount || 0) >= perUserLimit) {
    return { valid: false, reason: 'You have already used this coupon' };
  }
  const basePrice = Math.max(0, Number(planPrice || 0));
  const minAmount = Math.max(0, Number(coupon.min_plan_amount || 0));
  if (minAmount > 0 && basePrice < minAmount) {
    return { valid: false, reason: `Minimum plan price ₹${minAmount} required` };
  }
  const allowedRaw = String(coupon.applicable_plans || '').trim();
  if (allowedRaw && planCode) {
    const allowed = allowedRaw
      .split(',')
      .map((s) => s.trim().toLowerCase())
      .filter(Boolean);
    if (allowed.length > 0 && !allowed.includes(String(planCode).trim().toLowerCase())) {
      return { valid: false, reason: 'Coupon is not valid for this plan' };
    }
  }
  const dtype = String(coupon.discount_type || 'flat').toLowerCase();
  const dval = Math.max(0, Number(coupon.discount_value || 0));
  let discountInr = 0;
  if (dtype === 'percent') {
    discountInr = Math.round(((basePrice * Math.min(95, dval)) / 100) * 100) / 100;
  } else {
    discountInr = Math.round(dval * 100) / 100;
  }
  const maxDiscountAllowed = Math.max(0, basePrice - 1);
  if (discountInr > maxDiscountAllowed) {
    discountInr = maxDiscountAllowed;
  }
  const finalPrice = Math.max(1, Math.round((basePrice - discountInr) * 100) / 100);
  const bonusDays = Math.max(0, Math.min(365, Number.parseInt(coupon.bonus_days || 0, 10) || 0));
  return {
    valid: true,
    code: String(coupon.code || '').toUpperCase(),
    discountType: dtype,
    discountValue: dval,
    discountInr,
    finalPrice,
    bonusDays,
  };
}

const DASHBOARD_ADDR_NOISE_REGEX =
  /\b(?:available orders|accept and earn|accept & earn|today'?s earning|todays earning|ledger balance|low balance recharge now|noticeboard|view profile|go offline|go online)\b/gi;

function sanitizeOrderAddress(raw) {
  return String(raw || '')
    .replace(DASHBOARD_ADDR_NOISE_REGEX, '')
    .split(',')
    .map((p) => p.trim())
    .filter(Boolean)
    .join(', ')
    .slice(0, 250);
}

async function cleanPollutedOrderData(dbExecutor = { query }) {
  const [delOrd, delNotif, dirtyRows] = await Promise.all([
    dbExecutor.query(
      `DELETE FROM order_events
       WHERE action <> 'ACCEPTED'
          OR COALESCE(log_text, '') ~* '(WAIT:|SKIP:|RETRY:|BLOCKED:|DIAG:)'
          OR (
            platform = 'uber'
            AND (
              COALESCE(sub_type, '') ~* '^OCR\\b'
              OR COALESCE(log_text, '') ~* '\\[OCR\\s*\\|'
              OR LOWER(TRIM(COALESCE(pickup_address, ''))) = 'close'
            )
          )`
    ),
    dbExecutor.query(
      `DELETE FROM admin_notifications
       WHERE type = 'order_accepted'
         AND (
           COALESCE(body, '') ~* '(WAIT:|SKIP:|RETRY:|BLOCKED:|DIAG:)'
           OR (
             COALESCE(title, '') ~* 'UBER'
             AND (
               created_at < '2026-12-02T10:00:00Z'::timestamptz
               OR COALESCE(body, '') ~* '(Pick:\\s*(Close|Zutech|LIVE)\\b|Pick:\\s*[FTZ]\\d)'
             )
           )
         )`
    ),
    dbExecutor.query(
      `SELECT id, pickup_address, drop_address
       FROM order_events
       WHERE COALESCE(pickup_address, '') ~* '(available orders|accept and earn|accept & earn|today''?s earning|todays earning|ledger balance|noticeboard|view profile|go offline|go online)'
          OR COALESCE(drop_address, '') ~* '(available orders|accept and earn|accept & earn|today''?s earning|todays earning|ledger balance|noticeboard|view profile|go offline|go online)'`
    ),
  ]);

  let cleanedAddresses = 0;
  for (const row of dirtyRows.rows || []) {
    const cleanPick = sanitizeOrderAddress(row.pickup_address);
    const cleanDrop = sanitizeOrderAddress(row.drop_address);
    await dbExecutor.query(
      `UPDATE order_events SET pickup_address = $1, drop_address = $2 WHERE id = $3`,
      [cleanPick, cleanDrop, row.id]
    );
    cleanedAddresses++;
  }

  const syncedUsers = await dbExecutor.query(
    `UPDATE users u
     SET total_accepted = COALESCE(cnt.real_count, 0)
     FROM (
       SELECT u2.id, COUNT(oe.id)::int AS real_count
       FROM users u2
       LEFT JOIN order_events oe
         ON oe.user_id = u2.id
        AND oe.action = 'ACCEPTED'
        AND COALESCE(oe.log_text, '') !~* '(WAIT:|SKIP:|RETRY:|BLOCKED:|DIAG:)'
       GROUP BY u2.id
     ) cnt
     WHERE u.id = cnt.id
       AND u.total_accepted IS DISTINCT FROM COALESCE(cnt.real_count, 0)`
  );

  return {
    deletedOrders: delOrd.rowCount || 0,
    deletedNotifications: delNotif.rowCount || 0,
    cleanedAddresses,
    reconciledUsers: syncedUsers.rowCount || 0,
  };
}

module.exports = {
  initDb,
  query,
  withTransaction,
  sanitizeUser,
  sanitizeOrderAddress,
  cleanPollutedOrderData,
  computeCouponDiscount,
  isDbReady: () => dbReady,
  getDbError: () => dbError,
  getRemoteConfig,
  getPlatformRules,
  getPlatformRulesForUser,
  applyUserPlatformOverrides,
  normalizeDisabledApps,
  getSubscriptionPlans,
  getCities,
  createAdminNotification,
  recordUserNotification,
  DEFAULT_REMOTE_CONFIG,
  DEFAULT_PLATFORM_RULES,
  DEFAULT_SUBSCRIPTION_PLANS,
  DEFAULT_CITIES,
};
