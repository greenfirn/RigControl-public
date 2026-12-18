@echo off
title RigControl Agent - remove the Windows service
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
    echo ERROR: nssm.exe not found, remove it with: sc stop %SVC% ^& sc delete %SVC%
    pause
    exit /b 1
)
sc query %SVC% >nul 2>&1
if errorlevel 1 (
    echo The service %SVC% is not installed.
    pause
    exit /b 0
)
"%NSSM%" stop %SVC%
"%NSSM%" remove %SVC% confirm
echo Service removed. Start the agent with run.bat again if you want it in a window. The logs folder is kept.
pause
exit /b 0
