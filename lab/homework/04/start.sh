#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
echo "[ДЗ 4] Часть CTF — только vulnerable. Production остановите."
"$ROOT/scripts/stop-all.sh" >/dev/null 2>&1 || true
"$ROOT/scripts/start-all.sh" vulnerable
echo "[ДЗ 4] MFA/step-up делайте на СВОЁМ контуре из ДЗ 2–3, не на общем iam-course."
echo "[ДЗ 4] Правила: $ROOT/CTF-RULES.md"
