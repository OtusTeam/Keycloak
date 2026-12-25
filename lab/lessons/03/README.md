# Занятие 3. Production-стенд: Keycloak, TLS, PostgreSQL, Admin API

| | |
|---|---|
| Неделя | 2 |
| Длительность | 1,5 часа (2 академических часа) |
| Стенд | production |
| ДЗ | нет (ДЗ 2 на занятии 4) |

## Цели

Поднять стенд, понять изоляцию сетей, создать объект через Admin REST API.

## Подготовка

Стенд ещё не ставили — [`../../stands.md`](../../stands.md) (один раз `../../scripts/setup-machine.sh`).

```bash
cd lab/lessons/03
./start.sh
```

Если контейнеры уже есть — `docker compose -f ../../production/docker-compose.yml ps`.

## Практика

### 1. Что запущено

```bash
cd ../../production
docker compose ps
docker compose logs keycloak --tail 30
```

Проверьте:

```bash
curl -k https://auth.iam-course.local/health
# ответ "OK" — это Nginx, не Keycloak. Живой IdP:
curl -k https://auth.iam-course.local/realms/iam-course/.well-known/openid-configuration | jq .issuer
# метрики Keycloak на хост не проброшены (Prometheus ходит на keycloak:9000 внутри сети)
# Порт контейнера Postgres наружу не проброшен.
# Если на машине уже есть свой Postgres, 127.0.0.1:5432 может отвечать — это не стенд.
docker compose port postgres 5432 && echo "ОШИБКА: 5432 опубликован" || echo "5432 наружу не проброшен"
```

Откройте `production/docker-compose.yml`: зачем `iam-backend` с `internal: true`, зачем Nginx на 443.

### 2. Admin Console

https://auth.iam-course.local/admin — realm **master**, логин из `production/.env`.  
Затем realm `iam-course`: clients `spa-app`, `task-api`, `notification-service`.

### 3. Admin REST API

```bash
set -a
source ../../production/.env
set +a
ADMIN_TOKEN=$(curl -sk -X POST \
  https://auth.iam-course.local/realms/master/protocol/openid-connect/token \
  -d client_id=admin-cli \
  -d username="${KEYCLOAK_ADMIN:-admin}" \
  -d password="$KEYCLOAK_ADMIN_PASSWORD" \
  -d grant_type=password | jq -r .access_token)

curl -sk https://auth.iam-course.local/admin/realms/iam-course/clients \
  -H "Authorization: Bearer $ADMIN_TOKEN" | jq '.[].clientId'
```

Создайте тестового пользователя `lab03-user` через `POST /admin/realms/iam-course/users` и удалите его в конце пары.

### 4. Экспорт

В Admin Console: Realm settings → Action → Partial export (или `kc.sh export` из контейнера). Сохраните JSON себе — пригодится в ДЗ 2.

### 5. Сравнение с CTF (только обсуждение)

`lab/vulnerable` крутится в `start-dev`, Admin на `:8080`, `admin:admin`. Это антипаттерн. Не поднимайте CTF на этом занятии.

## Артефакт

Скриншот `docker compose ps` (все healthy), команды Admin API, заметка про сети.
