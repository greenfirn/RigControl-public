@echo off
title RigControl Notifier - build the app
cd /d "%~dp0"
set "DIR=%~dp0"
set "DIR=%DIR:~0,-1%"
set "PY=%DIR%\.venv\Scripts\python.exe"

if not exist "%PY%" (
    echo == creating the python environment ^( needs Python 3 from python.org or the Microsoft Store ^) ==
    py -3 -m venv "%DIR%\.venv" 2>nul || python -m venv "%DIR%\.venv"
)
if not exist "%PY%" (
    echo ERROR: could not create the python environment. Install Python 3 first.
    pause
    exit /b 1
)

echo == installing the packages ==
"%PY%" -m pip install --upgrade pip pyinstaller -r "%DIR%\requirements.txt"
if errorlevel 1 (
    echo ERROR: pip install failed.
    pause
    exit /b 1
)

echo == stopping a running copy ==
taskkill /f /t /im "RigControl Notifier.exe" >nul 2>&1
timeout /t 2 /nobreak >nul

set "VERARG="
if exist "%DIR%\notifier-version.txt" set "VERARG=--version-file "%DIR%\notifier-version.txt""
echo == building "RigControl Notifier.exe" ^( a minute or two ^) ==
"%PY%" -m PyInstaller --noconfirm --clean --noconsole --onefile --name "RigControl Notifier" --icon "%DIR%\rigcontrol_notifier.ico" --add-data "%DIR%\rigcontrol_notifier.ico;." %VERARG% --distpath "%DIR%" --workpath "%DIR%\build" --specpath "%DIR%\build" "%DIR%\rigcontrol_notifier.py"
if errorlevel 1 (
    echo ERROR: the build failed. run-notifier.bat starts the python version instead.
    pause
    exit /b 1
)
rmdir /s /q "%DIR%\build" >nul 2>&1
if not exist "%DIR%\RigControl Notifier.exe" (
    echo ERROR: RigControl Notifier.exe was not created.
    pause
    exit /b 1
)
echo == adding it to the Windows startup apps ^( current user, no administrator needed ^) ==
reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Run" /v "RigControl Notifier" /t REG_SZ /d "\"%DIR%\RigControl Notifier.exe\" --startup" /f >nul
if errorlevel 1 ( echo WARNING: could not write the startup entry, use "Start with Windows" in the app menu. ) else ( echo startup entry written )
echo.
echo Done: %DIR%\RigControl Notifier.exe
echo Set the dashboard address in its Settings. "Start with Windows" in its menu turns the startup entry on or off.
echo.
choice /c YN /n /m "Use copy-notifier.bat now ( copies the exe to C:\rigcontrol\RigControl Notifier and starts it from there )? ( Y / N ) "
if errorlevel 2 goto ASK_START
call "%DIR%\copy-notifier.bat"
exit /b 0

:ASK_START
choice /c YN /n /m "Start RigControl Notifier from here now? ( Y / N ) "
if errorlevel 2 exit /b 0
start "" explorer.exe "%DIR%\RigControl Notifier.exe"
exit /b 0
