#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
"$ROOT/scripts/start-all.sh" production
echo "[02] SPA: https://app.iam-course.local"
echo "[02] Auth: https://auth.iam-course.local/admin"
