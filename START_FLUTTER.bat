@echo off
title Gesture Architect - Flutter Edition
cd /d "%~dp0"

echo ======================================================================
echo                GESTURE ARCHITECT - FLUTTER EDITION
echo ======================================================================
echo.

rem Start the Python hand tracking backend & HTTP server
if exist "gesture-architect\backend\main.py" (
    echo Starting Gesture Tracking Backend and Web Server...
    if exist "gesture-architect\.venv\Scripts\python.exe" (
        start "Gesture Architect Backend" "gesture-architect\.venv\Scripts\python.exe" gesture-architect\backend\main.py
    ) else (
        start "Gesture Architect Backend" python gesture-architect\backend\main.py
    )
) else (
    echo Python backend folder not found.
    pause
    exit /b 1
)

echo.
echo Gesture Architect Flutter Edition is opening in your default browser.
echo URL: http://127.0.0.1:8000/
echo.
timeout /t 2 /nobreak >nul
start http://127.0.0.1:8000/
