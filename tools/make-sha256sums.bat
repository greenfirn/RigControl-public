@echo off
cd /d "%~dp0.."
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0make-sha256sums.ps1" %*
echo.
timeout /t 10
