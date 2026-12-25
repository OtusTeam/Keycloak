#!/bin/bash
# Import ctf-realm into the vulnerable Keycloak and mark the master realm
# so the default-admin task has a visible flag.
set -euo pipefail

KEYCLOAK_URL="${KEYCLOAK_URL:-http://localhost:8080}"
ADMIN_USER="${KEYCLOAK_ADMIN:-admin}"
ADMIN_PASSWORD="${KEYCLOAK_ADMIN_PASSWORD:-admin}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REALM_FILE="${REALM_FILE:-$SCRIPT_DIR/../vulnerable/keycloak/import/ctf-realm.json}"

if [ ! -f "$REALM_FILE" ]; then
  echo "Realm file not found: $REALM_FILE" >&2
  exit 1
fi

echo "[INFO] Waiting for Keycloak at $KEYCLOAK_URL ..."
for i in $(seq 1 60); do
  if curl -sf "$KEYCLOAK_URL/realms/master/.well-known/openid-configuration" >/dev/null; then
    break
  fi
  if [ "$i" -eq 60 ]; then
    echo "[ERROR] Keycloak is not ready" >&2
    exit 1
  fi
  sleep 3
done

token() {
  curl -sf -X POST "$KEYCLOAK_URL/realms/master/protocol/openid-connect/token" \
    -d "client_id=admin-cli" \
    -d "username=$ADMIN_USER" \
    -d "password=$ADMIN_PASSWORD" \
    -d "grant_type=password" | python3 -c "import sys,json; print(json.load(sys.stdin)['access_token'])"
}

TOKEN="$(token)"

if curl -sf -H "Authorization: Bearer $TOKEN" "$KEYCLOAK_URL/admin/realms/ctf-realm" >/dev/null; then
  echo "[INFO] Realm ctf-realm already exists"
else
  echo "[INFO] Importing ctf-realm"
  curl -sf -X POST "$KEYCLOAK_URL/admin/realms" \
    -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/json" \
    --data-binary @"$REALM_FILE" >/dev/null
  echo "[INFO] Realm imported"
fi

TOKEN="$(token)"
python3 - "$KEYCLOAK_URL" "$TOKEN" <<'PY'
import json, sys, urllib.error, urllib.request

base, token = sys.argv[1], sys.argv[2]
FLAG = "CTF{admin_admin_everywhere}"
headers = {
    "Authorization": f"Bearer {token}",
    "Content-Type": "application/json",
}

def call(method, path, payload=None):
    data = None if payload is None else json.dumps(payload).encode()
    req = urllib.request.Request(f"{base}{path}", data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req) as resp:
            raw = resp.read()
            return resp.status, raw
    except urllib.error.HTTPError as err:
        return err.code, err.read()

status, _ = call("PUT", "/admin/realms/master", {
    "realm": "master",
    "displayName": FLAG,
})
if status not in (204, 200):
    print(f"[WARN] Could not set master displayName (HTTP {status})")

status, body = call("GET", "/admin/realms/master/clients?clientId=ctf-flag")
clients = json.loads(body.decode() or "[]") if body else []
if not clients:
    status, body = call("POST", "/admin/realms/master/clients", {
        "clientId": "ctf-flag",
        "name": FLAG,
        "description": FLAG,
        "enabled": False,
        "publicClient": True,
        "protocol": "openid-connect",
    })
    if status not in (201, 204, 200, 409):
        print(f"[WARN] Could not create ctf-flag client (HTTP {status}): {body.decode()}")
        sys.exit(1)
print("[INFO] Master realm flag is available via displayName and client ctf-flag")

status, body = call("GET", "/admin/realms/ctf-realm/clients?clientId=spa-vulnerable")
clients = json.loads(body.decode() or "[]") if body else []
if clients:
    cid = clients[0]["id"]
    status, body = call("GET", f"/admin/realms/ctf-realm/clients/{cid}")
    client = json.loads(body.decode()) if status == 200 and body else clients[0]
    attrs = dict(client.get("attributes") or {})
    if attrs.get("pkce.code.challenge.method") != "S256":
        attrs["pkce.code.challenge.method"] = "S256"
        client["attributes"] = attrs
        status, body = call("PUT", f"/admin/realms/ctf-realm/clients/{cid}", client)
        if status not in (204, 200):
            print(f"[WARN] Could not set spa-vulnerable PKCE S256 (HTTP {status}): {body.decode()}")
        else:
            print("[INFO] spa-vulnerable PKCE method set to S256")
    else:
        print("[INFO] spa-vulnerable PKCE method is S256")
PY
