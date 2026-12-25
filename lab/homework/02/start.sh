#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
echo "[ДЗ 2] Образец курса — production. Сдаёте СВОЙ Compose, не этот стенд «как есть»."
"$ROOT/scripts/start-all.sh" production
echo "[ДЗ 2] Заготовка API: $ROOT/homework/02/setup-realm.example.sh"
echo "[ДЗ 2] Инструкция: $ROOT/homework/02/README.md"
