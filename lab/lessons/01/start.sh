#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
echo "[01] Подготовка машины (полный стенд на этой паре не обязателен)"
"$ROOT/scripts/setup-machine.sh"
echo "[01] На занятии 2: cd $ROOT/lessons/02 && ./start.sh"
echo "[01] Развёртывание: $ROOT/stands.md"
