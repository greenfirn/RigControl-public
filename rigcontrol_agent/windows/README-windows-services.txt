RigControl Windows Agent - built in miner control ( no NSSM services needed )
==============================================================================

The agent can run the miners itself. Send a flightsheet to the worker from the dashboard as usual: the agent saves it as
rig-cpu.json / rig-gpu.json / rig-aux.json in the agent's miner-control folder ( with the state file, gpu_apply_ocs.sh, pids\
and logs\ ; the module itself is miner-control\rigcontrol_miner_control_win.py ), downloads the miner for Windows into the agent folder's
\miners folder ( checked against its sha256 when the flightsheet has a checksum link ), starts it and keeps it running
( it is started again 10 seconds after it exits ). cpu.start / cpu.stop / cpu.restart ( and gpu, aux ) then start, stop and
restart that miner instead of the miner-control_* services; a slot that has had no flightsheet from this agent keeps using
the services described below. A slot that was running is started again when the agent starts.

Run the agent as a Windows service ( optional )
-----------------------------------------------
install-service.bat ( run as administrator, it downloads nssm.exe itself when it is not next to it, in C:\nssm or on the PATH: the 2.24-101
pre-release from nssm.cc, SHA1 checked against nssm.cc/builds, the 2.24 release fails to start services on Windows 10 and later; needs
and the .venv that run.bat creates ) installs the agent as the service "rigcontrol-agent" with NSSM: it starts at boot without a
login, is started again 5 seconds after the agent exits or crashes, and its output goes to logs\agent.log ( rotated at 5 MB,
follow it with: powershell Get-Content logs\agent.log -Wait -Tail 50 ). remove-service.bat removes it. kill-service.bat ( administrator ) stops the service and everything it runs: the miners ( every program
from the agent's miners folder ), the fan curve and any agent in a window, then sets the fans back to automatic with py-nvtool --setfan 0. It also disables the service so it does not start at boot
( to use it again run start-service.bat: it enables the service and starts it ).
update.bat stops and starts the
service for you ( run it as administrator ).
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
* the download comes from the miner template ( Settings > Templates ): install_url_windows ( .zip, .tar.gz or .exe ),
  install_sha256_url_windows ( optional, may start with %INSTALL_URL% ) and bin_windows ( the exe name if it differs from the
  miner name ), copied into the flightsheet when it is saved. %VERSION% in the links is the template / flightsheet version.
* stopping a miner is graceful like on Ubuntu: its PID is kept in miner-control\pids\<slot>_miner.pid, Ctrl+C is sent to it, it gets 10 seconds
  to close on its own, then it is killed with its child processes.
* a flightsheet with reset_oc true resets the NVIDIA GPUs after its miner has stopped ( gpu and aux slots ), in this order: the
  core and mem clock offsets, then the locked core and mem clocks, then the static fan settings back to automatic, then the
  power limit ( the card's default, or mc_reset_power_limit of the flightsheet ). each step is its own
  call with a 15 second limit, a failing step is logged ( [GPU-RESET] WARNING ) and the next one still runs, except the offsets: if they can not be reset the whole reset is aborted with a warning. the offsets and fans need
  py-nvtool: copy py-nvtool.py ( the py-nvtool folder of the repo ) into the agent folder, or set PY_NVTOOL_PATH in
  rigcontrol_agent.conf. without it only the locked clocks are reset ( nvidia-smi -rgc / -rmc ). the agent must run as administrator
  for the driver to accept the reset.
* update.bat downloads py-nvtool.py into the agent folder too ( checked against SHA256SUMS ), so the download below is only needed
  before the first update.bat run.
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
* not done yet: overclocks, fans, scheduler and the other miner-control features of the Ubuntu workers.


RigControl Windows Agent - Creating the CPU / GPU / AUX Services
==================================================================

rigcontrol_cmd.bat and rigcontrol_telemetry.py both now expect three
real Windows services to exist, with these EXACT names:

    miner-control_cpu
    miner-control_gpu
    miner-control_aux   (optional - only if this rig runs a 3rd miner slot)

Right now those services don't exist on a fresh Windows rig - "sc start
miner-control_cpu" (and the others) will fail with "service does not
exist" until you create them. cmd.bat's cpu.start/cpu.stop/cpu.restart,
gpu.*, and aux.* commands, plus the dashboard's telemetry state (running/
stopped, and now also which unit name it checked), all depend on these
three services actually being registered.

Windows can't turn an arbitrary .bat/.exe into a service on its own the
way systemd can on Linux (a systemd unit file is enough there) - you
need a small wrapper. The standard, free tool for this is NSSM
(the Non-Sucking Service Manager).


1. Download NSSM
-----------------
https://nssm.cc/download

Grab the win64 build, unzip it somewhere permanent, e.g.:
    C:\nssm\nssm.exe


2. Create each service
-----------------------
Open an elevated (Run as Administrator) Command Prompt and run one
"nssm install" per service. NSSM opens a small GUI the first time you
run "install" with just a name - point it at whatever actually starts
your CPU/GPU/AUX miner (a .bat launcher, docker.exe with the right
compose args, whatever this rig currently uses to start mining).

    C:\nssm\nssm.exe install miner-control_cpu

In the GUI:
    Path:             the .bat / .exe that starts the CPU miner
    Startup directory: the folder that script lives in
    Arguments:        any args that script needs

Repeat for GPU and (if used) AUX:

    C:\nssm\nssm.exe install miner-control_gpu
    C:\nssm\nssm.exe install miner-control_aux

If you'd rather skip the GUI, you can do it in one line per service
instead (same result):

    C:\nssm\nssm.exe install miner-control_cpu "C:\path\to\start-cpu-miner.bat"
    C:\nssm\nssm.exe install miner-control_gpu "C:\path\to\start-gpu-miner.bat"
    C:\nssm\nssm.exe install miner-control_aux "C:\path\to\start-aux-miner.bat"

The service name you give NSSM here (miner-control_cpu / _gpu / _aux)
MUST match exactly - that's the same string rigcontrol_cmd.bat and
rigcontrol_telemetry.py both use.


3. Set each service to start automatically (optional but recommended)
------------------------------------------------------------------------
    C:\nssm\nssm.exe set miner-control_cpu Start SERVICE_AUTO_START
    C:\nssm\nssm.exe set miner-control_gpu Start SERVICE_AUTO_START
    C:\nssm\nssm.exe set miner-control_aux Start SERVICE_AUTO_START

Leave a service on SERVICE_DEMAND_START instead if you don't want it
launching on every boot.


4. Verify
---------
    sc query miner-control_cpu
    sc query miner-control_gpu
    sc query miner-control_aux

Each should report STATE as either RUNNING or STOPPED (not "service
does not exist"). Once that's true, the dashboard's Command modal
(cpu.start / cpu.stop / cpu.restart / gpu.* / aux.*) and the
cpu_service / gpu_service / aux_service telemetry fields will reflect
real state instead of always showing "unknown" or "inactive".


5. Removing / renaming a service later
----------------------------------------
    C:\nssm\nssm.exe stop miner-control_cpu
    C:\nssm\nssm.exe remove miner-control_cpu confirm

Then re-run "nssm install" with the corrected target if you need to
point it at a different script.


Notes
-----
- All nssm commands above need an elevated Command Prompt (Run as
  Administrator) - "sc" commands to query status don't.
- If you use a different service name than the three above, update
  GPU_SERVICE / CPU_SERVICE / AUX_SERVICE at the top of
  rigcontrol_cmd.bat to match, and the matching "sc query ..." lines in
  rigcontrol_telemetry.py's collect_full_stats() (search for
  miner-control_cpu / miner-control_gpu / miner-control_aux) - all three
  places need to agree on the exact name.
- AUX is optional - if this rig only ever runs CPU or GPU mining, you
  can skip creating miner-control_aux. rigcontrol_telemetry.py will just
  report aux_service as inactive/unknown, which is harmless.


6. Stopping a miner cleanly WITHOUT skipping graceful shutdown
-------------------------------------------------------------------
IMPORTANT: if your miner needs to run its own cleanup on shutdown (e.g.
keryx-miner.exe resetting GPU overclocks before it exits), do NOT set
AppStopMethodSkip to skip the Console/Ctrl+C method - that jumps
straight to TerminateProcess, a hard kill that runs zero cleanup code.
An earlier version of this doc suggested that; it's wrong for any miner
that needs graceful shutdown to happen at all. Skipping Ctrl+C is only
appropriate for a miner you know does no cleanup work on exit.

The actual risk with the original start-logs.bat design wasn't Ctrl+C
failing to reach keryx-miner.exe (it does reach it - nothing in that
script opens a new console for it). The risk is the cmd.exe layer in
between: cmd.exe's own reaction to Ctrl+C while running a batch file is
to prompt "Terminate batch job (Y/N)?", which has no one to answer it
under a service, and a `goto loop`-style wrapper can also relaunch the
miner moments after a stop if the timing races NSSM's own teardown of
the tree.

The reliable fix is to remove cmd.exe (and PowerShell) from the picture
entirely and let NSSM run keryx-miner.exe directly, using NSSM's own
built-in equivalents for what the batch loop was hand-rolling:

  a) Point the service straight at the miner, no wrapper script:

         nssm edit miner-control_gpu

     Set Path to keryx-miner.exe itself, Arguments to the
     --mining-address/--keryxd-address flags, Startup directory to the
     miner's folder. (Or non-interactively: `nssm set miner-control_gpu
     Application "C:\path\to\keryx-miner.exe"` plus `AppParameters` and
     `AppDirectory`.)

  b) Auto-restart on crash - NSSM's native replacement for the
     `goto loop`. Critically, NSSM already knows the difference between
     "the app crashed, restart it" and "the service was told to stop,
     don't restart" - the exact race the STOP_FLAG file was working
     around. With this setup that file isn't needed for GPU anymore
     (rigcontrol_cmd.bat still writes/clears it - harmless, just unused
     here):

         nssm set miner-control_gpu AppExit Default Restart
         nssm set miner-control_gpu AppRestartDelay 5000

  c) Logging - NSSM's native replacement for the Tee-Object piping:

         nssm set miner-control_gpu AppStdout "C:\path\to\gpu_miner.log"
         nssm set miner-control_gpu AppStderr "C:\path\to\gpu_miner.log"

     Optional log rotation so the file doesn't grow forever:

         nssm set miner-control_gpu AppRotateFiles 1
         nssm set miner-control_gpu AppRotateOnline 1
         nssm set miner-control_gpu AppRotateBytes 10485760

  d) Give the graceful stop enough time to actually finish resetting
     overclocks before NSSM gives up and escalates further. Default is
     1500ms - almost certainly too short for an overclock reset. Watch
     the miner's own log for how long its cleanup actually takes after
     Ctrl+C and tune this accordingly (start around 8-10 seconds):

         nssm set miner-control_gpu AppStopMethodConsole 8000

     Do NOT touch AppStopMethodSkip for this service - leave Ctrl+C
     enabled, it's the only method that runs the miner's own cleanup
     code at all.

  Do the same for CPU/AUX only if those miners also need graceful
  cleanup on exit. If they don't, keeping their own batch loop +
  STOP_FLAG (or even skipping Ctrl+C for them specifically) is fine -
  this all applies per-service, not globally.
