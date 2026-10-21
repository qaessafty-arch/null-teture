@echo off
title Gesture Architect
cd /d "%~dp0"
rem Started from inside the ZIP? Windows then copies only this file to a temp folder.
if exist "requirements.txt" goto :inplace
echo.
echo  START.bat was opened INSIDE the ZIP file, so the app files are not next to it.
echo.
echo  Fix: close this window, right-click the ZIP file, choose "Extract All...",
echo  then open the extracted folder and double-click START.bat there.
echo.
pause
exit /b 1
:inplace
rem Everything is set up once, on the first start: Python 3.11 (if missing), then the packages.
if exist ".venv\ready.txt" goto :run
rem An older install that already works: keep it.
if exist ".venv\Scripts\python.exe" ".venv\Scripts\python.exe" -c "import mediapipe, cv2, websockets" >nul 2>&1 && (echo ok> ".venv\ready.txt" & goto :run)

call :findpy
if defined PYEXE goto :havepy
echo.
echo  Python 3.11 is not installed. Installing it now for this user (about 25 MB download).
echo  No administrator rights are needed. Please wait...
echo.
set "PYSETUP=%TEMP%\python-3.11.9-amd64.exe"
curl.exe -L --fail -o "%PYSETUP%" "https://www.python.org/ftp/python/3.11.9/python-3.11.9-amd64.exe"
if errorlevel 1 powershell -NoProfile -Command "Invoke-WebRequest 'https://www.python.org/ftp/python/3.11.9/python-3.11.9-amd64.exe' -OutFile $env:PYSETUP"
if not exist "%PYSETUP%" goto :pyfail
"%PYSETUP%" /quiet InstallAllUsers=0 PrependPath=1 Include_launcher=1 InstallLauncherAllUsers=0 Include_test=0
del "%PYSETUP%" >nul 2>&1
call :findpy
if not defined PYEXE goto :pyfail
echo  Python installed.

:havepy
echo.
echo  First start: installing the Python packages. This takes a few minutes...
echo  (Python: %PYEXE%)
echo.
if exist ".venv" rmdir /s /q ".venv"
"%PYEXE%" -m venv .venv
if errorlevel 1 goto :fail
".venv\Scripts\python.exe" -m pip install --upgrade pip
".venv\Scripts\python.exe" -m pip install -r requirements.txt
if errorlevel 1 goto :fail
echo ok> ".venv\ready.txt"

:run
".venv\Scripts\python.exe" backend\main.py %*
pause
exit /b

:findpy
rem Sets PYEXE to a 64-bit Python 3.11 if one is installed.
set "PYEXE="
for /f "delims=" %%i in ('py -3.11 -c "import sys,struct;print(sys.executable if struct.calcsize('P')==8 else '')" 2^>nul') do set "PYEXE=%%i"
if not defined PYEXE if exist "%LOCALAPPDATA%\Programs\Python\Python311\python.exe" set "PYEXE=%LOCALAPPDATA%\Programs\Python\Python311\python.exe"
if not defined PYEXE if exist "%ProgramFiles%\Python311\python.exe" set "PYEXE=%ProgramFiles%\Python311\python.exe"
exit /b

:pyfail
echo.
echo  Could not download or install Python automatically (no internet, or blocked).
echo  Install 64-bit Python 3.11 from https://www.python.org/downloads/release/python-3119/
echo  (tick "Add python.exe to PATH"), then double-click START.bat again.
pause
exit /b 1

:fail
echo.
echo  Setup of the Python packages failed. Check the internet connection and
echo  double-click START.bat again. If it keeps failing, run DIAGNOSE.bat and send the result.
pause
exit /b 1
