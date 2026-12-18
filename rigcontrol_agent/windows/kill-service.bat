@echo off
title RigControl Agent - stop everything
cd /d "%~dp0"
set "DIR=%~dp0"
set "DIR=%DIR:~0,-1%"
set "SVC=rigcontrol-agent"
set "PY=%DIR%\.venv\Scripts\python.exe"

net session >nul 2>&1
if errorlevel 1 (
    echo ERROR: run this as administrator ^( right click, Run as administrator ^).
    pause
    exit /b 1
)

echo == disabling and stopping the %SVC% service ==
sc query %SVC% >nul 2>&1
if errorlevel 1 (
    echo the service %SVC% is not installed, stopping what is running anyway
) else (
    sc config %SVC% start= disabled
    net stop %SVC%
)

echo == stopping the miners, the fan curve and the agent ==
powershell -NoProfile -Command "$m=[IO.Path]::GetFullPath('%DIR%\miners'); $me=$PID; Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -ne $me -and ( ( $_.ExecutablePath -and $_.ExecutablePath.StartsWith($m, 'OrdinalIgnoreCase') ) -or ( $_.CommandLine -and ( $_.CommandLine -like '*rigcontrol_fan_curve_win.py*' -or $_.CommandLine -like '*rigcontrol_agent_win.py*' ) ) ) } | ForEach-Object { Write-Host ('stopping '+$_.Name+' pid '+$_.ProcessId); Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
del /q "%DIR%\miner-control\pids\*.pid" >nul 2>&1
timeout /t 2 /nobreak >nul

echo == fans back to automatic ==
if exist "%PY%" if exist "%DIR%\py-nvtool.py" (
    "%PY%" "%DIR%\py-nvtool.py" --setfan 0
) else (
    echo WARNING: py-nvtool.py or the .venv was not found, the fans were not reset.
)
echo.
echo Done. The miners, the fan curve and the agent are stopped, the fans are on automatic control and the service is disabled ^( it does not start at boot ^).
echo To use it again run start-service.bat ^( it enables the service and starts it, the slots that were running are started again ^)
pause
exit /b 0
