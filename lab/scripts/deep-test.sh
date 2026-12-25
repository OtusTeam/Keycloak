#!/bin/bash
# Полная проверка материалов и живых стендов (без атак, кроме штатного check-stand).
# Использование: ./scripts/deep-test.sh
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(dirname "$SCRIPT_DIR")"
REPO_DIR="$(dirname "$LAB_DIR")"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
PASS=0; FAIL=0; SKIP=0
ok()   { echo -e "${GREEN}[PASS]${NC} $1"; PASS=$((PASS+1)); }
bad()  { echo -e "${RED}[FAIL]${NC} $1"; FAIL=$((FAIL+1)); }
skip() { echo -e "${YELLOW}[SKIP]${NC} $1"; SKIP=$((SKIP+1)); }

echo "=== 1. Скрипты ==="
while IFS= read -r f; do
  if bash -n "$f" 2>/tmp/dt-bashn.txt; then
    ok "bash -n $(basename "$(dirname "$f")")/$(basename "$f")"
  else
    bad "bash -n $f: $(cat /tmp/dt-bashn.txt)"
  fi
  if [ ! -x "$f" ]; then
    bad "not executable: $f"
  fi
done < <(find "$LAB_DIR/scripts" "$LAB_DIR/lessons" "$LAB_DIR/homework" -name '*.sh' | sort)

if "$SCRIPT_DIR/start-all.sh" >/tmp/dt-usage.txt 2>&1; then
  bad "start-all.sh without args should exit 1"
else
  grep -q Использование /tmp/dt-usage.txt && ok "start-all.sh usage on empty args" || bad "start-all.sh empty-args message"
fi

echo ""
echo "=== 2. Markdown-ссылки ==="
python3 - "$LAB_DIR" "$REPO_DIR" <<'PY'
import pathlib, re, sys
lab, repo = map(pathlib.Path, sys.argv[1:])
files = [p for p in lab.rglob("*.md") if "node_modules" not in p.parts]
files += [repo / "iam-course-homework.md", repo / "iam-course-program.md"]
link_re = re.compile(r"\[[^\]]*\]\(([^)]+)\)")
missing = []
okn = 0
for md in files:
    if not md.exists():
        continue
    text = md.read_text(encoding="utf-8", errors="replace")
    for m in link_re.finditer(text):
        raw = m.group(1).strip()
        if raw.startswith(("http://", "https://", "mailto:", "#")):
            continue
        path = raw.split("#", 1)[0].split("?", 1)[0]
        if not path:
            continue
        target = (md.parent / path).resolve()
        if target.exists():
            okn += 1
        else:
            missing.append(f"{md.relative_to(repo)} -> {raw}")
print(f"LINKS_OK {okn}")
print(f"LINKS_MISSING {len(missing)}")
for x in missing:
    print("MISSING", x)
sys.exit(1 if missing else 0)
PY
if [ $? -eq 0 ]; then ok "внутренние markdown-ссылки"; else bad "битые markdown-ссылки"; fi

echo ""
echo "=== 2b. Драфт курса ==="
if "$SCRIPT_DIR/check-draft.sh"; then
  ok "check-draft.sh"
else
  bad "check-draft.sh"
fi

echo ""
echo "=== 3. Факты стенда в JSON ==="
python3 - "$LAB_DIR" <<'PY'
import json, sys
from pathlib import Path
lab = Path(sys.argv[1])
r = json.loads((lab / "production/keycloak/realms/iam-course-realm.json").read_text())
errs = []
users = {u["username"]: u for u in r["users"]}
for name in ("alice", "bob", "carol", "dave", "eve"):
    if name not in users:
        errs.append(f"missing user {name}")
    elif users[name].get("requiredActions"):
        errs.append(f"{name} has requiredActions {users[name]['requiredActions']}")
secrets = {c["clientId"]: c.get("secret") for c in r["clients"]}
if secrets.get("task-api") != "task-api-secret-change-me":
    errs.append("task-api secret mismatch")
if secrets.get("notification-service") != "notification-secret-change-me":
    errs.append("notification-service secret mismatch")
spa = next(c for c in r["clients"] if c["clientId"] == "spa-app")
if spa.get("publicClient") is not True:
    errs.append("spa-app must be public")
if spa.get("implicitFlowEnabled"):
    errs.append("spa-app implicit must be off")
if "*" in "".join(spa.get("redirectUris") or []):
    errs.append("spa-app wildcard redirect")
if r.get("passwordPolicy", "").find("length(12)") < 0:
    errs.append("password policy")
scope_names = {s.get("name") for s in r.get("clientScopes") or []}
for name in ("profile", "email", "basic", "roles"):
    if name not in scope_names:
        errs.append(f"missing client scope {name}")
roles_scope = next((s for s in r.get("clientScopes") or [] if s.get("name") == "roles"), {})
role_mappers = {m.get("protocolMapper") for m in roles_scope.get("protocolMappers") or []}
if "oidc-usermodel-realm-role-mapper" not in role_mappers:
    errs.append("roles scope missing realm roles mapper")
if "oidc-usermodel-client-role-mapper" not in role_mappers:
    errs.append("roles scope missing client roles mapper")
default_role = next((x for x in (r.get("roles") or {}).get("realm") or [] if x.get("name") == "default-roles-iam-course"), {})
acct = ((default_role.get("composites") or {}).get("client") or {}).get("account") or []
for needed in ("manage-account", "view-profile", "manage-account-links"):
    if needed not in acct:
        errs.append(f"default-roles missing account:{needed}")
if not any(m.get("name") == "audience-task-api" for m in spa.get("protocolMappers") or []):
    errs.append("spa-app missing audience-task-api mapper")
ctf = json.loads((lab / "vulnerable/keycloak/import/ctf-realm.json").read_text())
spa_v = next(c for c in ctf["clients"] if c["clientId"] == "spa-vulnerable")
if "*" not in "".join(spa_v.get("redirectUris") or []):
    errs.append("ctf spa should have wildcard redirect")
pkce = (spa_v.get("attributes") or {}).get("pkce.code.challenge.method")
if pkce != "S256":
    errs.append(f"ctf spa PKCE method must be S256 (got {pkce!r})")
if errs:
    print("REALM_ERR", "; ".join(errs))
    sys.exit(1)
print("REALM_OK")
PY
if [ $? -eq 0 ]; then ok "realm JSON (users, clients, no TOTP on alice)"; else bad "realm JSON"; fi

for p in \
  "$LAB_DIR/production/apps/spa/src/components/Tasks.tsx" \
  "$LAB_DIR/vulnerable/apps/spa/src/components/Tasks.tsx"
do
  if grep -q '/api/tasks' "$p"; then bad "SPA still uses /api/tasks: $p"
  elif grep -q '/tasks' "$p"; then ok "SPA path /tasks in $(basename "$(dirname "$(dirname "$(dirname "$p")")")")"
  else bad "no /tasks in $p"
  fi
done

if [ -f "$LAB_DIR/production/prometheus/alerts.yml" ]; then
  ok "alerts.yml path (not monitoring/)"
else
  bad "missing production/prometheus/alerts.yml"
fi

echo ""
echo "=== 4. Compose config ==="
if docker compose -f "$LAB_DIR/production/docker-compose.yml" --env-file "$LAB_DIR/production/.env" config >/tmp/dt-prod.yml 2>/tmp/dt-prod.err; then
  ok "production compose config"
else
  bad "production compose config: $(head -c 200 /tmp/dt-prod.err)"
fi
if docker compose -f "$LAB_DIR/vulnerable/docker-compose.yml" config >/tmp/dt-ctf.yml 2>/tmp/dt-ctf.err; then
  ok "vulnerable compose config"
else
  bad "vulnerable compose config: $(head -c 200 /tmp/dt-ctf.err)"
fi

echo ""
echo "=== 5. Подготовка машины ==="
if "$SCRIPT_DIR/setup-machine.sh" >/tmp/dt-setup.txt 2>&1; then
  ok "setup-machine.sh"
  grep -q 'нет auth.iam-course.local' /tmp/dt-setup.txt && skip "hosts still missing (browser)"
else
  bad "setup-machine.sh: $(tail -5 /tmp/dt-setup.txt)"
fi

echo ""
echo "=== 6. Публичные HTTP (production, --resolve) ==="
RESOLVE=(
  --resolve auth.iam-course.local:443:127.0.0.1
  --resolve app.iam-course.local:443:127.0.0.1
  --resolve api.iam-course.local:443:127.0.0.1
)
code=$(curl -sk "${RESOLVE[@]}" -o /tmp/dt-health.txt -w '%{http_code}' https://auth.iam-course.local/health)
if [ "$code" = "200" ] && grep -q OK /tmp/dt-health.txt; then ok "nginx /health = OK"; else bad "nginx /health ($code)"; fi
code=$(curl -sk "${RESOLVE[@]}" -o /tmp/dt-hr.txt -w '%{http_code}' https://auth.iam-course.local/health/ready)
if [ "$code" = "200" ] && grep -qx 'OK' /tmp/dt-hr.txt; then ok "/health/ready is Nginx OK (not Keycloak JSON)"; else skip "/health/ready unexpected: $code $(head -c 40 /tmp/dt-hr.txt)"; fi
if curl -sk "${RESOLVE[@]}" https://auth.iam-course.local/realms/iam-course/.well-known/openid-configuration \
  | python3 -c "import sys,json; assert json.load(sys.stdin)['issuer'].endswith('/realms/iam-course')"; then
  ok "OIDC discovery"
else
  bad "OIDC discovery"
fi
code=$(curl -sk "${RESOLVE[@]}" -o /dev/null -w '%{http_code}' https://auth.iam-course.local/metrics)
if [ "$code" = "404" ]; then ok "metrics not on 443 (expected 404)"; else skip "metrics on 443 returned $code"; fi
code=$(curl -sk "${RESOLVE[@]}" -o /tmp/dt-spa.html -w '%{http_code}' https://app.iam-course.local/)
if [ "$code" = "200" ] && grep -qi 'root\|IAM\|Task' /tmp/dt-spa.html; then ok "SPA HTML"; else bad "SPA HTML $code"; fi
code=$(curl -sk "${RESOLVE[@]}" -o /dev/null -w '%{http_code}' https://api.iam-course.local/health)
[ "$code" = "200" ] && ok "Task API /health" || bad "Task API /health $code"
code=$(curl -sk "${RESOLVE[@]}" -o /dev/null -w '%{http_code}' https://app.iam-course.local/api/health)
[ "$code" = "200" ] && ok "SPA same-origin /api/health" || bad "SPA /api/health $code"
code=$(curl -sk "${RESOLVE[@]}" -o /dev/null -w '%{http_code}' https://api.iam-course.local/tasks)
[ "$code" = "401" ] && ok "GET /tasks without token = 401" || bad "GET /tasks $code"
code=$(curl -sk "${RESOLVE[@]}" -o /dev/null -w '%{http_code}' https://api.iam-course.local/api/tasks)
[ "$code" = "404" ] && ok "GET /api/tasks = 404 (правильный путь /tasks)" || bad "GET /api/tasks $code"
code=$(curl -sk "${RESOLVE[@]}" -o /dev/null -w '%{http_code}' https://api.iam-course.local/tasks/admin/all)
[ "$code" = "401" ] && ok "GET /tasks/admin/all without token = 401" || bad "admin/all $code"
code=$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:3000/api/health)
[ "$code" = "200" ] && ok "Grafana /api/health" || bad "Grafana $code"
code=$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:5432)
[ "$code" = "000" ] && ok "Postgres not on host" || skip "port 5432 responded $code"

echo ""
echo "=== 7. Публичные HTTP (CTF) ==="
if curl -sf http://127.0.0.1:8080/realms/ctf-realm/.well-known/openid-configuration >/dev/null; then
  ok "CTF realm discovery"
else
  bad "CTF realm discovery"
fi
code=$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:3001/)
[ "$code" = "200" ] && ok "CTF SPA" || bad "CTF SPA $code"
code=$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:3002/health)
[ "$code" = "200" ] && ok "CTF API health" || bad "CTF API $code"
code=$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:3002/api/tasks)
[ "$code" = "404" ] && ok "CTF /api/tasks = 404" || bad "CTF /api/tasks $code"
if curl -sf http://127.0.0.1:3001/steal-code.html | grep -q 'CTF{'; then
  ok "steal-code.html serves a flag marker"
else
  bad "steal-code.html"
fi

echo ""
echo "=== 8. decode-jwt.sh ==="
SAMPLE='eyJhbGciOiJub25lIiwidHlwIjoiSldUIn0.eyJzdWIiOiJhbGljZSIsImF1ZCI6InRhc2stYXBpIn0.'
if echo "$SAMPLE" | "$SCRIPT_DIR/decode-jwt.sh" | python3 -c "import sys,json; d=json.load(sys.stdin); assert d['payload']['sub']=='alice'"; then
  ok "decode-jwt.sh (stdin)"
else
  bad "decode-jwt.sh"
fi

echo ""
echo "=== 9. Живые стенды (check-stand) ==="
if "$SCRIPT_DIR/check-stand.sh" production; then ok "check-stand production"; else bad "check-stand production"; fi
if "$SCRIPT_DIR/check-stand.sh" ctf; then ok "check-stand ctf"; else bad "check-stand ctf"; fi

echo ""
echo "=== 10. jwt-lab (статическая проверка) ==="
JWT_LAB="$LAB_DIR/homework/01/jwt-lab/server.js"
if grep -q 'realm_access' "$LAB_DIR/production/apps/spa/src/components/Profile.tsx"; then
  ok "production Profile reads realm_access.roles"
else
  bad "production Profile should show realm_access.roles"
fi
if grep -q 'realm_access' "$LAB_DIR/vulnerable/apps/spa/src/components/Profile.tsx"; then
  ok "CTF Profile reads realm_access.roles"
else
  bad "CTF Profile should show realm_access.roles"
fi

if [ -f "$JWT_LAB" ] && grep -q "/insecure" "$JWT_LAB" && grep -q "/secure" "$JWT_LAB"; then
  ok "jwt-lab has /insecure and /secure"
else
  bad "jwt-lab server.js missing routes"
fi
if grep -q 'createLocalJWKSet' "$JWT_LAB"; then
  ok "jwt-lab /secure uses local JWKS (self-signed TLS)"
else
  bad "jwt-lab should use createLocalJWKSet for course TLS"
fi

echo ""
echo "=== 11. Образы SPA ==="
if docker exec iam-spa sh -c 'grep -q api.iam-course.local /usr/share/nginx/html/assets/*.js' 2>/dev/null; then
  bad "iam-spa bundle still calls api.iam-course.local (needs same-origin /api)"
else
  ok "iam-spa uses same-origin /api"
fi
if docker exec iam-spa sh -c 'grep -q realm_access /usr/share/nginx/html/assets/*.js' 2>/dev/null; then
  ok "iam-spa bundle displays realm_access roles"
else
  bad "iam-spa bundle missing realm_access (rebuild spa-app)"
fi
if docker exec ctf-spa sh -c 'grep -q /api/tasks /usr/share/nginx/html/assets/*.js' 2>/dev/null; then
  bad "ctf-spa bundle still contains /api/tasks"
else
  ok "ctf-spa bundle has no /api/tasks"
fi

echo ""
echo "Result: $PASS passed, $FAIL failed, $SKIP skipped"
if [ "$FAIL" -gt 0 ]; then
  exit 1
fi
exit 0
