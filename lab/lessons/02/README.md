# Занятие 2. JWT и ручной Authorization Code Flow

| | |
|---|---|
| Неделя | 1 |
| Длительность | 1,5 часа (2 академических часа) |
| Стенд | production |
| ДЗ | [ДЗ 1](../../homework/01/) |

## Цели

Разобрать JWT, пройти Authorization Code + PKCE вручную, отличить access token от id token.

## Подготовка

Первый раз на машине (Docker, `.env`, сертификаты, hosts): [`../../stands.md`](../../stands.md) или занятие [1](../01/).

```bash
cd lab
./scripts/setup-machine.sh          # если ещё не делали
cd lessons/02 && ./start.sh         # production, 2–4 мин в первый раз
```

Браузер: https://auth.iam-course.local/admin и https://app.iam-course.local — в `/etc/hosts` должны быть `*.iam-course.local`.

## Практика

### 1. Discovery и JWKS

```bash
curl -k https://auth.iam-course.local/realms/iam-course/.well-known/openid-configuration | jq .
curl -k https://auth.iam-course.local/realms/iam-course/protocol/openid-connect/certs | jq '.keys[].alg'
```

Ожидание: `iss` = `https://auth.iam-course.local/realms/iam-course`, алгоритм ключа `RS256`.

### 2. PKCE и /authorize

```bash
CODE_VERIFIER=$(openssl rand -base64 48 | tr -d '=+/' | head -c 64)
CODE_CHALLENGE=$(printf '%s' "$CODE_VERIFIER" | openssl dgst -sha256 -binary | openssl base64 -A | tr '+/' '-_' | tr -d '=')
echo "verifier=$CODE_VERIFIER"
echo "https://auth.iam-course.local/realms/iam-course/protocol/openid-connect/auth?client_id=spa-app&response_type=code&redirect_uri=https://app.iam-course.local/callback&scope=openid%20profile%20email&code_challenge=${CODE_CHALLENGE}&code_challenge_method=S256&state=lab02"
```

Откройте **эту** URL в браузере (войдите как `alice` / `CoursePassword2026!`). Не оставляйте буквально строку `CODE_CHALLENGE`.

Скопируйте `code` из адресной строки после редиректа. Код одноразовый и живёт около минуты.

### 3. Обмен code на токены

```bash
curl -k -X POST \
  https://auth.iam-course.local/realms/iam-course/protocol/openid-connect/token \
  -d grant_type=authorization_code \
  -d code='PASTE_CODE' \
  -d redirect_uri=https://app.iam-course.local/callback \
  -d client_id=spa-app \
  -d code_verifier="$CODE_VERIFIER" | tee tokens.json | jq .
```

Без `code_verifier` запрос должен упасть. Повторите с неверным verifier — убедитесь, что PKCE работает.

### 4. Разбор JWT

```bash
ACCESS=$(jq -r .access_token tokens.json)
ID=$(jq -r .id_token tokens.json)
../../scripts/decode-jwt.sh "$ACCESS"
../../scripts/decode-jwt.sh "$ID"
```

Сравните `aud`, `azp`, `realm_access`. У access token на этом стенде `aud` = `task-api` (mapper), у id token `aud` = `spa-app`. Id token **не** носите на API.

### 5. Защита библиотек

Правильная проверка: явный `algorithms: ['RS256']`, `iss`, `aud`, ключ из JWKS.  
`jwt.decode()` без verify — это не валидация.

## Артефакт

Лог curl (секреты замазать), таблица access vs id token.

## Дома

[`../../homework/01/README.md`](../../homework/01/README.md) — сдать до занятия 3.
