#!/bin/bash
# Align a running production Keycloak with the course realm JSON (idempotent).
# Fixes leftover CONFIGURE_TOTP and missing OIDC profile/email/basic scopes
# on volumes that were imported before the JSON was updated.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(dirname "$SCRIPT_DIR")"
ENV_FILE="$LAB_DIR/production/.env"
REALM_FILE="$LAB_DIR/production/keycloak/realms/iam-course-realm.json"

if [ -f "$ENV_FILE" ]; then
  # shellcheck disable=SC1090
  set -a
  # shellcheck disable=SC1091
  source "$ENV_FILE"
  set +a
fi

ADMIN_USER="${KEYCLOAK_ADMIN:-admin}"
ADMIN_PASSWORD="${KEYCLOAK_ADMIN_PASSWORD:-}"
if [ -z "$ADMIN_PASSWORD" ]; then
  echo "[WARN] KEYCLOAK_ADMIN_PASSWORD empty — skip realm sync" >&2
  exit 0
fi

RESOLVE=(--resolve auth.iam-course.local:443:127.0.0.1)
BASE="https://auth.iam-course.local"

token="$(curl -sk "${RESOLVE[@]}" -X POST "$BASE/realms/master/protocol/openid-connect/token" \
  -d "client_id=admin-cli" \
  -d "username=$ADMIN_USER" \
  -d "password=$ADMIN_PASSWORD" \
  -d "grant_type=password" \
  | python3 -c "import sys,json; print(json.load(sys.stdin).get('access_token',''))" 2>/dev/null || true)"

if [ -z "$token" ]; then
  echo "[WARN] Could not get admin token — skip realm sync" >&2
  exit 0
fi

python3 - "$BASE" "$token" "$REALM_FILE" <<'PY'
import json, subprocess, sys

base, token, realm_file = sys.argv[1], sys.argv[2], sys.argv[3]
resolve = ["--resolve", "auth.iam-course.local:443:127.0.0.1"]

def curl(method, path, data=None):
    cmd = [
        "curl", "-sk", "-w", "\n%{http_code}", *resolve, "-X", method,
        "-H", f"Authorization: Bearer {token}",
        "-H", "Content-Type: application/json",
        f"{base}{path}",
    ]
    if data is not None:
        cmd.extend(["--data-binary", json.dumps(data)])
    out = subprocess.check_output(cmd).decode()
    body, _, code = out.rpartition("\n")
    return int(code.strip() or 0), body

code, body = curl("GET", "/admin/realms/iam-course/users?max=50")
if code != 200:
    print(f"[WARN] users list HTTP {code}")
    sys.exit(0)
users = json.loads(body)
needed = {"alice", "bob", "carol", "dave", "eve"}
for u in users:
    if u.get("username") not in needed:
        continue
    acts = u.get("requiredActions") or []
    if not acts:
        continue
    u["requiredActions"] = []
    c, b = curl("PUT", f"/admin/realms/iam-course/users/{u['id']}", u)
    if c in (204, 200):
        print(f"[INFO] Cleared requiredActions on {u['username']} (was {acts})")
    else:
        print(f"[WARN] Could not clear {u['username']} requiredActions HTTP {c}: {b[:200]}")

realm = json.loads(open(realm_file, encoding="utf-8").read())
want_scopes = {s["name"]: s for s in realm.get("clientScopes") or []}
code, body = curl("GET", "/admin/realms/iam-course/client-scopes")
if code != 200:
    print(f"[WARN] client-scopes HTTP {code}")
    sys.exit(0)
have = {s["name"]: s for s in json.loads(body)}
for name in ("profile", "email", "basic"):
    if name in have:
        continue
    spec = want_scopes.get(name)
    if not spec:
        continue
    payload = {k: v for k, v in spec.items() if k != "id"}
    for m in payload.get("protocolMappers") or []:
        m.pop("id", None)
    c, b = curl("POST", "/admin/realms/iam-course/client-scopes", payload)
    print(f"[INFO] Posted client scope {name} HTTP {c}")

code, body = curl("GET", "/admin/realms/iam-course/client-scopes")
have = {s["name"]: s for s in json.loads(body)}

def ensure_mappers(prefix, wanted):
    c, b = curl("GET", f"{prefix}/protocol-mappers/models")
    if c != 200:
        print(f"[WARN] mappers {prefix} HTTP {c}")
        return
    existing = {m["name"]: m for m in json.loads(b)}
    for spec in wanted or []:
        spec = {k: v for k, v in spec.items() if k != "id"}
        name = spec.get("name")
        if not name:
            continue
        if name in existing:
            cur = existing[name]
            if cur.get("config") != spec.get("config") or cur.get("protocolMapper") != spec.get("protocolMapper"):
                payload = dict(cur)
                payload.update(spec)
                curl("PUT", f"{prefix}/protocol-mappers/models/{cur['id']}", payload)
                print(f"[INFO] Updated mapper {name}")
        else:
            curl("POST", f"{prefix}/protocol-mappers/models", spec)
            print(f"[INFO] Created mapper {name}")

if "roles" in have and "roles" in want_scopes:
    ensure_mappers(
        f"/admin/realms/iam-course/client-scopes/{have['roles']['id']}",
        want_scopes["roles"].get("protocolMappers"),
    )

ATTR_KEYS = (
    "pkce.code.challenge.method",
    "use.refresh.tokens",
    "post.logout.redirect.uris",
    "tls.client.certificate.bound.access.tokens",
    "access.token.lifespan",
    "client_credentials.use_refresh_token",
    "token.endpoint.auth.method",
)

for spec in realm.get("clients") or []:
    cid_name = spec.get("clientId")
    c, b = curl("GET", f"/admin/realms/iam-course/clients?clientId={cid_name}")
    rows = json.loads(b) if c == 200 else []
    if not rows:
        print(f"[WARN] client {cid_name} not found")
        continue
    c, b = curl("GET", f"/admin/realms/iam-course/clients/{rows[0]['id']}")
    if c != 200:
        print(f"[WARN] client {cid_name} GET HTTP {c}")
        continue
    live = json.loads(b)
    changed = False
    attrs = dict(live.get("attributes") or {})
    for key in ATTR_KEYS:
        if key in (spec.get("attributes") or {}) and attrs.get(key) != spec["attributes"][key]:
            attrs[key] = spec["attributes"][key]
            changed = True
    live["attributes"] = attrs
    for field in ("redirectUris", "webOrigins"):
        if spec.get(field) is not None and live.get(field) != spec.get(field):
            live[field] = spec[field]
            changed = True
    if changed:
        c, b = curl("PUT", f"/admin/realms/iam-course/clients/{live['id']}", live)
        print(f"[INFO] Updated client {cid_name} HTTP {c}")
    ensure_mappers(
        f"/admin/realms/iam-course/clients/{live['id']}",
        spec.get("protocolMappers"),
    )
    if cid_name == "spa-app":
        if "basic" in have:
            curl("PUT", f"/admin/realms/iam-course/clients/{live['id']}/default-client-scopes/{have['basic']['id']}")
        for name in ("profile", "email"):
            if name in have:
                curl("PUT", f"/admin/realms/iam-course/clients/{live['id']}/optional-client-scopes/{have[name]['id']}")

code, body = curl("GET", "/admin/realms/iam-course/clients?clientId=account-console")
rows = json.loads(body) if code == 200 else []
if rows:
    ac_id = rows[0]["id"]
    for name in ("roles", "web-origins", "acr", "basic", "profile", "email"):
        if name not in have:
            continue
        sid = have[name]["id"]
        # profile/email must be default: the console header reads name from the token.
        # A scope cannot be both optional and default.
        curl("DELETE", f"/admin/realms/iam-course/clients/{ac_id}/optional-client-scopes/{sid}")
        c, b = curl("PUT", f"/admin/realms/iam-course/clients/{ac_id}/default-client-scopes/{sid}")
        if c not in (204, 200):
            print(f"[WARN] account-console default scope {name} HTTP {c}")
    print("[INFO] account-console default scopes include profile and email")
else:
    print("[WARN] account-console not found")

# New users get whatever Keycloak calls the default role (often *-1).
# The course role also includes realm role employee. Service accounts must
# not keep that composite, or client-credentials tokens look like employees.
code, body = curl("GET", "/admin/realms/iam-course")
live_default = ""
if code == 200:
    live_default = (json.loads(body).get("defaultRole") or {}).get("name") or ""
code, body = curl("GET", "/admin/realms/iam-course/roles/employee")
employee = json.loads(body) if code == 200 else None
if employee:
    targets = ["default-roles-iam-course"]
    if live_default and live_default not in targets:
        targets.append(live_default)
    for rname in targets:
        c, b = curl(
            "POST",
            f"/admin/realms/iam-course/roles/{rname}/composites",
            [{"id": employee["id"], "name": employee["name"]}],
        )
        print(f"[INFO] employee composite on {rname} HTTP {c}")
else:
    print("[WARN] realm role employee not found")

for client_id in ("task-api", "notification-service"):
    c, b = curl("GET", f"/admin/realms/iam-course/clients?clientId={client_id}")
    rows = json.loads(b) if c == 200 else []
    if not rows:
        print(f"[WARN] client {client_id} not found for service-account roles")
        continue
    c, b = curl("GET", f"/admin/realms/iam-course/clients/{rows[0]['id']}/service-account-user")
    if c != 200:
        print(f"[WARN] service account for {client_id} HTTP {c}")
        continue
    sa_id = json.loads(b)["id"]
    c, b = curl("GET", f"/admin/realms/iam-course/users/{sa_id}/role-mappings/realm")
    mapped = json.loads(b) if c == 200 else []
    drop = [r for r in mapped if str(r.get("name") or "").startswith("default-roles-")]
    if not drop:
        print(f"[INFO] {client_id} service account has no default-roles-* mapping")
        continue
    c, b = curl("DELETE", f"/admin/realms/iam-course/users/{sa_id}/role-mappings/realm", drop)
    print(f"[INFO] removed default realm roles from {client_id} service account HTTP {c}")

print("[INFO] Production realm sync done")
PY

# Account Console needs account client roles on the role Keycloak actually
# assigns to new users. Import often leaves that as default-roles-iam-course-1
# while alice…eve stay on the imported default-roles-iam-course. PUT realm
# does not switch defaultRole in Keycloak 26, so attach the roles to both.
attach_account_roles() {
  local rname="$1"
  docker exec iam-keycloak /opt/keycloak/bin/kcadm.sh add-roles \
    -r iam-course \
    --rname "$rname" \
    --cclientid account \
    --rolename manage-account \
    --rolename view-profile \
    --rolename manage-account-links >/dev/null 2>&1
}

if docker exec iam-keycloak /opt/keycloak/bin/kcadm.sh config credentials \
    --server http://127.0.0.1:8080 \
    --realm master \
    --user "$ADMIN_USER" \
    --password "$ADMIN_PASSWORD" >/dev/null 2>&1; then
  attach_account_roles default-roles-iam-course \
    && echo "[INFO] default-roles-iam-course includes account console roles" \
    || echo "[WARN] Could not attach account client roles to default-roles-iam-course" >&2
  # kcadm --fields defaultRole returns {} on Keycloak 26; read the name over Admin REST.
  live_default="$(curl -sk "${RESOLVE[@]}" -H "Authorization: Bearer $(
      curl -sk "${RESOLVE[@]}" -X POST "$BASE/realms/master/protocol/openid-connect/token" \
        -d "client_id=admin-cli" -d "username=$ADMIN_USER" -d "password=$ADMIN_PASSWORD" \
        -d "grant_type=password" \
        | python3 -c "import sys,json; print(json.load(sys.stdin).get('access_token',''))"
    )" "$BASE/admin/realms/iam-course" \
    | python3 -c "import sys,json; print((json.load(sys.stdin).get('defaultRole') or {}).get('name',''))" 2>/dev/null || true)"
  if [ -n "$live_default" ] && [ "$live_default" != "default-roles-iam-course" ]; then
    attach_account_roles "$live_default" \
      && echo "[INFO] live default role $live_default includes account console roles" \
      || echo "[WARN] Could not attach account client roles to $live_default" >&2
  fi
else
  echo "[WARN] Could not log in to kcadm for default-role composites" >&2
fi
