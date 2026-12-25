// =============================================================================
// Production Task API — Secure REST API with JWT validation
// =============================================================================
const express = require('express');
const jwt = require('express-jwt');
const jwksRsa = require('jwks-rsa');
const cors = require('cors');
const morgan = require('morgan');
const fs = require('fs');
const path = require('path');
const http = require('http');
const https = require('https');

const app = express();
const PORT = process.env.PORT || 3000;

// --- Config ---
const OIDC_ISSUER = process.env.OIDC_ISSUER || 'https://auth.iam-course.local/realms/iam-course';
const OIDC_AUDIENCE = process.env.OIDC_AUDIENCE || 'task-api';
const OIDC_JWKS_URI = process.env.OIDC_JWKS_URI || `${OIDC_ISSUER}/protocol/openid-connect/certs`;
const DB_PATH = process.env.DB_PATH || '/data/tasks.json';
const NOTIFICATION_SERVICE_URL = process.env.NOTIFICATION_SERVICE_URL || 'http://notification-service:3000';
const NOTIFICATION_CLIENT_ID = process.env.NOTIFICATION_CLIENT_ID || 'notification-service';
const NOTIFICATION_CLIENT_SECRET = process.env.NOTIFICATION_CLIENT_SECRET || 'notification-secret-change-me';
const KEYCLOAK_TOKEN_URL = process.env.KEYCLOAK_TOKEN_URL || `${OIDC_ISSUER}/protocol/openid-connect/token`;

app.use(cors({
  origin: ['https://app.iam-course.local'],
  methods: ['GET', 'POST', 'PATCH', 'DELETE'],
  allowedHeaders: ['Authorization', 'Content-Type'],
  credentials: true
}));

app.use(express.json());
app.use(morgan(':method :url :status :response-time ms - :remote-addr'));

const checkJwt = jwt.expressjwt({
  secret: jwksRsa.expressJwtSecret({
    cache: true,
    rateLimit: true,
    jwksRequestsPerMinute: 10,
    jwksUri: OIDC_JWKS_URI
  }),
  audience: OIDC_AUDIENCE,
  issuer: OIDC_ISSUER,
  algorithms: ['RS256']
});

function tokenRoles(auth) {
  if (!auth) return [];
  if (Array.isArray(auth.realm_access?.roles)) return auth.realm_access.roles;
  if (Array.isArray(auth.roles)) return auth.roles;
  return [];
}

const READ_ALL_ROLES = ['portal_admin', 'hr_manager', 'project_manager'];
const WRITE_ALL_ROLES = ['portal_admin', 'project_manager'];

function hasAnyRole(auth, names) {
  const roles = tokenRoles(auth);
  return names.some(role => roles.includes(role));
}

function ownsTask(task, auth) {
  if (!task || !auth) return false;
  const username = auth.preferred_username || auth.sub;
  return task.author_sub === auth.sub || task.author_name === username;
}

function canReadTask(task, auth) {
  return hasAnyRole(auth, READ_ALL_ROLES) || ownsTask(task, auth);
}

function canWriteTask(task, auth) {
  return hasAnyRole(auth, WRITE_ALL_ROLES) || ownsTask(task, auth);
}

function requireRole(...roles) {
  return (req, res, next) => {
    const hasRole = roles.some(role => tokenRoles(req.auth).includes(role));
    if (!hasRole) {
      return res.status(403).json({ error: 'Insufficient permissions', required: roles });
    }
    next();
  };
}

function requireAcr(minAcr) {
  return (req, res, next) => {
    const acr = parseInt(req.auth?.acr || '0', 10);
    if (acr < minAcr) {
      return res.status(401).set({
        'WWW-Authenticate': `Keycloak realm="iam-course", acr_values=${minAcr}`
      }).json({
        error: 'Step-up authentication required',
        acr_required: minAcr,
        current_acr: acr
      });
    }
    next();
  };
}

function loadDb() {
  try {
    return JSON.parse(fs.readFileSync(DB_PATH, 'utf8'));
  } catch {
    return { seq: 0, tasks: [] };
  }
}

function saveDb(db) {
  fs.mkdirSync(path.dirname(DB_PATH), { recursive: true });
  fs.writeFileSync(DB_PATH, JSON.stringify(db, null, 2));
}

const db = loadDb();
if (db.tasks.length === 0) {
  const seed = [
    ['Секретный проект Alpha', 'alice-sub', 'alice', 'done'],
    ['Миграция на новую БД', 'bob-sub', 'bob', 'in_progress'],
    ['Обновить документацию', 'eve-sub', 'eve', 'todo'],
    ['Провести код-ревью', 'alice-sub', 'alice', 'todo']
  ];
  for (const [title, author_sub, author_name, status] of seed) {
    db.seq += 1;
    db.tasks.push({
      id: db.seq,
      title,
      description: '',
      author_sub,
      author_name,
      status,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString()
    });
  }
  saveDb(db);
}

app.get('/health', (req, res) => {
  res.json({ status: 'ok', timestamp: new Date().toISOString() });
});

app.get('/tasks', checkJwt, (req, res) => {
  const visible = hasAnyRole(req.auth, READ_ALL_ROLES)
    ? db.tasks
    : db.tasks.filter(task => ownsTask(task, req.auth));
  const tasks = [...visible].sort((a, b) => b.created_at.localeCompare(a.created_at));
  res.json(tasks);
});

app.get('/tasks/admin/all', checkJwt, requireRole('portal_admin', 'project_manager'), (req, res) => {
  const tasks = [...db.tasks].sort((a, b) => b.created_at.localeCompare(a.created_at));
  res.json({ total: tasks.length, tasks });
});

app.get('/tasks/:id', checkJwt, (req, res) => {
  const task = db.tasks.find(t => String(t.id) === String(req.params.id));
  if (!task) return res.status(404).json({ error: 'Task not found' });

  if (!canReadTask(task, req.auth)) {
    return res.status(403).json({ error: 'Access denied' });
  }

  res.json(task);
});

app.post('/tasks', checkJwt, (req, res) => {
  const { title, description } = req.body;
  if (!title) return res.status(400).json({ error: 'Title is required' });

  const username = req.auth?.preferred_username || req.auth.sub;
  db.seq += 1;
  const task = {
    id: db.seq,
    title,
    description: description || '',
    author_sub: req.auth.sub,
    author_name: username,
    status: 'todo',
    created_at: new Date().toISOString(),
    updated_at: new Date().toISOString()
  };
  db.tasks.push(task);
  saveDb(db);
  res.status(201).json({ id: task.id, title, author: username, status: 'todo' });
});

app.patch('/tasks/:id', checkJwt, (req, res) => {
  const task = db.tasks.find(t => String(t.id) === String(req.params.id));
  if (!task) return res.status(404).json({ error: 'Task not found' });

  if (!canWriteTask(task, req.auth)) {
    return res.status(403).json({ error: 'Access denied' });
  }

  const { title, description, status } = req.body;
  if (title !== undefined) task.title = title;
  if (description !== undefined) task.description = description;
  if (status !== undefined) task.status = status;
  task.updated_at = new Date().toISOString();
  saveDb(db);
  res.json(task);
});

app.delete('/tasks/:id', checkJwt, requireRole('portal_admin'), requireAcr(1), (req, res) => {
  const index = db.tasks.findIndex(t => String(t.id) === String(req.params.id));
  if (index === -1) return res.status(404).json({ error: 'Task not found' });

  const id = db.tasks[index].id;
  db.tasks.splice(index, 1);
  saveDb(db);
  res.json({ message: 'Task deleted', id });
});

app.post('/tasks/:id/notify', checkJwt, async (req, res) => {
  const task = db.tasks.find(t => String(t.id) === String(req.params.id));
  if (!task) return res.status(404).json({ error: 'Task not found' });
  if (!canReadTask(task, req.auth)) {
    return res.status(403).json({ error: 'Access denied' });
  }

  try {
    const ccToken = await getClientCredentialsToken();
    const notificationResponse = await callNotificationService(
      ccToken,
      task.id,
      req.body.message || 'Task updated'
    );
    res.json({ notified: true, taskId: task.id, notification: notificationResponse });
  } catch (err) {
    console.error(`[NOTIFY] Failed to notify for task ${task.id}: ${err.message}`);
    res.status(502).json({ error: 'Notification service unavailable' });
  }
});

function requestJson(targetUrl, options, body) {
  return new Promise((resolve, reject) => {
    const url = new URL(targetUrl);
    const lib = url.protocol === 'https:' ? https : http;
    const req = lib.request({
      hostname: url.hostname,
      port: url.port || (url.protocol === 'https:' ? 443 : 80),
      path: url.pathname + url.search,
      method: options.method || 'GET',
      headers: options.headers || {},
      rejectUnauthorized: false
    }, (res) => {
      let data = '';
      res.on('data', chunk => data += chunk);
      res.on('end', () => {
        try {
          resolve({ status: res.statusCode, body: JSON.parse(data) });
        } catch {
          resolve({ status: res.statusCode, body: { raw: data } });
        }
      });
    });
    req.on('error', reject);
    if (body) req.write(body);
    req.end();
  });
}

async function getClientCredentialsToken() {
  const postData = new URLSearchParams({
    grant_type: 'client_credentials',
    client_id: NOTIFICATION_CLIENT_ID,
    client_secret: NOTIFICATION_CLIENT_SECRET
  }).toString();

  const { body } = await requestJson(KEYCLOAK_TOKEN_URL, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/x-www-form-urlencoded',
      'Content-Length': Buffer.byteLength(postData)
    }
  }, postData);

  if (!body.access_token) {
    throw new Error(body.error_description || 'No access_token in response');
  }
  return body.access_token;
}

async function callNotificationService(token, taskId, message) {
  const postData = JSON.stringify({
    type: 'task-update',
    taskId,
    message
  });
  const { body } = await requestJson(`${NOTIFICATION_SERVICE_URL}/notify`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
      'Content-Length': Buffer.byteLength(postData)
    }
  }, postData);
  return body;
}

app.use((err, req, res, next) => {
  if (err.name === 'UnauthorizedError') {
    return res.status(401).json({ error: 'Invalid or missing token' });
  }
  if (err.name === 'ForbiddenError') {
    return res.status(403).json({ error: 'Insufficient permissions' });
  }
  console.error(`[ERROR] ${err.message}`);
  res.status(500).json({ error: 'Internal server error' });
});

app.listen(PORT, () => {
  console.log(`[TASK-API] Running on port ${PORT}`);
  console.log(`[TASK-API] Issuer: ${OIDC_ISSUER}`);
  console.log(`[TASK-API] Audience: ${OIDC_AUDIENCE}`);
  console.log(`[TASK-API] JWKS: ${OIDC_JWKS_URI}`);
  console.log(`[TASK-API] Algorithm: RS256 only`);
});
