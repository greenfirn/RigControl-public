@echo off
title RigControl Agent Update
cd /d "%~dp0"
set "HERE=%~dp0"
set "UPD=%~dp0update"
set "FAIL=0"

set "NOSTART=0"
set "LOCAL=0"
for %%A in (%*) do (
    if /i "%%A"=="/nostart" set "NOSTART=1"
    if /i "%%A"=="/local" set "LOCAL=1"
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
    pause
    exit /b 1
)

if "%LOCAL%"=="1" (
    echo == using the files already in the update folder ==
) else (
    curl.exe --version >nul 2>&1
    if errorlevel 1 (
        echo ERROR: curl.exe not found, it comes with Windows 10 and later. Nothing was changed.
        pause
        exit /b 1
    )
    echo == downloading the files from GitHub into the update folder ==
    mkdir "%UPD%" >nul 2>&1
    set "DLFAIL=0"
    for %%N in (rigcontrol_agent_win.py rigcontrol_telemetry.py requirements.txt rigcontrol_agent.conf rigcontrol_cmd.bat run.bat get-client-cert.bat command-signing-set.ps1 update_merge.py update.bat) do (
        curl.exe -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/windows/%%N" -o "%UPD%\%%N"
        if errorlevel 1 (
            echo FAILED to download %%N
            set "DLFAIL=1"
        ) else (
            echo downloaded %%N
        )
    )
)
if "%DLFAIL%"=="1" (
    echo ERROR: download failed, nothing was changed.
    pause
    exit /b 1
)
if not exist "%UPD%\rigcontrol_agent_win.py" (
    echo ERROR: %UPD%\rigcontrol_agent_win.py not found, nothing was changed.
    pause
    exit /b 1
)

set "MERGE=%UPD%\update_merge.py"
if not exist "%MERGE%" set "MERGE=%HERE%update_merge.py"
if not exist "%MERGE%" (
    echo ERROR: update_merge.py not found in the update folder or here, nothing was changed.
    pause
    exit /b 1
)

for /f %%T in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmmss"') do set "STAMP=%%T"
set "BAK=%HERE%backup\%STAMP%"
mkdir "%BAK%" >nul 2>&1

if exist "%UPD%\rigcontrol_agent.conf" if exist "%HERE%rigcontrol_agent.conf" (
    echo == applying your current settings to the new rigcontrol_agent.conf ==
    %PY% "%MERGE%" settings-merge "%HERE%rigcontrol_agent.conf" "%UPD%\rigcontrol_agent.conf"
    if errorlevel 1 (
        echo ERROR: could not apply your current settings to the new config, nothing was changed.
        pause
        exit /b 1
    )
)
if exist "%UPD%\rigcontrol_telemetry.py" if exist "%HERE%rigcontrol_telemetry.py" (
    echo == applying your flags to the new rigcontrol_telemetry.py ==
    %PY% "%MERGE%" flags-merge "%HERE%rigcontrol_telemetry.py" "%UPD%\rigcontrol_telemetry.py"
    if errorlevel 1 (
        echo ERROR: could not apply your flags to the new rigcontrol_telemetry.py, nothing was changed.
        pause
        exit /b 1
    )
)

echo.
echo Stopping the agent...
powershell -NoProfile -Command "Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like '*rigcontrol_agent_win.py*' -and $_.ProcessId -ne $PID } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }"
timeout /t 2 /nobreak >nul

echo Copying files, old versions go to %BAK%
for %%F in ("%UPD%\*") do call :one "%%F"

if exist "%BAK%\rigcontrol_agent.conf" if exist "%UPD%\rigcontrol_agent.conf" (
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
    pause
    exit /b 1
)
echo Update done.
if "%NOSTART%"=="1" (
    echo Not started, run run.bat to start the agent.
    pause
    exit /b 0
)
echo Starting the agent in a new window...
start "RigCloud Agent" "%HERE%run.bat"
pause
exit /b 0

:one
set "NAME=%~nx1"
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
