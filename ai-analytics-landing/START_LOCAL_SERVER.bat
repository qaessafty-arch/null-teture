@echo off
title AETHER AI Analytics - Local Dev Server
cd /d "%~dp0"
echo ========================================================
echo   Starting Local Server at http://localhost:4100
echo ========================================================
start http://localhost:4100
node server.js
pause
