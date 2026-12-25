@echo off
REM =============================================================================
REM Остановка всех стендов (Windows)
REM Использование: scripts\stop-all.bat [production|vulnerable|all]
REM =============================================================================

setlocal

set "LAB_DIR=%~dp0.."

if "%1"=="" set "TARGET=all"
if not "%1"=="" set "TARGET=%1"

if /I "%TARGET%"=="production" (
    echo [INFO] Остановка production-стенда...
    cd /d "%LAB_DIR%\production"
    docker compose down
    echo [INFO] Production-стенд остановлен.
)

if /I "%TARGET%"=="vulnerable" (
    echo [INFO] Остановка уязвимого стенда...
    cd /d "%LAB_DIR%\vulnerable"
    docker compose down
    echo [INFO] Уязвимый стенд остановлен.
)

if /I "%TARGET%"=="all" (
    echo [INFO] Остановка production-стенда...
    cd /d "%LAB_DIR%\production"
    docker compose down
    echo [INFO] Остановка уязвимого стенда...
    cd /d "%LAB_DIR%\vulnerable"
    docker compose down
    echo [INFO] Все стенды остановлены.
)

if /I not "%TARGET%"=="production" if /I not "%TARGET%"=="vulnerable" if /I not "%TARGET%"=="all" (
    echo Использование: %0 [production^|vulnerable^|all]
    exit /b 1
)