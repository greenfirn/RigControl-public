@echo off
set "RAWB=https://raw.githubusercontent.com/greenfirn/RigControl-public/main"
if defined RIGCONTROL_RAW_BASE set "RAWB=%RIGCONTROL_RAW_BASE%"
title RigControl Agent Update
cd /d "%~dp0"
set "HERE=%~dp0"
set "UPD=%~dp0update"
set "FAIL=0"

set "NOSTART=0"
set "NOPAUSE="
set "LOCAL=0"
set "FRESH=0"
set "INSTALL=0"
set "RC_SERVER="
set "RC_USER="
set "RC_PASS="

:parse
if "%~1"=="" goto parsed
if /i "%~1"=="--install" (
    set "INSTALL=1"
    shift
    goto parse
)
if /i "%~1"=="--server" (
    set "RC_SERVER=%~2"
    shift
    shift
    goto parse
)
if /i "%~1"=="--user" (
    set "RC_USER=%~2"
    shift
    shift
    goto parse
)
if /i "%~1"=="--pass" (
    set "RC_PASS=%~2"
    shift
    shift
    goto parse
)
if /i "%~1"=="--local" (
    set "LOCAL=1"
    shift
    goto parse
)
if /i "%~1"=="/local" (
    set "LOCAL=1"
    shift
    goto parse
)
if /i "%~1"=="--nopause" (
    set "NOPAUSE=1"
    shift
    goto parse
)
if /i "%~1"=="--no-start" (
    set "NOSTART=1"
    shift
    goto parse
)
if /i "%~1"=="/nostart" (
    set "NOSTART=1"
    shift
    goto parse
)
echo ERROR: unknown option %~1
echo Usage: update.bat [--install --server IP --user NAME --pass PASSWORD] [--local] [--no-start] [--nopause]
if not defined NOPAUSE timeout /t 30
exit /b 1

:parsed
if not exist "%HERE%rigcontrol_agent.conf" set "FRESH=1"
if "%INSTALL%"=="1" set "FRESH=1"
set "HAVEFLAGS=0"
if defined RC_SERVER set "HAVEFLAGS=1"
if defined RC_USER set "HAVEFLAGS=1"
if defined RC_PASS set "HAVEFLAGS=1"
if "%FRESH%"=="0" if "%HAVEFLAGS%"=="1" (
    echo ERROR: --server, --user and --pass are only for a new install, add --install. Nothing was changed.
    if not defined NOPAUSE timeout /t 30
    exit /b 1
)
if "%INSTALL%"=="1" if exist "%HERE%rigcontrol_agent.conf" (
    echo WARNING: --install replaces your rigcontrol_agent.conf with a new one, the old one is saved in the backup folder.
)

if exist ".venv\Scripts\python.exe" (
    set "PY=.venv\Scripts\python.exe"
) else (
    py -3.11 --version >nul 2>&1
    if not errorlevel 1 (
        set "PY=py -3.11"
    ) else (
        set "PY=python"
    )
)
%PY% --version >nul 2>&1
if errorlevel 1 (
    echo ERROR: Python was not found, nothing was changed.
    if not defined NOPAUSE timeout /t 30
    exit /b 1
)

if "%LOCAL%"=="1" (
    echo == using the files already in the update folder ==
) else (
    curl.exe --version >nul 2>&1
    if errorlevel 1 (
        echo ERROR: curl.exe not found, it comes with Windows 10 and later. Nothing was changed.
        if not defined NOPAUSE timeout /t 30
        exit /b 1
    )
    echo == downloading the files from GitHub into the update folder ==
    mkdir "%UPD%" >nul 2>&1
    set "DLFAIL=0"
    set "SUMS_OK=0"
    curl.exe %RIGCONTROL_CURL_OPTS% -fsSL "%RAWB%/SHA256SUMS" -o "%UPD%\SHA256SUMS"
    if not errorlevel 1 set "SUMS_OK=1"
    for %%N in (rigcontrol_agent_win.py rigcontrol_telemetry.py requirements.txt rigcontrol_agent.conf rigcontrol_cmd.bat run.bat get-client-cert.bat command-signing-set.ps1 update_merge.py install-service.bat remove-service.bat kill-service.bat kill-miners-fans.bat start-service.bat stop-service.bat restart-service.bat build-tray.bat update-tray.bat update-files.bat tray-version.txt rigcontrol_tray.py rigcontrol_tray.ico get-update.bat update.bat) do (
        curl.exe %RIGCONTROL_CURL_OPTS% -fsSL "%RAWB%/rigcontrol_agent/windows/%%N" -o "%UPD%\%%N"
        if errorlevel 1 (
            echo FAILED to download %%N
            set "DLFAIL=1"
        ) else (
            call :verify "%%N"
            if errorlevel 1 set "DLFAIL=1"
        )
    )
    mkdir "%UPD%\miner-control" >nul 2>&1
    for %%N in (rigcontrol_miner_control_win.py rigcontrol_scheduler_win.py) do (
        curl.exe %RIGCONTROL_CURL_OPTS% -fsSL "%RAWB%/rigcontrol_agent/windows/miner-control/%%N" -o "%UPD%\miner-control\%%N"
        if errorlevel 1 (
            echo FAILED to download miner-control\%%N
            set "DLFAIL=1"
        ) else (
            call :verify "miner-control\%%N" "rigcontrol_agent/windows/miner-control/%%N"
            if errorlevel 1 set "DLFAIL=1"
        )
    )
    mkdir "%UPD%\fan" >nul 2>&1
    for %%N in (rigcontrol_fan_control_win.py rigcontrol_fan_curve_win.py) do (
        curl.exe %RIGCONTROL_CURL_OPTS% -fsSL "%RAWB%/rigcontrol_agent/windows/fan/%%N" -o "%UPD%\fan\%%N"
        if errorlevel 1 (
            echo FAILED to download fan\%%N
            set "DLFAIL=1"
        ) else (
            call :verify "fan\%%N" "rigcontrol_agent/windows/fan/%%N"
            if errorlevel 1 set "DLFAIL=1"
        )
    )
    curl.exe %RIGCONTROL_CURL_OPTS% -fsSL "%RAWB%/py-nvtool/py-nvtool.py" -o "%UPD%\py-nvtool.py"
    if errorlevel 1 (
        echo FAILED to download py-nvtool.py
        set "DLFAIL=1"
    ) else (
        call :verify "py-nvtool.py" "py-nvtool/py-nvtool.py"
        if errorlevel 1 set "DLFAIL=1"
    )
    curl.exe %RIGCONTROL_CURL_OPTS% -fsSL "%RAWB%/tools/rigtune/rigtune.py" -o "%UPD%\rigtune.py"
    if errorlevel 1 (
        echo FAILED to download rigtune.py
        set "DLFAIL=1"
    ) else (
        call :verify "rigtune.py" "tools/rigtune/rigtune.py"
        if errorlevel 1 set "DLFAIL=1"
    )
)
if "%DLFAIL%"=="1" (
    echo ERROR: download failed or a file does not match SHA256SUMS, nothing was changed. Run it again, right after a push GitHub can serve an old copy for a moment ^( SHA256SUMS is made by tools\make-sha256sums.bat ^).
    if not defined NOPAUSE timeout /t 30
    exit /b 1
)
if not exist "%UPD%\rigcontrol_agent_win.py" (
    echo ERROR: %UPD%\rigcontrol_agent_win.py not found, nothing was changed.
    if not defined NOPAUSE timeout /t 30
    exit /b 1
)

set "MERGE=%UPD%\update_merge.py"
if not exist "%MERGE%" set "MERGE=%HERE%update_merge.py"
if not exist "%MERGE%" (
    echo ERROR: update_merge.py not found in the update folder or here, nothing was changed.
    if not defined NOPAUSE timeout /t 30
    exit /b 1
)

for /f %%T in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmmss"') do set "STAMP=%%T"
set "BAK=%HERE%backup\%STAMP%"
mkdir "%BAK%" >nul 2>&1

if "%FRESH%"=="0" if exist "%UPD%\rigcontrol_agent.conf" if exist "%HERE%rigcontrol_agent.conf" (
    echo == applying your current settings to the new rigcontrol_agent.conf ==
    %PY% "%MERGE%" settings-merge "%HERE%rigcontrol_agent.conf" "%UPD%\rigcontrol_agent.conf"
    if errorlevel 1 (
        echo ERROR: could not apply your current settings to the new config, nothing was changed.
        if not defined NOPAUSE timeout /t 30
        exit /b 1
    )
)
if exist "%UPD%\rigcontrol_telemetry.py" if exist "%HERE%rigcontrol_telemetry.py" (
    echo == applying your flags to the new rigcontrol_telemetry.py ==
    %PY% "%MERGE%" flags-merge "%HERE%rigcontrol_telemetry.py" "%UPD%\rigcontrol_telemetry.py"
    if errorlevel 1 (
        echo ERROR: could not apply your flags to the new rigcontrol_telemetry.py, nothing was changed.
        if not defined NOPAUSE timeout /t 30
        exit /b 1
    )
)

if "%HAVEFLAGS%"=="1" (
    if not exist "%UPD%\rigcontrol_agent.conf" (
        echo ERROR: no rigcontrol_agent.conf in the update folder to set the server, user and password in, nothing was changed.
        if not defined NOPAUSE timeout /t 30
        exit /b 1
    )
    echo == setting server, user and password in the new rigcontrol_agent.conf ==
    %PY% "%MERGE%" conf-set "%UPD%\rigcontrol_agent.conf"
    if errorlevel 1 (
        echo ERROR: could not set them, nothing was changed.
        if not defined NOPAUSE timeout /t 30
        exit /b 1
    )
)

echo.
set "SVCNAME=rigcontrol-agent"
set "ISSVC=0"
sc query %SVCNAME% >nul 2>&1
if not errorlevel 1 set "ISSVC=1"
if not "%ISSVC%"=="1" goto svcstopped
net session >nul 2>&1
if errorlevel 1 (
    echo ERROR: run update.bat as administrator ^( right click, Run as administrator ^), the %SVCNAME% service can not be stopped otherwise. Nothing was changed.
    if not defined NOPAUSE timeout /t 30
    exit /b 1
)
echo Stopping the %SVCNAME% service...
set "NSSMEXE="
if exist "%HERE%nssm.exe" set "NSSMEXE=%HERE%nssm.exe"
if not defined NSSMEXE for %%P in (nssm.exe) do set "NSSMEXE=%%~$PATH:P"
if not defined NSSMEXE if exist "C:\nssm\nssm.exe" set "NSSMEXE=C:\nssm\nssm.exe"
if defined NSSMEXE "%NSSMEXE%" set %SVCNAME% AppStopMethodConsole 4000 >nul 2>&1
del /q "%HERE%netstop.log" >nul 2>&1
start "" /b cmd /c net stop %SVCNAME% ^> "%HERE%netstop.log" 2^>^&1
timeout /t 2 /nobreak >nul
echo stop> "%HERE%stop.request"
set "WAITN=0"
:waitsvc
sc query %SVCNAME% | find "STOPPED" >nul
if not errorlevel 1 goto svcstopped
set /a WAITN+=1
if %WAITN% EQU 3 if exist "%HERE%stop.request" echo The agent has not picked up stop.request yet ^( an agent without the stop watcher ignores it ^)
if %WAITN% EQU 3 if not exist "%HERE%stop.request" echo The agent took the stop request.
if %WAITN% EQU 3 echo --- net stop said:
if %WAITN% EQU 3 type "%HERE%netstop.log" 2>nul
if %WAITN% EQU 3 echo --- service state:
if %WAITN% EQU 3 sc query %SVCNAME% | find "STATE"
if %WAITN% EQU 3 echo NSSM is not finishing the stop, ending the agent process and the service host ^( the miners keep running ^) ...
if %WAITN% EQU 3 powershell -NoProfile -Command "$me=$PID; Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -ne $me -and $_.Name -notlike 'nssm*' -and $_.CommandLine -like '*rigcontrol_agent_win.py*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
if %WAITN% EQU 3 for /f "tokens=3" %%P in ('sc queryex %SVCNAME% ^| find "PID"') do if not "%%P"=="0" taskkill /f /pid %%P >nul 2>&1
if %WAITN% GEQ 12 goto svcstuck
if %WAITN% EQU 1 echo Waiting for the service to finish stopping ...
set /a RETRYN=%WAITN% %% 4
if %RETRYN% EQU 0 net stop %SVCNAME% >nul 2>&1
timeout /t 1 /nobreak >nul
goto waitsvc
:svcstuck
echo --- net stop said:
type "%HERE%netstop.log" 2>nul
echo --- service state:
sc query %SVCNAME% | find "STATE"
echo The service is still not stopped after 12 seconds, ending its process ...
for /f "tokens=3" %%P in ('sc queryex %SVCNAME% ^| find "PID"') do if not "%%P"=="0" taskkill /f /t /pid %%P >nul 2>&1
timeout /t 3 /nobreak >nul
sc query %SVCNAME% | find "STOPPED" >nul
if errorlevel 1 (
    echo ERROR: the %SVCNAME% service did not stop. Nothing was changed. Check it with: sc query %SVCNAME%
    if not defined NOPAUSE timeout /t 30
    exit /b 1
)
:svcstopped
del /q "%HERE%stop.request" >nul 2>&1
echo Stopping the agent...
powershell -NoProfile -Command "$me=$PID; $run='*'+'%HERE%'+'run.bat*'; $f={ @(Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -ne $me -and $_.CommandLine -and ( $_.CommandLine -like '*rigcontrol_agent_win.py*' -or ( $_.Name -eq 'cmd.exe' -and $_.CommandLine -like $run ) ) }) }; for($i=0;$i -lt 6;$i++){ $p=& $f; if(-not $p){break}; foreach($x in $p){ try{ Stop-Process -Id $x.ProcessId -Force -ErrorAction Stop; Write-Host ('stopped '+$x.Name+' pid '+$x.ProcessId) }catch{ Write-Host ('could not stop '+$x.Name+' pid '+$x.ProcessId+': '+$_.Exception.Message) } }; Start-Sleep -Seconds 1 }; if(& $f){ exit 1 }"
if errorlevel 1 (
    echo ERROR: the agent is still running, nothing was changed. Close its window, or run update.bat as administrator if the agent was started as administrator.
    if not defined NOPAUSE timeout /t 30
    exit /b 1
)

echo Copying files, old versions go to %BAK%
for %%F in ("%UPD%\*") do call :one "%%F"
if exist "%UPD%\miner-control\*" (
    mkdir "%HERE%miner-control" >nul 2>&1
    mkdir "%BAK%\miner-control" >nul 2>&1
    for %%F in ("%UPD%\miner-control\*") do call :onesub "miner-control" "%%F"
)
if exist "%UPD%\fan\*" (
    mkdir "%HERE%fan" >nul 2>&1
    mkdir "%BAK%\fan" >nul 2>&1
    for %%F in ("%UPD%\fan\*") do call :onesub "fan" "%%F"
)
del /q "%HERE%rigcontrol_fan_control_win.py" "%HERE%rigcontrol_fan_curve_win.py" "%HERE%rigcontrol_miner_control_win.py" >nul 2>&1

if "%FRESH%"=="0" if exist "%BAK%\rigcontrol_agent.conf" if exist "%UPD%\rigcontrol_agent.conf" (
    %PY% "%MERGE%" settings-verify "%BAK%\rigcontrol_agent.conf" "%HERE%rigcontrol_agent.conf"
    if errorlevel 1 echo The previous config is in %BAK%
)
if exist "%BAK%\rigcontrol_telemetry.py" if exist "%UPD%\rigcontrol_telemetry.py" (
    %PY% "%MERGE%" flags-verify "%BAK%\rigcontrol_telemetry.py" "%HERE%rigcontrol_telemetry.py"
    if errorlevel 1 echo The previous file is in %BAK%
)

if exist ".venv\Scripts\python.exe" (
    echo Updating Python packages...
    ".venv\Scripts\python.exe" -m pip install --upgrade pip
    ".venv\Scripts\python.exe" -m pip install -r requirements.txt
    if errorlevel 1 (
        echo ERROR: pip install failed.
        set "FAIL=1"
    )
) else (
    echo No .venv yet, run.bat creates it and installs the packages on its first start.
)

echo.
if "%FAIL%"=="1" (
    echo Update finished with errors, see above. The agent was not started.
    if not defined NOPAUSE timeout /t 30
    exit /b 1
)
set "ALLFLAGS=0"
if defined RC_SERVER if defined RC_USER if defined RC_PASS set "ALLFLAGS=1"
if "%FRESH%"=="1" if not "%ALLFLAGS%"=="1" (
    echo Install done. The agent was not started, you still need to set your server, user and password:
    echo   1. edit %HERE%rigcontrol_agent.conf and set BROKER_HOST, BROKER_USER and BROKER_PASS
    echo   2. run run.bat to start the agent, it creates the .venv and installs the packages on its first start
    if not defined NOPAUSE timeout /t 30
    exit /b 0
)
if "%FRESH%"=="1" echo Install done, server %RC_SERVER% and user %RC_USER% set, the password is set.
if "%FRESH%"=="0" echo Update done.
if "%NOSTART%"=="1" (
    if "%ISSVC%"=="1" (echo Not started, run net start %SVCNAME% to start the agent service.) else (echo Not started, run run.bat to start the agent.)
    if not defined NOPAUSE timeout /t 30
    exit /b 0
)
if "%ISSVC%"=="1" (
    echo Starting the %SVCNAME% service...
    net start %SVCNAME%
    if not defined NOPAUSE timeout /t 30
    exit /b 0
)
echo Starting the agent in a new window...
start "RigCloud Agent" "%HERE%run.bat"
if not defined NOPAUSE timeout /t 30
exit /b 0

:one
set "NAME=%~nx1"
if /i "%NAME%"=="SHA256SUMS" goto :eof
if /i "%NAME%"=="rigcontrol_miner_control_win.py" goto :eof
if /i "%NAME:~0,18%"=="rigcontrol_fan_con" goto :eof
if /i "%NAME:~0,18%"=="rigcontrol_fan_cur" goto :eof
if /i "%NAME%"=="update.bat" (
    fc /b "%~1" "%HERE%update.bat" >nul 2>&1
    if errorlevel 1 (
        copy /y "%~1" "%HERE%update.bat.new" >nul
        echo A newer update.bat was saved as update.bat.new, replace update.bat with it after this run.
    )
    goto :eof
)
if /i "%NAME:~0,6%"=="start-" (
    echo Skipped %NAME%, your miner launcher stays as it is
    goto :eof
)
if exist "%HERE%%NAME%" copy /y "%HERE%%NAME%" "%BAK%\" >nul
copy /y "%~1" "%HERE%%NAME%" >nul
if errorlevel 1 (
    echo FAILED to copy %NAME%
    set "FAIL=1"
) else (
    echo Updated %NAME%
)
goto :eof

:onesub
set "SUB=%~1"
set "NAME=%~nx2"
if exist "%HERE%%SUB%\%NAME%" copy /y "%HERE%%SUB%\%NAME%" "%BAK%\%SUB%\" >nul
copy /y "%~2" "%HERE%%SUB%\%NAME%" >nul
if errorlevel 1 (
    echo FAILED to copy %SUB%\%NAME%
    set "FAIL=1"
) else (
    echo Updated %SUB%\%NAME%
)
goto :eof

:verify
rem compares the sha256 of the downloaded file %~1 with its line in SHA256SUMS, errorlevel 1 only when it differs
set "VF=%~1"
set "VP=%~2"
if not defined VP set "VP=rigcontrol_agent/windows/%~1"
set "WANT="
set "GOT="
if "%SUMS_OK%"=="0" (
    echo downloaded %VF%, not verified ^( SHA256SUMS not available ^)
    exit /b 0
)
for /f "tokens=1,2" %%A in ('type "%UPD%\SHA256SUMS"') do if "%%B"=="%VP%" set "WANT=%%A"
if not defined WANT (
    echo downloaded %VF%, not verified ^( not listed in SHA256SUMS ^)
    exit /b 0
)
for /f "skip=1 tokens=*" %%H in ('certutil -hashfile "%UPD%\%VF%" SHA256') do if not defined GOT set "GOT=%%H"
if not defined GOT (
    echo downloaded %VF%, not verified ^( certutil failed ^)
    exit /b 0
)
set "GOT=%GOT: =%"
if /i "%GOT%"=="%WANT%" (
    echo downloaded %VF%, sha256 ok
    exit /b 0
)
echo FAILED %VF% does not match SHA256SUMS
exit /b 1
