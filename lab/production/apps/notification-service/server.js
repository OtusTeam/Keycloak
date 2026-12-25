'use strict';

const express = require('express');
const cors = require('cors');
const { expressjwt: jwt } = require('express-jwt');
const jwksRsa = require('jwks-rsa');

// ---------------------------------------------------------------------------
// Configuration
// ---------------------------------------------------------------------------
const PORT = process.env.PORT || 3000;
const OIDC_ISSUER = process.env.OIDC_ISSUER || 'https://auth.iam-course.local/realms/iam-course';
const OIDC_AUDIENCE = process.env.OIDC_AUDIENCE || 'notification-service';
const OIDC_JWKS_URI = process.env.OIDC_JWKS_URI || `${OIDC_ISSUER}/protocol/openid-connect/certs`;

// Allowed CORS origins — restrict to known frontends / services
const ALLOWED_ORIGINS = (process.env.CORS_ALLOWED_ORIGINS || 'http://localhost:3000,https://app.iam-course.local')
  .split(',')
  .map((o) => o.trim())
  .filter(Boolean);

// ---------------------------------------------------------------------------
// Structured logging (no tokens / secrets ever logged)
// ---------------------------------------------------------------------------
function log(level, message, meta) {
  const entry = {
    timestamp: new Date().toISOString(),
    level,
    service: 'notification-service',
    message,
  };
  if (meta) entry.meta = meta;
  // JSON stdout — picked up by Docker / Loki
  process.stdout.write(JSON.stringify(entry) + '\n');
}

const logger = {
  info: (msg, meta) => log('info', msg, meta),
  warn: (msg, meta) => log('warn', msg, meta),
  error: (msg, meta) => log('error', msg, meta),
};

// ---------------------------------------------------------------------------
// In-memory notification store
// ---------------------------------------------------------------------------
const notifications = [];
const MAX_NOTIFICATIONS = 1000;

// ---------------------------------------------------------------------------
// JWT validation middleware
// ---------------------------------------------------------------------------
// Fetch signing keys from Keycloak JWKS endpoint
const jwksClient = jwksRsa({
  jwksUri: OIDC_JWKS_URI,
  cache: true,
  cacheMaxAge: 600000, // 10 min
  rateLimit: true,
  jwksRequestsPerMinute: 10,
});

const checkJwt = jwt({
  secret: jwksRsa.expressJwtSecret({
    cache: true,
    rateLimit: true,
    jwksRequestsPerMinute: 10,
    jwksUri: OIDC_JWKS_URI,
  }),
  audience: OIDC_AUDIENCE,
  issuer: OIDC_ISSUER,
  algorithms: ['RS256'], // RS256 only — never allow HS256 / none
  credentialsRequired: true,
});

// ---------------------------------------------------------------------------
// Express app
// ---------------------------------------------------------------------------
const app = express();

// Body parsing
app.use(express.json({ limit: '64kb' }));

// CORS — explicit origin allowlist
app.use(
  cors({
    origin(origin, cb) {
      // Allow same-origin / server-to-server (no Origin header)
      if (!origin || ALLOWED_ORIGINS.includes(origin)) {
        return cb(null, true);
      }
      return cb(new Error('CORS blocked: origin not allowed'));
    },
    methods: ['GET', 'POST', 'OPTIONS'],
    allowedHeaders: ['Content-Type', 'Authorization'],
    credentials: false,
    maxAge: 600,
  })
);

// Request logging (no authorization header value)
app.use((req, res, next) => {
  logger.info('request', {
    method: req.method,
    path: req.path,
    ip: req.ip,
  });
  next();
});

// ---------------------------------------------------------------------------
// Health check — no auth
// ---------------------------------------------------------------------------
app.get('/health', (req, res) => {
  res.json({ status: 'ok', service: 'notification-service', timestamp: new Date().toISOString() });
});

// ---------------------------------------------------------------------------
// POST /notify — requires valid JWT with notification-service audience
// ---------------------------------------------------------------------------
app.post('/notify', checkJwt, (req, res) => {
  const { type, message, recipient, taskId } = req.body || {};
  const resolvedType = type || (taskId ? 'task-update' : null);

  if (!resolvedType || typeof resolvedType !== 'string') {
    return res.status(400).json({ error: 'Field "type" is required and must be a string' });
  }
  if (!message || typeof message !== 'string') {
    return res.status(400).json({ error: 'Field "message" is required and must be a string' });
  }
  if (recipient && typeof recipient !== 'string') {
    return res.status(400).json({ error: 'Field "recipient" must be a string if provided' });
  }

  const notification = {
    id: notifications.length + 1,
    type: resolvedType,
    message,
    recipient: recipient || null,
    taskId: taskId || null,
    createdAt: new Date().toISOString(),
    createdBy: req.auth?.sub || 'unknown',
  };

  notifications.push(notification);
  if (notifications.length > MAX_NOTIFICATIONS) {
    notifications.shift(); // drop oldest
  }

  logger.info('notification_created', {
    id: notification.id,
    type: notification.type,
    recipient: notification.recipient,
  });

  res.status(201).json(notification);
});

// ---------------------------------------------------------------------------
// GET /notifications — requires valid JWT, returns notification history
// ---------------------------------------------------------------------------
app.get('/notifications', checkJwt, (req, res) => {
  const limit = Math.min(parseInt(req.query.limit, 10) || 50, 100);
  const offset = Math.max(parseInt(req.query.offset, 10) || 0, 0);

  const slice = notifications.slice(offset, offset + limit);

  res.json({
    total: notifications.length,
    limit,
    offset,
    notifications: slice,
  });
});

// ---------------------------------------------------------------------------
// Error handling
// ---------------------------------------------------------------------------

// JWT / auth errors → 401
app.use((err, req, res, next) => {
  if (err.name === 'UnauthorizedError') {
    logger.warn('auth_failure', {
      method: req.method,
      path: req.path,
      reason: err.message, // reason only — no token
    });
    return res.status(401).json({ error: 'Invalid or missing authentication token' });
  }

  // CORS errors
  if (err.message && err.message.startsWith('CORS blocked')) {
    logger.warn('cors_blocked', { origin: req.headers.origin });
    return res.status(403).json({ error: 'Origin not allowed' });
  }

  next(err);
});

// Generic error handler — never leak internals
app.use((err, req, res, next) => { // eslint-disable-line no-unused-vars
  logger.error('unhandled_error', {
    method: req.method,
    path: req.path,
    errorName: err.name,
  });
  res.status(500).json({ error: 'Internal server error' });
});

// ---------------------------------------------------------------------------
// Start
// ---------------------------------------------------------------------------
app.listen(PORT, () => {
  logger.info('server_started', {
    port: PORT,
    issuer: OIDC_ISSUER,
    audience: OIDC_AUDIENCE,
    corsOrigins: ALLOWED_ORIGINS,
  });
});

module.exports = app;