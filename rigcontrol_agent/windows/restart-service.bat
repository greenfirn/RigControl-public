@echo off
title RigControl Agent - restart the Windows service
cd /d "%~dp0"
set "DIR=%~dp0"
set "DIR=%DIR:~0,-1%"
set "SVC=rigcontrol-agent"
set "NOPAUSE="
if /i "%~1"=="--nopause" set "NOPAUSE=1"

net session >nul 2>&1
if errorlevel 1 (
    echo ERROR: run this as administrator ^( right click, Run as administrator ^).
    if not defined NOPAUSE timeout /t 10
    exit /b 1
)
sc query %SVC% >nul 2>&1
if errorlevel 1 (
    echo ERROR: the service %SVC% is not installed, run install-service.bat first.
    if not defined NOPAUSE timeout /t 10
    exit /b 1
)

sc query %SVC% | find "RUNNING" >nul
if not errorlevel 1 (
    call "%DIR%\stop-service.bat" --nopause
    if errorlevel 1 (
        echo The service did not stop, not starting it.
        if not defined NOPAUSE timeout /t 10
        exit /b 1
    )
)

echo == starting the %SVC% service ==
net start %SVC%
echo.
echo The service was started ^( its start type was not changed ^). Log: logs\agent.log
if not defined NOPAUSE timeout /t 10
exit /b 0
