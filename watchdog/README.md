# Watchdog ( ubuntu worker )

Mining Watchdog and Log Watcher, configured from the dashboard's Watchdog Config module ( Apply to Selected Rigs ). The agent has to be installed first, the watchdog uses its venv.

Install or update ( your config is kept, options it does not have yet are added ):

```bash
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/watchdog/rigcontrol_watchdog.sh | bash
```

Start it from the WD button in the dashboard, or `sudo systemctl enable --now rigcontrol_watchdog.service`. After an update restart it: `sudo systemctl restart rigcontrol_watchdog.service`.

Start fresh ( overwrites everything: a new empty config, no backup, the action counts reset ):

```bash
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/watchdog/rigcontrol_watchdog.sh | bash -s -- --clean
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
