# jwt-lab (ДЗ 1, часть 3)

```bash
cd lab/homework/01/jwt-lab
npm install

# Свой realm (HTTP start-dev). Порт 8080 на этой машине — CTF, поэтому как в ДЗ 1: 8180.
ISSUER=http://localhost:8180/realms/homework-1 AUDIENCE=spa-app npm start

# Стенд курса (self-signed). Access token: aud=task-api.
NODE_EXTRA_CA_CERTS=../../../production/certs/ca.crt \
ISSUER=https://auth.iam-course.local/realms/iam-course \
AUDIENCE=task-api npm start
```

Слушает порт **4001** (`PORT`). Health: `GET /health`.

Если Node на хосте нет, запустите в Docker:

```bash
cd lab/homework/01/jwt-lab
docker run -d --name jwt-lab --network host \
  --add-host auth.iam-course.local:127.0.0.1 \
  -v "$PWD":/app \
  -v ../../../production/certs:/certs:ro \
  -w /app \
  -e NODE_EXTRA_CA_CERTS=/certs/ca.crt \
  -e ISSUER=https://auth.iam-course.local/realms/iam-course \
  -e AUDIENCE=task-api \
  node:20-alpine node server.js
```

Остановка: `docker rm -f jwt-lab`.

- `GET /insecure` — только payload, без подписи.
- `GET /secure` — JWKS + только RS256 + `iss` + `aud`.

ID token на `/secure` должен получить 401 (`aud` не тот). Это нормально.
