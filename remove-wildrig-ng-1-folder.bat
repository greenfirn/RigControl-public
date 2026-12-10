@echo off
rem run from the repo root: removes the old wildrig-ng 1 folder ( the files are now in the wildrig-ng folder itself )
if exist "Miner-scripts\Container-images\wildrig-ng\1" rmdir /s /q "Miner-scripts\Container-images\wildrig-ng\1"
echo done
