# Занятие 7. MFA, политики паролей, brute-force, события

| | |
|---|---|
| Неделя | 4 |
| Длительность | 1,5 часа (2 академических часа) |
| Стенд | production |
| ДЗ | нет (ДЗ 4 на занятии 8) |

## Цели

Включить OTP, увидеть блокировку brute-force и события входа. Не ломать общий стенд без согласования.

## Подготовка

Стенд ещё не ставили — [`../../stands.md`](../../stands.md).

```bash
cd lab/lessons/07
./start.sh
```

Для OTP создайте **своего** пользователя `otp-demo-<фамилия>`. У `alice` нет `CONFIGURE_TOTP` — не включайте его на общей учётке.

## Практика

### 1. Политика паролей

Realm settings → Security defenses / Authentication → Policies.  
Попробуйте задать пользователю короткий пароль через Admin API — должен быть отказ.

### 2. OTP

Authentication → Required actions / Flows. Для `otp-demo-*` включите Configure OTP.  
Войдите в SPA, пройдите QR в приложении-аутентификаторе.  
Отключите OTP у своего пользователя в конце пары.

### 3. Brute-force

Realm settings → Security defenses → Brute force detection.  
Несколько неверных паролей → `temporarily disabled`.  
**Не** гоняйте brute-force на общих учётках курса.

### 4. События

Realm settings → Events: Login events, Admin events.  
Найдите свой успешный и неуспешный вход.  
Grafana на хосте: http://localhost:3000 (пароль из `production/.env`).

### 5. Алерты (обзор)

`production/prometheus/alerts.yml` — шаблоны. Реально скрейпится только `keycloak:9000` (`up{service="keycloak"}`). Остальные expr — учебные, на стенде могут не сработать. Не меняйте пороги на общем стенде.

## Артефакт

Скриншот OTP-входа, событие LOGIN, заметка: «OTP не защищает от phishing-прокси».
