#!/bin/bash
# =============================================================================
# Остановка всех стендов
# Использование: ./scripts/stop-all.sh [production|vulnerable|all]
# =============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(dirname "$SCRIPT_DIR")"

GREEN='\033[0;32m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }

stop_production() {
    log_info "Остановка production-стенда..."
    cd "$LAB_DIR/production"
    docker compose down
    log_info "Production-стенд остановлен."
}

stop_vulnerable() {
    log_info "Остановка уязвимого стенда..."
    cd "$LAB_DIR/vulnerable"
    docker compose down
    log_info "Уязвимый стенд остановлен."
}

case "${1:-all}" in
    production)
        stop_production
        ;;
    vulnerable)
        stop_vulnerable
        ;;
    all)
        stop_production
        stop_vulnerable
        ;;
    *)
        echo "Использование: $0 [production|vulnerable|all]"
        exit 1
        ;;
esac