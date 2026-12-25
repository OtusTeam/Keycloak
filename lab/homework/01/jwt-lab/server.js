'use strict';

const http = require('http');
const https = require('https');
const fs = require('fs');
const express = require('express');
const { createLocalJWKSet, jwtVerify } = require('jose');

const PORT = Number(process.env.PORT || 4001);
const ISSUER = process.env.ISSUER || 'https://auth.iam-course.local/realms/iam-course';
// Access token стенда курса имеет aud=task-api (audience mapper). ID token — aud=spa-app.
const AUDIENCE = process.env.AUDIENCE || 'task-api';
const JWKS_URI = process.env.JWKS_URI || `${ISSUER}/protocol/openid-connect/certs`;

const insecureTls =
  process.env.JWT_LAB_INSECURE_TLS === '1' ||
  (process.env.JWT_LAB_INSECURE_TLS !== '0' && JWKS_URI.includes('iam-course.local'));

const app = express();
let jwksPromise;

function fetchJson(url) {
  return new Promise((resolve, reject) => {
    const u = new URL(url);
    const lib = u.protocol === 'https:' ? https : http;
    const opts = {
      hostname: u.hostname,
      port: u.port || (u.protocol === 'https:' ? 443 : 80),
      path: `${u.pathname}${u.search}`,
      method: 'GET',
    };
    if (u.protocol === 'https:') {
      opts.rejectUnauthorized = !insecureTls;
      const ca = process.env.NODE_EXTRA_CA_CERTS;
      if (ca && fs.existsSync(ca)) opts.ca = fs.readFileSync(ca);
    }
    const req = lib.request(opts, (res) => {
      let data = '';
      res.on('data', (c) => { data += c; });
      res.on('end', () => {
        try {
          resolve(JSON.parse(data));
        } catch (e) {
          reject(e);
        }
      });
    });
    req.on('error', reject);
    req.end();
  });
}

function getJwks() {
  if (!jwksPromise) {
    jwksPromise = fetchJson(JWKS_URI).then((json) => createLocalJWKSet(json));
  }
  return jwksPromise;
}

function bearer(req) {
  const h = req.headers.authorization || '';
  const m = h.match(/^Bearer\s+(.+)$/i);
  return m ? m[1] : '';
}

function decodePayload(token) {
  const parts = token.split('.');
  if (parts.length < 2) throw new Error('not a jwt');
  const json = Buffer.from(parts[1].replace(/-/g, '+').replace(/_/g, '/'), 'base64').toString('utf8');
  return JSON.parse(json);
}

// Демонстрация дыры: смотрит только payload. Не используйте так в проде.
app.get('/insecure', (req, res) => {
  const token = bearer(req);
  if (!token) return res.status(401).json({ error: 'missing token' });
  try {
    return res.json({ accepted: true, payload: decodePayload(token) });
  } catch (e) {
    return res.status(400).json({ error: e.message });
  }
});

app.get('/secure', async (req, res) => {
  const token = bearer(req);
  if (!token) return res.status(401).json({ error: 'missing token' });
  try {
    const jwks = await getJwks();
    const { payload } = await jwtVerify(token, jwks, {
      issuer: ISSUER,
      audience: AUDIENCE,
      algorithms: ['RS256'],
    });
    return res.json({ accepted: true, payload });
  } catch (e) {
    jwksPromise = undefined;
    return res.status(401).json({ error: 'invalid token', detail: e.message });
  }
});

app.get('/health', (_req, res) => res.json({ issuer: ISSUER, audience: AUDIENCE, jwks: JWKS_URI }));

app.listen(PORT, () => {
  console.log(`jwt-lab :${PORT}  ISSUER=${ISSUER}  AUDIENCE=${AUDIENCE}  insecureTLS=${insecureTls}`);
});
