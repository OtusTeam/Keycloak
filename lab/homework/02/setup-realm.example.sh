#!/bin/bash
# Заготовка ДЗ 2: realm, публичный client, роли, пользователи через Admin REST API.
# Запуск:
#   KEYCLOAK_URL=https://auth.iam-course.local KC_ADMIN=admin KC_ADMIN_PASSWORD=... ./setup-realm.example.sh
set -euo pipefail

KEYCLOAK_URL="${KEYCLOAK_URL:-https://auth.iam-course.local}"
KC_ADMIN="${KC_ADMIN:-admin}"
KC_ADMIN_PASSWORD="${KC_ADMIN_PASSWORD:?задайте пароль админа master}"
REALM="${REALM:-homework-2}"
CURL=(curl -sk)

echo "[setup] token master…"
TOKEN="$("${CURL[@]}" -X POST \
  "${KEYCLOAK_URL}/realms/master/protocol/openid-connect/token" \
  -d client_id=admin-cli \
  -d username="${KC_ADMIN}" \
  -d password="${KC_ADMIN_PASSWORD}" \
  -d grant_type=password | python3 -c "import sys,json; print(json.load(sys.stdin)['access_token'])")"

auth=(-H "Authorization: Bearer ${TOKEN}" -H "Content-Type: application/json")

kc() {
  "${CURL[@]}" "$@"
}

exists="$(kc -o /dev/null -w '%{http_code}' \
  "${KEYCLOAK_URL}/admin/realms/${REALM}" \
  -H "Authorization: Bearer ${TOKEN}")"

if [ "$exists" != "200" ]; then
  echo "[setup] create realm ${REALM}"
  kc -X POST "${KEYCLOAK_URL}/admin/realms" "${auth[@]}" \
    -d "{\"realm\":\"${REALM}\",\"enabled\":true,\"sslRequired\":\"external\"}"
else
  echo "[setup] realm ${REALM} already exists"
fi

ensure_role() {
  local name="$1"
  local code
  code="$(kc -o /dev/null -w '%{http_code}' \
    "${KEYCLOAK_URL}/admin/realms/${REALM}/roles/${name}" \
    -H "Authorization: Bearer ${TOKEN}")"
  if [ "$code" = "200" ]; then
    echo "[setup] role ${name} ok"
    return
  fi
  echo "[setup] create role ${name}"
  kc -X POST "${KEYCLOAK_URL}/admin/realms/${REALM}/roles" "${auth[@]}" \
    -d "{\"name\":\"${name}\"}"
}

ensure_role employee
ensure_role hr_manager
ensure_role hr_viewer
ensure_role project_manager
ensure_role project_executor
ensure_role portal_admin

CLIENTS_JSON="$(kc "${KEYCLOAK_URL}/admin/realms/${REALM}/clients?clientId=spa-app" \
  -H "Authorization: Bearer ${TOKEN}")"
CLIENT_LEN="$(python3 -c "import sys,json; print(len(json.load(sys.stdin)))" <<<"$CLIENTS_JSON")"
if [ "$CLIENT_LEN" = "0" ]; then
  echo "[setup] create public client spa-app"
  kc -X POST "${KEYCLOAK_URL}/admin/realms/${REALM}/clients" "${auth[@]}" \
    -d '{"clientId":"spa-app","publicClient":true,"standardFlowEnabled":true,"implicitFlowEnabled":false,"directAccessGrantsEnabled":false,"redirectUris":["http://localhost:8180/*"],"webOrigins":["+"],"attributes":{"pkce.code.challenge.method":"S256"}}'
else
  echo "[setup] client spa-app ok"
fi

ensure_user() {
  local username="$1"
  shift
  local found
  found="$(kc "${KEYCLOAK_URL}/admin/realms/${REALM}/users?username=${username}&exact=true" \
    -H "Authorization: Bearer ${TOKEN}")"
  local n
  n="$(python3 -c "import sys,json; print(len(json.load(sys.stdin)))" <<<"$found")"
  if [ "$n" = "0" ]; then
    echo "[setup] create user ${username}"
    kc -X POST "${KEYCLOAK_URL}/admin/realms/${REALM}/users" "${auth[@]}" \
      -d "{\"username\":\"${username}\",\"enabled\":true,\"email\":\"${username}@homework.local\",\"credentials\":[{\"type\":\"password\",\"value\":\"ChangeMe-Homework2!\",\"temporary\":false}]}"
    found="$(kc "${KEYCLOAK_URL}/admin/realms/${REALM}/users?username=${username}&exact=true" \
      -H "Authorization: Bearer ${TOKEN}")"
  else
    echo "[setup] user ${username} ok"
  fi
  local uid
  uid="$(python3 -c "import sys,json; print(json.load(sys.stdin)[0]['id'])" <<<"$found")"
  for role in "$@"; do
    local role_json
    role_json="$(kc "${KEYCLOAK_URL}/admin/realms/${REALM}/roles/${role}" \
      -H "Authorization: Bearer ${TOKEN}")"
    kc -X POST "${KEYCLOAK_URL}/admin/realms/${REALM}/users/${uid}/role-mappings/realm" "${auth[@]}" \
      -d "[${role_json}]"
  done
}

ensure_user alice portal_admin employee
ensure_user bob hr_manager employee
ensure_user carol hr_viewer employee
ensure_user dave project_manager employee
ensure_user eve project_executor employee

echo "[setup] готово. Пароль пользователей по умолчанию: ChangeMe-Homework2!"
echo "[setup] допишите: confidential clients, audience mapper, группы — см. README ДЗ 2."
