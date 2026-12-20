@echo off
title RigControl Agent - build the tray icon app
cd /d "%~dp0"
set "DIR=%~dp0"
set "DIR=%DIR:~0,-1%"
set "NOPAUSE="
if /i "%~1"=="--nopause" set "NOPAUSE=1"
set "PY=%DIR%\.venv\Scripts\python.exe"

if not exist "%PY%" (
    echo ERROR: %PY% not found. Run run.bat once ^( it creates the .venv and installs the packages ^), close it, then run this again.
    if not defined NOPAUSE timeout /t 10
    exit /b 1
)
if not exist "%DIR%\rigcontrol_tray.py" (
    echo ERROR: rigcontrol_tray.py not found, run get-update.bat and update.bat first.
    if not defined NOPAUSE timeout /t 10
    exit /b 1
)

echo == installing PyInstaller, pystray and Pillow into the .venv ==
"%PY%" -m pip install --upgrade pyinstaller pystray Pillow
if errorlevel 1 (
    echo ERROR: pip install failed.
    if not defined NOPAUSE timeout /t 10
    exit /b 1
)

echo == stopping a running tray app ==
taskkill /f /t /im "RigControl Tray.exe" >nul 2>&1
powershell -NoProfile -Command "Get-CimInstance Win32_Process | Where-Object { ( $_.CommandLine -like '*rigcontrol_tray.py*' -or $_.Name -eq 'RigControl Tray.exe' ) -and $_.ProcessId -ne $PID } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
timeout /t 2 /nobreak >nul

echo == building "RigControl Tray.exe" ^( a minute or two ^) ==
set "VERARG="
if exist "%DIR%\tray-version.txt" set "VERARG=--version-file "%DIR%\tray-version.txt""
"%PY%" -m PyInstaller --noconfirm --clean --noconsole --onefile --name "RigControl Tray" --icon "%DIR%\rigcontrol_tray.ico" --add-data "%DIR%\rigcontrol_tray.ico;." %VERARG% --distpath "%DIR%" --workpath "%DIR%\build-tray" --specpath "%DIR%\build-tray" "%DIR%\rigcontrol_tray.py"
if errorlevel 1 (
    echo ERROR: the build failed, the python script version still works ^( install-service.bat uses it when there is no exe ^).
    if not defined NOPAUSE timeout /t 10
    exit /b 1
)
rmdir /s /q "%DIR%\build-tray" >nul 2>&1

if not exist "%DIR%\RigControl Tray.exe" (
    echo ERROR: RigControl Tray.exe was not created.
    if not defined NOPAUSE timeout /t 10
    exit /b 1
)
echo.
echo Done: %DIR%\RigControl Tray.exe
echo Run install-service.bat ^( as administrator ^) now: it puts the exe in the startup apps instead of the python script and starts it.
if not defined NOPAUSE timeout /t 10
exit /b 0
