'use strict';

const path = require('path');
const express = require('express');
const cors = require('cors');
const helmet = require('helmet');

const config = require('./config');
const db = require('./db');
const firebase = require('./firebase');
const { startReminderScheduler } = require('./reminders');
const publicRoutes = require('./routes/public');
const adminRoutes = require('./routes/admin');
const paymentRoutes = require('./routes/payment');
const featuresRoutes = require('./routes/features');

const app = express();

app.set('trust proxy', 1);
app.use(
  helmet({
    contentSecurityPolicy: false,
    crossOriginEmbedderPolicy: false,
  })
);
app.use(cors({ origin: true, credentials: true }));
app.use(express.json({ limit: '2mb' }));
app.use(express.urlencoded({ extended: true, limit: '2mb' }));

// Static assets & Web Apps
const publicDir = path.join(__dirname, '..', 'public');
app.use('/assets', express.static(path.join(publicDir, 'assets')));
app.use('/app', express.static(path.join(publicDir, 'app')));
app.use('/admin', express.static(path.join(publicDir, 'admin')));

// API routes
app.use('/api', publicRoutes);
app.use('/api', featuresRoutes);
app.use('/api/admin', adminRoutes);
app.use('/api/payment', paymentRoutes);

// Root serves the Live RIDOVEXA User Web App
app.get('/', (_req, res) => {
  res.sendFile(path.join(publicDir, 'app', 'index.html'));
});

app.get('/app/*', (_req, res) => {
  res.sendFile(path.join(publicDir, 'app', 'index.html'));
});

app.get('/admin/*', (_req, res) => {
  res.sendFile(path.join(publicDir, 'admin', 'index.html'));
});

async function start() {
  firebase.initFirebase();
  const ready = await db.initDb();
  if (ready) {
    startReminderScheduler();
  }

  app.listen(config.port, '0.0.0.0', () => {
    console.log(`[RIDOVEXA] Server running on port ${config.port}`);
    console.log(`[RIDOVEXA] Live App:   http://localhost:${config.port}/app`);
    console.log(`[RIDOVEXA] Admin UI:   http://localhost:${config.port}/admin`);
    console.log(`[RIDOVEXA] Health API: http://localhost:${config.port}/api/health`);
  });
}

start();
