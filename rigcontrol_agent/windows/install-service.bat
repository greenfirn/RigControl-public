@echo off
title RigControl Agent - install the Windows service
cd /d "%~dp0"
set "DIR=%~dp0"
set "DIR=%DIR:~0,-1%"
set "SVC=rigcontrol-agent"

net session >nul 2>&1
if errorlevel 1 (
    echo ERROR: run this as administrator ^( right click, Run as administrator ^).
    pause
    exit /b 1
)

set "NSSM="
if exist "%DIR%\nssm.exe" set "NSSM=%DIR%\nssm.exe"
if not defined NSSM for %%P in (nssm.exe) do set "NSSM=%%~$PATH:P"
if not defined NSSM if exist "C:\nssm\nssm.exe" set "NSSM=C:\nssm\nssm.exe"
if not defined NSSM (
    echo ERROR: nssm.exe not found. Download NSSM from https://nssm.cc/download, copy win64\nssm.exe into %DIR% ^( or C:\nssm ^) and run this again.
    pause
    exit /b 1
)

set "PY=%DIR%\.venv\Scripts\python.exe"
if not exist "%PY%" (
    echo ERROR: %PY% not found. Run run.bat once ^( it creates the .venv and installs the packages ^), close it, then run this again.
    pause
    exit /b 1
)

powershell -NoProfile -Command "if (Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like '*rigcontrol_agent_win.py*' -and $_.ProcessId -ne $PID -and $_.Name -notlike 'nssm*' }) { exit 1 }"
if errorlevel 1 (
    sc query %SVC% >nul 2>&1
    if errorlevel 1 (
        echo ERROR: the agent is running in a window ^( run.bat ^), close it first, then run this again.
        pause
        exit /b 1
    )
)

sc query %SVC% >nul 2>&1
if not errorlevel 1 (
    echo The service %SVC% exists, replacing it.
    "%NSSM%" stop %SVC% >nul 2>&1
    "%NSSM%" remove %SVC% confirm
)

mkdir "%DIR%\logs" >nul 2>&1
"%NSSM%" install %SVC% "%PY%" rigcontrol_agent_win.py
if errorlevel 1 (
    echo ERROR: nssm install failed.
    pause
    exit /b 1
)
"%NSSM%" set %SVC% AppDirectory "%DIR%"
"%NSSM%" set %SVC% DisplayName "RigControl Agent"
"%NSSM%" set %SVC% Description "RigControl worker agent: telemetry, miner control, fan curve"
"%NSSM%" set %SVC% Start SERVICE_AUTO_START
"%NSSM%" set %SVC% AppEnvironmentExtra PYTHONUNBUFFERED=1 PYTHONIOENCODING=utf-8
"%NSSM%" set %SVC% AppStdout "%DIR%\logs\agent.log"
"%NSSM%" set %SVC% AppStderr "%DIR%\logs\agent.log"
"%NSSM%" set %SVC% AppRotateFiles 1
"%NSSM%" set %SVC% AppRotateOnline 1
"%NSSM%" set %SVC% AppRotateBytes 5000000
"%NSSM%" set %SVC% AppExit Default Restart
"%NSSM%" set %SVC% AppRestartDelay 5000
"%NSSM%" set %SVC% AppThrottle 10000
"%NSSM%" set %SVC% AppStopMethodConsole 15000
"%NSSM%" start %SVC%
echo.
echo Service %SVC% installed and started ^( starts at boot, restarts 5 seconds after the agent exits ^).
echo Log:  %DIR%\logs\agent.log    follow it with:  powershell Get-Content "%DIR%\logs\agent.log" -Wait -Tail 50
echo Stop / start:  net stop %SVC%   /   net start %SVC%      Remove: remove-service.bat
echo update.bat stops and starts the service for you ^( run it as administrator ^).
echo The miners are started by the service too ^( no window you can see, set MINER_CONSOLE=0 in rigcontrol_agent.conf to write their output to miner-control\logs\miner-^<slot^>.log ^).
pause
exit /b 0
