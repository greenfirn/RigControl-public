# Watchdog ( ubuntu worker )

Mining Watchdog and Log Watcher, configured from the dashboard's Watchdog Config module ( Apply to Selected Rigs ). The agent has to be installed first, the watchdog uses its venv.

Install or update ( your config is kept, options it does not have yet are added ):

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/watchdog/rigcontrol_watchdog.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="watchdog/rigcontrol_watchdog.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

Start it from the WD button in the dashboard, or `sudo systemctl enable --now rigcontrol_watchdog.service`.

Container rows ( Mode: Container in the Mining tab, written as `[docker=name~image:miner:algo]` ): tick **Docker** under When Triggered ( `ACTION_RESTART_DOCKER "1"` ) to restart the running container(s) that match the row's container name and image words when the row's hashrate / power check fails ( `docker restart`, logged as `[docker-restart]` ). Restart CPU / GPU / AUX restart the miner-control services, not the container, so untick them on that row if only the container should restart. On a row that is not a Container row, or has no name / image word, it does nothing. The restart is subject to the row's grace checks and cooldown like every other action.

Start fresh ( overwrites everything: a new empty config, no backup, the action counts reset ):

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/watchdog/rigcontrol_watchdog.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="watchdog/rigcontrol_watchdog.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f" --clean; rc=$?; rm -f "$f"; (exit $rc)
```

The install is two scripts: `rigcontrol_watchdog.sh` ( the program, the config, the venv ) and `rigcontrol_watchdog-service.sh` ( the systemd service ), the first one runs the second.

## * Only email notify tested so far *

** updated service to use .venv virtual environment, uninstall not needed requirements from system **

Ubuntu 24.04:

```bash
sudo python3 -m pip uninstall -y aiomqtt typing_extensions paho-mqtt --break-system-packages
```

Ubuntu 22.04:

```bash
sudo python3 -m pip uninstall -y aiomqtt typing_extensions paho-mqtt
```
