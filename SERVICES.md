# Services

Install and remove commands for every RigControl service on a worker. Run them over ssh or from Send Cmd. Each has a copy button. The commands that run a script from GitHub download it to a temp file, compare its sha256 with its line in `SHA256SUMS`, and only run it when they match ( see [Commands](COMMANDS.md) ). Removing a service keeps its config files unless it says otherwise.

The Flightsheets ( miner-control gpu / cpu / aux ), Scheduler, Fan and Watchdog tabs also have install / remove buttons that send these for you.

## Agent ( `rigcontrol-agent.service` )

New install, test mode without certificates, replaces the agent config ( set `SERVER_IP` and `YOUR_MQTT_PASSWORD`, add `--pi` for a Raspberry Pi worker ). For certificates and signed commands see [Add a new worker](rigcontrol_agent/README.md#new-or-outdated-worker-certificates-and-signed-commands):

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --new --server SERVER_IP --user admin --pass 'YOUR_MQTT_PASSWORD' -y; rc=$?; rm -f "$f"; (exit $rc)
```

Update, keeps your settings and certificates:

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --update; rc=$?; rm -f "$f"; (exit $rc)
```

**WARNING: removing the agent removes this worker from the dashboard.** It stops reporting and can no longer be controlled, and the dashboard shows it offline until the agent is installed again.

Remove the service ( the config in `/etc/rigcontrol` and the agent files in `/usr/local/bin` are kept ):

```bash
sudo systemctl disable --now rigcontrol-agent.service 2>/dev/null; sudo rm -f /etc/systemd/system/rigcontrol-agent.service; sudo systemctl daemon-reload; sudo systemctl reset-failed rigcontrol-agent.service 2>/dev/null; echo "rigcontrol-agent.service stopped, disabled and removed"
```

## Miner-control ( `miner-control_gpu.service`, `_cpu`, `_aux` )

**Note:** gpu / cpu / aux are the default service names only. These commands do not install or remove a service with a custom name ( one set in the agent conf ), for those change the name in the command yourself.

Install or update only, writes the miner-control script and conf and keeps your current conf values. No service is written, enabled or restarted ( more options in [Commands](COMMANDS.md#install--update-miner-control) ):

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/Miner-control/install.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

Install or update and enable the GPU service ( `--service gpu --enable` writes the service, enables and restarts it, use `cpu` / `aux` for the other types ):

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/Miner-control/install.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f" --service gpu --enable; rc=$?; rm -f "$f"; (exit $rc)
```

Remove the GPU service ( the miner-control script and conf are kept ):

```bash
sudo systemctl disable --now miner-control_gpu.service 2>/dev/null; sudo rm -f /etc/systemd/system/miner-control_gpu.service; sudo systemctl daemon-reload; sudo systemctl reset-failed miner-control_gpu.service 2>/dev/null; echo "miner-control_gpu.service stopped, disabled and removed"
```

Remove the CPU service ( the miner-control script and conf are kept ):

```bash
sudo systemctl disable --now miner-control_cpu.service 2>/dev/null; sudo rm -f /etc/systemd/system/miner-control_cpu.service; sudo systemctl daemon-reload; sudo systemctl reset-failed miner-control_cpu.service 2>/dev/null; echo "miner-control_cpu.service stopped, disabled and removed"
```

Remove the AUX service ( the miner-control script and conf are kept ):

```bash
sudo systemctl disable --now miner-control_aux.service 2>/dev/null; sudo rm -f /etc/systemd/system/miner-control_aux.service; sudo systemctl daemon-reload; sudo systemctl reset-failed miner-control_aux.service 2>/dev/null; echo "miner-control_aux.service stopped, disabled and removed"
```

## Watchdog ( `rigcontrol_watchdog.service` )

Install or update, keeps your config. The service is installed but not started, configure it in the Watchdog tab and start it from there:

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/watchdog/rigcontrol_watchdog.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="watchdog/rigcontrol_watchdog.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

Install clean, overwrites everything: a new empty config, no backup, the action counts reset:

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/watchdog/rigcontrol_watchdog.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="watchdog/rigcontrol_watchdog.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f" --clean; rc=$?; rm -f "$f"; (exit $rc)
```

Start and enable it ( only when you want it running ):

```bash
sudo systemctl enable --now rigcontrol_watchdog.service
```

Remove the service ( `/etc/rigcontrol/rigcontrol-watchdog.conf` is kept ):

```bash
sudo systemctl disable --now rigcontrol_watchdog.service 2>/dev/null; sudo rm -f /etc/systemd/system/rigcontrol_watchdog.service /usr/local/bin/rigcontrol_watchdog.py; sudo systemctl daemon-reload; sudo systemctl reset-failed rigcontrol_watchdog.service 2>/dev/null; echo "watchdog service stopped, disabled and removed ( /etc/rigcontrol/rigcontrol-watchdog.conf was kept )"
```

## Scheduler ( `rigcontrol_scheduler.service` )

Install, writes the program and the service file, does not enable or start it ( the Scheduler tab's Save and start scheduler does ):

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/ubuntu/rigcontrol_scheduler.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/ubuntu/rigcontrol_scheduler.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

Remove the service ( the schedule file and the state file are kept ):

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/ubuntu/rigcontrol_scheduler.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/ubuntu/rigcontrol_scheduler.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --remove; rc=$?; rm -f "$f"; (exit $rc)
```

## Fan curve ( `fan-curve.service` )

Needs py-nvtool in `/usr/sbin/py-nvtool` first ( see [Commands](COMMANDS.md#install-py-nvtool--nvidia- ) ). Install with a curve of `temp°C:fan%` points:

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Fan-control/py-nvtool/install_fan-curve.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Fan-control/py-nvtool/install_fan-curve.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --curve "30:30,45:55,55:65,60:85,65:100"; rc=$?; rm -f "$f"; (exit $rc)
```

Remove the service ( the GPU fans go back to automatic control ):

```bash
sudo systemctl disable --now fan-curve.service 2>/dev/null; sudo rm -f /etc/systemd/system/fan-curve.service /usr/local/bin/fan_curve.py; sudo systemctl daemon-reload; sudo systemctl reset-failed fan-curve.service 2>/dev/null; echo "fan-curve.service stopped, disabled and removed ( the GPU fans go back to automatic control )"
```

## Check a service

Replace `NAME` with a service name from above:

```bash
systemctl status NAME --no-pager
```

```bash
journalctl -u NAME -n 50 --no-pager
```
