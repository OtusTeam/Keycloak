#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
echo "[ДЗ 5] Образец курса — production. Сдаёте СВОЙ контур из ДЗ 2–3."
"$ROOT/scripts/stop-all.sh" >/dev/null 2>&1 || true
"$ROOT/scripts/start-all.sh" production
echo "[ДЗ 5] Чек-лист: $ROOT/checklists/iam-security-checklist.md"
echo "[ДЗ 5] Инструкция: $(cd "$(dirname "$0")" && pwd)/README.md"
