@echo off
rem run from the repo root: removes the old Docker-Events folder ( moved to Miner-scripts\archived\Docker-Events )
if exist "Miner-scripts\Docker-Events" rmdir /s /q "Miner-scripts\Docker-Events"
echo done
