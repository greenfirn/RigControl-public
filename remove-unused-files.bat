@echo off
rem removes the old renamed files, images no README or page uses, and python cache folders
rem run from the repo root ( the folder with README.md ), a review list is printed first, nothing is removed until you press a key
setlocal

if not exist "Miner-scripts\" (
    echo run this from the repo root, Miner-scripts folder not found
    exit /b 1
)

echo old renamed files ( only removed when the new name is there ):
echo   Miner-scripts\write-script-files-LATEST.sh
echo   Miner-scripts\Docker-Events\no-container-docker_events_monitor--LATEST-log.sh
echo   Miner-scripts\Docker-Events\no-container-docker_events_monitor--no-screen-log-aux-FIXED.sh
echo   Miner-scripts\no-docker_launcher--no-screen-aux-FIXED.sh
echo.
echo unused images ( not used by any README, page or script ):
echo   images\Screenshot-backups.png
echo   images\Screenshot-client-connect-disconnect.png
echo   images\Screenshot-dashboard-popout.png
echo   images\Screenshot-dashboard.png
echo   images\Screenshot-docker-compose-mappings.png
echo   images\Screenshot-flightsheet.png
echo   images\Screenshot-gpus-pane.png
echo   images\Screenshot-local-config-keryx-miner.png
echo   images\Screenshot-local-config.png
echo   images\Screenshot-notify-4.png
echo   images\Screenshot-overclocks-module.png
echo   images\Screenshot-quick-action.png
echo   images\Screenshot-send-cmd.png
echo   images\Screenshot-send-cmd2.png
echo   images\Screenshot-settings.png
echo   images\Screenshot-summary.png
echo   images\Screenshot-wallet.png
echo   images\Screenshot-watchdog.png
echo   images\Screenshot-web-console.png
echo   images\Screenshot.png
echo   images\watchdog_action_flow.png
echo   images\watchdog_detection_flow.png
echo   themes\Alien (Nostromo)-icons.json
echo.
echo python cache folders ( __pycache__ ) anywhere in the repo
echo.
pause
echo.
call :rmren "Miner-scripts\write-script-files-LATEST.sh" "Miner-scripts\write-script-files.sh"
call :rmren "Miner-scripts\Docker-Events\no-container-docker_events_monitor--LATEST-log.sh" "Miner-scripts\Docker-Events\no-container-docker_events_monitor-log.sh"
call :rmren "Miner-scripts\Docker-Events\no-container-docker_events_monitor--no-screen-log-aux-FIXED.sh" "Miner-scripts\Docker-Events\no-container-docker_events_monitor--no-screen-log-aux.sh"
call :rmren "Miner-scripts\no-docker_launcher--no-screen-aux-FIXED.sh" "Miner-scripts\no-docker_launcher--no-screen-aux.sh"
call :rm "images\Screenshot-backups.png"
call :rm "images\Screenshot-client-connect-disconnect.png"
call :rm "images\Screenshot-dashboard-popout.png"
call :rm "images\Screenshot-dashboard.png"
call :rm "images\Screenshot-docker-compose-mappings.png"
call :rm "images\Screenshot-flightsheet.png"
call :rm "images\Screenshot-gpus-pane.png"
call :rm "images\Screenshot-local-config-keryx-miner.png"
call :rm "images\Screenshot-local-config.png"
call :rm "images\Screenshot-notify-4.png"
call :rm "images\Screenshot-overclocks-module.png"
call :rm "images\Screenshot-quick-action.png"
call :rm "images\Screenshot-send-cmd.png"
call :rm "images\Screenshot-send-cmd2.png"
call :rm "images\Screenshot-settings.png"
call :rm "images\Screenshot-summary.png"
call :rm "images\Screenshot-wallet.png"
call :rm "images\Screenshot-watchdog.png"
call :rm "images\Screenshot-web-console.png"
call :rm "images\Screenshot.png"
call :rm "images\watchdog_action_flow.png"
call :rm "images\watchdog_detection_flow.png"
call :rm "themes\Alien (Nostromo)-icons.json"
for /d /r %%d in (__pycache__) do if exist "%%d" ( rmdir /s /q "%%d" & echo removed: %%d )

echo done
exit /b 0

:rm
if not exist "%~1" (
    echo not found, already removed: %~1
    exit /b 0
)
del "%~1"
echo removed: %~1
exit /b 0

:rmren
if not exist "%~1" (
    echo not found, already removed: %~1
    exit /b 0
)
if not exist "%~2" (
    echo SKIPPED %~1 - new file %~2 is missing, copy it in first
    exit /b 0
)
del "%~1"
echo removed: %~1
exit /b 0
