'use strict';

const path = require('path');
const express = require('express');

const app = express();
const publicDir = path.join(__dirname, 'public');
const adminDir = path.join(publicDir, 'admin');
const assetsDir = path.join(publicDir, 'assets');

app.disable('x-powered-by');
app.get('/health', (_req, res) => res.json({ ok: true, service: 'ridovexa-admin' }));
app.use('/assets', express.static(assetsDir, { maxAge: '7d', immutable: true }));
app.use('/admin', express.static(adminDir, { index: 'index.html' }));
app.get('/', (_req, res) => res.sendFile(path.join(adminDir, 'index.html')));
app.get('/admin/*', (_req, res) => res.sendFile(path.join(adminDir, 'index.html')));
app.use((_req, res) => res.status(404).json({ error: 'NOT_FOUND' }));

const port = Number(process.env.PORT) || 3000;
app.listen(port, '0.0.0.0', () => {
  console.log(`[RIDOVEXA Admin] Admin UI listening on port ${port}`);
});
