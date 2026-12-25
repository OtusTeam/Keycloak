# Занятие 1. Модель угроз IAM, OAuth 2.0 и OpenID Connect

| | |
|---|---|
| Неделя | 1 |
| Длительность | 1,5 часа (2 академических часа) |
| Стенд | на паре не обязателен; **сегодня готовят машину** |
| ДЗ | нет (ДЗ 1 выдаётся на занятии 2) |
| Развёртывание | [`../../stands.md`](../../stands.md) |

## Цели

Выбрать grant type под задачу, отличить OAuth 2.0 от OIDC и назвать, где живут identity-данные. К занятию 2 машина должна уметь поднять production-стенд.

## Подготовка и развёртывание

### 1. Docker

```bash
docker --version
docker compose version
docker info
```

Нет Docker — поставьте: [Linux](https://docs.docker.com/engine/install/) / [macOS](https://docs.docker.com/desktop/install/mac-install/) / [Windows + WSL2](https://docs.docker.com/desktop/install/windows-install/).  
Linux: `sudo usermod -aG docker $USER` и новый логин.

### 2. Один раз на машине

```bash
cd lab
chmod +x scripts/*.sh lessons/*/start.sh homework/*/start.sh
./scripts/setup-machine.sh
```

Или из папки занятия (то же самое):

```bash
cd lab/lessons/01
./start.sh
```

Скрипт проверит Docker, создаст `production/.env`, сертификаты и подскажет строки для hosts.

Откройте `lab/production/.env` и смените `KEYCLOAK_ADMIN_PASSWORD`, `POSTGRES_PASSWORD`.

### 3. Hosts (браузер)

**Linux / macOS**

```bash
echo '127.0.0.1 auth.iam-course.local app.iam-course.local api.iam-course.local' | sudo tee -a /etc/hosts
```

**Windows:** `C:\Windows\System32\drivers\etc\hosts` от администратора — те же три имени на `127.0.0.1`.

### 4. Проверить, что стенд вообще встаёт (дома или если осталось время)

```bash
cd lab
./scripts/start-all.sh production
```

Ждите 2–4 минуты. Успех:

- `check-stand.sh` в конце старта почти без FAIL (hosts могут быть SKIP);
- https://auth.iam-course.local/admin — логин `admin` / пароль из `.env`;
- https://app.iam-course.local — предупреждение сертификата, «продолжить».

Подробности, CTF, поломки: [`../../stands.md`](../../stands.md).

На **этой** паре контейнеры можно не держать — теория ниже. На занятии 2 стенд обязателен: `cd lab/lessons/02 && ./start.sh`.

## Практика

1. Нарисуйте карту: браузер (cookie / memory / localStorage), сервер (сессии, логи), хранилище (БД, LDAP). Отметьте, что украдут при XSS и при утечке логов.
2. Для трёх сценариев выберите grant type:
   - SPA в браузере;
   - Task API вызывает Notification Service;
   - обновление просроченного access token.
3. Запишите, почему **не** используете Resource Owner Password Grant и Implicit Flow.
4. Откройте [спецификацию OIDC Discovery](https://openid.net/specs/openid-connect-discovery-1_0.html) и выпишите, зачем нужен `.well-known/openid-configuration` (на занятии 2 увидите его на стенде).

## Артефакт

- таблица «сценарий → grant type»;
- конспект: OAuth vs OIDC, зачем state и PKCE;
- машина готова: Docker, `.env`, сертификаты, hosts.

## Дальше

Занятие 2: ручной flow на production. Если сегодня стенд не поднимали — дома пройдите §4 и [`../../stands.md`](../../stands.md).
