# Лабораторные занятия

Каждое занятие — **1,5 часа (2 академических часа)**. Папка занятия: инструкция для студента + скрипт запуска стенда.

| № | Неделя | Папка | Стенд | ДЗ |
|---|---|---|---|---|
| 1 | 1 | [01](01/) | подготовка машины | — |
| 2 | 1 | [02](02/) | production | [ДЗ 1](../homework/01/) |
| 3 | 2 | [03](03/) | production | — |
| 4 | 2 | [04](04/) | production | [ДЗ 2](../homework/02/) |
| 5 | 3 | [05](05/) | production | — |
| 6 | 3 | [06](06/) | production | [ДЗ 3](../homework/03/) |
| 7 | 4 | [07](07/) | production | — |
| 8 | 4 | [08](08/) | vulnerable | [ДЗ 4](../homework/04/) |
| 9 | 5 | [09](09/) | production | [ДЗ 5](../homework/05/) |

## Как развернуть стенд

Пошагово (Docker, `.env`, сертификаты, hosts, старт, поломки): [`../stands.md`](../stands.md).

```bash
# один раз на машине
cd lab && ./scripts/setup-machine.sh

# каждое занятие 2–7, 9
cd lab/lessons/02 && ./start.sh

# занятие 8 (CTF)
cd lab/lessons/08 && ./start.sh
```

`https://auth.iam-course.local/health` — ответ Nginx (`OK`), не Keycloak. IdP жив, если открывается discovery. Браузеру нужны записи в `/etc/hosts`.
