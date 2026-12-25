#!/bin/bash
# Health + regression checks for production (secure) and CTF (intended issues).
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(dirname "$SCRIPT_DIR")"
TARGET="${1:-all}"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

PASS=0
FAIL=0
SKIP=0

log_ok()   { echo -e "${GREEN}[PASS]${NC} $1"; PASS=$((PASS+1)); }
log_fail() { echo -e "${RED}[FAIL]${NC} $1"; FAIL=$((FAIL+1)); }
log_skip() { echo -e "${YELLOW}[SKIP]${NC} $1"; SKIP=$((SKIP+1)); }
log_info() { echo -e "       $1"; }

need_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "[ERROR] Missing command: $1" >&2
    exit 1
  fi
}

need_cmd curl
need_cmd python3
need_cmd docker

b64url() {
  python3 -c "import base64,sys; sys.stdout.write(base64.urlsafe_b64encode(sys.stdin.buffer.read()).rstrip(b'=').decode())"
}

unsigned_jwt() {
  python3 - <<'PY'
import base64, json
def enc(obj):
    return base64.urlsafe_b64encode(json.dumps(obj, separators=(",", ":")).encode()).rstrip(b"=").decode()
print(enc({"alg":"none","typ":"JWT"}) + "." + enc({
    "sub": "alice",
    "preferred_username": "alice",
    "iss": "https://auth.iam-course.local/realms/iam-course",
    "aud": "task-api",
    "exp": 9999999999,
    "realm_access": {"roles": ["portal_admin"]},
}) + ".")
PY
}

ctf_unsigned_admin() {
  python3 - <<'PY'
import base64, json
def enc(obj):
    return base64.urlsafe_b64encode(json.dumps(obj, separators=(",", ":")).encode()).rstrip(b"=").decode()
print(enc({"alg":"none","typ":"JWT"}) + "." + enc({
    "sub": "alice",
    "preferred_username": "alice",
    "realm_access": {"roles": ["admin"]},
}) + ".")
PY
}

ctf_hs256_admin() {
  python3 - <<'PY'
import hmac, hashlib, base64, json
def enc(obj):
    return base64.urlsafe_b64encode(json.dumps(obj, separators=(",", ":")).encode()).rstrip(b"=").decode()
header = enc({"alg":"HS256","typ":"JWT"})
payload = enc({
    "sub": "alice",
    "preferred_username": "alice",
    "aud": "task-api",
    "realm_access": {"roles": ["admin"]},
})
secret = b"ctf-public-secret-2026"
sig = base64.urlsafe_b64encode(hmac.new(secret, f"{header}.{payload}".encode(), hashlib.sha256).digest()).rstrip(b"=").decode()
print(f"{header}.{payload}.{sig}")
PY
}

RESOLVE=(
  --resolve auth.iam-course.local:443:127.0.0.1
  --resolve auth.iam-course.local:80:127.0.0.1
  --resolve app.iam-course.local:443:127.0.0.1
  --resolve app.iam-course.local:80:127.0.0.1
  --resolve api.iam-course.local:443:127.0.0.1
  --resolve api.iam-course.local:80:127.0.0.1
)

http_code() {
  curl -sk "${RESOLVE[@]}" -o /dev/null -w '%{http_code}' "$@"
}

http_body() {
  curl -sk "${RESOLVE[@]}" "$@"
}

check_hosts() {
  echo ""
  echo "=== Hosts and certs ==="
  for host in auth.iam-course.local app.iam-course.local api.iam-course.local; do
    if grep -Eq "[[:space:]]$host([[:space:]]|$)" /etc/hosts 2>/dev/null; then
      log_ok "/etc/hosts has $host"
    else
      log_skip "/etc/hosts missing $host — add: 127.0.0.1 $host (browser login needs this; API checks use curl --resolve)"
    fi
  done
  if [ -f "$LAB_DIR/production/certs/auth.iam-course.local.crt" ]; then
    log_ok "TLS certificate exists"
  else
    log_fail "TLS certificate missing — run lab/scripts/generate-certs.sh"
  fi
  if [ -f "$LAB_DIR/production/.env" ]; then
    log_ok "production/.env exists"
  else
    log_fail "production/.env missing — copy from .env.example"
  fi
}

check_production() {
  echo ""
  echo "=== Production stand ==="
  local base_auth="https://auth.iam-course.local"
  local base_api="https://api.iam-course.local"
  local base_app="https://app.iam-course.local"

  if [ "$(http_code "$base_auth/health")" = "200" ]; then
    log_ok "Nginx health"
  else
    log_fail "Nginx health (is production up? docker compose ps)"
    return
  fi

  if http_body "$base_auth/realms/iam-course/.well-known/openid-configuration" | python3 -c "import sys,json; json.load(sys.stdin)['issuer']" 2>/dev/null; then
    log_ok "OIDC discovery for iam-course"
  else
    log_fail "OIDC discovery for iam-course (realm import / hostname)"
  fi

  if [ "$(http_code "$base_app")" = "200" ]; then
    log_ok "SPA is reachable"
  else
    log_fail "SPA is not reachable"
  fi

  if http_body "$base_api/health" | python3 -c "import sys,json; assert json.load(sys.stdin).get('status')=='ok'" 2>/dev/null; then
    log_ok "Task API health"
  else
    log_fail "Task API health"
  fi

  code="$(http_code "$base_api/tasks")"
  if [ "$code" = "401" ]; then
    log_ok "Task API rejects request without token (401)"
  else
    log_fail "Task API without token returned $code (expected 401)"
  fi

  code="$(http_code "$base_api/tasks" -H "Authorization: Bearer $(unsigned_jwt)")"
  if [ "$code" = "401" ]; then
    log_ok "Task API rejects unsigned JWT (401)"
  else
    log_fail "Task API accepted unsigned JWT ($code) — production must reject alg:none"
  fi

  if [ -f "$LAB_DIR/production/.env" ]; then
    # shellcheck disable=SC1091
    set -a
    # shellcheck disable=SC1090
    source "$LAB_DIR/production/.env"
    set +a
  fi

  local token
  token="$(curl -sk "${RESOLVE[@]}" -X POST "$base_auth/realms/iam-course/protocol/openid-connect/token" \
    -d "grant_type=client_credentials" \
    -d "client_id=task-api" \
    -d "client_secret=task-api-secret-change-me" | python3 -c "import sys,json; print(json.load(sys.stdin).get('access_token',''))" 2>/dev/null || true)"

  if [ -n "$token" ]; then
    log_ok "Client credentials token issued for task-api"
    code="$(http_code "$base_api/tasks" -H "Authorization: Bearer $token")"
    if [ "$code" = "200" ] || [ "$code" = "403" ]; then
      log_ok "Task API accepts a real RS256 token ($code)"
    else
      log_fail "Task API rejected a real RS256 token ($code) — check JWKS/issuer/audience"
    fi
  else
    log_fail "Could not get task-api client credentials token"
  fi

  local ntoken
  ntoken="$(curl -sk "${RESOLVE[@]}" -X POST "$base_auth/realms/iam-course/protocol/openid-connect/token" \
    -d "grant_type=client_credentials" \
    -d "client_id=notification-service" \
    -d "client_secret=notification-secret-change-me" | python3 -c "import sys,json; print(json.load(sys.stdin).get('access_token',''))" 2>/dev/null || true)"

  if [ -n "$ntoken" ] && [ -n "$token" ]; then
    # Call notify through task-api using a user-less path: hit notification directly from host is not exposed.
    log_ok "Notification service client credentials token issued"
  else
    log_fail "Could not get notification-service client credentials token"
  fi

  if curl -sf "http://localhost:3000/api/health" >/dev/null; then
    log_ok "Grafana health"
  else
    log_fail "Grafana is not reachable on :3000"
  fi

  local authz_hdr authz_body pkce_ch
  pkce_ch="$(openssl rand -base64 48 | tr -d '=+/' | head -c 64 | openssl dgst -sha256 -binary | openssl base64 -A | tr '+/' '-_' | tr -d '=')"
  authz_hdr="$(mktemp)"
  authz_body="$(mktemp)"
  curl -sk "${RESOLVE[@]}" -D "$authz_hdr" -o "$authz_body" \
    "$base_auth/realms/iam-course/protocol/openid-connect/auth?client_id=spa-app&response_type=code&redirect_uri=https://app.iam-course.local/callback&scope=openid%20profile%20email&code_challenge=${pkce_ch}&code_challenge_method=S256&state=check" >/dev/null 2>&1 || true
  if grep -qi 'error=invalid_scope' "$authz_hdr" "$authz_body"; then
    log_fail "Authorize rejects openid profile email — run sync-production-realm.sh"
  elif grep -qiE 'name="username"|login-actions' "$authz_hdr" "$authz_body"; then
    log_ok "Authorize accepts openid profile email"
  else
    log_fail "Authorize did not return a login form"
  fi
  rm -f "$authz_hdr" "$authz_body"

  if [ -n "${KEYCLOAK_ADMIN_PASSWORD:-}" ]; then
    local admin_token
    admin_token="$(curl -sk "${RESOLVE[@]}" -X POST "$base_auth/realms/master/protocol/openid-connect/token" \
      -d "client_id=admin-cli" -d "username=${KEYCLOAK_ADMIN:-admin}" \
      -d "password=$KEYCLOAK_ADMIN_PASSWORD" -d "grant_type=password" \
      | python3 -c "import sys,json; print(json.load(sys.stdin).get('access_token',''))" 2>/dev/null || true)"
    if [ -n "$admin_token" ]; then
      if curl -sk "${RESOLVE[@]}" -H "Authorization: Bearer $admin_token" \
        "$base_auth/admin/realms/iam-course/users?username=alice&exact=true" \
        | python3 -c "import sys,json; u=json.load(sys.stdin); assert u and not u[0].get('requiredActions')" 2>/dev/null; then
        log_ok "alice has no requiredActions (no CONFIGURE_TOTP)"
      else
        log_fail "alice still has requiredActions — run sync-production-realm.sh"
      fi
      export ADMIN_TOKEN="$admin_token"
      if curl -sk "${RESOLVE[@]}" -H "Authorization: Bearer $admin_token" \
        "$base_auth/admin/realms/iam-course" \
        | python3 -c "
import json, os, sys, urllib.request
r=json.load(sys.stdin)
name=(r.get('defaultRole') or {}).get('name') or ''
assert name
req=urllib.request.Request(
    'https://auth.iam-course.local/admin/realms/iam-course/roles/'+name+'/composites',
    headers={'Authorization':'Bearer '+os.environ['ADMIN_TOKEN']})
import ssl
ctx=ssl._create_unverified_context()
comps=json.load(urllib.request.urlopen(req, context=ctx))
need={'manage-account','view-profile','manage-account-links'}
have={c.get('name') for c in comps}
assert need<=have, sorted(have)
" 2>/dev/null; then
        log_ok "live default role includes Account Console roles"
      else
        log_fail "live default role missing Account Console roles — run sync-production-realm.sh"
      fi
      if curl -sk "${RESOLVE[@]}" -H "Authorization: Bearer $admin_token" \
        "$base_auth/admin/realms/iam-course/clients?clientId=spa-app" \
        | python3 -c "
import sys,json
c=json.load(sys.stdin)[0]
mappers=[m.get('name') for m in (c.get('protocolMappers') or [])]
assert 'audience-task-api' in mappers
assert (c.get('attributes') or {}).get('use.refresh.tokens')=='true'
" 2>/dev/null; then
        log_ok "spa-app has audience mapper and refresh tokens"
      else
        log_fail "spa-app missing audience mapper or refresh tokens — run sync-production-realm.sh"
      fi
    else
      log_skip "Could not get master admin token to inspect alice"
    fi
  else
    log_skip "KEYCLOAK_ADMIN_PASSWORD empty — skip alice requiredActions check"
  fi
}

check_ctf() {
  echo ""
  echo "=== CTF stand ==="
  local kc="http://localhost:8080"
  local api="http://localhost:3002"
  local spa="http://localhost:3001"
  local notify="http://localhost:3003"

  if curl -sf "$kc/realms/master/.well-known/openid-configuration" >/dev/null; then
    log_ok "CTF Keycloak is up"
  else
    log_fail "CTF Keycloak is not up"
    return
  fi

  if curl -sf "$kc/realms/ctf-realm/.well-known/openid-configuration" >/dev/null; then
    log_ok "ctf-realm is imported"
  else
    log_fail "ctf-realm missing — run lab/scripts/import-ctf-realm.sh"
    return
  fi

  if curl -sf "$api/health" >/dev/null; then
    log_ok "CTF Task API health"
  else
    log_fail "CTF Task API is not up"
    return
  fi

  if curl -sf "$spa/steal-code.html" | grep -q 'CTF{redirect_wherever_you_want}'; then
    log_ok "Open-redirect catcher page is present"
  else
    log_fail "SPA steal-code.html is missing the redirect flag"
  fi

  local ctf_hdr ctf_body ctf_ch
  ctf_ch="$(openssl rand -base64 48 | tr -d '=+/' | head -c 64 | openssl dgst -sha256 -binary | openssl base64 -A | tr '+/' '-_' | tr -d '=')"
  ctf_hdr="$(mktemp)"
  ctf_body="$(mktemp)"
  curl -s -D "$ctf_hdr" -o "$ctf_body" \
    "$kc/realms/ctf-realm/protocol/openid-connect/auth?client_id=spa-vulnerable&response_type=code&redirect_uri=http://localhost:3001/callback&scope=openid%20profile%20email&code_challenge=${ctf_ch}&code_challenge_method=S256&state=check" >/dev/null 2>&1 || true
  if grep -qi 'code+challenge+method+is+not+matching' "$ctf_hdr" "$ctf_body"; then
    log_fail "CTF SPA PKCE S256 rejected — re-run import-ctf-realm.sh"
  elif grep -qiE 'name="username"|login-actions' "$ctf_hdr" "$ctf_body"; then
    log_ok "CTF authorize accepts PKCE S256"
  else
    log_fail "CTF authorize did not return a login form"
  fi
  rm -f "$ctf_hdr" "$ctf_body"

  local admin_token
  admin_token="$(curl -sf -X POST "$kc/realms/master/protocol/openid-connect/token" \
    -d "client_id=admin-cli" -d "username=admin" -d "password=admin" -d "grant_type=password" \
    | python3 -c "import sys,json; print(json.load(sys.stdin).get('access_token',''))" 2>/dev/null || true)"
  if [ -n "$admin_token" ]; then
    log_ok "Default admin:admin still works on master"
    if curl -sf -H "Authorization: Bearer $admin_token" "$kc/admin/realms/master/clients?clientId=ctf-flag" \
      | python3 -c "import sys,json; rows=json.load(sys.stdin); assert any('CTF{admin_admin_everywhere}' in (c.get('description') or '') or 'CTF{admin_admin_everywhere}' in (c.get('name') or '') for c in rows)" 2>/dev/null \
      || curl -sf -H "Authorization: Bearer $admin_token" "$kc/admin/realms/master" \
      | python3 -c "import sys,json; d=json.load(sys.stdin); assert 'CTF{admin_admin_everywhere}' in (d.get('displayName') or '')" 2>/dev/null; then
      log_ok "Master admin access exposes CTF{admin_admin_everywhere}"
    else
      log_fail "Master realm flag is missing — re-run import-ctf-realm.sh"
    fi
  else
    log_fail "admin:admin did not issue a token"
  fi

  local body
  body="$(http_body "$api/admin/users" -H "Authorization: Bearer $(ctf_unsigned_admin)")"
  if echo "$body" | grep -q 'CTF{alg_none_is_not_your_friend}'; then
    log_ok "alg:none is accepted and returns its flag"
  else
    log_fail "alg:none did not return its flag: $body"
  fi

  body="$(http_body "$api/admin/users" -H "Authorization: Bearer $(ctf_hs256_admin)")"
  if echo "$body" | grep -q 'CTF{secret_in_public_client}'; then
    log_ok "HS256 with the public secret returns its flag"
  else
    log_fail "HS256 path did not return its flag: $body"
  fi

  local id_token
  id_token="$(curl -sf -X POST "$kc/realms/ctf-realm/protocol/openid-connect/token" \
    -d "client_id=spa-vulnerable" \
    -d "username=charlie" \
    -d "password=password123" \
    -d "grant_type=password" \
    -d "scope=openid profile email" \
    | python3 -c "import sys,json; print(json.load(sys.stdin).get('id_token',''))" 2>/dev/null || true)"
  if [ -n "$id_token" ]; then
    body="$(http_body "$api/tasks" -H "Authorization: Bearer $id_token")"
    if echo "$body" | grep -q 'CTF{id_token_is_not_for_authz}'; then
      log_ok "ID token is accepted as a bearer token and returns its flag"
    else
      log_fail "ID token path did not return its flag: $body"
    fi
  else
    log_fail "Could not get an ID token for charlie"
  fi

  local cc
  cc="$(curl -sf -X POST "$kc/realms/ctf-realm/protocol/openid-connect/token" \
    -d "client_id=task-api" \
    -d "client_secret=ctf-public-secret-2026" \
    -d "grant_type=client_credentials" \
    | python3 -c "import sys,json; print(json.load(sys.stdin).get('access_token',''))" 2>/dev/null || true)"
  if [ -n "$cc" ]; then
    body="$(http_body "$notify/notify" -H "Authorization: Bearer $cc" -H "Content-Type: application/json" -d '{"taskId":1,"message":"lab-check"}')"
    if echo "$body" | grep -q 'CTF{who_are_you_talking_to}'; then
      log_ok "Notification service accepts a task-api token and returns its flag"
    else
      log_fail "Audience check path did not return its flag: $body"
    fi
  else
    log_fail "Could not get task-api client credentials token on CTF"
  fi

  if docker logs ctf-task-api 2>&1 | grep -q 'CTF{logs_are_not_for_tokens}'; then
    log_ok "Task API logs contain the token-in-logs flag"
  else
    log_fail "Task API logs do not contain CTF{logs_are_not_for_tokens}"
  fi
}

case "$TARGET" in
  production)
    check_hosts
    check_production
    ;;
  ctf|vulnerable)
    check_ctf
    ;;
  all)
    check_hosts
    check_production
    check_ctf
    ;;
  *)
    echo "Usage: $0 [production|ctf|vulnerable|all]"
    exit 1
    ;;
esac

echo ""
echo "Result: $PASS passed, $FAIL failed, $SKIP skipped"
if [ "$FAIL" -gt 0 ]; then
  exit 1
fi
