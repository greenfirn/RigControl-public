@echo off
title RigControl Agent - stop everything
cd /d "%~dp0"
set "NOPAUSE="
if /i "%~1"=="--nopause" set "NOPAUSE=1"
set "DIR=%~dp0"
set "DIR=%DIR:~0,-1%"
set "SVC=rigcontrol-agent"
set "PY=%DIR%\.venv\Scripts\python.exe"

net session >nul 2>&1
if errorlevel 1 (
    echo ERROR: run this as administrator ^( right click, Run as administrator ^).
    if not defined NOPAUSE pause
    exit /b 1
)

echo == stopping the miners cleanly, then the agent ^( service %SVC% ^) ==
set "SVCINST=0"
sc query %SVC% >nul 2>&1
if not errorlevel 1 set "SVCINST=1"
if "%SVCINST%"=="0" echo the service %SVC% is not installed, stopping what is running anyway
set "TRAYRUN="
reg query "HKCU\Software\Microsoft\Windows\CurrentVersion\Run" /v "RigControl Tray" >nul 2>&1
if errorlevel 1 reg query "HKLM\Software\Microsoft\Windows\CurrentVersion\Run" /v "RigControl Tray" >nul 2>&1
if not errorlevel 1 set "TRAYRUN=1"
if "%SVCINST%"=="1" if defined TRAYRUN sc config %SVC% start= demand
if "%SVCINST%"=="1" if not defined TRAYRUN sc config %SVC% start= disabled
if "%SVCINST%"=="1" start "" /b cmd /c "net stop %SVC% >nul 2>&1"
timeout /t 2 /nobreak >nul
echo miners> "%DIR%\stop.request"
set "WAITN=0"
:waitagent
powershell -NoProfile -Command "if (Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like '*rigcontrol_agent_win.py*' -and $_.ProcessId -ne $PID -and $_.Name -notlike 'nssm*' }) { exit 1 }"
if not errorlevel 1 goto agentgone
set /a WAITN+=1
if %WAITN% GEQ 45 goto agentstuck
if %WAITN% EQU 1 echo waiting for the agent to stop the miners ^( Ctrl+C, then the GPU reset if the flightsheet asks for it ^) ...
timeout /t 1 /nobreak >nul
goto waitagent
:agentstuck
echo the agent did not stop in 45 seconds ^( an agent from before this version does not know stop.request ^), ending what is left ...
:agentgone
del /q "%DIR%\stop.request" >nul 2>&1

echo == making sure nothing is left: miners, fan curve and agent ==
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
if not defined NOPAUSE pause
exit /b 0
