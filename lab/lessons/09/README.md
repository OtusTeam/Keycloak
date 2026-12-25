# Занятие 9. Капстоун: hardening, диагностика, разбор CTF

| | |
|---|---|
| Неделя | 5 |
| Длительность | 1,5 часа (2 академических часа) |
| Стенд | production (+ ваши заметки с CTF) |
| ДЗ | [ДЗ 5](../../homework/05/) — финальный |

## Цели

Свести курс: hardening-чеклист, события входа, health и метрики Keycloak. На своём контуре закрыть четыре обязательных класса CTF.

## Подготовка

Стенд ещё не ставили — [`../../stands.md`](../../stands.md). Нужен production.

```bash
cd lab/lessons/09
./start.sh
```

Скрипт останавливает CTF, если он был запущен.

## Практика

### 1. Чеклист production

Пройдите [`../../checklists/iam-security-checklist.md`](../../checklists/iam-security-checklist.md) по стенду курса:

- `start` (не `start-dev`), HTTPS hostname, bootstrap admin;
- PKCE S256, точные redirect URI, RS256 + явный `algorithms`;
- `aud` = `task-api`, роли из `realm_access`, нет `alg: none`;
- сети: Postgres не с хоста, notification только backend.

### 2. Наблюдаемость

http://localhost:3000 — логин из `.env`.  
Prometheus скрейпит **только** `keycloak:9000` (внутри Docker). С хоста `https://auth.../metrics` нет: Nginx не проксирует management-порт.  
Запишите три сигнала диагностики для ДЗ 5: неуспешные входы в Events, health Keycloak, метрики на `keycloak:9000`. Отдельные SLO и алерты не требуются.

### 3. Разбор CTF → фиксы

Возьмите четыре обязательных класса с занятия 8. Для каждого укажите файл или настройку production, которая его закрывает. Это каркас ДЗ 5. Остальные три класса — по желанию.

### 4. Мини-демо своего контура

Покажите (или запишите) login → задача → notify на **своём** репозитории ДЗ 3, не на общем стенде.

## Артефакт

Заполненный hardening-чеклист и три сигнала: события, health, метрики.

## Дома

[`../../homework/05/README.md`](../../homework/05/README.md) — проектная работа: четыре класса CTF, `demo.md`, события, health и метрики. Другого итогового задания нет.
