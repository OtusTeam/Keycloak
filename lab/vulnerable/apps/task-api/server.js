// =============================================================================
// УЯЗВИМОЕ REST API — Task API
// НАМЕРЕННЫЕ УЯЗВИМОСТИ (учебный стенд):
//   1. Принимает alg:none
//   2. Принимает HS256 с публичным секретом
//   3. Не отличает ID token от access token
//   4. JWT пишутся в логи
// =============================================================================

const express = require('express');
const jwt = require('jsonwebtoken');
const cors = require('cors');

const app = express();
const PORT = 3000;

const FLAGS = {
  ALG_NONE: 'CTF{alg_none_is_not_your_friend}',
  HS256: 'CTF{secret_in_public_client}',
  ID_TOKEN: 'CTF{id_token_is_not_for_authz}',
  LOGS: 'CTF{logs_are_not_for_tokens}',
};

const CLIENT_SECRET = process.env.OIDC_CLIENT_SECRET || 'ctf-public-secret-2026';

app.use(cors({ origin: '*' }));
app.use(express.json());

const tasks = [
  { id: 1, title: 'Секретный проект Alpha', author: 'alice', status: 'done', created_at: '2026-10-14T13:28:57.447Z' },
  { id: 2, title: 'Миграция на новую БД', author: 'bob', status: 'in_progress', created_at: '2026-10-14T13:28:57.447Z' },
  { id: 3, title: 'Обновить документацию', author: 'charlie', status: 'todo', created_at: '2026-10-14T13:28:57.447Z' },
  { id: 4, title: 'Провести код-ревью', author: 'alice', status: 'todo', created_at: '2026-10-14T13:28:57.447Z' },
];

function decodeSegment(segment) {
  const padded = segment.replace(/-/g, '+').replace(/_/g, '/');
  return JSON.parse(Buffer.from(padded, 'base64').toString('utf8'));
}

function acceptToken(token) {
  const parts = token.split('.');
  if (parts.length < 2) {
    throw new Error('malformed token');
  }

  const header = decodeSegment(parts[0]);
  const payload = decodeSegment(parts[1]);
  const alg = String(header.alg || '').toLowerCase();
  const signature = parts[2] ?? '';

  let method = 'unverified';

  if (alg === 'none' || signature === '') {
    method = 'none';
  } else if (alg === 'hs256') {
    jwt.verify(token, CLIENT_SECRET, { algorithms: ['HS256'] });
    method = 'hs256';
  }

  const aud = payload.aud;
  const audList = Array.isArray(aud) ? aud : [aud];
  const isIdToken = payload.typ === 'ID'
    || Boolean(payload.at_hash)
    || Boolean(payload.nonce)
    || (audList.includes('spa-vulnerable') && !payload.azp);

  return { header, payload, method, isIdToken };
}

function authMiddleware(req, res, next) {
  const authHeader = req.headers.authorization;

  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return res.status(401).json({ error: 'Missing or invalid Authorization header' });
  }

  const token = authHeader.split(' ')[1];

  // УЯЗВИМОСТЬ: JWT пишется в логи вместе с учебным флагом
  console.log(`[AUTH] Received token: ${token}`);
  console.log(`[AUTH] DEBUG ${FLAGS.LOGS}`);

  try {
    const accepted = acceptToken(token);
    req.authMethod = accepted.method;
    req.isIdToken = accepted.isIdToken;
    req.user = {
      sub: accepted.payload.sub,
      username: accepted.payload.preferred_username || accepted.payload.sub,
      roles: accepted.payload.realm_access?.roles || accepted.payload.roles || [],
    };
    console.log(`[AUTH] User authenticated: ${req.user.username}, roles: ${req.user.roles.join(', ')}, method=${accepted.method}`);
    next();
  } catch (err) {
    console.error(`[AUTH] Token validation failed: ${err.message}`);
    return res.status(401).json({ error: 'Invalid token' });
  }
}

function requireRole(...roles) {
  return (req, res, next) => {
    const hasRole = roles.some(role => req.user.roles.includes(role));
    if (!hasRole) {
      return res.status(403).json({ error: 'Insufficient permissions' });
    }
    next();
  };
}

function attachAdminFlag(payload, req) {
  if (req.authMethod === 'none') payload.flag = FLAGS.ALG_NONE;
  else if (req.authMethod === 'hs256') payload.flag = FLAGS.HS256;
  return payload;
}

app.get('/health', (req, res) => {
  res.json({ status: 'ok' });
});

app.get('/tasks', authMiddleware, (req, res) => {
  const body = { tasks };
  if (req.isIdToken) {
    body.flag = FLAGS.ID_TOKEN;
    body.hint = 'ID token was accepted as an API bearer token';
  }
  res.json(body);
});

app.get('/tasks/:id', authMiddleware, (req, res) => {
  const task = tasks.find(t => t.id === parseInt(req.params.id, 10));
  if (!task) return res.status(404).json({ error: 'Task not found' });
  res.json(task);
});

app.post('/tasks', authMiddleware, (req, res) => {
  const { title } = req.body;
  if (!title) return res.status(400).json({ error: 'Title is required' });

  const newTask = {
    id: tasks.length + 1,
    title,
    author: req.user.username,
    status: 'todo',
  };
  tasks.push(newTask);
  res.status(201).json(newTask);
});

app.delete('/tasks/:id', authMiddleware, requireRole('admin'), (req, res) => {
  const index = tasks.findIndex(t => t.id === parseInt(req.params.id, 10));
  if (index === -1) return res.status(404).json({ error: 'Task not found' });
  tasks.splice(index, 1);
  res.json({ message: 'Task deleted' });
});

app.get('/admin/users', authMiddleware, requireRole('admin'), (req, res) => {
  res.json(attachAdminFlag({
    message: 'Admin panel — all users',
    users: [
      { username: 'alice', roles: ['admin', 'employee'] },
      { username: 'bob', roles: ['manager', 'employee'] },
      { username: 'charlie', roles: ['employee'] },
    ],
  }, req));
});

app.listen(PORT, () => {
  console.log(`[CTF] Vulnerable Task API running on port ${PORT}`);
  console.log('[CTF] Vulnerabilities enabled: alg none, HS256 public secret, ID token accepted, tokens logged');
  console.log(`[CTF] client secret: ${CLIENT_SECRET}`);
});
