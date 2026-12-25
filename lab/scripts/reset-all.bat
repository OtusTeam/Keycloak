@echo off
REM =============================================================================
REM Полный сброс стендов — удаление всех данных (Windows)
REM Использование: scripts\reset-all.bat [production|vulnerable|all]
REM ВНИМАНИЕ: Все данные будут безвозвратно удалены!
REM =============================================================================

setlocal

set "LAB_DIR=%~dp0.."

if "%1"=="" set "TARGET=all"
if not "%1"=="" set "TARGET=%1"

if /I "%TARGET%"=="production" goto :reset_production
if /I "%TARGET%"=="vulnerable" goto :reset_vulnerable
if /I "%TARGET%"=="all" goto :reset_all

echo Использование: %0 [production^|vulnerable^|all]
exit /b 1

:reset_production
    echo [WARN] Сброс production-стенда — ВСЕ ДАННЫЕ БУДУТ УДАЛЕНЫ!
    set /p CONFIRM="Вы уверены? [y/N] "
    if /I not "%CONFIRM%"=="y" (
        echo [INFO] Отменено.
        exit /b 0
    )
    cd /d "%LAB_DIR%\production"
    docker compose down -v
    echo [INFO] Production-стенд полностью сброшен.
    goto :eof

:reset_vulnerable
    echo [WARN] Сброс уязвимого стенда...
    cd /d "%LAB_DIR%\vulnerable"
    docker compose down -v
    echo [INFO] Уязвимый стенд полностью сброшен.
    goto :eof

:reset_all
    echo [WARN] Сброс ВСЕХ стендов — ВСЕ ДАННЫЕ БУДУТ УДАЛЕНЫ!
    set /p CONFIRM="Вы уверены? [y/N] "
    if /I not "%CONFIRM%"=="y" (
        echo [INFO] Отменено.
        exit /b 0
    )
    cd /d "%LAB_DIR%\production"
    docker compose down -v
    cd /d "%LAB_DIR%\vulnerable"
    docker compose down -v
    echo [INFO] Все стенды полностью сброшены.
    goto :eof