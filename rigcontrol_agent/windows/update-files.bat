@echo off
title RigControl Agent - get the latest files ^( nothing is restarted ^)
cd /d "%~dp0"
set "HERE=%~dp0"
set "UPD=%~dp0update"
set "FAIL=0"
set "NOPAUSE="
if /i "%~1"=="--nopause" set "NOPAUSE=1"
set "BASE=https://raw.githubusercontent.com/greenfirn/RigControl-public/main"
if defined RIGCONTROL_RAW_BASE set "BASE=%RIGCONTROL_RAW_BASE%"

rem Same download, SHA256SUMS check and copy as update.bat, but the service, agent, miners and tray are NOT stopped or restarted and pip is not run.
rem The old code keeps running until restart-service.bat / update-tray.bat. Your rigcontrol_agent.conf settings are merged into the new one ( settings-merge ), start-*.bat launchers are kept.
rem update.bat is replaced, update-files.bat itself is saved as update-files.bat.new when it changed.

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

curl.exe --version >nul 2>&1
if errorlevel 1 (
    echo ERROR: curl.exe not found, it comes with Windows 10 and later. Nothing was changed.
    if not defined NOPAUSE timeout /t 30
    exit /b 1
)
echo == downloading the files from GitHub into the update folder ==
rmdir /s /q "%UPD%" >nul 2>&1
mkdir "%UPD%" >nul 2>&1
set "DLFAIL=0"
set "SUMS_OK=0"
curl.exe %RIGCONTROL_CURL_OPTS% -fsSL "%BASE%/SHA256SUMS" -o "%UPD%\SHA256SUMS"
if not errorlevel 1 set "SUMS_OK=1"
for %%N in (rigcontrol_agent_win.py rigcontrol_telemetry.py requirements.txt rigcontrol_agent.conf rigcontrol_cmd.bat run.bat get-client-cert.bat command-signing-set.ps1 update_merge.py install-service.bat remove-service.bat kill-service.bat kill-miners-fans.bat start-service.bat stop-service.bat restart-service.bat build-tray.bat update-tray.bat update-files.bat tray-version.txt rigcontrol_tray.py rigcontrol_tray.ico get-update.bat update.bat) do (
    curl.exe %RIGCONTROL_CURL_OPTS% -fsSL "%BASE%/rigcontrol_agent/windows/%%N" -o "%UPD%\%%N"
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
    curl.exe %RIGCONTROL_CURL_OPTS% -fsSL "%BASE%/rigcontrol_agent/windows/miner-control/%%N" -o "%UPD%\miner-control\%%N"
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
    curl.exe %RIGCONTROL_CURL_OPTS% -fsSL "%BASE%/rigcontrol_agent/windows/fan/%%N" -o "%UPD%\fan\%%N"
    if errorlevel 1 (
        echo FAILED to download fan\%%N
        set "DLFAIL=1"
    ) else (
        call :verify "fan\%%N" "rigcontrol_agent/windows/fan/%%N"
        if errorlevel 1 set "DLFAIL=1"
    )
)
curl.exe %RIGCONTROL_CURL_OPTS% -fsSL "%BASE%/py-nvtool/py-nvtool.py" -o "%UPD%\py-nvtool.py"
if errorlevel 1 (
    echo FAILED to download py-nvtool.py
    set "DLFAIL=1"
) else (
    call :verify "py-nvtool.py" "py-nvtool/py-nvtool.py"
    if errorlevel 1 set "DLFAIL=1"
)
curl.exe %RIGCONTROL_CURL_OPTS% -fsSL "%BASE%/tools/rigtune/rigtune.py" -o "%UPD%\rigtune.py"
if errorlevel 1 (
    echo FAILED to download rigtune.py
    set "DLFAIL=1"
) else (
    call :verify "rigtune.py" "tools/rigtune/rigtune.py"
    if errorlevel 1 set "DLFAIL=1"
)
if "%DLFAIL%"=="1" (
    echo ERROR: download failed or a file does not match SHA256SUMS, nothing was changed. Run it again, right after a push GitHub can serve an old copy for a moment ^( SHA256SUMS is made by tools\make-sha256sums.bat ^).
    if not defined NOPAUSE timeout /t 30
    exit /b 1
)

set "MERGE=%UPD%\update_merge.py"
if exist "%UPD%\rigcontrol_agent.conf" if exist "%HERE%rigcontrol_agent.conf" (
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

for /f %%T in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmmss"') do set "STAMP=%%T"
set "BAK=%HERE%backup\%STAMP%"
mkdir "%BAK%" >nul 2>&1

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
echo.
if "%FAIL%"=="1" (
    echo Finished with errors, see above ^( a running program can lock its file ^).
    if not defined NOPAUSE timeout /t 30
    exit /b 1
)
echo Done. Nothing was restarted: restart-service.bat applies agent changes, update-tray.bat the tray app, rerun install-service.bat if it changed.
if not defined NOPAUSE timeout /t 30
exit /b 0

:one
set "NAME=%~nx1"
if /i "%NAME%"=="SHA256SUMS" goto :eof
if /i "%NAME%"=="update-files.bat" (
    fc /b "%~1" "%HERE%update-files.bat" >nul 2>&1
    if errorlevel 1 (
        copy /y "%~1" "%HERE%update-files.bat.new" >nul
        echo A newer update-files.bat was saved as update-files.bat.new, replace update-files.bat with it after this run.
    )
    goto :eof
)
if /i "%NAME:~0,6%"=="start-" if /i not "%NAME:~0,13%"=="start-service" (
    echo Skipped %NAME%, your miner launcher stays as it is
    goto :eof
)
if exist "%HERE%%NAME%" (
    fc /b "%~1" "%HERE%%NAME%" >nul 2>&1
    if not errorlevel 1 goto :eof
    copy /y "%HERE%%NAME%" "%BAK%\" >nul
)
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
if exist "%HERE%%SUB%\%NAME%" (
    fc /b "%~2" "%HERE%%SUB%\%NAME%" >nul 2>&1
    if not errorlevel 1 goto :eof
    copy /y "%HERE%%SUB%\%NAME%" "%BAK%\%SUB%\" >nul
)
copy /y "%~2" "%HERE%%SUB%\%NAME%" >nul
if errorlevel 1 (
    echo FAILED to copy %SUB%\%NAME%
    set "FAIL=1"
) else (
    echo Updated %SUB%\%NAME%
)
goto :eof

:verify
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
