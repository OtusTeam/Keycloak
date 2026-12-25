# Руководство студента

---

## 1. Добро пожаловать

Добро пожаловать на практический курс по безопасной аутентификации и авторизации (IAM).

В течение 5 недель и 9 занятий (каждое по 1,5 часа = 2 академических часа) вы пройдёте путь от модели угроз IAM до самостоятельно спроектированного, развёрнутого и защищённого решения на базе Keycloak. Курс ориентирован на практику: не менее 60% времени — hands-on работа со стендами, кодом и инструментами.

### Чего ожидать

- Погружение в протоколы OAuth 2.0 и OpenID Connect на уровне HTTP-запросов
- Развёртывание Keycloak в production-режиме с TLS, PostgreSQL и мониторингом
- Интеграция SPA и REST API с IdP, корректная валидация JWT
- Настройка MFA (TOTP) и SSO. Step-up — по желанию
- Мини-CTF: стенд из 7 задач; обязательный отчёт — 4 класса
- Hardening-чеклист и базовая диагностика: события, health, метрики Keycloak

### Итоговые артефакты

К концу курса у вас будет:

1. Работающий Keycloak в Docker Compose с production-конфигурацией
2. Свой контур SPA + Task API + Notification (ДЗ 3)
3. RBAC и TOTP для привилегированных ролей (ДЗ 4). Step-up — бонус
4. Заполненный чек-лист безопасности IAM (58 пунктов)
5. Отчёт CTF по четырём классам: `alg: none`, id token, чужой `aud`, wildcard redirect

---

## 2. Системные требования

### Минимальные требования

| Ресурс | Значение |
|---|---|
| **Docker** | 24.0+ |
| **Docker Compose** | 2.20+ |
| **RAM** | 4 ГБ (рекомендуется 8 ГБ) |
| **CPU** | 2 ядра (рекомендуется 4) |
| **Диск** | 10 ГБ свободного места |
| **Git** | любой актуальной версии |
| **ОС** | Linux, macOS, Windows (WSL2) |

### Проверка версии Docker

```bash
docker --version
# Ожидаемый результат: Docker version 24.0.0 или новее

docker compose version
# Ожидаемый результат: Docker Compose version v2.20.0 или новее
```

### Рекомендуемые инструменты

- Браузер с DevTools (Chrome или Firefox)
- curl или Postman / Insomnia для ручной работы с HTTP-запросами
- jq для обработки JSON в терминале
- Редактор кода (VS Code, WebStorm и т.д.)
- Git-клиент

---

## 3. Быстрый старт

Краткая шпаргалка развёртывания (hosts, старт, поломки): **[stands.md](stands.md)**.  
На занятии 1 то же самое разобрано в [lessons/01](lessons/01/). Один раз на машине: `./scripts/setup-machine.sh`.

### Шаг 1. Клонирование репозитория

```bash
git clone <repo-url> iam-course
cd iam-course/lab
```

### Шаг 2. Установка Docker

Если Docker ещё не установлен, установите его по официальной документации:

- **Linux (Ubuntu/Debian):** https://docs.docker.com/engine/install/ubuntu/
- **macOS:** https://docs.docker.com/desktop/install/mac-install/
- **Windows (WSL2):** https://docs.docker.com/desktop/install/windows-install/

После установки убедитесь, что демон Docker запущен:

```bash
docker info
# Если выводит информацию о Docker — всё готово
```

### Шаг 3. Настройка переменных окружения

```bash
cd production
cp .env.example .env
```

Откройте файл `.env` в редакторе и **обязательно измените** значения паролей:

```ini
KEYCLOAK_ADMIN_PASSWORD=<ваш-надёжный-пароль>
POSTGRES_PASSWORD=<ваш-надёжный-пароль-БД>
GRAFANA_PASSWORD=<ваш-надёжный-пароль-Grafana>
```

> **Важно:** файл `.env` не коммитится в репозиторий (он в `.gitignore`). Коммитится только `.env.example` с заглушками.

### Шаг 4. Генерация сертификатов

Production-стенд использует TLS с self-signed сертификатами. Сгенерируйте их скриптом:

**Linux / macOS:**
```bash
cd ../scripts
chmod +x generate-certs.sh
./generate-certs.sh
```

**Windows (cmd):**
```cmd
cd ..\scripts
generate-certs.bat
```

Сертификаты будут помещены в `lab/production/certs/`.

### Шаг 5. Добавление хостов в /etc/hosts или hosts

Для корректной работы TLS-сертификатов и маршрутизации добавьте записи в файл hosts:

**Linux / macOS:** `/etc/hosts`
**Windows:** `C:\Windows\System32\drivers\etc\hosts` (от имени администратора)

```
127.0.0.1  auth.iam-course.local
127.0.0.1  app.iam-course.local
127.0.0.1  api.iam-course.local
```

### Шаг 6. Запуск production-стенда

Предпочтительный путь (сертификаты, ожидание, проверка):

```bash
cd ..   # lab/
./scripts/start-all.sh production
```

Или вручную:

```bash
cd ../production
docker compose up -d --build
```

Дождитесь запуска всех сервисов (Keycloak может стартовать до 60 секунд):

```bash
# Проверить статус контейнеров
docker compose ps

# Проверить health-статус
docker compose ps --format "table {{.Name}}\t{{.Status}}"
```

Все контейнеры должны быть в статусе `Up` или `healthy`.

> **Примечание:** Nginx может не запуститься сразу — он ждёт, пока Keycloak станет healthy (зависит от healthcheck). Если Nginx остаётся в статусе `Created`, запустите его вручную после того, как Keycloak станет healthy:
> ```bash
> docker compose up -d nginx
> ```

### Шаг 7. Проверка работоспособности

```bash
# Nginx (не Keycloak): ожидается текст OK
curl -k https://auth.iam-course.local/health

# Живой IdP
curl -k https://auth.iam-course.local/realms/iam-course/.well-known/openid-configuration | jq .issuer

# Grafana
curl http://localhost:3000/api/health
# Ожидаемый результат: {"database": "ok", "version": "11.3.0", ...}

# Сводка
../scripts/check-stand.sh production

# Проверка SPA
curl -k https://app.iam-course.local
# Ожидаемый результат: HTML-страница приложения

# Проверка API
curl -k https://api.iam-course.local/health
# Ожидаемый результат: {"status": "ok"}
```

Откройте в браузере:

- **Keycloak Admin Console:** https://auth.iam-course.local/admin
- **Keycloak Account Console:** https://auth.iam-course.local/realms/iam-course/account
- **SPA-приложение:** https://app.iam-course.local
- **Grafana:** http://localhost:3000

> При первом открытии браузер предупредит о недоверенном сертификате. Это нормально для self-signed сертификатов. См. раздел [Установка доверия к сертификатам](#8-установка-доверия-к-сертификатам).

---

## 4. Структура репозитория

```
iam-course/
├── iam-course-program.md          # Программа курса
├── iam-course-homework.md         # Оглавление ДЗ → lab/homework/
├── lab/
│   ├── TEACHER-GUIDE.md           # Руководство для преподавателя
│   ├── STUDENT-GUIDE.md           # Этот файл — руководство для студента
│   ├── stands.md                  # Запуск production и CTF
│   ├── lessons/                   # Занятия 01–09 (инструкция + start.sh)
│   ├── homework/                  # ДЗ 01–05 (отдельные инструкции)
│   ├── production/                # Production-стенд (занятия 2–7, 9)
│   │   ├── docker-compose.yml     # Основная конфигурация Docker Compose
│   │   ├── .env.example           # Шаблон переменных окружения
│   │   ├── nginx/                 # Конфигурация Nginx reverse proxy
│   │   │   └── conf.d/             # Конфиги vhost'ов
│   │   │       ├── keycloak.conf   # Проксирование Keycloak
│   │   │       └── apps.conf       # Проксирование SPA и Task API
│   │   ├── certs/                 # Директория для TLS-сертификатов (.gitignore)
│   │   ├── init/                  # Скрипты инициализации БД
│   │   ├── keycloak/              # Темы и провайдеры Keycloak
│   │   │   └── realms/             # Realm-импорт
│   │   │       └── iam-course-realm.json  # Конфигурация production realm
│   │   ├── prometheus/            # Конфигурация Prometheus и алерты
│   │   ├── grafana/               # Дашборды и источники данных Grafana
│   │   └── apps/                  # Примеры приложений
│   │       ├── spa/               # React SPA
│   │       ├── task-api/          # REST API (Node.js/Express)
│   │       └── notification-service/
│   ├── vulnerable/                # Уязвимый стенд для CTF (занятие 8)
│   │   ├── docker-compose.yml
│   │   ├── keycloak/
│   │   │   └── import/            # Импорт CTF-realm
│   │   └── apps/                  # Уязвимые приложения
│   ├── scripts/                   # Вспомогательные скрипты (4 .sh + 4 .bat)
│   │   ├── generate-certs.sh      # Генерация сертификатов (Linux/macOS)
│   │   ├── generate-certs.bat     # Генерация сертификатов (Windows)
│   │   ├── start-all.sh           # Запуск всех стендов (Linux/macOS)
│   │   ├── start-all.bat          # Запуск всех стендов (Windows)
│   │   ├── stop-all.sh            # Остановка всех стендов (Linux/macOS)
│   │   ├── stop-all.bat           # Остановка всех стендов (Windows)
│   │   ├── reset-all.sh           # Сброс всех стендов (Linux/macOS)
│   │   └── reset-all.bat          # Сброс всех стендов (Windows)
│   └── checklists/                # Чек-листы безопасности
│       ├── iam-security-checklist.md
│       └── ctf-flags.md
```

### Описание директорий

| Директория | Назначение | Когда используется |
|---|---|---|
| `lessons/01`…`09` | Инструкция занятия и `start.sh` | Каждая пара |
| `homework/01`…`05` | Инструкция ДЗ, заготовки | После занятий 2, 4, 6, 8, 9 |
| `production/` | Полноценный стенд с TLS, мониторингом, приложениями | Занятия 2–7, 9 |
| `vulnerable/` | Намеренно уязвимый стенд для практики атак | Занятие 8, ДЗ 4 |
| `scripts/` | Скрипты генерации сертификатов и сброса стендов | Все занятия |
| `checklists/` | Чек-листы безопасности и шаблон сдачи CTF-флагов | Занятия 8–9, ДЗ 4–5 |

---

## 5. URLs стендов

### Production-стенд

| Сервис | URL | Описание |
|---|---|---|
| Keycloak Admin Console | https://auth.iam-course.local/admin | Управление Keycloak (realm, clients, users) |
| Keycloak Account Console | https://auth.iam-course.local/realms/iam-course/account | Личный кабинет пользователя |
| Nginx health | https://auth.iam-course.local/health | Ответ `OK` (это reverse proxy) |
| OIDC discovery | https://auth.iam-course.local/realms/iam-course/.well-known/openid-configuration | Проверка, что realm жив |
| SPA-приложение | https://app.iam-course.local | React SPA с OIDC-интеграцией |
| REST API | https://api.iam-course.local | Task API с JWT-валидацией |
| Grafana | http://localhost:3000 | Дашборды мониторинга |
| Prometheus | Internal only (accessible via Grafana Explore) | Сбор метрик |

### Уязвимый стенд (CTF)

| Сервис | URL | Описание |
|---|---|---|
| Keycloak (dev-режим) | http://localhost:8080 | Keycloak без TLS (для CTF) |
| Keycloak Admin | http://localhost:8080/admin | Admin Console (дефолтные креды) |
| SPA (уязвимое) | http://localhost:3001 | Уязвимое SPA-приложение |
| Task API (уязвимый) | http://localhost:3002 | Уязвимый REST API |
| Notification Service | http://localhost:3003 | Уязвимый сервис уведомлений |

---

## 6. Тестовые учётные записи

### Production-стенд (realm: `iam-course`)

| Пользователь | Пароль | Роли | Назначение |
|---|---|---|---|
| `alice` | `CoursePassword2026!` | `portal_admin`, `employee` | Администратор портала (OTP на ней не включайте — заведите `otp-demo-*`) |
| `bob` | `CoursePassword2026!` | `hr_manager`, `employee` | HR-менеджер |
| `carol` | `CoursePassword2026!` | `project_manager`, `employee` | Менеджер проектов |
| `dave` | `CoursePassword2026!` | `employee` | Сотрудник |
| `eve` | `CoursePassword2026!` | `employee` | Сотрудник |

### Keycloak Admin (master realm)

| Пользователь | Пароль | Описание |
|---|---|---|
| `admin` | из `.env` (`KEYCLOAK_ADMIN_PASSWORD`) | Суперпользователь Keycloak |

### Grafana

| Пользователь | Пароль |
|---|---|
| `admin` | из `.env` (`GRAFANA_PASSWORD`) |

> **Важно:** Пароли пользователей (`alice`, `bob`, и т.д.) задаются при первичной инициализации realm. В реальных заданиях используйте пароли, указанные преподавателем или заданные в скрипте инициализации.

### CTF-стенд (realm: `ctf-realm`)

| Пользователь | Пароль | Роли |
|---|---|---|
| `alice` | `password123` | `admin`, `employee` |
| `bob` | `password123` | `manager`, `employee` |
| `charlie` | `password123` | `employee` |

### Keycloak master admin (CTF)

| Пользователь | Пароль | Описание |
|---|---|---|
| `admin` | `admin` | Дефолтные креды Keycloak (master realm) |

---

## 7. Работа с ДЗ

Тексты заданий — в [`homework/`](homework/). На паре работайте из [`lessons/`](lessons/).

| ДЗ | После занятия | Инструкция |
|---|---|---|
| 1 | 2 | [homework/01](homework/01/) |
| 2 | 4 | [homework/02](homework/02/) |
| 3 | 6 | [homework/03](homework/03/) |
| 4 | 8 | [homework/04](homework/04/) |
| 5 | 9 | [homework/05](homework/05/) |

Сдаёте **свой** репозиторий. Общий `lab/production` — образец, не файл сдачи.

### Формат сдачи

Каждое домашнее задание сдаётся в виде **Git-репозитория** (или подкаталога в общем репозитории) со следующей структурой:

```
homework-N/
├── README.md              # Краткое описание: что сделано, ключевые выводы
├── <заданные-файлы>/      # Файлы из задания
└── screenshots/           # Скриншоты/логи ключевых шагов (если требуется)
```

### Требования к сдаче

1. **Воспроизводимость:** проверяющий должен иметь возможность запустить ваш код одной командой (например, `docker compose up -d`).
2. **Документация:** каждый нетривиальный шаг должен быть описан в README.md или в соответствующих `.md` файлах.
3. **Безопасность:** чувствительные данные (пароли, секреты) не должны быть закоммичены. Используйте `.env.example` с заглушками.
4. **Честность:** если что-то не получилось — честно укажите это и опишите, что было попыткой, а что — blocker.

### Критерии оценки

Баллы не ставятся. У работы два статуса: **«Принято»** и **«Возвращено на доработку»**.

Список пунктов — в инструкции конкретного ДЗ (`## Критерии оценки`). Статус «Принято» ставится, только если выполнены все обязательные пункты. Бонусные части на статус не влияют. Если чего-то нет, работа возвращается с номером пункта.

### Дедлайны

| Блок | ДЗ | Дедлайн |
|---|---|---|
| 1 | ДЗ №1: ручной OAuth/OIDC и jwt-lab | конец недели 1 |
| 2 | ДЗ №2: свой production-подобный стенд и RBAC | конец недели 2 |
| 3 | ДЗ №3: SPA + Task API + Notification, SSO | конец недели 3 |
| 4 | ДЗ №4: TOTP и отчёт по четырём классам CTF | конец недели 4 |
| 5 | Проектная работа (ДЗ №5): защищённый контур | конец недели 5 |

---

## 8. Установка доверия к сертификатам

Production-стенд использует self-signed TLS-сертификаты. Чтобы браузер и системные инструменты доверяли им, необходимо установить корневой сертификат в хранилище доверенных сертификатов ОС.

### Где находится сертификат

После запуска скрипта `generate-certs.sh` (или `generate-certs.bat`) сертификаты находятся в:

```
lab/production/certs/
├── ca.crt          # Корневой CA-сертификат (его нужно добавить в доверенные)
├── ca.key          # Приватный ключ CA (не коммитится)
├── auth.iam-course.local.crt  # Сертификат сервера
└── auth.iam-course.local.key  # Приватный ключ сервера (не коммитится)
```

### Windows

#### Через графический интерфейс

1. Дважды кликните на файл `ca.crt`
2. Нажмите «Установить сертификат...» (Install Certificate)
3. Выберите «Локальный компьютер» (Local Machine)
4. Выберите «Поместить сертификат в следующее хранилище» (Place all certificates in the following store)
5. Нажмите «Обзор...» (Browse) и выберите «Доверенные корневые центры сертификации» (Trusted Root Certification Authorities)
6. Нажмите «Далее» (Next), затем «Готово» (Finish)

#### Через PowerShell (от имени администратора)

```powershell
Import-Certificate -FilePath "C:\path\to\ca.crt" `
  -CertStoreLocation Cert:\LocalMachine\Root
```

### macOS

#### Через Связку ключей (Keychain Access)

1. Откройте приложение «Связка ключей» (Keychain Access)
2. Файл → Импорт элементов (File → Import Items)
3. Выберите файл `ca.crt`
4. Найдите импортированный сертификат, дважды кликните на него
5. Разверните раздел «Доверие» (Trust)
6. Измените «При использовании этого сертификата» на «Всегда доверять» (Always Trust)
7. Закройте окно, введите пароль администратора

#### Через терминал

```bash
sudo security add-trusted-cert -d -r trustRoot \
  -k /Library/Keychains/System.keychain \
  /path/to/ca.crt
```

### Linux

#### Ubuntu / Debian

```bash
sudo cp ca.crt /usr/local/share/ca-certificates/iam-course-ca.crt
sudo update-ca-certificates
```

#### Fedora / RHEL / CentOS

```bash
sudo cp ca.crt /etc/pki/ca-trust/source/anchors/iam-course-ca.crt
sudo update-ca-trust
```

#### Arch Linux

```bash
sudo trust anchor --store ca.crt
```

### Проверка

После установки сертификата:

```bash
# Без флага -k (должно работать без ошибок сертификата)
curl -k https://auth.iam-course.local/health
```

### Настройка браузеров

- **Chrome / Edge (Windows):** автоматически использует системное хранилище сертификатов. После установки в ОС перезапустите браузер.
- **Firefox:** использует собственное хранилище. Зайдите в `about:preferences#privacy` → «Просмотр сертификатов» (View Certificates) → вкладка «Центры сертификации» (Authorities) → Импортируйте `ca.crt`.
- **Chrome / Edge (macOS):** автоматически использует Связку ключей. После импорта в Keychain перезапустите браузер.

### Быстрый обход (не для production)

Если не хотите устанавливать сертификат, можно обходить предупреждение:

- **Chrome:** перейдите на `chrome://flags/#allow-insecure-localhost` и включите эту опцию
- **Firefox:** перейдите на `about:config`, установите `network.stricttransportsecurity.preloadlist` = `false`
- **curl:** используйте флаг `-k` (или `--insecure`)

---

## 9. Частые проблемы

### Проблема 1: Docker не запущен

**Симптомы:**
```
Cannot connect to the Docker daemon at unix:///var/run/docker.sock. Is the docker daemon running?
```

**Решение:**
```bash
# Проверить статус Docker
docker info

# Linux: запустить демон
sudo systemctl start docker
sudo systemctl enable docker

# macOS / Windows: запустить Docker Desktop

# WSL2: убедитесь, что Docker Desktop интегрирован с вашим дистрибутивом
# Docker Desktop → Settings → Resources → WSL Integration → включите ваш дистрибутив
```

---

### Проблема 2: Порты заняты

**Симптомы:**
```
Bind for 0.0.0.0:443 failed: port is already allocated
```

**Решение:**
```bash
# Найти процесс, занимающий порт
# Linux / macOS:
sudo lsof -i :443
# Или:
sudo netstat -tulpn | grep :443

# Windows:
netstat -ano | findstr :443

# Остановить процесс (Linux / macOS):
sudo kill -9 <PID>

# Остановить процесс (Windows):
taskkill /PID <PID> /F

# Альтернативно: изменить порт в docker-compose.yml
ports:
  - "8443:443"  # вместо "443:443"
```

Часто занятые порты: `80`, `443` (Nginx), `3000` (Grafana), `8080` (Keycloak dev), `5432` (PostgreSQL).

---

### Проблема 3: Сертификаты не доверенные

**Симптомы:**
```
curl: (60) SSL certificate problem: unable to get local issuer certificate
```

**Решение:**

1. Установите корневой CA-сертификат в ОС (см. раздел [Установка доверия к сертификатам](#8-установка-доверия-к-сертификатам))
2. Для curl используйте флаг `-k` как временную меру:
   ```bash
   curl -k https://auth.iam-course.local/health
   ```
3. Убедитесь, что сертификаты сгенерированы:
   ```bash
   ls -la lab/production/certs/
   # Должны быть ca.crt, ca.key, auth.iam-course.local.crt, auth.iam-course.local.key
   ```
4. Если сертификатов нет — перегенерируйте:
   ```bash
   cd lab/scripts
   ./generate-certs.sh   # Linux / macOS
   generate-certs.bat    # Windows
   ```

---

### Проблема 4: Keycloak не стартует

**Симптомы:**
```
keycloak container is unhealthy
# Или: Keycloak логирует ошибки подключения к БД
```

**Решение:**
```bash
# 1. Проверить логи Keycloak
docker compose logs keycloak

# 2. Проверить, что PostgreSQL запущен и здоров
docker compose ps postgres
# Статус должен быть "healthy"

# 3. Проверить подключение к БД
docker compose exec postgres pg_isready -U keycloak -d keycloak

# 4. Проверить переменные окружения
docker compose exec keycloak env | grep -E "KC_DB|POSTGRES"

# 5. Если БД не стартует — проверить логи PostgreSQL
docker compose logs postgres

# 6. Полный сброс и перезапуск
docker compose down -v
docker compose up -d
```

**Частая причина:** неверный пароль в `.env`. Убедитесь, что `POSTGRES_PASSWORD` в `.env` совпадает с тем, что ожидает Keycloak.

---

### Проблема 5: CORS ошибки

**Симптомы:**
```
Access to fetch at 'https://auth.iam-course.local/...' from origin 'https://app.iam-course.local'
has been blocked by CORS policy
```

**Решение:**

1. В Keycloak: проверьте настройку **Web Origins** для клиента `spa-app`:
   - Должно быть `https://app.iam-course.local` (или `+` для наследования от Valid Redirect URIs)
   - Не должно быть `*` (wildcard) в production

2. В Nginx: проверьте, что заголовки CORS проксируются корректно:
   ```bash
   docker compose exec nginx cat /etc/nginx/conf.d/keycloak.conf
   ```

3. Убедитесь, что хосты добавлены в `/etc/hosts` (или `hosts` на Windows):
   ```
   127.0.0.1  auth.iam-course.local
   127.0.0.1  app.iam-co
