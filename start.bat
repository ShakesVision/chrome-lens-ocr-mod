@echo off
title Chrome Lens OCR - Web UI

echo.
echo ================================================
echo   Chrome Lens OCR - Web UI Setup
echo ================================================
echo.

:: Check if Node.js is installed
where node >nul 2>nul
if %ERRORLEVEL% NEQ 0 (
    echo [ERROR] Node.js is not installed or not in PATH.
    echo.
    echo Please install Node.js v20 or higher from:
    echo   https://nodejs.org/
    echo.
    pause
    exit /b 1
)

:: Check Node.js version
for /f "tokens=1 delims=v" %%a in ('node -v') do set NODE_VERSION=%%a
for /f "tokens=1 delims=." %%a in ('node -v') do set NODE_MAJOR=%%a
set NODE_MAJOR=%NODE_MAJOR:v=%

if %NODE_MAJOR% LSS 20 (
    echo [ERROR] Node.js version is too old.
    echo   Current: %NODE_VERSION%
    echo   Required: v20.0.0 or higher
    echo.
    echo Please upgrade Node.js from:
    echo   https://nodejs.org/
    echo.
    pause
    exit /b 1
)

echo [OK] Node.js %NODE_VERSION% detected
echo.

:: Check if node_modules exists
if not exist "node_modules\" (
    echo [INFO] Installing dependencies...
    call npm install
    if %ERRORLEVEL% NEQ 0 (
        echo [ERROR] Failed to install dependencies.
        pause
        exit /b 1
    )
    echo.
)

echo [OK] Dependencies ready
echo.
echo ================================================
echo   Starting Web Server...
echo   Open http://localhost:3847 in your browser
echo ================================================
echo.
echo Press Ctrl+C to stop the server.
echo.

:: Start the server
node web\server.js

pause

