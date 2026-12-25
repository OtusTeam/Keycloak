#!/bin/bash
# Разбор JWT без проверки подписи (header + payload).
#   ./scripts/decode-jwt.sh "$ACCESS"
#   echo "$ACCESS" | ./scripts/decode-jwt.sh
set -euo pipefail
if [ "$#" -ge 1 ]; then
  TOKEN="$1"
else
  TOKEN="$(cat)"
fi
export TOKEN
python3 - <<'PY'
import json, os, sys, base64

tok = os.environ.get("TOKEN", "").strip()
if tok.lower().startswith("bearer "):
    tok = tok[7:].strip()
parts = tok.split(".")
if len(parts) < 2:
    sys.exit("not a jwt")

def dec(segment):
    pad = "=" * ((4 - len(segment) % 4) % 4)
    raw = base64.urlsafe_b64decode(segment.replace("-", "+").replace("_", "/") + pad)
    return json.loads(raw.decode())

print(json.dumps({"header": dec(parts[0]), "payload": dec(parts[1])}, indent=2, ensure_ascii=False))
PY
