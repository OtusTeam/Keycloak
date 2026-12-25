#!/bin/bash
# =============================================================================
# Полный сброс стендов (удаление всех данных)
# Использование: ./scripts/reset-all.sh [production|vulnerable|all]
# ВНИМАНИЕ: Все данные будут безвозвратно удалены!
# =============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(dirname "$SCRIPT_DIR")"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info()  { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn()  { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

reset_production() {
    log_warn "Сброс production-стенда (все данные будут удалены)..."
    cd "$LAB_DIR/production"
    docker compose down -v
    log_info "Production-стенд полностью сброшен."
}

reset_vulnerable() {
    log_warn "Сброс уязвимого стенда (все данные будут удалены)..."
    cd "$LAB_DIR/vulnerable"
    docker compose down -v
    log_info "Уязвимый стенд полностью сброшен."
}

case "${1:-all}" in
    production)
        echo -n "Вы уверены, что хотите сбросить production-стенд? Все данные будут удалены. [y/N] "
        read -r confirm
        if [ "$confirm" = "y" ] || [ "$confirm" = "Y" ]; then
            reset_production
        else
            log_info "Отменено."
        fi
        ;;
    vulnerable)
        reset_vulnerable
        ;;
    all)
        echo -n "Вы уверены, что хотите сбросить ВСЕ стенды? Все данные будут удалены. [y/N] "
        read -r confirm
        if [ "$confirm" = "y" ] || [ "$confirm" = "Y" ]; then
            reset_production
            reset_vulnerable
        else
            log_info "Отменено."
        fi
        ;;
    *)
        echo "Использование: $0 [production|vulnerable|all]"
        exit 1
        ;;
esac