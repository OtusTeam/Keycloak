#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
# Порты не пересекаются с production, но оба стенда сразу — тяжело по RAM
"$ROOT/scripts/stop-all.sh" >/dev/null 2>&1 || true
"$ROOT/scripts/start-all.sh" vulnerable
echo "[08] CTF Admin: http://localhost:8080  (admin / admin)"
echo "[08] Правила: $ROOT/CTF-RULES.md"
echo "[08] Production на этом занятии не используем"
