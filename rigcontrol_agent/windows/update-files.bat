@echo off
title RigControl Agent - get the latest files ^( nothing is restarted ^)
cd /d "%~dp0"
set "HERE=%~dp0"
set "HERE=%HERE:~0,-1%"
set "TMP_DIR=%HERE%\update-files"
set "NOPAUSE="
if /i "%~1"=="--nopause" set "NOPAUSE=1"

rem Downloads the newest agent files ( the same list as update.bat, verified against SHA256SUMS ) and copies them over, old copies go to backup\<time>.
rem Nothing is stopped or restarted: the agent, miners and tray keep running their old code until you restart them ( restart-service.bat, update-tray.bat ).
rem Kept as they are: rigcontrol_agent.conf ( your settings ), start-*.bat ( your miner launchers ). update.bat is replaced, update-files.bat itself is saved as update-files.bat.new.

if exist "%HERE%\.venv\Scripts\python.exe" ( set "PY=%HERE%\.venv\Scripts\python.exe" ) else ( set "PY=python" )

rmdir /s /q "%TMP_DIR%" >nul 2>&1
mkdir "%TMP_DIR%" >nul 2>&1
echo == downloading the newest files ==
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $b='https://raw.githubusercontent.com/greenfirn/RigControl-public/main'; $t='%TMP_DIR%'; $sums=@{}; try { (Invoke-WebRequest -UseBasicParsing \"$b/SHA256SUMS\").Content -split \"`n\" | ForEach-Object { $x=$_.Trim() -split '\s+'; if ($x.Count -ge 2) { $sums[$x[1].TrimStart('*')]=$x[0] } } } catch { Write-Host 'WARNING: SHA256SUMS not downloaded, files are not verified.' }; $files=@(); foreach ($n in 'rigcontrol_agent_win.py','rigcontrol_telemetry.py','requirements.txt','rigcontrol_cmd.bat','run.bat','get-client-cert.bat','command-signing-set.ps1','update_merge.py','install-service.bat','remove-service.bat','kill-service.bat','kill-miners-fans.bat','start-service.bat','stop-service.bat','restart-service.bat','build-tray.bat','update-tray.bat','tray-version.txt','rigcontrol_tray.py','rigcontrol_tray.ico','update.bat','update-files.bat') { $files += ,@($n,('rigcontrol_agent/windows/'+$n),$n) }; $files += ,@('rigcontrol_miner_control_win.py','rigcontrol_agent/windows/miner-control/rigcontrol_miner_control_win.py','miner-control/rigcontrol_miner_control_win.py'); foreach ($n in 'rigcontrol_fan_control_win.py','rigcontrol_fan_curve_win.py') { $files += ,@($n,('rigcontrol_agent/windows/fan/'+$n),('fan/'+$n)) }; $files += ,@('py-nvtool.py','py-nvtool/py-nvtool.py','py-nvtool.py'); $bad=0; foreach ($f in $files) { $dst=Join-Path $t $f[2]; New-Item -ItemType Directory -Force -Path (Split-Path $dst) | Out-Null; try { $ok=$false; for ($try=0; $try -lt 3 -and -not $ok; $try++) { Invoke-WebRequest -UseBasicParsing \"$b/$($f[1])?nocache=$([DateTime]::UtcNow.Ticks)\" -OutFile $dst -Headers @{'Cache-Control'='no-cache'}; $h=(Get-FileHash $dst -Algorithm SHA256).Hash.ToLower(); if ($sums.ContainsKey($f[1]) -and $sums[$f[1]] -ne $h) { if ($try -lt 2) { Start-Sleep -Seconds 3 } else { Write-Host \"FAILED $($f[0]) does not match SHA256SUMS: listed $($sums[$f[1]]) got $h\"; $bad=1 } } else { $ok=$true; Write-Host \"downloaded $($f[0])\" } } } catch { Write-Host \"FAILED to download $($f[0])\"; $bad=1 } }; if ($bad) { exit 1 }"
if errorlevel 1 (
    echo ERROR: download failed or a file does not match SHA256SUMS, nothing was changed. Run it again, right after a push GitHub can serve an old copy for a moment.
    rmdir /s /q "%TMP_DIR%" >nul 2>&1
    if not defined NOPAUSE timeout /t 30
    exit /b 1
)

if exist "%TMP_DIR%\rigcontrol_telemetry.py" if exist "%HERE%\rigcontrol_telemetry.py" if exist "%TMP_DIR%\update_merge.py" (
    echo == applying your flags to the new rigcontrol_telemetry.py ==
    "%PY%" "%TMP_DIR%\update_merge.py" flags-merge "%HERE%\rigcontrol_telemetry.py" "%TMP_DIR%\rigcontrol_telemetry.py"
    if errorlevel 1 (
        echo ERROR: could not apply your flags to the new rigcontrol_telemetry.py, nothing was changed.
        rmdir /s /q "%TMP_DIR%" >nul 2>&1
        if not defined NOPAUSE timeout /t 30
        exit /b 1
    )
)

echo == copying, old versions go to backup ==
powershell -NoProfile -ExecutionPolicy Bypass -Command "$h='%HERE%'; $t='%TMP_DIR%'; $bak=Join-Path $h ('backup\'+(Get-Date -Format yyyyMMdd-HHmmss)); $fail=0; Get-ChildItem $t -Recurse -File | ForEach-Object { $rel=$_.FullName.Substring($t.Length+1); $dst=Join-Path $h $rel; if ($rel -eq 'update-files.bat') { if ((Test-Path $dst) -and ((Get-FileHash $dst).Hash -ne (Get-FileHash $_.FullName).Hash)) { Copy-Item $_.FullName ($dst+'.new') -Force; Write-Host 'A newer update-files.bat was saved as update-files.bat.new, replace it after this run.' } elseif (-not (Test-Path $dst)) { Copy-Item $_.FullName $dst -Force }; return }; if ((Test-Path $dst) -and ((Get-FileHash $dst).Hash -eq (Get-FileHash $_.FullName).Hash)) { return }; try { if (Test-Path $dst) { $bd=Join-Path $bak (Split-Path $rel); New-Item -ItemType Directory -Force -Path $bd | Out-Null; Copy-Item $dst $bd -Force }; New-Item -ItemType Directory -Force -Path (Split-Path $dst) | Out-Null; Copy-Item $_.FullName $dst -Force -ErrorAction Stop; Write-Host ('Updated '+$rel) } catch { Write-Host ('FAILED to copy '+$rel+': '+$_.Exception.Message); $fail=1 } }; if (-not (Test-Path (Join-Path $h 'rigcontrol_agent.conf'))) { Write-Host 'Note: no rigcontrol_agent.conf here, use update.bat --install for a new install.' }; if ($fail) { exit 1 }"
set "RC=%errorlevel%"
rmdir /s /q "%TMP_DIR%" >nul 2>&1
if not "%RC%"=="0" (
    echo Finished with errors, see above.
    if not defined NOPAUSE timeout /t 30
    exit /b 1
)
echo.
echo Done. Nothing was restarted: restart-service.bat applies agent changes, update-tray.bat the tray app, rerun install-service.bat if it changed.
if not defined NOPAUSE timeout /t 30
exit /b 0
