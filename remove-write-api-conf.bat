@echo off
cd /d "%~dp0"
if exist "Miner-scripts\write-api.conf" del /q "Miner-scripts\write-api.conf"
echo removed Miner-scripts\write-api.conf
(goto) 2>nul & del "%~f0"
