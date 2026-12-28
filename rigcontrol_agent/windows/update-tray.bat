@echo off
title RigControl Agent - update the tray icon app
cd /d "%~dp0"
set "DIR=%~dp0"
set "DIR=%DIR:~0,-1%"
set "NOPAUSE="
if /i "%~1"=="--nopause" set "NOPAUSE=1"
set "TRAYEXE=%DIR%\RigControl Tray.exe"
set "TRAYPYW=%DIR%\.venv\Scripts\pythonw.exe"

echo == downloading the newest tray files ==
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $b='https://raw.githubusercontent.com/greenfirn/RigControl-public/main'; if ($env:RIGCONTROL_RAW_BASE) { $b=$env:RIGCONTROL_RAW_BASE }; function Get-RC($u,$o) { if ($env:CURL_CA_BUNDLE) { & curl.exe --ssl-no-revoke -fsSL $u -o $o; if ($LASTEXITCODE -ne 0) { throw 'curl failed' } } else { Invoke-WebRequest -UseBasicParsing $u -OutFile $o } }; $sums=@{}; try { $st=Join-Path '%DIR%' 'SHA256SUMS.download'; Get-RC \"$b/SHA256SUMS\" $st; (Get-Content $st -Raw) -split \"`n\" | ForEach-Object { $t=$_.Trim() -split '\s+'; if ($t.Count -ge 2) { $sums[$t[1].TrimStart('*')]=$t[0] } } } catch { Write-Host 'WARNING: SHA256SUMS not downloaded, files are not verified.' }; Remove-Item (Join-Path '%DIR%' 'SHA256SUMS.download') -ErrorAction SilentlyContinue; $ok=$true; foreach ($f in 'rigcontrol_tray.py','rigcontrol_tray.ico','tray-version.txt','build-tray.bat') { $rel='rigcontrol_agent/windows/'+$f; $tmp=Join-Path '%DIR%' ($f+'.download'); try { Get-RC \"$b/$rel\" $tmp; $h=(Get-FileHash $tmp -Algorithm SHA256).Hash; if ($sums.ContainsKey($rel) -and $sums[$rel] -ne $h.ToLower()) { Write-Host \"ERROR: $f sha256 does not match, skipped\"; Remove-Item $tmp; $ok=$false; continue }; Move-Item $tmp (Join-Path '%DIR%' $f) -Force; Write-Host \"updated $f\" } catch { Write-Host \"ERROR: could not download $f\"; Remove-Item $tmp -ErrorAction SilentlyContinue; $ok=$false } }; if (-not $ok) { exit 1 }"
if errorlevel 1 (
    echo Some files were not updated, continuing with what is here.
)

rem build RigControl Tray.exe from the new rigcontrol_tray.py ( also the first time ), build-tray.bat stops the running tray first.
rem If there is no .venv or the build fails the python script version is used
set "BUILT=0"
if exist "%DIR%\.venv\Scripts\python.exe" (
    call "%DIR%\build-tray.bat" --nopause
    if not errorlevel 1 set "BUILT=1"
)
if "%BUILT%"=="0" echo The exe was not built, the tray runs as the python script.
echo == stopping the running tray app ==
taskkill /f /t /im "RigControl Tray.exe" >nul 2>&1
powershell -NoProfile -Command "Get-CimInstance Win32_Process | Where-Object { ( $_.CommandLine -like '*rigcontrol_tray.py*' -or $_.Name -eq 'RigControl Tray.exe' ) -and $_.ProcessId -ne $PID } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
timeout /t 2 /nobreak >nul

powershell -NoProfile -Command "if (Get-CimInstance Win32_Process | Where-Object { ( $_.CommandLine -like '*rigcontrol_tray.py*' -or $_.Name -eq 'RigControl Tray.exe' ) -and $_.ProcessId -ne $PID }) { exit 1 }"
if errorlevel 1 (
    echo ERROR: a tray app is still running and could not be ended ^( it was started as administrator, the install-service.bat one is^). Run update-tray.bat as administrator once, or end it in Task Manager. Not starting a second one.
    if not defined NOPAUSE timeout /t 10
    exit /b 1
)
set "RUNCMD="
if exist "%TRAYEXE%" set "RUNCMD=\"%TRAYEXE%\""
if not defined RUNCMD if exist "%DIR%\rigcontrol_tray.py" if exist "%TRAYPYW%" set "RUNCMD=\"%TRAYPYW%\" \"%DIR%\rigcontrol_tray.py\""
set "HAVEENTRY="
reg query "HKCU\Software\Microsoft\Windows\CurrentVersion\Run" /v "RigControl Tray" >nul 2>&1
if not errorlevel 1 set "HAVEENTRY=1"
reg query "HKLM\Software\Microsoft\Windows\CurrentVersion\Run" /v "RigControl Tray" >nul 2>&1
if not errorlevel 1 set "HAVEENTRY=1"
if defined HAVEENTRY if defined RUNCMD (
    reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Run" /v "RigControl Tray" /t REG_SZ /d "%RUNCMD%" /f >nul 2>&1
    reg query "HKLM\Software\Microsoft\Windows\CurrentVersion\Run" /v "RigControl Tray" >nul 2>&1
    if not errorlevel 1 (
        reg delete "HKLM\Software\Microsoft\Windows\CurrentVersion\Run" /v "RigControl Tray" /f >nul 2>&1
        if errorlevel 1 echo NOTE: the old startup entry in HKLM could not be removed ^( needs administrator, once ^), until then it also starts the tray at logon ^( only one runs ^).
    )
    echo The startup entry ^( your user, Task Manager ^> Startup apps ^) starts %RUNCMD%
)
echo == starting the tray app ==
if exist "%TRAYEXE%" (
    start "" "%TRAYEXE%"
) else if exist "%DIR%\rigcontrol_tray.py" if exist "%TRAYPYW%" (
    start "" "%TRAYPYW%" "%DIR%\rigcontrol_tray.py"
) else (
    echo ERROR: no RigControl Tray.exe and no rigcontrol_tray.py + .venv found, run install-service.bat as administrator first.
    if not defined NOPAUSE timeout /t 10
    exit /b 1
)
if not exist "%TRAYEXE%" echo NOTE: there is no RigControl Tray.exe, the tray runs as the python script ^( "pythonw.exe" in Task Manager and the startup apps ^). Run build-tray.bat once to make the exe, then update-tray.bat as administrator points the startup entry at it.
echo Done. The service is untouched.
if not defined NOPAUSE timeout /t 10
exit /b 0
