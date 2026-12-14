# ДЗ 1. Ручной OAuth 2.0 / OIDC и аудит токенов

| | |
|---|---|
| После занятия | [2](../../lessons/02/) |
| Срок | конец недели 1 |
| Стенд курса | можно смотреть `lab/production`, **сдаёте свой** realm |
| Заготовка | [`jwt-lab/`](jwt-lab/) |
| Оценка | «Принято» или «Возвращено на доработку». Баллы не ставятся |

## Цель

В этом ДЗ вам нужно на своём Keycloak пройти Authorization Code + PKCE вручную, разобрать access, refresh и id token и показать на заготовке `jwt-lab`, чем опасен `alg: none`.

Вы научитесь отличать нормальный вход от обмена без `code_verifier` и отличать токен, который API имеет право принять, от токена, который только выглядит как JWT.

## Что понадобится

- Занятие 2 и команды PKCE из [`../../lessons/02/README.md`](../../lessons/02/README.md).
- Свой Keycloak. Общий realm `iam-course` — образец, не файл сдачи.
- Порт **8080** на учебной машине занимает CTF. Свой `start-dev` поднимайте на **8180**.
- [`jwt-lab/README.md`](jwt-lab/README.md).

Общий стенд, если нужен как образец: [`../../stands.md`](../../stands.md).

```bash
cd lab && ./scripts/setup-machine.sh
./scripts/start-all.sh production
```

## Инструкция

### Шаг 1. Поднять свой realm

1. Запустите Keycloak так, чтобы issuer был `http://localhost:8180`. Для Docker: хост-порт `8180`, внутри контейнера `8080`, команда `start-dev`. Для этого ДЗ `start-dev` допустим.
2. В Admin Console создайте realm `homework-1`.
3. Создайте публичный client `spa-app`:
   - Client authentication: выключена;
   - Standard flow: включён;
   - Implicit и Direct access grants: выключены;
   - Valid redirect URIs: `http://localhost:8180/*`;
   - Web origins: `+`;
   - PKCE Code Challenge Method: `S256`.
4. Создайте своего пользователя и задайте ему пароль. Пароль курса не используйте.

В `part1/flow.md` запишите URL Admin Console, имя realm и client id.

### Шаг 2. Пройти flow без OIDC-библиотеки

Библиотеку не подключайте. Браузер и `curl`. Сохраните команды и ответы в `part1/flow.md`. В ответах замажьте `code`, `access_token`, `refresh_token`, `id_token` и пароль. Claims после локальной раскодировки payload оставьте.

1. `code_verifier`: 43–128 символов из `[A-Za-z0-9-._~]`.
2. `code_challenge = BASE64URL(SHA256(code_verifier))` без padding `=`.
3. Откройте в браузере:

```text
GET /realms/homework-1/protocol/openid-connect/auth
  ?response_type=code
  &client_id=spa-app
  &redirect_uri=http://localhost:8180/callback
  &scope=openid profile email
  &code_challenge=...
  &code_challenge_method=S256
  &state=<случайная строка>
```

4. Войдите своим пользователем. Со страницы redirect скопируйте `code`. Сверьте, что вернулся ваш `state`.
5. Обменяйте code:

```text
POST .../protocol/openid-connect/token
  grant_type=authorization_code
  code=...
  redirect_uri=http://localhost:8180/callback
  client_id=spa-app
  code_verifier=...
```

`redirect_uri` должен совпасть с тем, что был на шаге 3.
6. Повторите обмен **без** `code_verifier` и ещё раз с **чужим** verifier. Оба раза сервер отказывает. В отчёт вставьте код ответа и `error`, не токен.
7. Положите в `part1/screenshots/` три кадра: страница redirect (code замазан), успешный обмен (токены замазаны), отказ без verifier.

### Шаг 3. Разобрать три токена

Файл `part2/tokens.md`. На каждый вопрос — несколько предложений, не «да/нет».

**Access token**

- Какие claims в payload.
- Совпадает ли `iss` с URL вашего realm.
- Кто в `aud` и `azp`: client SPA или API.
- TTL: `exp − iat` в секундах.
- `POST .../token/introspect` — поле `active`. Для introspection нужен confidential client: создайте временный `audit-cli` с client authentication и service account, секрет в git не кладите. Ответ без токена сохраните в `part2/introspection.json`.
- Зачем opaque access token вместо JWT: один плюс и один минус.

**Refresh token**

- `grant_type=refresh_token` выдаёт новый access token.
- Проверьте экспериментом, жив ли старый refresh после обмена. Опишите, что увидели.
- Зачем rotation и reuse detection. Включать rotation на realm не обязательно.

**ID token**

- Чем payload отличается от access token.
- Три причины не отправлять id token на API.

### Шаг 4. `alg: none` только на своём jwt-lab

Маршруты заготовки:

- `GET /insecure` — декодирует payload **без** проверки подписи;
- `GET /secure` — JWKS, только `RS256`, `iss` и `aud`.

1. Запуск — в [`jwt-lab/README.md`](jwt-lab/README.md). Для своего realm: `ISSUER=http://localhost:8180/realms/homework-1` и `AUDIENCE` как в `aud` **access** token.
2. Соберите JWT с `"alg":"none"` и чужим `sub`. Отправьте на `/insecure` — запрос проходит.
3. Тот же токен на `/secure` — отказ.
4. Настоящий RS256 **access** token на `/secure` — успех.
5. Тот же **id token** на `/secure` — 401, потому что `aud` другой. Это ожидаемо.
6. В `part3/fix.md` разберите `server.js`: где задан `algorithms` и почему нельзя брать алгоритм из заголовка токена. Маршрут `/secure` не ослабляйте.

Коды ответов и замазанные заголовки токенов — в `part3/exploit.md`. Это журнал только своего jwt-lab.

Не направляйте эти запросы на стенд курса и на чужие сервисы.

## Форма сдачи

Ссылка на Git-репозиторий или на каталог `homework-1` в общем репозитории. Перед отправкой проверьте, что преподаватель может открыть ссылку и прочитать файлы.

```
homework-1/
├── part1/flow.md
├── part1/screenshots/
├── part2/tokens.md
├── part2/introspection.json
├── part3/exploit.md          # только свой jwt-lab
├── part3/fix.md
├── jwt-lab/                  # рабочий /secure, без ваших секретов
└── README.md                 # как поднять realm и jwt-lab; что узнали
```

В репозитории нет паролей, client secret, живых токенов и `.env` с секретами. В README — команда запуска jwt-lab с вашими `ISSUER` и `AUDIENCE`.

## Критерии оценки

Статус **«Принято»**, если выполнены все пункты:

1. В `part1/flow.md` есть успешный обмен code на токены и два отказа: без `code_verifier` и с чужим verifier. `redirect_uri` в обоих запросах один и тот же.
2. `part2/tokens.md` закрывает чек-лист access, refresh и id token. Ответы не односложные. Introspection показывает `active` без самого токена в файле.
3. `/insecure` принимает токен с `alg: none`, `/secure` его отвергает. Настоящий RS256 access token на `/secure` принимается, id token — нет.
4. `part3/fix.md` указывает место allow-list алгоритма в `server.js`. `/secure` не переведён на проверку «без подписи».
5. В git нет паролей и живых токенов.

Если хотя бы один пункт не выполнен, статус **«Возвращено на доработку»**. В комментарии будет номер пункта.

## Примечания для преподавателя

Смотреть факты, не красоту отчёта.

- Отказ PKCE: HTTP 400 и `invalid_grant` (или эквивалентный `error` Keycloak), не 200 с токеном.
- `/insecure` на `alg: none` — 200. `/secure` на тот же токен — 401. Access RS256 с верным `aud` — 200. ID token — 401.
- Студент не обязан включать refresh rotation. Достаточно эксперимента «старый refresh ещё принимается или уже нет» и объяснения, зачем rotation.
- Чужой стенд и `iam-course` в журнале части 3 — повод вернуть работу.
- Правильный разбор `/secure`: `algorithms` задан в коде (`RS256`), алгоритм из заголовка JWT не выбирает ключ.
