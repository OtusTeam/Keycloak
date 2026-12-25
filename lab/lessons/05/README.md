# Занятие 5. Интеграция SPA, Task API и Client Credentials

| | |
|---|---|
| Неделя | 3 |
| Длительность | 1,5 часа (2 академических часа) |
| Стенд | production |
| ДЗ | нет (ДЗ 3 на занятии 6) |

## Цели

Пройти user-flow SPA→API и service-flow Task API→Notification. Понять public vs confidential client.

## Подготовка

Стенд ещё не ставили — [`../../stands.md`](../../stands.md).

```bash
cd lab/lessons/05
./start.sh
```

## Практика

### 1. User flow

1. Откройте https://app.iam-course.local
2. Login как `alice` — редирект на Keycloak, PKCE, возврат на `/callback`
3. Должны появиться имя и список задач
4. DevTools → Application: токен в **sessionStorage**, не в localStorage
5. На карточке задачи нажмите **Notify** (или curl ниже)
6. Logout

Исходники: `lab/production/apps/spa/src/auth.ts` (`oidc-client-ts`, S256).

### 2. API без токена и с токеном

```bash
curl -k -i https://api.iam-course.local/health
curl -k -i https://api.iam-course.local/tasks
# 401
```

После логина в SPA скопируйте access token и повторите `GET /tasks`.  
Код проверки: `lab/production/apps/task-api/server.js` — JWKS, `iss`, `aud: task-api`, только RS256.

### 3. Service token

```bash
CC=$(curl -sk -X POST \
  https://auth.iam-course.local/realms/iam-course/protocol/openid-connect/token \
  -d grant_type=client_credentials \
  -d client_id=task-api \
  -d client_secret=task-api-secret-change-me | jq -r .access_token)
../../scripts/decode-jwt.sh "$CC"
```

В service-токене нет `preferred_username`. `aud` = `task-api`. Notification Service принимает только `aud` = `notification-service` — другой client.

### 4. Notify

Из SPA кнопка Notify или curl с **user**-токеном (не CC):

```bash
curl -k -X POST https://api.iam-course.local/tasks/1/notify \
  -H "Authorization: Bearer $ACCESS" \
  -H "Content-Type: application/json" \
  -d '{"message":"lab05"}'
```

Task API сам берёт токен клиента `notification-service` и ходит во внутреннюю сеть. Notification с хоста не слушает порт.

## Артефакт

Скриншот SPA после логина, два разобранных токена (user vs service), коды 401/200/403.
