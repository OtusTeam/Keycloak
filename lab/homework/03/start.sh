#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
echo "[ДЗ 3] Образец SPA+API+notify — production. Сдаёте СВОЙ контур."
"$ROOT/scripts/start-all.sh" production
echo "[ДЗ 3] Инструкция: $ROOT/homework/03/README.md"
