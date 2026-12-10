'use strict';

const path = require('path');
const express = require('express');
const db = require('./src/db');

const app = express();
const publicDir = path.join(__dirname, 'public');
const adminDir = path.join(publicDir, 'admin');
const assetsDir = path.join(publicDir, 'assets');

if (process.env.DATABASE_URL) {
  db.initDb().catch((err) => console.error('[RIDOVEXA Admin DB]', err?.message || err));
}

app.disable('x-powered-by');
app.get('/health', (_req, res) =>
  res.json({ ok: true, service: 'ridovexa-admin', version: '1.4.26', dbReady: db.isDbReady() })
);
app.use('/assets', express.static(assetsDir, { maxAge: '7d', immutable: true }));
app.use('/admin', express.static(adminDir, { index: 'index.html' }));
app.get('/', (_req, res) => res.sendFile(path.join(adminDir, 'index.html')));
app.get('/admin/*', (_req, res) => res.sendFile(path.join(adminDir, 'index.html')));
app.use((_req, res) => res.status(404).json({ error: 'NOT_FOUND' }));

const port = Number(process.env.PORT) || 3000;
app.listen(port, '0.0.0.0', () => {
  console.log(`[RIDOVEXA Admin] Admin UI listening on port ${port}`);
});
