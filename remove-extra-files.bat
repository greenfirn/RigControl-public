@echo off
cd /d "%~dp0"
if exist "Miner-scripts\write-api.conf" del /q "Miner-scripts\write-api.conf"
echo removed Miner-scripts\write-api.conf
if exist "images\wildrig-ng-worker-name.png" del /q "images\wildrig-ng-worker-name.png"
echo removed images\wildrig-ng-worker-name.png
if exist "themes\Alien (Nostromo)-icons.json" del /q "themes\Alien (Nostromo)-icons.json"
echo removed themes\Alien (Nostromo)-icons.json
echo.
echo updating SHA256SUMS
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\make-sha256sums.ps1"
timeout /t 10
(goto) 2>nul & del "%~f0"
