@echo off
cd /d "%~dp0"
if not exist ".venv\Scripts\pythonw.exe" (
    echo Run build-notifier.bat first ^( it creates the python environment ^).
    pause
    exit /b 1
)
start "" ".venv\Scripts\pythonw.exe" "%~dp0rigcontrol_notifier.py"
