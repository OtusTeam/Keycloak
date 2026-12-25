# Занятие 6. SSO, Single Logout и федерация

| | |
|---|---|
| Неделя | 3 |
| Длительность | 1,5 часа (2 академических часа) |
| Стенд | production |
| ДЗ | [ДЗ 3](../../homework/03/) |

## Цели

Показать SSO на сессии Keycloak, проверить logout, набросать подключение внешнего IdP.

## Подготовка

Стенд ещё не ставили — [`../../stands.md`](../../stands.md).

```bash
cd lab/lessons/06
./start.sh
```

Второго готового SPA на стенде нет. SSO проверяем так: два окна на один realm.

## Практика

### 1. SSO-сессия

1. Приватное окно A: https://app.iam-course.local — войдите как `carol`
2. Приватное окно B: https://auth.iam-course.local/realms/iam-course/account  
   Если cookie `KEYCLOAK_SESSION` жива — второй вход без пароля.
3. Logout из SPA. Обновите Account Console — сессия должна погаснуть (или показать login).

Параметры: Realm settings → Sessions (idle / max).  
Logout: `end_session_endpoint` из Discovery, `post.logout.redirect.uris` у `spa-app`.

### 2. prompt

Добавьте к `/auth` `prompt=login` — принудительный пароль.  
`prompt=none` — silent renew (iframe `/silent-renew`).

### 3. Федерация (на занятии или в ДЗ)

Admin Console → iam-course → Identity providers → Add provider (Google / GitHub / OIDC).  
Запишите: JIT, маппинг email, риск связать аккаунты по непроверенной почте.

### 4. Open redirect

В production у `spa-app` точные redirect URI. Сравните с CTF-клиентом `spa-vulnerable` (`redirectUris: *`) — это занятие 8.

## Артефакт

Протокол «окно A / окно B / logout», 5 строк про IdP.

## Дома

[`../../homework/03/README.md`](../../homework/03/README.md) — свой контур SPA+API+notify (стенд курса — образец, не копия «как есть» без понимания).
