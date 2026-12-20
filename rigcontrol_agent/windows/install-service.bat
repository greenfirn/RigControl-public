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
if not defined NSSM call :getnssm
if not defined NSSM (
    echo ERROR: nssm.exe is not available. Get the NSSM 2.24-101 pre-release by hand from https://nssm.cc/download ^( the 2.24 release fails to start services on Windows 10 and later ^), copy win64\nssm.exe into %DIR% and run this again.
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
if errorlevel 1 goto svcfree
echo The service %SVC% exists, replacing it.
echo == stopping the service ^( the agent is asked to exit, the miners keep running ^) ==
start "" /b cmd /c "net stop %SVC% >nul 2>&1"
timeout /t 2 /nobreak >nul
echo.> "%DIR%\stop.request"
set "WAITN=0"
:waitold
powershell -NoProfile -Command "if (Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like '*rigcontrol_agent_win.py*' -and $_.ProcessId -ne $PID -and $_.Name -notlike 'nssm*' }) { exit 1 }"
if not errorlevel 1 goto oldgone
set /a WAITN+=1
if %WAITN% GEQ 20 goto oldstuck
timeout /t 1 /nobreak >nul
goto waitold
:oldstuck
echo the agent did not exit in 20 seconds, ending it ...
powershell -NoProfile -Command "Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like '*rigcontrol_agent_win.py*' -and $_.ProcessId -ne $PID } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
:oldgone
del /q "%DIR%\stop.request" >nul 2>&1
"%NSSM%" remove %SVC% confirm
:svcfree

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
set "TRAYOK=0"
set "TRAYEXE=%DIR%\RigControl Tray.exe"
if exist "%TRAYEXE%" set "TRAYOK=1"
if exist "%DIR%\rigcontrol_tray.py" if exist "%DIR%\.venv\Scripts\pythonw.exe" set "TRAYOK=1"
if "%TRAYOK%"=="1" ( "%NSSM%" set %SVC% Start SERVICE_DEMAND_START ) else ( "%NSSM%" set %SVC% Start SERVICE_AUTO_START )
"%NSSM%" set %SVC% AppEnvironmentExtra PYTHONUNBUFFERED=1 PYTHONIOENCODING=utf-8
"%NSSM%" set %SVC% AppStdout "%DIR%\logs\agent.log"
"%NSSM%" set %SVC% AppStderr "%DIR%\logs\agent.log"
"%NSSM%" set %SVC% AppRotateFiles 1
"%NSSM%" set %SVC% AppRotateOnline 1
"%NSSM%" set %SVC% AppRotateBytes 5000000
"%NSSM%" set %SVC% AppExit Default Restart
"%NSSM%" set %SVC% AppRestartDelay 5000
"%NSSM%" set %SVC% AppThrottle 10000
"%NSSM%" set %SVC% AppStopMethodConsole 4000
"%NSSM%" start %SVC%
if "%TRAYOK%"=="1" sc sdset %SVC% "D:(A;;CCLCSWRPWPDTLOCRRC;;;SY)(A;;CCDCLCSWRPWPDTLOCRSDRCWDWO;;;BA)(A;;CCLCSWRPWPDTLOCRRC;;;IU)(A;;CCLCSWLOCRRC;;;SU)S:(AU;FA;CCDCLCSWRPWPDTLOCRSDRCWDWO;;;WD)" >nul
echo.
echo Service %SVC% installed and started ^( restarts 5 seconds after the agent exits; with the tray icon app it starts at logon through the tray app, not at boot by itself, disable the tray in Task Manager ^> Startup apps and it does not start ^).
echo Log:  %DIR%\logs\agent.log    follow it with:  powershell Get-Content "%DIR%\logs\agent.log" -Wait -Tail 50

set "TRAYPYW=%DIR%\.venv\Scripts\pythonw.exe"
set "TRAYRUNCMD="
if exist "%TRAYEXE%" set "TRAYRUNCMD=\"%TRAYEXE%\""
if not defined TRAYRUNCMD if exist "%DIR%\rigcontrol_tray.py" if exist "%TRAYPYW%" set "TRAYRUNCMD=\"%TRAYPYW%\" \"%DIR%\rigcontrol_tray.py\""
if defined TRAYRUNCMD (
    echo == installing the tray icon ^( a startup app: Task Manager, Startup apps, can disable it ^) ==
    if not exist "%TRAYEXE%" "%DIR%\.venv\Scripts\python.exe" -m pip install pystray Pillow >nul 2>&1
    powershell -NoProfile -Command "Get-CimInstance Win32_Process | Where-Object { ( $_.CommandLine -like '*rigcontrol_tray.py*' -or $_.Name -eq 'RigControl Tray.exe' ) -and $_.ProcessId -ne $PID } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
    reg delete "HKLM\Software\Microsoft\Windows\CurrentVersion\Run" /v "RigControl Tray" /f >nul 2>&1
    reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Run" /v "RigControl Tray" /t REG_SZ /d "%TRAYRUNCMD%" /f >nul
    if errorlevel 1 ( echo WARNING: could not add the tray icon to the startup apps. ) else ( if exist "%TRAYEXE%" ( explorer.exe "%TRAYEXE%" ) else ( start "" %TRAYRUNCMD% ) )
    if not exist "%TRAYEXE%" echo Tip: build-tray.bat makes "RigControl Tray.exe" so Windows shows that name instead of "python" in the tray settings.
)
echo Stop / start:  net stop %SVC%   /   net start %SVC%      Remove: remove-service.bat
echo update.bat stops and starts the service for you ^( run it as administrator ^).
echo The miners are started by the service too ^( no window you can see, set MINER_CONSOLE=0 in rigcontrol_agent.conf to write their output to miner-control\logs\miner-^<slot^>.log ^).
pause
exit /b 0

:getnssm
rem downloads the NSSM 2.24-101 pre-release from nssm.cc, checks its SHA1 ( the one listed on nssm.cc/builds ) and copies win64\nssm.exe next to this file
set "NZIP=nssm-2.24-101-g897c7ad.zip"
set "NDIR=nssm-2.24-101-g897c7ad"
set "NSHA1=ca2f6782a05af85facf9b620e047b01271edd11d"
echo nssm.exe not found, downloading the NSSM 2.24-101 pre-release from nssm.cc ...
curl.exe -fsSL "https://nssm.cc/ci/%NZIP%" -o "%DIR%\%NZIP%"
if errorlevel 1 goto :getnssm_fail
set "GOT="
for /f "skip=1 tokens=*" %%H in ('certutil -hashfile "%DIR%\%NZIP%" SHA1') do if not defined GOT set "GOT=%%H"
set "GOT=%GOT: =%"
if /i not "%GOT%"=="%NSHA1%" goto :getnssm_badsha
tar -xf "%DIR%\%NZIP%" -C "%DIR%" "%NDIR%/win64/nssm.exe"
if errorlevel 1 goto :getnssm_fail
copy /y "%DIR%\%NDIR%\win64\nssm.exe" "%DIR%\nssm.exe" >nul
rmdir /s /q "%DIR%\%NDIR%" >nul 2>&1
del /q "%DIR%\%NZIP%" >nul 2>&1
if exist "%DIR%\nssm.exe" set "NSSM=%DIR%\nssm.exe"
if defined NSSM echo nssm.exe downloaded, sha1 ok
goto :eof
:getnssm_badsha
echo ERROR: the download does not match the SHA1 listed on nssm.cc ^( got %GOT% ^), it was deleted.
del /q "%DIR%\%NZIP%" >nul 2>&1
goto :eof
:getnssm_fail
echo ERROR: could not download or unpack %NZIP% from nssm.cc.
del /q "%DIR%\%NZIP%" >nul 2>&1
goto :eof
