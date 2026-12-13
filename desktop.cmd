@echo off
setlocal
if not exist "%~dp0.venv\Scripts\pythonw.exe" (
    echo Project virtual environment is missing. See README.md.
    pause
    exit /b 1
)
"%~dp0.venv\Scripts\python.exe" -c "from PySide6 import QtQuick" >nul 2>&1
if errorlevel 1 (
    echo Qt Quick is missing. Install requirements-lock.txt as described in README.md.
    pause
    exit /b 1
)
start "" "%~dp0.venv\Scripts\pythonw.exe" "%~dp0desktop.py"
