#!/bin/bash
# =============================================================================
# Генерация self-signed сертификатов для production-стенда
# Использование: ./scripts/generate-certs.sh
# =============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(dirname "$SCRIPT_DIR")"
CERTS_DIR="$LAB_DIR/production/certs"

mkdir -p "$CERTS_DIR"

echo "=== Генерация self-signed сертификатов ==="

# Корневой CA (если ещё нет)
if [ ! -f "$CERTS_DIR/ca.key" ]; then
    echo "[1/4] Создание корневого CA..."
    openssl genrsa -out "$CERTS_DIR/ca.key" 4096
    openssl req -x509 -new -nodes \
        -key "$CERTS_DIR/ca.key" \
        -sha256 -days 3650 \
        -out "$CERTS_DIR/ca.crt" \
        -subj "/C=RU/O=IAM Course/CN=IAM Course Root CA"
else
    echo "[1/4] Корневой CA уже существует, пропускаем."
fi

# Ключ и CSR для Keycloak
echo "[2/4] Создание ключа и CSR для Keycloak..."
openssl genrsa -out "$CERTS_DIR/auth.iam-course.local.key" 2048
openssl req -new \
    -key "$CERTS_DIR/auth.iam-course.local.key" \
    -out "$CERTS_DIR/auth.iam-course.local.csr" \
    -subj "/C=RU/O=IAM Course/CN=auth.iam-course.local"

# Подписать сертификат
echo "[3/4] Подписание сертификата..."
cat > "$CERTS_DIR/auth.ext" << EOF
authorityKeyIdentifier=keyid,issuer
basicConstraints=CA:FALSE
keyUsage = digitalSignature, nonRepudiation, keyEncipherment, dataEncipherment
subjectAltName = @alt_names

[alt_names]
DNS.1 = auth.iam-course.local
DNS.2 = app.iam-course.local
DNS.3 = api.iam-course.local
DNS.4 = localhost
IP.1 = 127.0.0.1
EOF

openssl x509 -req \
    -in "$CERTS_DIR/auth.iam-course.local.csr" \
    -CA "$CERTS_DIR/ca.crt" \
    -CAkey "$CERTS_DIR/ca.key" \
    -CAcreateserial \
    -out "$CERTS_DIR/auth.iam-course.local.crt" \
    -days 365 \
    -sha256 \
    -extfile "$CERTS_DIR/auth.ext"

# Очистка временных файлов
echo "[4/4] Очистка временных файлов..."
rm -f "$CERTS_DIR/auth.iam-course.local.csr" "$CERTS_DIR/auth.ext"

echo ""
echo "=== Сертификаты сгенерированы ==="
echo ""
echo "Файлы:"
echo "  CA сертификат:   $CERTS_DIR/ca.crt"
echo "  Сертификат:      $CERTS_DIR/auth.iam-course.local.crt"
echo "  Приватный ключ:  $CERTS_DIR/auth.iam-course.local.key"
echo ""
echo "Для добавления CA в доверенные (Linux):"
echo "  sudo cp $CERTS_DIR/ca.crt /usr/local/share/ca-certificates/iam-course.crt"
echo "  sudo update-ca-certificates"
echo ""
echo "Для Windows:"
echo "  certutil -addstore Root $CERTS_DIR/ca.crt"
echo ""
echo "Для macOS:"
echo "  sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain $CERTS_DIR/ca.crt"