#!/bin/bash
# Один раз на машине: сертификаты, .env, проверка Docker и /etc/hosts.
# Использование: ./scripts/setup-machine.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(dirname "$SCRIPT_DIR")"

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'
ok()   { echo -e "${GREEN}[OK]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
fail() { echo -e "${RED}[FAIL]${NC} $1"; }

echo "=== Подготовка машины к стендам курса ==="
chmod +x "$SCRIPT_DIR"/*.sh \
  "$LAB_DIR"/lessons/*/start.sh \
  "$LAB_DIR"/homework/*/start.sh \
  "$LAB_DIR"/homework/02/setup-realm.example.sh 2>/dev/null || true

if ! command -v docker >/dev/null 2>&1; then
    fail "Docker не установлен."
    echo "    Linux:  https://docs.docker.com/engine/install/"
    echo "    macOS:  https://docs.docker.com/desktop/install/mac-install/"
    echo "    Windows: https://docs.docker.com/desktop/install/windows-install/  (WSL2)"
    exit 1
fi
ok "docker: $(docker --version)"

if ! docker compose version >/dev/null 2>&1; then
    fail "Нужен Docker Compose v2 (команда: docker compose)."
    exit 1
fi
ok "compose: $(docker compose version)"

if ! docker info >/dev/null 2>&1; then
    fail "Демон Docker не запущен или нет прав. Проверьте: docker info"
    echo "    Linux: sudo usermod -aG docker \$USER  затем перелогиньтесь"
    exit 1
fi
ok "демон Docker отвечает"

if ! command -v openssl >/dev/null 2>&1; then
    fail "Нужен openssl (для сертификатов)."
    exit 1
fi

if [ ! -f "$LAB_DIR/production/.env" ]; then
    cp "$LAB_DIR/production/.env.example" "$LAB_DIR/production/.env"
    warn "Создан production/.env из примера. Смените KEYCLOAK_ADMIN_PASSWORD и POSTGRES_PASSWORD."
else
    ok "production/.env уже есть"
fi

"$SCRIPT_DIR/generate-certs.sh"
ok "сертификаты: $LAB_DIR/production/certs/"

missing=0
for host in auth.iam-course.local app.iam-course.local api.iam-course.local; do
    if grep -Eq "[[:space:]]$host([[:space:]]|$)" /etc/hosts 2>/dev/null; then
        ok "/etc/hosts: $host"
    else
        missing=1
        warn "/etc/hosts: нет $host"
    fi
done

if [ "$missing" -eq 1 ]; then
    echo ""
    echo "Браузер не откроет https://app.iam-course.local без этих строк."
    echo "Linux / macOS:"
    echo "  echo '127.0.0.1 auth.iam-course.local app.iam-course.local api.iam-course.local' | sudo tee -a /etc/hosts"
    echo "Windows (PowerShell от администратора):"
    echo "  Add-Content -Path C:\\Windows\\System32\\drivers\\etc\\hosts -Value '127.0.0.1 auth.iam-course.local'"
    echo "  Add-Content -Path C:\\Windows\\System32\\drivers\\etc\\hosts -Value '127.0.0.1 app.iam-course.local'"
    echo "  Add-Content -Path C:\\Windows\\System32\\drivers\\etc\\hosts -Value '127.0.0.1 api.iam-course.local'"
fi

echo ""
echo "Дальше — поднять стенд:"
echo "  $SCRIPT_DIR/start-all.sh production"
echo "или из занятия:  cd $LAB_DIR/lessons/02 && ./start.sh"
echo "CTF (занятие 8): $SCRIPT_DIR/start-all.sh vulnerable"
echo "Подробно: $LAB_DIR/stands.md"
