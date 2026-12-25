#!/bin/bash
# =============================================================================
# Запуск всех стендов
# Использование: ./scripts/start-all.sh [production|vulnerable|all]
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

need_docker() {
    if ! command -v docker >/dev/null 2>&1; then
        log_error "Docker не найден. Установите Docker Engine / Desktop."
        exit 1
    fi
    if ! docker info >/dev/null 2>&1; then
        log_error "Docker не запущен или нет прав. Проверьте: docker info"
        exit 1
    fi
    if ! docker compose version >/dev/null 2>&1; then
        log_error "Нужен Docker Compose v2 (команда: docker compose)."
        exit 1
    fi
}

warn_hosts() {
    local missing=0
    for host in auth.iam-course.local app.iam-course.local api.iam-course.local; do
        if ! grep -Eq "[[:space:]]$host([[:space:]]|$)" /etc/hosts 2>/dev/null; then
            missing=1
        fi
    done
    if [ "$missing" -eq 1 ]; then
        log_warn "В /etc/hosts нет *.iam-course.local — браузер не откроет стенд."
        log_warn "Добавьте: 127.0.0.1 auth.iam-course.local app.iam-course.local api.iam-course.local"
        log_warn "curl в check-stand.sh работает через --resolve и без hosts."
    fi
}

start_production() {
    log_info "Запуск production-стенда..."
    cd "$LAB_DIR/production"

    if [ ! -f ".env" ]; then
        log_warn ".env не найден. Копирую .env.example..."
        cp .env.example .env
        log_warn "ОБЯЗАТЕЛЬНО измените пароли в .env перед использованием в реальной среде!"
    fi

    if [ ! -f "certs/auth.iam-course.local.crt" ]; then
        log_info "Сертификаты не найдены. Генерирую..."
        "$SCRIPT_DIR/generate-certs.sh"
    fi

    docker compose up -d --build

    log_info "Ожидание готовности Keycloak (до 3 минут)..."
    kc_ready=0
    for i in $(seq 1 60); do
        if docker compose exec -T keycloak bash -c 'exec 3<>/dev/tcp/127.0.0.1/9000; echo -e "GET /health/ready HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n" >&3; cat <&3' 2>/dev/null | grep -q UP; then
            kc_ready=1
            break
        fi
        sleep 3
    done
    if [ "$kc_ready" -ne 1 ]; then
        log_warn "Keycloak ещё не ответил на /health/ready. Смотрите: docker compose logs keycloak"
    fi

    log_info "Ожидание Nginx..."
    for i in $(seq 1 20); do
        if curl -sk --resolve auth.iam-course.local:443:127.0.0.1 \
          https://auth.iam-course.local/health 2>/dev/null | grep -q OK; then
            break
        fi
        sleep 2
    done

    echo ""
    log_info "Статус контейнеров:"
    docker compose ps --format "table {{.Name}}\t{{.Status}}"

    echo ""
    log_info "Production-стенд запущен:"
    echo "  Keycloak Admin:  https://auth.iam-course.local/admin"
    echo "  SPA:             https://app.iam-course.local"
    echo "  Task API:        https://api.iam-course.local"
    echo "  Grafana:         http://localhost:3000"
    echo "  Nginx /health:   https://auth.iam-course.local/health  (это Nginx, не Keycloak)"
    echo ""
    warn_hosts
    log_info "Синхронизация realm (scopes, requiredActions)..."
    "$SCRIPT_DIR/sync-production-realm.sh" || log_warn "sync-production-realm.sh завершился с ошибкой"
    if [ "${SKIP_CHECK:-}" != "1" ]; then
        log_info "Автопроверка..."
        "$SCRIPT_DIR/check-stand.sh" production || log_warn "Автопроверка завершилась с ошибками — см. вывод выше"
    fi
}

start_vulnerable() {
    log_info "Запуск уязвимого стенда (CTF)..."
    cd "$LAB_DIR/vulnerable"

    docker compose up -d --build

    log_info "Ожидание готовности Keycloak и импорт ctf-realm..."
    "$SCRIPT_DIR/import-ctf-realm.sh"

    echo ""
    log_info "Статус контейнеров:"
    docker compose ps --format "table {{.Name}}\t{{.Status}}"

    echo ""
    log_info "Уязвимый стенд запущен:"
    echo "  Keycloak:        http://localhost:8080"
    echo "  SPA:             http://localhost:3001"
    echo "  Task API:        http://localhost:3002"
    echo "  Notification:    http://localhost:3003"
    echo ""
    log_warn "ВНИМАНИЕ: Этот стенд НАМЕРЕННО УЯЗВИМ. Используйте только в изолированной среде!"
    if [ "${SKIP_CHECK:-}" != "1" ]; then
        log_info "Автопроверка..."
        "$SCRIPT_DIR/check-stand.sh" ctf || log_warn "Автопроверка завершилась с ошибками — см. вывод выше"
    fi
}

need_docker

case "${1:-}" in
    production)
        start_production
        ;;
    vulnerable)
        start_vulnerable
        ;;
    all)
        start_production
        echo ""
        start_vulnerable
        ;;
    *)
        echo "Использование: $0 [production|vulnerable|all]"
        echo "Не запускайте all на занятии: production и CTF лучше по очереди."
        exit 1
        ;;
esac