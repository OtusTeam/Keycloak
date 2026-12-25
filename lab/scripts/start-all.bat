@echo off
REM =============================================================================
REM Запуск всех стендов (Windows)
REM Использование: scripts\start-all.bat [production|vulnerable|all]
REM =============================================================================

setlocal enabledelayedexpansion

set "LAB_DIR=%~dp0.."

if "%1"=="" (
    echo Использование: %0 [production^|vulnerable^|all]
    echo На занятии запускайте production или vulnerable, не all.
    exit /b 1
)
set "TARGET=%1"

if /I "%TARGET%"=="production" goto :start_production
if /I "%TARGET%"=="vulnerable" goto :start_vulnerable
if /I "%TARGET%"=="all" goto :start_all

echo Использование: %0 [production^|vulnerable^|all]
exit /b 1

:start_production
    echo [INFO] Запуск production-стенда...
    cd /d "%LAB_DIR%\production"

    if not exist ".env" (
        echo [WARN] .env не найден. Копирую .env.example...
        copy .env.example .env
        echo [WARN] ОБЯЗАТЕЛЬНО измените пароли в .env!
    )

    if not exist "certs\auth.iam-course.local.crt" (
        echo [INFO] Сертификаты не найдены. Генерирую...
        call "%LAB_DIR%\scripts\generate-certs.bat"
    )

    docker compose up -d --build
    echo [INFO] Production-стенд запущен.
    echo   Keycloak Admin: https://auth.iam-course.local/admin
    echo   SPA:            https://app.iam-course.local
    echo   Grafana:        http://localhost:3000
    goto :eof

:start_vulnerable
    echo [INFO] Запуск уязвимого стенда (CTF)...
    cd /d "%LAB_DIR%\vulnerable"
    docker compose up -d --build
    where bash >nul 2>&1 && bash "%LAB_DIR%\scripts\import-ctf-realm.sh"
    if errorlevel 1 echo [WARN] Импорт realm: запустите из Git Bash lab/scripts/import-ctf-realm.sh
    echo [INFO] Уязвимый стенд запущен.
    echo   Keycloak:       http://localhost:8080
    echo   SPA:            http://localhost:3001
    echo   Task API:       http://localhost:3002
    echo   Notification:   http://localhost:3003
    echo [WARN] ВНИМАНИЕ: Этот стенд НАМЕРЕННО УЯЗВИМ!
    goto :eof

:start_all
    call :start_production
    echo.
    call :start_vulnerable
    goto :eof