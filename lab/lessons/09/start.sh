#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
"$ROOT/scripts/stop-all.sh" >/dev/null 2>&1 || true
"$ROOT/scripts/start-all.sh" production
echo "[09] Hardening: $ROOT/checklists/iam-security-checklist.md"
echo "[09] Капстоун: $ROOT/homework/05/README.md"
