# Deployment Guide — IAM Course Lab

> **Version:** 1.0 | **Updated:** August 2026
> **Keycloak:** 26.1 | **Docker Compose:** v2.20+

This guide covers full deployment of both stands: **Production** (TLS, monitoring, apps) and **CTF Vulnerable** (intentionally insecure, for training).

---

## Table of Contents

1. [Prerequisites](#1-prerequisites)
2. [Quick Start (Automated)](#2-quick-start-automated)
3. [Manual Deployment — Production Stand](#3-manual-deployment--production-stand)
4. [Manual Deployment — CTF Vulnerable Stand](#4-manual-deployment--ctf-vulnerable-stand)
5. [Post-Deployment Verification](#5-post-deployment-verification)
6. [Service Reference](#6-service-reference)
7. [Configuration Reference](#7-configuration-reference)
8. [Troubleshooting](#8-troubleshooting)
9. [Maintenance Operations](#9-maintenance-operations)
10. [Known Issues & Limitations](#10-known-issues--limitations)

---

## 1. Prerequisites

### 1.1 System Requirements

| Resource | Minimum | Recommended |
|---|---|---|
| **OS** | Linux, macOS, Windows (WSL2) | Linux |
| **Docker** | 24.0+ | 28.0+ |
| **Docker Compose** | v2.20+ | v2.20+ |
| **RAM** | 4 GB | 8 GB |
| **CPU** | 2 cores | 4 cores |
| **Disk** | 10 GB free | 15 GB free |
| **OpenSSL** | any | 1.1.1+ |

### 1.2 Verify Prerequisites

```bash
# Docker
docker --version
# Expected: Docker version 24.0.0 or newer

# Docker Compose
docker compose version
# Expected: Docker Compose version v2.20.0 or newer

# OpenSSL (for cert generation)
openssl version

# Python 3 (for CTF realm import)
python3 --version

# Available disk space
df -h .
# Ensure at least 10 GB free
```

### 1.3 DNS / Hosts Configuration

The production stand uses local domain names. Add them to your hosts file:

**Linux / macOS:** `/etc/hosts`
```bash
echo '127.0.0.1 auth.iam-course.local app.iam-course.local api.iam-course.local' | sudo tee -a /etc/hosts
```

**Windows:** `C:\Windows\System32\drivers\etc\hosts` (run as Administrator)
```
127.0.0.1 auth.iam-course.local
127.0.0.1 app.iam-course.local
127.0.0.1 api.iam-course.local
```

> The CTF stand uses `localhost` ports directly — no hosts entries needed.

### 1.4 Docker DNS (Build-Time)

Docker BuildKit containers need DNS to download npm packages. If your Docker uses `systemd-resolved` (common on Ubuntu/Mint), builds may fail with `EAI_AGAIN` errors. The docker-compose files use `network: host` for builds to work around this. If the issue persists, configure Docker DNS:

```bash
# Option A: Add DNS to Docker daemon
sudo tee /etc/docker/daemon.json << 'EOF'
{
  "dns": ["8.8.8.8", "1.1.1.1"]
}
EOF
sudo systemctl restart docker

# Option B: Use --network=host (already configured in docker-compose.yml)
```

---

## 2. Quick Start (Automated)

### 2.1 Using Scripts

```bash
# Clone the repository
git clone <repo-url> iam-course
cd iam-course/lab

# Make scripts executable (Linux/macOS only)
chmod +x scripts/*.sh

# Production (usual path for lessons 2–7, 9)
./scripts/start-all.sh production

# CTF (lesson 8) — better not together with production (RAM)
./scripts/start-all.sh vulnerable

# Both (ports do not clash; heavy on RAM)
./scripts/start-all.sh all
```

Or one-time machine prep first: `./scripts/setup-machine.sh`.

The `start-all.sh` script will:
1. Check Docker
2. Copy `.env.example` → `.env` if not present (production)
3. Generate TLS certificates if not present (production)
4. Run `docker compose up -d --build`
5. Wait for Keycloak; import `ctf-realm` on the CTF stand
6. Run `check-stand.sh` unless `SKIP_CHECK=1`

### 2.2 Import CTF Realm

Keycloak 26.1 in `start-dev` does not import the realm JSON on boot. `./scripts/start-all.sh vulnerable` waits for Keycloak and runs `import-ctf-realm.sh`. To import again:

```bash
./scripts/import-ctf-realm.sh
```

### 2.3 Stop / Reset

```bash
# Stop all stands (preserve data)
./scripts/stop-all.sh all

# Stop only production
./scripts/stop-all.sh production

# Stop only CTF
./scripts/stop-all.sh vulnerable

# Full reset — delete ALL data (volumes, databases, etc.)
./scripts/reset-all.sh all    # Prompts for confirmation
./scripts/reset-all.sh production  # Prompts for confirmation
./scripts/reset-all.sh vulnerable  # No prompt (CTF is disposable)
```

---

## 3. Manual Deployment — Production Stand

### 3.1 Step-by-Step

```bash
# 1. Navigate to the lab directory
cd lab

# 2. Generate TLS certificates
./scripts/generate-certs.sh
# Output: production/certs/{ca.crt, ca.key, auth.iam-course.local.crt, auth.iam-course.local.key}

# 3. Configure environment
cd production
cp .env.example .env

# 4. Edit .env — CHANGE ALL PASSWORDS
#    KEYCLOAK_ADMIN_PASSWORD  — admin password for Keycloak
#    POSTGRES_PASSWORD        — database password
#    GRAFANA_PASSWORD         — Grafana admin password
nano .env  # or: vim .env

# 5. Start the stack
docker compose up -d

# 6. Wait for Keycloak to become healthy (first run: ~90s for DB schema init)
watch -n 5 'docker compose ps --format "table {{.Name}}\t{{.Status}}"'
# Wait until iam-keycloak shows "healthy"

# 7. If Nginx is stuck in "Created" state (waiting for Keycloak), start it:
docker compose up -d nginx
```

### 3.2 What Happens During First Start

1. **PostgreSQL** starts and initializes the database
2. **Keycloak** waits for PostgreSQL health, then:
   - Initializes database schema (Liquibase, ~30s)
   - Imports `iam-course-realm.json` (realm, clients, users, roles)
   - Starts listening on port 8080 (internal)
3. **Nginx** waits for Keycloak health, then starts TLS proxy on ports 80/443
4. **SPA, Task API, Notification Service** start in parallel
5. **Prometheus** starts scraping Keycloak metrics
6. **Grafana** starts with pre-provisioned dashboards

### 3.3 Production Architecture

```
                    Internet / localhost
                          |
                    +-----+-----+
                    |  Nginx    |  TLS termination (ports 80→443)
                    |  (443/80) |
                    +-----+-----+
                          |
          +---------------+---------------+
          |               |               |
   auth.iam-course  app.iam-course  api.iam-course
     .local           .local          .local
          |               |               |
    +-----+-----+  +-----+-----+  +-----+-----+
    | Keycloak  |  |  SPA App  |  | Task API  |
    | (port 8080|  | (port 80)  |  | (port 3000)|
    +-----+-----+  +-----------+  +-----+-----+
          |                              |
    +-----+-----+                  +-----+-----+
    | PostgreSQL |                  | Notification|
    | (port 5432)|                  | Service    |
    +-----+-----+                  | (port 3003)|
          |                        +-----+-----+
    +-----+-----+                        |
    | Prometheus |  ←--- scrapes --------+
    | (internal)|
    +-----+-----+
          |
    +-----+-----+
    |  Grafana   |  (port 3000, host-exposed)
    +-----+-----+

    Networks:
      iam_frontend — external (Nginx, SPA, Grafana)
      iam_backend  — internal only (Keycloak, Postgres, API, Prometheus, Grafana)
```

---

## 4. Manual Deployment — CTF Vulnerable Stand

### 4.1 Step-by-Step

```bash
# 1. Navigate to the vulnerable directory
cd lab/vulnerable

# 2. Start the stack (no certs or .env needed)
docker compose up -d

# 3. Wait for Keycloak to be ready (~60s)
until curl -s http://localhost:8080/realms/master/.well-known/openid-configuration > /dev/null 2>&1; do
  echo "Waiting for CTF Keycloak..."
  sleep 5
done
echo "CTF Keycloak is ready."

# 4. Import the CTF realm (required — see note below)
TOKEN=$(curl -s http://localhost:8080/realms/master/protocol/openid-connect/token \
  -d "client_id=admin-cli" \
  -d "username=admin" \
  -d "password=admin" \
  -d "grant_type=password" \
  | python3 -c "import sys,json; print(json.load(sys.stdin)['access_token'])")

curl -s -o /dev/null -w "Realm import: HTTP %{http_code}\n" -X POST \
  http://localhost:8080/admin/realms \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d @keycloak/import/ctf-realm.json

# 5. Verify all CTF services
curl -s http://localhost:8080/realms/ctf-realm/.well-known/openid-configuration | python3 -c "import sys,json; print('Keycloak:', json.load(sys.stdin)['issuer'])"
curl -s http://localhost:3001/ | head -1
curl -s http://localhost:3002/health
curl -s http://localhost:3003/health
```

> **Note:** The CTF realm import returns HTTP 201 (created) on first import. If you see HTTP 409 (conflict), the realm already exists — this is fine after a restart without volume reset.

### 4.2 CTF Architecture

```
    localhost
       |
  +----+----+----+----+
  |    |    |    |    |
 8080 3001 3002 3003
  |    |    |    |
 Keycloak SPA  API  Notif
 (dev)        (vuln)(vuln)
  |
PostgreSQL
```

All services are on localhost with direct port mappings. No TLS, no Nginx.

---

## 5. Post-Deployment Verification

### 5.1 Production Stand

```bash
# === Containers ===
docker compose -f production/docker-compose.yml ps --format "table {{.Name}}\t{{.Status}}"
# All 8 containers should be Up; Keycloak, Nginx, Postgres should be healthy

# === Keycloak ===
curl -k https://auth.iam-course.local/health
# Expected: OK

curl -k https://auth.iam-course.local/realms/iam-course/.well-known/openid-configuration \
  | python3 -c "import sys,json; d=json.load(sys.stdin); print('Issuer:', d['issuer'])"
# Expected: Issuer: https://auth.iam-course.local/realms/iam-course

# === Admin API (verify users) ===
ADMIN_TOKEN=$(curl -sk -X POST \
  https://auth.iam-course.local/realms/master/protocol/openid-connect/token \
  -d "client_id=admin-cli" \
  -d "username=admin" \
  -d "password=change-me-in-production-2026" \
  -d "grant_type=password" \
  | python3 -c "import sys,json; print(json.load(sys.stdin)['access_token'])")

curl -sk https://auth.iam-course.local/admin/realms/iam-course/users \
  -H "Authorization: Bearer $ADMIN_TOKEN" \
  | python3 -c "import sys,json; users=json.load(sys.stdin); [print(f'  {u[\"username\"]}') for u in users]"
# Expected: alice, bob, carol, dave, eve

# === SPA ===
curl -k https://app.iam-course.local/ | head -1
# Expected: <!DOCTYPE html>

# === Task API ===
curl -k https://api.iam-course.local/health
# Expected: {"status":"ok",...}

# === Notification Service ===
docker exec iam-notification wget -qO- http://localhost:3003/health
# Expected: {"status":"ok",...}

# === Grafana ===
curl http://localhost:3000/api/health
# Expected: {"database":"ok","version":"11.3.0",...}
```

### 5.2 CTF Stand

```bash
# === Containers ===
docker compose -f vulnerable/docker-compose.yml ps --format "table {{.Name}}\t{{.Status}}"
# All 5 containers should be Up; Postgres healthy, Keycloak healthy

# === Keycloak ===
curl -s http://localhost:8080/realms/ctf-realm/.well-known/openid-configuration \
  | python3 -c "import sys,json; d=json.load(sys.stdin); print('Issuer:', d['issuer'])"
# Expected: Issuer: http://localhost:8080/realms/ctf-realm

# === Admin API (verify users) ===
CTF_TOKEN=$(curl -s http://localhost:8080/realms/master/protocol/openid-connect/token \
  -d "client_id=admin-cli" -d "username=admin" -d "password=admin" -d "grant_type=password" \
  | python3 -c "import sys,json; print(json.load(sys.stdin)['access_token'])")

curl -s http://localhost:8080/admin/realms/ctf-realm/users \
  -H "Authorization: Bearer $CTF_TOKEN" \
  | python3 -c "import sys,json; users=json.load(sys.stdin); [print(f'  {u[\"username\"]}') for u in users]"
# Expected: alice, bob, charlie

# === SPA ===
curl -s http://localhost:3001/ | head -1
# Expected: <!DOCTYPE html>

# === Task API ===
curl -s http://localhost:3002/health
# Expected: {"status":"ok"}

# === Notification ===
curl -s http://localhost:3003/health
# Expected: {"status":"ok"}
```

---

## 6. Service Reference

### 6.1 Production Stand

| Service | Container | Internal Port | Host Port | URL |
|---|---|---|---|---|
| Keycloak | iam-keycloak | 8080 (HTTP), 9000 (mgmt) | — | https://auth.iam-course.local |
| Nginx | iam-nginx | 80, 443 | 80, 443 | TLS proxy |
| PostgreSQL | iam-postgres | 5432 | — | Internal only |
| SPA | iam-spa | 80 | — | https://app.iam-course.local |
| Task API | iam-task-api | 3000 | — | https://api.iam-course.local |
| Notification | iam-notification | 3003 | — | Internal only |
| Prometheus | iam-prometheus | 9090 | — | Internal only (via Grafana) |
| Grafana | iam-grafana | 3000 | 3000 | http://localhost:3000 |

### 6.2 CTF Vulnerable Stand

| Service | Container | Internal Port | Host Port | URL |
|---|---|---|---|---|
| Keycloak (dev) | ctf-keycloak | 8080 | 8080 | http://localhost:8080 |
| PostgreSQL | ctf-postgres | 5432 | — | Internal only |
| SPA (vuln) | ctf-spa | 80 | 3001 | http://localhost:3001 |
| Task API (vuln) | ctf-task-api | 3000 | 3002 | http://localhost:3002 |
| Notification (vuln) | ctf-notification | 3000 | 3003 | http://localhost:3003 |

### 6.3 Test Credentials

#### Production (realm: `iam-course`)

| User | Password | Roles | Notes |
|---|---|---|---|
| alice | CoursePassword2026! | portal_admin, employee | Do not enable OTP on the shared alice account |
| bob | CoursePassword2026! | hr_manager, employee | |
| carol | CoursePassword2026! | project_manager, employee | |
| dave | CoursePassword2026! | employee | |
| eve | CoursePassword2026! | employee | |
| admin | (from .env) | master admin | Keycloak superuser |

#### CTF (realm: `ctf-realm`)

| User | Password | Roles |
|---|---|---|
| alice | password123 | admin, employee |
| bob | password123 | manager, employee |
| charlie | password123 | employee |
| admin | admin | master admin (Keycloak) |

---

## 7. Configuration Reference

### 7.1 Environment Variables (.env)

| Variable | Default | Description |
|---|---|---|
| `KC_HOSTNAME` | auth.iam-course.local | Keycloak hostname (used in TLS cert) |
| `KEYCLOAK_ADMIN` | admin | Keycloak master admin username |
| `KEYCLOAK_ADMIN_PASSWORD` | change-me-in-production-2026 | **Must change!** Keycloak admin password |
| `KC_LOG_LEVEL` | INFO | Keycloak log level (INFO, DEBUG, WARN) |
| `POSTGRES_DB` | keycloak | PostgreSQL database name |
| `POSTGRES_USER` | keycloak | PostgreSQL username |
| `POSTGRES_PASSWORD` | change-me-db-password-2026 | **Must change!** PostgreSQL password |
| `GRAFANA_USER` | admin | Grafana admin username |
| `GRAFANA_PASSWORD` | admin | **Must change!** Grafana admin password |

### 7.2 TLS Certificates

Certificates are generated by `scripts/generate-certs.sh` and placed in `production/certs/`:

| File | Description |
|---|---|
| `ca.crt` | Root CA certificate (install in OS trust store) |
| `ca.key` | Root CA private key (keep secret) |
| `ca.srl` | CA serial number file |
| `auth.iam-course.local.crt` | Server certificate (covers auth/app/api domains via SAN) |
| `auth.iam-course.local.key` | Server private key |

**SAN entries:** `auth.iam-course.local`, `app.iam-course.local`, `api.iam-course.local`, `localhost`, `127.0.0.1`

**To trust the CA in your OS:**
```bash
# Linux (Ubuntu/Debian)
sudo cp production/certs/ca.crt /usr/local/share/ca-certificates/iam-course-ca.crt
sudo update-ca-certificates

# macOS
sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain production/certs/ca.crt

# Windows (PowerShell, as Admin)
Import-Certificate -FilePath "C:\path\to\ca.crt" -CertStoreLocation Cert:\LocalMachine\Root
```

### 7.3 Keycloak Configuration

**Production mode:**
- `start` command (production mode with optimized startup)
- `--import-realm` — auto-imports `iam-course-realm.json` on first start
- `--http-enabled=true` — HTTP internally (Nginx does TLS)
- `--proxy-headers=xforwarded` — trusts X-Forwarded-* headers from Nginx
- Health endpoint: port 9000 (`/health/ready`), not published to the host
- Metrics endpoint: port 9000 (`/metrics`), scraped by Prometheus as `keycloak:9000`
- `https://auth.iam-course.local/health` is **Nginx** (`OK`), not Keycloak

**CTF dev mode:**
- `start-dev` command (development mode, no TLS)
- Realm NOT auto-imported (Keycloak 26.1 limitation) — import via Admin REST API
- Health check: OIDC discovery endpoint (dev mode doesn't expose `/health/ready`)
- Debug logging enabled (`KC_LOG_LEVEL=DEBUG`)

### 7.4 Nginx Configuration

| File | Purpose |
|---|---|
| `nginx/nginx.conf` | Main Nginx config (worker, logging) |
| `nginx/conf.d/keycloak.conf` | Proxy for `auth.iam-course.local` → Keycloak:8080 |
| `nginx/conf.d/apps.conf` | Proxy for `app.iam-course.local` → SPA:80 and `api.iam-course.local` → Task API:3000 |

### 7.5 Monitoring

- **Prometheus** scrapes Keycloak metrics every 15s
- **Grafana** auto-provisions Prometheus datasource and Keycloak dashboard
- **Alerts** (defined in `prometheus/alerts.yml`):
  - `KeycloakDown` — critical, 2min
  - `DatabaseDown` — critical, 1min
  - `HighLoginFailureRate` — warning, >10/s for 5min
  - `HighTokenIssueRate` — warning, >50/s for 5min
  - `SessionCountAnomaly` — warning, >1000 for 10min
  - `CertificateExpiringSoon` — info, <7 days

---

## 8. Troubleshooting

### 8.1 Nginx Stuck in "Created" State

**Cause:** Nginx depends on Keycloak being healthy. On first start, Keycloak may take 90+ seconds to initialize the database.

**Fix:**
```bash
# Wait for Keycloak health
until [ "$(docker inspect --format='{{.State.Health.Status}}' iam-keycloak)" = "healthy" ]; do
  sleep 5; echo "Waiting for Keycloak..."
done

# Start Nginx
docker compose -f production/docker-compose.yml up -d nginx
```

### 8.2 Docker Build Fails with EAI_AGAIN

**Cause:** Docker BuildKit containers can't resolve DNS (common with systemd-resolved).

**Fix:** The docker-compose files already use `network: host` for builds. If the issue persists:
```bash
# Add DNS to Docker daemon
echo '{"dns": ["8.8.8.8", "1.1.1.1"]}' | sudo tee /etc/docker/daemon.json
sudo systemctl restart docker
```

### 8.3 npm ci Fails (No package-lock.json)

**Cause:** Dockerfiles previously used `npm ci` which requires `package-lock.json`.

**Fix:** All Dockerfiles have been updated to use `npm install` instead. If you encounter this error, ensure you have the latest Dockerfiles.

### 8.4 Keycloak "Session not bound to a realm"

**Cause:** Keycloak 26.1 dev mode crashes when using `--import-realm` flag.

**Fix:** The CTF compose file has no `--import-realm`. `./scripts/start-all.sh vulnerable` waits for Keycloak and runs `import-ctf-realm.sh`. Re-import: `./scripts/import-ctf-realm.sh`.

### 8.5 Keycloak "Unable to find composite realm role: uma_authorization"

**Cause:** Realm JSON references `uma_authorization` role which doesn't exist in Keycloak 26.1.

**Fix:** The production realm JSON has been fixed to remove this reference. If you see this error, ensure you have the latest `iam-course-realm.json`.

### 8.6 express-jwt "jwt is not a function"

**Cause:** `express-jwt` v8 changed its export API — `require('express-jwt')` returns `{ expressjwt }` object, not a function directly.

**Fix:** The notification-service has been updated to use `const { expressjwt: jwt } = require('express-jwt')`. The task-api uses `const jwt = require('express-jwt')` and calls `jwt.expressjwt()`.

### 8.7 Grafana Not Accessible on localhost:3000

**Cause:** Grafana was on `iam-backend` network only, which is `internal: true` — port publishing doesn't work on internal networks.

**Fix:** Grafana has been added to `iam-frontend` network as well. If still not working:
```bash
docker compose -f production/docker-compose.yml up -d --force-recreate grafana
```

### 8.8 CTF Keycloak Health Check Fails

**Cause:** Dev mode doesn't expose the management port 9000 or `/health/ready` endpoint.

**Fix:** The healthcheck has been changed to use the OIDC discovery endpoint on port 8080. If still failing:
```bash
# Verify manually
docker exec ctf-keycloak bash -c "exec 3<>/dev/tcp/127.0.0.1/8080; echo -e 'GET /realms/master/.well-known/openid-configuration HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r' >&3; cat <&3 | grep -q issuer"
```

### 8.9 Port Already in Use

```bash
# Find what's using a port
sudo lsof -i :443    # Linux/macOS
netstat -ano | findstr :443  # Windows

# Stop the process
sudo kill -9 <PID>

# Or change the port in docker-compose.yml
```

Common conflict ports: 80, 443 (Nginx), 3000 (Grafana), 8080 (CTF Keycloak).

---

## 9. Maintenance Operations

### 9.1 View Logs

```bash
# Production — all services
docker compose -f production/docker-compose.yml logs -f

# Production — specific service
docker compose -f production/docker-compose.yml logs -f keycloak
docker compose -f production/docker-compose.yml logs -f nginx
docker compose -f production/docker-compose.yml logs -f task-api

# CTF — all services
docker compose -f vulnerable/docker-compose.yml logs -f

# CTF — Keycloak only
docker compose -f vulnerable/docker-compose.yml logs -f keycloak
```

### 9.2 Restart a Service

```bash
# Restart single service (preserves data)
docker compose -f production/docker-compose.yml restart keycloak

# Recreate (applies config changes)
docker compose -f production/docker-compose.yml up -d --force-recreate keycloak
```

### 9.3 Rebuild Applications

```bash
# Rebuild all production apps
docker compose -f production/docker-compose.yml build

# Rebuild specific app (no cache)
docker compose -f production/docker-compose.yml build --no-cache spa-app

# Rebuild and recreate
docker compose -f production/docker-compose.yml up -d --build --force-recreate
```

### 9.4 Database Access

```bash
# Production PostgreSQL
docker exec -it iam-postgres psql -U keycloak -d keycloak

# Useful queries:
SELECT COUNT(*) FROM user_entity WHERE realm_id = 'iam-course';
SELECT id, client_id, enabled FROM client WHERE realm_id = 'iam-course';
SELECT username, email FROM user_entity WHERE realm_id = 'iam-course';
```

### 9.5 Keycloak Admin CLI

```bash
# Enter Keycloak container
docker exec -it iam-keycloak bash

# Authenticate (production — HTTP port 8080)
/opt/keycloak/bin/kcadm.sh config credentials \
  --server http://localhost:8080 \
  --realm master \
  --user admin \
  --password <password>

# List realms
/opt/keycloak/bin/kcadm.sh get realms

# Export realm
/opt/keycloak/bin/kcadm.sh get realms/iam-course --format json > realm-export.json
```

### 9.6 Backup & Restore

```bash
# Backup production realm (via Admin API)
ADMIN_TOKEN=$(curl -sk -X POST \
  https://auth.iam-course.local/realms/master/protocol/openid-connect/token \
  -d "client_id=admin-cli" -d "username=admin" -d "password=<password>" -d "grant_type=password" \
  | python3 -c "import sys,json; print(json.load(sys.stdin)['access_token'])")

curl -sk https://auth.iam-course.local/admin/realms/iam-course \
  -H "Authorization: Bearer $ADMIN_TOKEN" > backup-realm.json

# Backup database volume
docker run --rm -v iam_postgres_data:/data -v $(pwd):/backup alpine \
  tar czf /backup/keycloak-db-backup.tar.gz -C /data .

# Restore database volume
docker run --rm -v iam_postgres_data:/data -v $(pwd):/backup alpine \
  tar xzf /backup/keycloak-db-backup.tar.gz -C /data
```

### 9.7 Full Reset

```bash
# Reset production (prompts for confirmation)
./scripts/reset-all.sh production

# Reset CTF (no prompt)
./scripts/reset-all.sh vulnerable

# Reset everything
./scripts/reset-all.sh all
```

### 9.8 Clean Docker Resources

```bash
# Remove unused images, containers, volumes
docker system prune -a --volumes

# Check disk usage
docker system df
```

---

## 10. Known Issues & Limitations

### 10.1 CTF Realm Manual Import

**Issue:** Keycloak 26.1 in dev mode (`start-dev`) crashes with "Session not bound to a realm" when using `--import-realm`.

**Workaround:** After Keycloak is up, run `./scripts/import-ctf-realm.sh` (already called from `start-all.sh vulnerable`).

**Impact:** After `docker compose down && docker compose up -d` (without `-v`), the realm persists in the database volume and does NOT need re-importing. Only after `docker compose down -v` (which removes volumes) is re-import needed.

### 10.2 Prometheus Not Exposed

**Issue:** Prometheus has no host port mapping by design. It's only accessible internally via Grafana.

**Workaround:** To access Prometheus directly, add a port mapping:
```yaml
prometheus:
  ports:
    - "9090:9090"
```

### 10.3 Self-Signed Certificates

**Issue:** Browsers will show SSL warnings for self-signed certificates.

**Workaround:** Install `production/certs/ca.crt` in your OS trust store (see [section 7.2](#72-tls-certificates)). For quick testing, use `curl -k` or browser certificate bypass.

### 10.4 Build Network Mode

**Issue:** Docker Compose files use `network: host` for build contexts to avoid DNS resolution failures inside BuildKit.

**Impact:** This means builds use the host network. In CI/CD or restricted environments, you may need to configure Docker DNS instead (see [section 1.4](#14-docker-dns-build-time)).

### 10.5 CTF SPA Uses Production Source

**Issue:** The CTF SPA (`vulnerable/apps/spa/`) uses the same React source code as the production SPA.

**Impact:** The SPA application code is identical — the vulnerabilities are in the Keycloak client configuration (implicit flow, wildcard redirect URIs) and the API services, not in the SPA code itself.

### 10.6 Keycloak Health Check Port

**Issue:** Keycloak 26.1 exposes health endpoints on management port 9000 (production mode) but NOT in dev mode.

**Configuration:**
- **Production:** Healthcheck uses port 9000 (`/health/ready`)
- **CTF (dev mode):** Healthcheck uses port 8080 (OIDC discovery endpoint)

---

## Appendix: File Inventory

```
lab/
├── DEPLOYMENT.md                          ← This file
├── README.md                              Quick reference
├── STUDENT-GUIDE.md                       Student onboarding guide
├── TEACHER-GUIDE.md                       Teacher guide with CTF solutions
│
├── production/                            Production stand
│   ├── docker-compose.yml                 8 services, 2 networks
│   ├── .env.example                       Template — copy to .env
│   ├── .env                               (gitignored) Actual env vars
│   ├── .gitignore
│   ├── certs/                             TLS certificates (gitignored except .gitkeep)
│   │   ├── .gitkeep
│   │   ├── ca.crt                         Root CA certificate
│   │   ├── ca.key                         Root CA private key
│   │   ├── ca.srl                         CA serial number
│   │   ├── auth.iam-course.local.crt      Server certificate
│   │   └── auth.iam-course.local.key      Server private key
│   ├── init/
│   │   └── postgres/
│   │       └── 01-init.sql                PostgreSQL init script
│   ├── keycloak/
│   │   ├── themes/                        Custom Keycloak themes (.gitkeep)
│   │   ├── providers/                     Custom SPI providers (.gitkeep)
│   │   └── realms/
│   │       └── iam-course-realm.json       Realm config (auto-imported on startup)
│   ├── nginx/
│   │   ├── nginx.conf                     Main Nginx config
│   │   └── conf.d/
│   │       ├── keycloak.conf              Proxy: auth.iam-course.local → Keycloak:8080
│   │       └── apps.conf                  Proxy: app/api.iam-course.local → SPA/API
│   ├── prometheus/
│   │   ├── prometheus.yml                 Scrape config (Keycloak + Nginx)
│   │   └── alerts.yml                     Alert rules
│   ├── grafana/
│   │   ├── dashboards/
│   │   │   ├── default.yml                Dashboard provisioning config
│   │   │   └── keycloak-overview.json      Pre-built Keycloak dashboard
│   │   └── datasources/
│   │       └── prometheus.yml              Prometheus datasource config
│   └── apps/
│       ├── spa/                           React SPA (Vite + oidc-client-ts)
│       │   ├── Dockerfile                 Multi-stage: Node build → Nginx serve
│       │   ├── package.json
│       │   ├── index.html
│       │   ├── vite.config.ts
│       │   ├── tsconfig.json
│       │   ├── nginx.conf                 SPA static serving config
│       │   └── src/
│       │       ├── main.tsx
│       │       ├── App.tsx
│       │       ├── auth.ts                OIDC configuration
│       │       ├── styles.css
│       │       └── components/
│       │           ├── Login.tsx
│       │           ├── Callback.tsx
│       │           ├── Tasks.tsx
│       │           └── Profile.tsx
│       ├── task-api/                       REST API (Express + JWT + SQLite)
│       │   ├── Dockerfile
│       │   ├── package.json
│       │   └── server.js                  JWT validation, RBAC, step-up auth
│       └── notification-service/         Notification API (Express + JWT)
│           ├── Dockerfile
│           ├── package.json
│           └── server.js
│
├── vulnerable/                            CTF vulnerable stand
│   ├── docker-compose.yml                 5 services, 2 networks
│   ├── keycloak/
│   │   └── import/
│   │       └── ctf-realm.json             CTF realm (manual import)
│   └── apps/
│       ├── spa/                           Vulnerable SPA
│       │   ├── Dockerfile
│       │   ├── package.json
│       │   ├── index.html
│       │   ├── vite.config.ts
│       │   ├── tsconfig.json
│       │   ├── nginx.conf                 Wildcard CORS (vulnerability)
│       │   └── src/                       Same source as production
│       ├── task-api/                       Vulnerable API
│       │   ├── Dockerfile
│       │   ├── package.json
│       │   └── server.js                  alg:none, HS256, no audience check
│       └── notification-service/          Vulnerable notification
│           ├── Dockerfile
│           ├── package.json
│           └── server.js                  No signature verification
│
├── scripts/
│   ├── generate-certs.sh                  TLS cert generation (Linux/macOS)
│   ├── generate-certs.bat                 TLS cert generation (Windows)
│   ├── start-all.sh                       Start stands (Linux/macOS)
│   ├── start-all.bat                      Start stands (Windows)
│   ├── stop-all.sh                        Stop stands (Linux/macOS)
│   ├── stop-all.bat                       Stop stands (Windows)
│   ├── reset-all.sh                       Full reset (Linux/macOS)
│   └── reset-all.bat                      Full reset (Windows)
│
├── checklists/
│   ├── .gitkeep
│   ├── iam-security-checklist.md          IAM security audit checklist
│   └── ctf-flags.md                       CTF flag submission template
│
└── lesson-plans/
    ├── lesson-01.md
    ├── lesson-02.md
    ├── lesson-03.md
    └── ...
```
