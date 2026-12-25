# Как развернуть стенды

Пошаговая инструкция для студента. Два стенда: **production** (занятия 2–7, 9) и **vulnerable / CTF** (занятие 8). Docker-файлы общие — занятия их не копируют.

| | Production | CTF |
|---|---|---|
| Папка | [`production/`](production/) | [`vulnerable/`](vulnerable/) |
| Старт | `./scripts/start-all.sh production` | `./scripts/start-all.sh vulnerable` |
| Занятия | 2–7, 9 | 8 |
| Hosts | `*.iam-course.local` → 127.0.0.1 | не нужны (localhost) |

Полный гайд преподавателя: [`DEPLOYMENT.md`](DEPLOYMENT.md). Руководство студента: [`STUDENT-GUIDE.md`](STUDENT-GUIDE.md).

---

## 0. Что должно быть на машине

| | Минимум |
|---|---|
| ОС | Linux, macOS, Windows + WSL2 |
| Docker | 24+ и команда `docker compose` (v2) |
| RAM | 4 ГБ свободно (лучше 8) |
| Диск | ~10 ГБ |
| Утилиты | `curl`, `openssl`; удобно `jq` |

```bash
docker --version
docker compose version
docker info          # демон должен ответить, не «Cannot connect»
```

Нет Docker:

- Linux: https://docs.docker.com/engine/install/
- macOS: https://docs.docker.com/desktop/install/mac-install/
- Windows: https://docs.docker.com/desktop/install/windows-install/ (включите WSL2)

Linux: пользователь в группе `docker`, иначе `sudo usermod -aG docker $USER` и перелогин.

---

## 1. Один раз на машине

Из корня репозитория:

```bash
cd lab
chmod +x scripts/*.sh lessons/*/start.sh homework/*/start.sh homework/02/setup-realm.example.sh
./scripts/setup-machine.sh
```

Скрипт: проверит Docker, создаст `production/.env`, сгенерирует TLS, скажет, каких строк нет в `/etc/hosts`.

То же вручную:

```bash
cd lab
./scripts/generate-certs.sh
cp -n production/.env.example production/.env
# откройте production/.env и смените KEYCLOAK_ADMIN_PASSWORD, POSTGRES_PASSWORD
```

**Windows (cmd):** `scripts\generate-certs.bat`, скопируйте `production\.env.example` → `production\.env`.

### Hosts (нужны браузеру)

**Linux / macOS**

```bash
echo '127.0.0.1 auth.iam-course.local app.iam-course.local api.iam-course.local' | sudo tee -a /etc/hosts
```

**Windows** — файл `C:\Windows\System32\drivers\etc\hosts` от администратора:

```
127.0.0.1  auth.iam-course.local
127.0.0.1  app.iam-course.local
127.0.0.1  api.iam-course.local
```

Без этих строк Admin Console и SPA в браузере не откроются. `check-stand.sh` ходит через `curl --resolve` и без hosts проходит.

Сертификат самоподписанный: браузер покажет предупреждение — «Дополнительно → продолжить». Чтобы `curl` без `-k` доверял CA: раздел 8 в [`STUDENT-GUIDE.md`](STUDENT-GUIDE.md). На занятиях достаточно `curl -k`.

---

## 2. Поднять production (занятия 2–7, 9)

Самый простой путь — скрипт занятия:

```bash
cd lab/lessons/02    # или 03…07, 09
./start.sh
```

Он вызывает `scripts/start-all.sh production`: сертификаты при необходимости, `docker compose up -d --build`, ожидание Keycloak/Nginx, `check-stand.sh`.

Вручную из `lab/`:

```bash
./scripts/start-all.sh production
```

Первый запуск: сборка образов и импорт realm, **2–4 минуты**. Keycloak healthy — до ~90 секунд.

### Как понять, что живой

```bash
./scripts/check-stand.sh production
curl -k https://auth.iam-course.local/health
# текст OK — это Nginx, не Keycloak
curl -k https://auth.iam-course.local/realms/iam-course/.well-known/openid-configuration | jq .issuer
```

| Сервис | URL |
|---|---|
| Keycloak Admin | https://auth.iam-course.local/admin |
| Account | https://auth.iam-course.local/realms/iam-course/account |
| Разбор JWT | `./scripts/decode-jwt.sh "$ACCESS"` |
| SPA | https://app.iam-course.local |
| Task API | https://api.iam-course.local |
| Grafana | http://localhost:3000 |

Admin master: логин `admin`, пароль из `production/.env` (`KEYCLOAK_ADMIN_PASSWORD`).

Пользователи realm `iam-course`, пароль `CoursePassword2026!`:

| Логин | Роли |
|---|---|
| alice | portal_admin, employee |
| bob | hr_manager, employee |
| carol | project_manager, employee |
| dave, eve | employee |

Остановка: `./scripts/stop-all.sh production`  
Полный сброс томов: `./scripts/reset-all.sh production`

Полная проверка материалов и живых стендов (после того как оба стенда подняты):

```bash
./scripts/deep-test.sh
```

`start-all.sh production` сам вызывает `sync-production-realm.sh`: снимает случайный `CONFIGURE_TOTP` с alice и добавляет scopes `profile`/`email`, если realm импортировали со старого JSON. Keycloak 26 не даёт заменить default role через Admin API: у alice…eve остаётся импортированная `default-roles-iam-course`, а новым пользователям Keycloak может выдать `default-roles-iam-course-1`. Sync вешает роли Account Console на обе.

---

## 3. Поднять CTF (занятие 8, ДЗ 4)

Production на время CTF лучше остановить (скрипт занятия 8 так и делает):

```bash
cd lab/lessons/08
./start.sh
```

Или: `./scripts/start-all.sh vulnerable` — ждёт Keycloak и импортирует `ctf-realm`. Повторно: `./scripts/import-ctf-realm.sh`.

Hosts `*.iam-course.local` здесь не нужны.

| Сервис | URL |
|---|---|
| Keycloak Admin | http://localhost:8080/admin (`admin` / `admin`) |
| SPA | http://localhost:3001 |
| Task API | http://localhost:3002 |
| Notification | http://localhost:3003 |
| Redirect catcher | http://localhost:3001/steal-code.html |

Пользователи `ctf-realm`: `alice` / `bob` / `charlie` — `password123`.  
Атакуйте **только** этот стенд. Правила: [`CTF-RULES.md`](CTF-RULES.md).

---

## 4. Если не поднимается

| Симптом | Что сделать |
|---|---|
| `Cannot connect to Docker` | Запустите Docker Desktop / `sudo systemctl start docker` |
| permission denied на docker | Группа `docker` + перелогин |
| `bind: address already in use` | Занят 80/443/3000 (production) или 8080/3001–3003 (CTF). `./scripts/stop-all.sh` |
| Nginx Created / не healthy | Keycloak ещё стартует. Подождите или `cd production && docker compose up -d nginx` |
| Браузер «не удаётся получить доступ» | Нет строк в hosts, см. §1 |
| `NET::ERR_CERT` | Self-signed: «продолжить» на **app** и **auth**. Или импорт `production/certs/ca.crt` |
| SPA «Failed to fetch» после логина | Старый образ ходил на `api.` (другой TLS-origin). `./scripts/start-all.sh production` пересоберёт SPA. Или откройте разово https://api.iam-course.local/health |
| Account Console «Something went wrong» | `./scripts/sync-production-realm.sh` — роли `account` и scopes у `account-console` |
| Realm `iam-course` пустой | Первый импорт только в пустую БД. `./scripts/reset-all.sh production` сотрёт данные |
| CTF без ctf-realm | `./scripts/import-ctf-realm.sh` |
| Логин SPA «Invalid scopes: openid profile email» | `./scripts/sync-production-realm.sh` (старый том). Или `./scripts/reset-all.sh production` |
| CTF логин «code challenge method is not matching» | `./scripts/import-ctf-realm.sh` — spa-vulnerable должен требовать PKCE `S256`, как SPA |
| Сборка npm `EAI_AGAIN` | DNS в Docker, см. [`DEPLOYMENT.md`](DEPLOYMENT.md) §1.4 |

Логи:

```bash
cd lab/production    # или lab/vulnerable
docker compose ps
docker compose logs -f keycloak
```

---

## 5. Windows

1. Docker Desktop + WSL2.
2. Репозиторий лучше держать в WSL (`\\wsl$\...`) и запускать `.sh` из bash.
3. Из cmd: `scripts\generate-certs.bat`, `scripts\start-all.bat production`.
4. Hosts — §1. CTF-import из cmd: Git Bash / WSL → `./scripts/import-ctf-realm.sh` (`start-all.bat` попробует вызвать bash сам).
