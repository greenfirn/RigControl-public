@echo off
title RigControl Agent - stop the Windows service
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

echo == stopping the %SVC% service ^( the agent exits, the miners keep running and are taken over when it starts again ^) ==
start "" /b cmd /c "net stop %SVC% >nul 2>&1"
timeout /t 2 /nobreak >nul
echo.> "%DIR%\stop.request"
set "WAITN=0"
:waitagent
powershell -NoProfile -Command "if (Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like '*rigcontrol_agent_win.py*' -and $_.ProcessId -ne $PID -and $_.Name -notlike 'nssm*' }) { exit 1 }"
if not errorlevel 1 goto agentgone
set /a WAITN+=1
if %WAITN% GEQ 20 goto agentstuck
timeout /t 1 /nobreak >nul
goto waitagent
:agentstuck
echo the agent did not exit in 20 seconds, ending it ...
powershell -NoProfile -Command "Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like '*rigcontrol_agent_win.py*' -and $_.ProcessId -ne $PID } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
:agentgone
del /q "%DIR%\stop.request" >nul 2>&1
set "WAITN=0"
:waitsvc
sc query %SVC% | find "STOPPED" >nul
if not errorlevel 1 goto svcgone
set /a WAITN+=1
if %WAITN% GEQ 10 goto svcstuck
if %WAITN% EQU 4 net stop %SVC% >nul 2>&1
timeout /t 1 /nobreak >nul
goto waitsvc
:svcstuck
echo the service did not reach STOPPED, ending its process ^( the miners keep running ^) ...
for /f "tokens=3" %%P in ('sc queryex %SVC% ^| find "PID"') do if not "%%P"=="0" taskkill /f /t /pid %%P >nul 2>&1
timeout /t 3 /nobreak >nul
sc query %SVC% | find "STOPPED" >nul
if errorlevel 1 (
    echo ERROR: the service is still not stopped, check it with: sc queryex %SVC%
    if not defined NOPAUSE timeout /t 10
    exit /b 1
)
:svcgone
echo.
echo The service is stopped. The miners were not touched ^( stop them with the tray icon or kill-service.bat ^). Start it again with restart-service.bat.
if not defined NOPAUSE timeout /t 10
exit /b 0
