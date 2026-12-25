@echo off
REM =============================================================================
REM Генерация self-signed сертификатов для production-стенда (Windows)
REM Использование: scripts\generate-certs.bat
REM Требуется: OpenSSL (winget install OpenSSL.OpenSSL)
REM =============================================================================

setlocal enabledelayedexpansion

set "LAB_DIR=%~dp0.."
set "CERTS_DIR=%LAB_DIR%\production\certs"

if not exist "%CERTS_DIR%" mkdir "%CERTS_DIR%"

echo === Генерация self-signed сертификатов ===

REM Проверка наличия OpenSSL
where openssl >nul 2>nul
if %ERRORLEVEL% NEQ 0 (
    echo [ОШИБКА] OpenSSL не найден. Установите: winget install OpenSSL.OpenSSL
    exit /b 1
)

REM Корневой CA
if not exist "%CERTS_DIR%\ca.key" (
    echo [1/4] Создание корневого CA...
    openssl genrsa -out "%CERTS_DIR%\ca.key" 4096
    openssl req -x509 -new -nodes -key "%CERTS_DIR%\ca.key" -sha256 -days 3650 -out "%CERTS_DIR%\ca.crt" -subj "/C=RU/O=IAM Course/CN=IAM Course Root CA"
) else (
    echo [1/4] Корневой CA уже существует, пропускаем.
)

REM Ключ и CSR для Keycloak
echo [2/4] Создание ключа и CSR для Keycloak...
openssl genrsa -out "%CERTS_DIR%\auth.iam-course.local.key" 2048
openssl req -new -key "%CERTS_DIR%\auth.iam-course.local.key" -out "%CERTS_DIR%\auth.iam-course.local.csr" -subj "/C=RU/O=IAM Course/CN=auth.iam-course.local"

REM Подписать сертификат
echo [3/4] Подписание сертификата...
(
echo authorityKeyIdentifier=keyid,issuer
echo basicConstraints=CA:FALSE
echo keyUsage = digitalSignature, nonRepudiation, keyEncipherment, dataEncipherment
echo subjectAltName = @alt_names
echo.
echo [alt_names]
echo DNS.1 = auth.iam-course.local
echo DNS.2 = localhost
echo IP.1 = 127.0.0.1
) > "%CERTS_DIR%\auth.ext"

openssl x509 -req -in "%CERTS_DIR%\auth.iam-course.local.csr" -CA "%CERTS_DIR%\ca.crt" -CAkey "%CERTS_DIR%\ca.key" -CAcreateserial -out "%CERTS_DIR%\auth.iam-course.local.crt" -days 365 -sha256 -extfile "%CERTS_DIR%\auth.ext"

REM Очистка
echo [4/4] Очистка временных файлов...
del "%CERTS_DIR%\auth.iam-course.local.csr" "%CERTS_DIR%\auth.ext" 2>nul

echo.
echo === Сертификаты сгенерированы ===
echo.
echo Для добавления CA в доверенные (Windows, от администратора):
echo   certutil -addstore Root "%CERTS_DIR%\ca.crt"
echo.
echo ИЛИ добавьте ca.crt вручную через:
echo   certmgr.msc ^> Доверенные корневые центры сертификации ^> Импорт