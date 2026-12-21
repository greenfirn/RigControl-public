# RigControl Notifier (Windows)

A taskbar icon app for any Windows PC. It stays connected to the dashboard like an open browser tab and shows a popup (bottom right) that **stays until you click it** for:

- a worker going offline, and back online
- Action Output messages (red when the action failed)
- watchdog events (the Status Log entries, not the command replies)
- new miner versions

Left click the icon for the status window: the columns of the dashboard Overview ( Name, CPU, CPU usage, Load, Memory, Uptime, Core / Mem, Usage, Power / limit, Fan, VRAM, Core clock, Offset, Mem clock, CPU | GPU | AUX, D, Efficiency, Miner ) for every worker, the same fields and formats, red name = offline, then miner updates and the latest alerts. It opens as wide and high as the list needs ( up to the screen size ), a scroll bar shows when it is smaller. The top lines count up every second ( data updated N s ago, the dashboard refresh interval ) and the list redraws every 5 s. Not the same as the dashboard: no colour thresholds on temperatures, fan and power, the share colours are approximate, SRBMiner is one rate, and the columns you hid in the dashboard are all shown. Right click for the menu:

- **Refresh (this app only)**: Dashboard setting, 5, 10, 15, 20, 25, 30, 60, 120 s. Sets the dashboard's refresh interval while the app runs, **the original value is put back when you use Exit**. The interval is a server setting, so while the app runs it applies to every open dashboard. If the app is killed or the PC crashes the value stays where it was set, pick Dashboard setting or change it in Server settings.
- **Columns ( status window )**: tick or untick each Overview column ( Name is always shown ), **Show all columns**. Load, Memory and VRAM are hidden by default. Saved in the app's settings, the status window redraws at once.
- **Restart miners for updates...**: after a miner update popup ( it has a **Restart miners...** button ) or from the menu. Lists the active CPU / GPU miner services of the workers that are behind on a miner update ( offline workers and services waiting for a container are left out ), tick CPU miners / GPU miners / only the workers behind, then **Restart these miners** asks once and sends `cpu.restart` / `gpu.restart` like the dashboard buttons. A restarted miner service installs the latest miner version when it starts ( default `MINER_LATEST_VERSIONS` on the workers ). **Container miners ( experimental, off )**: also `sudo docker restart` the containers of Linux workers that mine from a container ( miner stats reported, no native miner service running; a worker without miner stats is a rental and is left alone ), the names are shown and confirmed first. Needs write access ( LAN address ). Without a miner update the dialog opens with "only workers behind" unticked, so it lists every worker with an active miner service. Nothing is restarted automatically.
- **Log window**: every message the app gets from the dashboard and what it did with it ( popup shown, switched off, muted, ignored as history ), newest at the bottom, with Clear, Copy and Pause. Good for checking what the app is watching. Worker snapshots are logged when they change and once a minute.
- **Alerts**: turn each kind of popup on or off. The **Early warning: worker did not reply to a refresh** item is in the main menu, below Alerts, it is off by default: it warns once as soon as the dashboard has no fresh data of a worker ( it missed a refresh ), long before the offline threshold. The first refresh interval after the app connects is not counted, the workers have not had time to answer yet. It says when the worker replies again. **Mute all alerts**.
- **Settings**: dashboard address (same as in the browser, for example `https://host/dashboard/`), optional user and password (kept with Windows DPAPI, only this Windows user can read it), ignore certificate errors for a self-signed address.
- **Start with Windows**: per user startup entry, no administrator needed.

Changing the refresh interval needs write access: use the LAN address of the dashboard. A view-only connection shows a message instead.

## Build

Double click `build-notifier.bat` (creates its own `.venv`, installs the packages, builds `RigControl Notifier.exe` with the dashboard icon, adds it to the Windows startup apps for the current user, and asks at the end: use `copy-notifier.bat` ( copy to `C:\rigcontrol\RigControl Notifier`, start from there, then it exits ), and if not, start it from here; run it again to update the app). Or `run-notifier.bat` for the python version after the build script has created the `.venv`. Settings are stored in `%APPDATA%\RigControlNotifier\config.json`.

`copy-notifier.bat` copies the built exe from this folder to `C:\rigcontrol\RigControl Notifier` ( or the folder you give as the first argument ), overwrites the old one, points the startup entry at the new location and starts it from there. It stops a running copy first; use Exit in the tray menu before that if you changed the dashboard refresh from the app, a forced stop does not restore it.
