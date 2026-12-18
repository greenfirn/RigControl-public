@echo off
title RigControl - stop miners and fans
cd /d "%~dp0"
set "DIR=%~dp0"
set "DIR=%DIR:~0,-1%"
set "PY=%DIR%\.venv\Scripts\python.exe"

echo == checking the agent is not running ==
powershell -NoProfile -Command "if (Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like '*rigcontrol_agent_win.py*' }) { exit 1 }"
if errorlevel 1 goto agentrunning

echo == stopping the miners and the fan curve ==
powershell -NoProfile -Command "$m=[IO.Path]::GetFullPath('%DIR%\miners'); $me=$PID; $n=0; Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -ne $me -and ( ( $_.ExecutablePath -and $_.ExecutablePath.StartsWith($m, 'OrdinalIgnoreCase') ) -or ( $_.CommandLine -and $_.CommandLine -like '*rigcontrol_fan_curve_win.py*' ) ) } | ForEach-Object { $n++; Write-Host ('stopping '+$_.Name+' pid '+$_.ProcessId); Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }; if (-not $n) { Write-Host 'no miner or fan curve was running' }"
del /q "%DIR%\miner-control\pids\*.pid" >nul 2>&1
timeout /t 2 /nobreak >nul

echo == fans back to automatic ==
if not exist "%PY%" goto nopy
if not exist "%DIR%\py-nvtool.py" goto nopy
"%PY%" "%DIR%\py-nvtool.py" --setfan 0
goto done

:nopy
echo WARNING: py-nvtool.py or the .venv was not found, the fans were not reset.

:done
echo.
echo Done. The miners and the fan curve are stopped and the fans are on automatic control.
echo The agent was not touched. Start it again with run.bat ^( or start-service.bat ^), the slots that were running start again.
pause
exit /b 0

:agentrunning
echo.
echo The agent is running, it would start the miners again. Use kill-service.bat ^( service ^) or close the agent window first.
pause
exit /b 1
