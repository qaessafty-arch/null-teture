@echo off
title Gesture Architect - self-check
cd /d "%~dp0"
if exist ".venv\Scripts\python.exe" (".venv\Scripts\python.exe" backend\diagnose.py) else (py -3.11 backend\diagnose.py)
pause
