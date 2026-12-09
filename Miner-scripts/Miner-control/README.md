[Miner-scripts](../README.md)

# Miner-control

> ⚠️ **For testing / experimental purposes only. Use extreme caution with any custom scripts — you're risking your host or account being banned.** OctaSpace gives a clear warning about mining outside of its own idle mining platform, see the header of [miner-control.sh](miner-control.sh).

one script that starts and stops the miner on a worker. replaces the separate docker events, podman, no docker and manual install scripts.

- [miner-control.sh](miner-control.sh) - writes `/usr/local/bin/miner-control.sh`
- [miner-control.conf.sh](miner-control.conf.sh) - writes `/etc/rigcontrol/miner-control.conf` ( the settings )
- [service-files](service-files) - writes the `miner-control_gpu` / `_cpu` / `_aux` services, run once per type

## Install

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/miner-control.sh" | bash
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/miner-control.conf.sh" | bash
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/service-files/miner-control_gpu-service.sh" | bash
sudo systemctl enable --now miner-control_gpu
```

use `_cpu` / `_aux` for the other types. the miner-control.sh command is also the update, then restart the service. the conf command overwrites an existing conf.

## Settings ( `/etc/rigcontrol/miner-control.conf` )

- `ALWAYS_LOGS`, `SCREEN_SESSION` - miner log file, screen session ( true ) or no screen with output in the service journal ( false )
- `DOCKER`, `PODMAN` - which engines to watch, both can be true. both false = no watching, the miner runs while the service is active
- `DOCKER_IGNORED_IMAGES`, `PODMAN_IGNORED_IMAGES` - image prefixes that never start / stop the miner
- `WATCH_CONTAINERS`, `WATCH_IMAGES` - empty = idle mining ( miner runs while no container does ). filled = miner runs only while a matching container runs
- `IDLE_CONFIRM_LOOPS`, `IDLE_CHECK_INTERVAL`, `STOP_EVENT_DELAY` - idle timing, see the comments in the conf

values set in the service `Environment=` override the conf. restart the service after editing.

follow the log: `sudo journalctl -u miner-control_gpu.service -f`
