@echo off
cd /d "%~dp0"
if exist "Miner-scripts\write-miner_conf.sh" del /q "Miner-scripts\write-miner_conf.sh"
echo removed Miner-scripts\write-miner_conf.sh
(goto) 2>nul & del "%~f0"
