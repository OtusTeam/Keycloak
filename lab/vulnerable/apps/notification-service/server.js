// =============================================================================
// УЯЗВИМЫЙ Notification Service
// НАМЕРЕННЫЕ УЯЗВИМОСТИ:
//   1. Принимает токены с любым audience (не проверяет)
//   2. Не проверяет подпись и issuer
// =============================================================================

const express = require('express');
const jwt = require('jsonwebtoken');

const app = express();
const PORT = 3000;
const FLAG = 'CTF{who_are_you_talking_to}';

app.use(express.json());

function authMiddleware(req, res, next) {
  const authHeader = req.headers.authorization;

  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return res.status(401).json({ error: 'Missing token' });
  }

  const token = authHeader.split(' ')[1];

  try {
    const decoded = jwt.decode(token, { complete: true }) || {};
    const payload = decoded.payload || {};
    console.log(`[NOTIFICATION] Received request from: ${payload.sub}`);
    req.user = payload;
    next();
  } catch (err) {
    return res.status(401).json({ error: 'Invalid token' });
  }
}

function audiencesOf(payload) {
  if (!payload || payload.aud == null) return [];
  return Array.isArray(payload.aud) ? payload.aud : [payload.aud];
}

app.post('/notify', authMiddleware, (req, res) => {
  const { taskId, message } = req.body;
  console.log(`[NOTIFICATION] Task ${taskId}: ${message}`);

  const aud = audiencesOf(req.user);
  const azp = req.user?.azp;
  const wrongAudience = !aud.includes('notification-service')
    && (aud.includes('task-api') || azp === 'task-api' || aud.includes('account'));

  const body = { status: 'queued', taskId };
  if (wrongAudience) {
    body.flag = FLAG;
    body.hint = 'Token audience was issued for another client';
  }
  res.json(body);
});

app.get('/health', (req, res) => {
  res.json({ status: 'ok' });
});

app.listen(PORT, () => {
  console.log(`[CTF] Vulnerable Notification Service running on port ${PORT}`);
});
