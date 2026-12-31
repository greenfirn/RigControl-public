RigControl Windows Agent - built in miner control ( no NSSM services needed )
==============================================================================

The agent can run the miners itself. Send a flightsheet to the worker from the dashboard as usual: the agent saves it as
rig-cpu.json / rig-gpu.json / rig-aux.json in the agent's miner-control folder ( with the state file, gpu_apply_ocs.sh, pids\
and logs\ ; the module itself is miner-control\rigcontrol_miner_control_win.py ), downloads the miner for Windows into the agent folder's
\miners folder ( checked against its sha256 when the flightsheet has a checksum link ), starts it and keeps it running
( it is started again 10 seconds after it exits ). cpu.start / cpu.stop / cpu.restart ( and gpu, aux ) then start, stop and
restart that miner; a slot that has had no flightsheet from this agent answers that no flightsheet has been applied yet.
A slot that was running is started again when the agent starts.

Run the agent as a Windows service ( optional )
-----------------------------------------------
install-service.bat ( run as administrator, it downloads nssm.exe itself when it is not next to it, in C:\nssm or on the PATH: the 2.24-101
pre-release from nssm.cc, SHA1 checked against nssm.cc/builds, the 2.24 release fails to start services on Windows 10 and later; needs
and the .venv that run.bat creates ) installs the agent as the service "rigcontrol-agent" with NSSM: it starts at boot without a
login, is started again 5 seconds after the agent exits or crashes, and its output goes to logs\agent.log ( rotated at 5 MB,
follow it with: powershell Get-Content logs\agent.log -Wait -Tail 50 ). remove-service.bat removes it. kill-service.bat ( administrator ) stops the service and everything it runs: the agent is asked ( stop.request ) to stop the miners gracefully first
( Ctrl+C, the GPU reset of the flightsheet ), then anything left is ended: the miners ( every program
from the agent's miners folder ), the fan curve and any agent in a window, then sets the fans back to automatic with py-nvtool --setfan 0. It also disables the service so it does not start at boot
( to use it again run start-service.bat: it enables the service and starts it ).
update.bat stops and starts the
service for you ( run it as administrator ). stop-service.bat only stops the service ( the agent exits, the miners keep running, nothing is disabled ) and
restart-service.bat stops it if it runs and starts it again ( the start type is not changed ), both as administrator.
Tray icon ( rigcontrol_tray.py )
-----------------------------
A service has no desktop, so the tray icon is a small separate program: install-service.bat adds it to the Windows startup apps
( the registry Run key HKCU\...\CurrentVersion\Run of the user who ran install-service.bat ( no administrator needed to change it ), entry "RigControl Tray": it shows in Task Manager > Startup apps where you can enable or
disable it, runs .venv\Scripts\pythonw.exe rigcontrol_tray.py without a window at logon of that user ), starts it now and
installs pystray and Pillow into the .venv ( they are in requirements.txt too ). remove-service.bat removes the entry. You can also just run it
by hand:  .venv\Scripts\pythonw.exe rigcontrol_tray.py   ( or python rigcontrol_tray.py to see errors ). The icon is the dashboard's favicon
( rigcontrol_tray.ico ) with a dot: green = the service runs, red = stopped, grey = not installed. Right click menu:
Stop CPU / GPU / AUX, Restart CPU / GPU / AUX ( the same as cpu.stop / cpu.restart ... from the dashboard: they are written as tray-*.request
files in the agent folder that the agent runs ), Stop all ( stops the three slots ), Kill service ( asks first, then runs kill-service.bat:
the miners are stopped, the service is stopped and disabled, the fans are set back to automatic, the tray icon stays ) and Kill and exit ( the
same, then the tray icon exits too ). Kill needs administrator rights: a startup app runs without them, so Windows asks ( UAC ) when you pick Kill service / Kill and
exit. With the tray icon installed the service is set to start on demand, not at boot: the tray app starts it when it starts at logon ( the
service ACL lets logged in users start / stop it ), so if you disable "RigControl Tray" in Task Manager > Startup apps the service does not start by
itself. A kill leaves it on demand ( it starts again at the next logon through the tray ); without the tray icon installed the service
still starts at boot and a kill disables it ( start-service.bat enables and starts it again ). Windows names a tray icon after the program
that runs it, so the script shows as "python" in the tray icon settings: build-tray.bat ( as a normal user or administrator, once, and after a
tray update ) builds "RigControl Tray.exe" with PyInstaller ( no console, the favicon, name RigControl Tray ), then run install-service.bat again: the
startup entry uses the exe when it exists and the python script when not. Not tested on a real rig.

Only the agent is the service, the miners and the fan curve are started by the agent as before. A service has no desktop, so the
miner consoles are not visible: the agent still reads them for the dashboard's miner log view, or set MINER_CONSOLE=0 in
rigcontrol_agent.conf and the miner output goes to miner-control\logs\miner-<slot>.log. Stopping the service may stop the miners with
it ( NSSM stops the agent's child processes ), a crash restart keeps them running and the agent takes them over again.
Not tested on a real rig: the graceful miner stop and the console read from inside a service, and the NvAPI core offset read.


* the miner is started as its own process ( its own .exe, not through a script ), so the agent's telemetry sees it by its
  process name and reads its stats from the api_host / api_port of the flightsheet.
* each miner runs in its own console window, minimized by default ( MINER_CONSOLE and MINER_MINIMIZED in
  rigcontrol_agent.conf ). The window needs the agent to run in a logged-in desktop session ( run.bat ), a Windows service
  can not show windows, set MINER_CONSOLE=0 there ( the output goes to miner-control\logs\miner-<slot>.log ).
* the download comes from the miner template ( Settings > Miners ): install_url_windows ( .zip, .tar.gz or .exe ),
  install_sha256_url_windows ( optional, may start with %INSTALL_URL% ) and bin_windows ( the exe name if it differs from the
  miner name ), copied into the flightsheet when it is saved. %VERSION% in the links is the template / flightsheet version.
* stopping a miner is graceful like on Ubuntu: its PID is kept in miner-control\pids\<slot>_miner.pid, Ctrl+C is sent to it, it gets 10 seconds
  to close on its own, then it is killed with its child processes.
* a flightsheet with reset_oc true resets the NVIDIA GPUs after its miner has stopped ( gpu and aux slots ), in this order: the
  core and mem clock offsets, then the locked core and mem clocks ( one py-nvtool or rigtune step, in the order core offset, mem offset, unlock mem, unlock core, 1 second between ), the fans are left alone, then the
  power limit ( the card's default, or mc_reset_power_limit of the flightsheet ). each step is its own
  call with a 15 second limit, a failing step is logged ( [GPU-RESET] WARNING ) and the next one still runs, except the offsets: if they can not be reset the whole reset is aborted with a warning. the offsets need
  py-nvtool ( or rigtune ): copy py-nvtool.py ( the py-nvtool folder of the repo ) into the agent folder, or set PY_NVTOOL_PATH in
  rigcontrol_agent.conf. without it only the locked clocks are reset ( nvidia-smi -rgc / -rmc ). the agent must run as administrator
  for the driver to accept the reset.
* update.bat downloads py-nvtool.py into the agent folder too ( checked against SHA256SUMS ), so the download below is only needed
  before the first update.bat run.
* rigtune ( test option for overclock profiles ): update.bat also downloads rigtune.py ( tools/rigtune ) into the agent folder, checked against
  SHA256SUMS. a profile with the Tool rigtune ( Overclock editor ) is applied and reset with rigtune.py instead of py-nvtool.py. set RIGTUNE_PATH in
  rigcontrol_agent.conf for another place. rigtune.py is plain Python and loads nvml.dll like py-nvtool.py.
* py-nvtool on Windows: py-nvtool.py is plain Python ( standard library only ) and loads nvml.dll from the NVIDIA driver, so the
  agent's Python runs it as it is. put the RigControl copy in the agent folder, in PowerShell ( run in the agent folder, it checks
  the sha256 against SHA256SUMS and removes the file when it does not match ):

    $u='https://raw.githubusercontent.com/greenfirn/RigControl-public/main'
    Invoke-WebRequest "$u/py-nvtool/py-nvtool.py" -OutFile py-nvtool.py
    $want=((Invoke-WebRequest "$u/SHA256SUMS").Content -split "`n" | Where-Object { $_ -match 'py-nvtool/py-nvtool\.py\s*$' }) -split '\s+' | Select-Object -First 1
    if ((Get-FileHash py-nvtool.py -Algorithm SHA256).Hash -ieq $want) { 'sha256 ok' } else { Remove-Item py-nvtool.py; 'sha256 MISMATCH, file removed' }

  test it ( as administrator ):  python py-nvtool.py -i 0     ( prints the GPU's clocks, offsets, power limit and fans )
  the agent finds py-nvtool.py in its own folder, or set PY_NVTOOL_PATH in rigcontrol_agent.conf. fan control through NVML
  needs a driver that allows it on Windows, this has not been tried.
* not done yet: overclocks, fans and the other miner-control features of the Ubuntu workers.
