# Занятие 4. Модели доступа: RBAC и Authorization Services

| | |
|---|---|
| Неделя | 2 |
| Длительность | 1,5 часа (2 академических часа) |
| Стенд | production |
| ДЗ | [ДЗ 2](../../homework/02/) |

## Цели

Спроектировать RBAC портала, прочитать роли в JWT, понять, когда нужен Authorization Services.

## Подготовка

Стенд ещё не ставили — [`../../stands.md`](../../stands.md).

```bash
cd lab/lessons/04
./start.sh
```

## Практика

### 1. Кто есть кто

| Пользователь | Роли |
|---|---|
| alice | portal_admin, employee |
| bob | hr_manager, employee |
| carol | project_manager, employee |
| dave, eve | employee |

### 2. Роли в токене

Войдите в https://app.iam-course.local как `alice` и как `eve`. В DevTools → Network найдите access token (или повторите ручной flow с занятия 2). Сравните `realm_access.roles`.

```bash
../../scripts/decode-jwt.sh "$TOKEN" | jq '{sub: .payload.sub, preferred_username: .payload.preferred_username, realm_access: .payload.realm_access, aud: .payload.aud}'
echo -n "$TOKEN" | wc -c
```

Если токен > 4 КБ — это token bloat.

### 3. Доступ к API

```bash
# без токена
curl -k -o /dev/null -w '%{http_code}\n' https://api.iam-course.local/tasks
# с токеном eve — свои задачи
curl -k https://api.iam-course.local/tasks -H "Authorization: Bearer $EVE"
# admin-список — eve должна получить 403, alice — 200
curl -k -o /dev/null -w '%{http_code}\n' \
  https://api.iam-course.local/tasks/admin/all -H "Authorization: Bearer $EVE"
```

Токен: DevTools → Application → Session storage (не localStorage) или вкладка Network.

`GET /tasks`, `GET /tasks/:id` и Notify: `portal_admin`, `hr_manager` и `project_manager` видят все задачи. `employee` (dave, eve) видит только свои, где `author_name` совпадает с логином. В seed задачи у alice (две), bob и eve. `PATCH` чужой задачи — автор, `portal_admin` или `project_manager` (`hr_manager` чужие не правит). `GET /tasks/admin/all`: 200 у alice и carol, 403 у bob и eve.

### 4. Модель на доске

Решите до кликов в UI:

- какие роли realm-level, какие client-level;
- нужен ли composite `portal_admin` ⊃ `employee`;
- один client или три (HR / Projects / Admin).

Это основа ДЗ 2.

## Артефакт

Схема ролей + замер размера JWT + таблица 200/401/403.

## Дома

[`../../homework/02/README.md`](../../homework/02/README.md)
