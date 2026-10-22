@echo off
title Rasel Real Estate Management WebApp
echo ======================================================================
echo           RASEL REAL ESTATE MANAGEMENT SYSTEM
echo       سیستەمی پیشەیی بەڕێوەبردنی موڵکەکانی ڕاسێل
echo ======================================================================
echo.
echo Starting WebApp on http://localhost:3000 ...
echo Master PIN: rasel2026
echo.

cd /d "%~dp0rasel-real-estate"

start "" "http://localhost:3000"
npm start

pause
