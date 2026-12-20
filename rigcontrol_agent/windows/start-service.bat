@echo off
title RigControl Agent - start the Windows service
cd /d "%~dp0"
set "SVC=rigcontrol-agent"

net session >nul 2>&1
if errorlevel 1 (
    echo ERROR: run this as administrator ^( right click, Run as administrator ^).
    pause
    exit /b 1
)
sc query %SVC% >nul 2>&1
if errorlevel 1 (
    echo ERROR: the service %SVC% is not installed, run install-service.bat first.
    pause
    exit /b 1
)

echo == enabling the %SVC% service ^( starts at boot ^) ==
reg query "HKCU\Software\Microsoft\Windows\CurrentVersion\Run" /v "RigControl Tray" >nul 2>&1
if errorlevel 1 reg query "HKLM\Software\Microsoft\Windows\CurrentVersion\Run" /v "RigControl Tray" >nul 2>&1
if errorlevel 1 ( sc config %SVC% start= auto ) else ( sc config %SVC% start= demand )
if errorlevel 1 (
    echo ERROR: could not enable the service.
    pause
    exit /b 1
)
echo == starting the %SVC% service ==
net start %SVC%
echo.
echo The agent starts the slots that were running again. Log: logs\agent.log
pause
exit /b 0
