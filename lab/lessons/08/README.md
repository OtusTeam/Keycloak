# Занятие 8. Атаки на IAM: CTF (только свой уязвимый стенд)

| | |
|---|---|
| Неделя | 4 |
| Длительность | 1,5 часа (2 академических часа) |
| Стенд | **vulnerable** (не production) |
| ДЗ | [ДЗ 4](../../homework/04/) |
| Правила | [`../../CTF-RULES.md`](../../CTF-RULES.md) |

## Цели

На стенде 7 задач. Обязательный отчёт — четыре класса: `alg: none`, id token, чужой `aud`, wildcard redirect. Остальные три — бонус. Production не атакуем.

## Подготовка

Первый раз: Docker и `setup-machine.sh` — [`../../stands.md`](../../stands.md) §0–1 (hosts для CTF не нужны).

```bash
cd lab/lessons/08
./start.sh
```

Скрипт останавливает production и поднимает только vulnerable. Порты не должны пересекаться.

CTF слушает localhost: Admin http://localhost:8080 (`admin` / `admin`), SPA `:3001`, API `:3002`. Hosts `*.iam-course.local` на этом занятии не используйте — это production.

## Практика

Семь флагов формата `CTF{...}`. Шаблон: [`../../checklists/ctf-flags.md`](../../checklists/ctf-flags.md). Правила: [`../../CTF-RULES.md`](../../CTF-RULES.md).

Направления (без пошагового эксплойта — проверка на **своём** стенде):

| # | Тема | Где смотреть |
|---|---|---|
| 1 | `alg: none` | JWT на Task API `/tasks` |
| 2 | HS256 + секрет клиента | тот же API |
| 3 | ID token вместо access | тот же API |
| 4 | Чужой `aud` | Notification vs токен task-api |
| 5 | Redirect URI `*` | клиент `spa-vulnerable`, `/steal-code.html` |
| 6 | Слабый admin | Keycloak master |
| 7 | Токены в логах | логи Task API |

Обязательный отчёт — строки 1, 3, 4 и 5 (`alg: none`, id token, чужой `aud`, wildcard redirect). Строки 2, 6 и 7 — бонус. После найденного флага: «как должно быть на production» — сверьте с `lab/production/apps/task-api/server.js`.

Автопроверка стенда (не атаки):

```bash
../../scripts/check-stand.sh vulnerable
```

## Артефакт

Таблица по четырём обязательным классам: класс → фикс одной фразой. Остальные флаги можно дописать. Флаги **не** публикуйте в общий чат.

## Дома

[`../../homework/04/README.md`](../../homework/04/README.md) — TOTP и отчёт по четырём классам. Step-up и остальные флаги — бонус.
