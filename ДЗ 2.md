# ДЗ 2. Production-развёртывание и модель доступа

| | |
|---|---|
| После занятия | [4](../../lessons/04/) |
| Срок | конец недели 2 |
| Образец | [`../../production/`](../../production/) |
| Заготовка | [`setup-realm.example.sh`](setup-realm.example.sh) |
| Оценка | «Принято» или «Возвращено на доработку». Баллы не ставятся |

## Цель

В этом ДЗ вам нужно поднять свой Keycloak близко к production и завести роли внутреннего портала так, чтобы конфиг поднимался скриптом, а не только кликами в консоли.

Вы научитесь отделять секрет стенда от git, выбирать realm- или client-роли и измерять, когда access token раздувается.

## Что понадобится

- Занятия 3 и 4. Образец сетей и `start`: `cd lab/homework/02 && ./start.sh` или [`../../stands.md`](../../stands.md).
- Свой каталог Compose. Сдача копии `lab/production` без своих решений не принимается.
- Заготовка скрипта. По умолчанию она смотрит на `https://auth.iam-course.local` и **создаст realm на стенде курса**, если не переопределить `KEYCLOAK_URL`. Укажите URL своего Keycloak.

## Инструкция

### Шаг 1. Собрать Compose

Свой `docker-compose.yml`:

1. PostgreSQL, не H2. Порт Postgres на хост не публикуйте.
2. Reverse proxy с TLS. Self-signed достаточно. Сертификат можно сгенерировать локально, Let's Encrypt не нужен.
3. Keycloak командой `start`, не `start-dev`.
4. Пароль БД, пароль bootstrap-админа и hostname — только из `.env`. В git — `.env.example` с заглушками.
5. Healthcheck у Postgres и у Keycloak. `depends_on` с `service_healthy` — желательно, без этого пункт зачёта не срывается, если в README написано, как дождаться готовности.
6. Проверка у себя: `docker compose ps` показывает healthy, Admin Console открывается по HTTPS.

В README напишите одну команду подъёма и URL консоли.

### Шаг 2. Описать портал до кликов

Сценарий: внутренний портал, три модуля.

| Модуль | Функции |
|---|---|
| HR | профили, отпуска; зарплаты — только `hr_manager` |
| Проекты | задачи, исполнители, отчёты |
| Админка | пользователи портала, аудит |

| Роль | Доступ |
|---|---|
| `employee` | свой профиль, свои задачи |
| `hr_manager` | весь HR, включая зарплаты |
| `hr_viewer` | HR на чтение, без зарплат |
| `project_manager` | задачи и отчёты своих проектов |
| `project_executor` | статус назначенных задач |
| `portal_admin` | пользователи и аудит |

В `model/design-decisions.md` до настройки ответьте:

- Роли realm-level или client-level и почему.
- Нужны ли composite-роли и группы.
- Один client на портал или три. К чему привязан `aud`.
- Когда хватает `realm_access.roles` в JWT и когда понадобились бы Authorization Services.

Authorization Services (resource `project/{id}`, scopes, JS-политика) — **бонус**. На зачёт не влияют.

### Шаг 3. Воспроизвести realm скриптом

Пользователи — ваши пароли, не пароли курса. Роли такие:

| Логин | Роли |
|---|---|
| alice | portal_admin |
| bob | hr_manager |
| carol | hr_viewer, employee |
| dave | project_manager, employee |
| eve | project_executor, employee |

1. Скопируйте [`setup-realm.example.sh`](setup-realm.example.sh) в `realm/setup-realm.sh`.
2. Запускайте его против **своего** Keycloak:

```bash
KEYCLOAK_URL=https://<ваш-хост> KC_ADMIN=admin KC_ADMIN_PASSWORD=... ./realm/setup-realm.sh
```

3. Допишите confidential-клиенты модулей, которым они нужны, и mapper audience для API. Повторный запуск не должен падать и не должен плодить дубликаты ролей и пользователей.
4. Экспортируйте realm (`kc.sh export` или Partial export) в `realm/realm-export.json`. Секреты в экспорте замажьте или исключите файл секретов из git и напишите об этом в README.
5. Возьмите access token alice и посчитайте размер: `echo -n "$TOKEN" | wc -c`. Если больше 4 КБ — в `model/design-decisions.md` план, что убрать (лишние роли, группы, protocol mappers). Если не больше — запишите число и чем измеряли.

Схема ролей — `model/roles.md`. Картинка drawio по желанию.

## Форма сдачи

Ссылка на Git-репозиторий. Преподаватель клонирует его и поднимает стенд по README. Секреты по запросу — отдельно, не в git.

```
homework-2/
├── docker-compose/
│   ├── docker-compose.yml
│   ├── .env.example
│   └── nginx/…
├── realm/
│   ├── realm-export.json
│   └── setup-realm.sh
├── model/
│   ├── roles.md
│   └── design-decisions.md
└── README.md
```

## Критерии оценки

Статус **«Принято»**, если выполнены все пункты:

1. По README стенд поднимается, Keycloak в режиме `start`, Admin Console открывается по HTTPS, Postgres не опубликован на хост.
2. В git есть `.env.example` и нет заполненного `.env` с паролями.
3. Шесть ролей из таблицы заведены, пять пользователей получают указанные роли. Решение realm/client и нарезка клиентов записаны в `model/design-decisions.md`.
4. `realm/setup-realm.sh` создаёт этот конфиг на вашем Keycloak. Второй запуск не ломает realm.
5. В отчёте есть размер access token alice и, если он больше 4 КБ, план как его ужать.
6. Сданный каталог — не переименованный `lab/production` без своих ответов на вопросы шага 2.

Если хотя бы один пункт не выполнен, статус **«Возвращено на доработку»**.

Бонус Authorization Services не требуется. Его отсутствие не причина возврата.

## Примечания для преподавателя

- `KEYCLOAK_URL` в примере по умолчанию указывает на стенд курса. Если студент гонял скрипт туда, realm `homework-2` на общем IdP нужно удалить, работу вернуть.
- Принятый `start`: в `docker-compose.yml` команда Keycloak — `start`. `start-dev` и H2 — возврат.
- Скрипт: второй прогон на чистом повторном запуске завершается без ошибки. Роли не дублируются.
- Токен: число байт в README. План ужатия нужен только при размере > 4096.
- Authorization Services выключены на `task-api` курса. В этой работе они бонус, не пункт зачёта.
