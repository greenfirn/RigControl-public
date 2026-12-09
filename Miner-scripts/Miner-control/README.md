[Miner-scripts](../README.md)

# Miner-control

> ⚠️ **For testing / experimental purposes only. Use extreme caution with any custom scripts — you're risking your host or account being banned.** OctaSpace gives a clear warning about mining outside of its own idle mining platform, see the header of [miner-control.sh](miner-control.sh).

one script that starts and stops the miner on a worker. replaces the separate docker events, podman, no docker and manual install scripts.

- [miner-control.sh](miner-control.sh) - writes `/usr/local/bin/miner-control.sh`
- [miner-control.conf.sh](miner-control.conf.sh) - writes `/etc/rigcontrol/miner-control.conf` ( the settings )
- [service-files](service-files) - writes the `miner-control_gpu` / `_cpu` / `_aux` services, run once per type

## Install / update

one command installs or updates `miner-control.sh`, writes the conf from options and writes the services. an option that is not given is written empty, which means the `miner-control.sh` default.

defaults ( what an option you leave out becomes ):

- `--docker` true, `--podman` false
- `--screen` true, `--always-logs` true
- `--watch-containers`, `--watch-images`, `--docker-ignored-images`, `--podman-ignored-images` empty ( idle mining: the miner runs only while no container does )
- `--idle-confirm-loops` 7, `--idle-check-interval` 2 seconds, `--stop-event-delay` 3 seconds
- `--max-log-bytes` 10485760, `--log-check-interval` 10 seconds

with `--rm-old` ( the worker still has the old `docker_events_*` services ):

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" | bash -s -- --rm-old --service gpu --enable --docker true --podman false
```

without:

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" | bash -s -- --service gpu --enable --docker true --podman false
```

options ( `--help` lists them ):

- `--docker`, `--podman`, `--screen`, `--always-logs` ( true / false )
- `--watch-containers`, `--watch-images`, `--docker-ignored-images`, `--podman-ignored-images` ( comma separated )
- `--idle-confirm-loops`, `--idle-check-interval`, `--stop-event-delay`, `--max-log-bytes`, `--log-check-interval` ( numbers )
- `--service gpu[,cpu,aux]` writes the services, `--enable` enables and restarts them
- `--rm-old` first stops, disables and removes the old `docker_events_gpu` / `_cpu` / `_aux` services ( run it once when moving to miner-control )
- `--no-script`, `--no-conf` skip that part, `--dry-run` prints the conf and what would run

example - no container ( idle mining: docker is watched, the miner runs only while no container does ), always write the miner log, run the miner in a screen session ( `sudo screen -r gpu` ), gpu service:

with `--rm-old` ( the worker still has the old `docker_events_*` services ):

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" | bash -s -- --rm-old --docker true --podman false --always-logs true --screen true --service gpu --enable
```

without:

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" | bash -s -- --docker true --podman false --always-logs true --screen true --service gpu --enable
```

example - without docker and podman, just run the miner while the service is active ( no watching ), always write the miner log, screen session, gpu service:

with `--rm-old` ( the worker still has the old `docker_events_*` services ):

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" | bash -s -- --rm-old --docker false --podman false --always-logs true --screen true --service gpu --enable
```

without:

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" | bash -s -- --docker false --podman false --always-logs true --screen true --service gpu --enable
```

re-running it with different options rewrites the conf, options from the earlier run are not kept. the three scripts can also be run one by one:

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/miner-control.sh" | bash
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/miner-control.conf.sh" | bash
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/service-files/miner-control_gpu-service.sh" | bash
sudo systemctl enable --now miner-control_gpu
```

## Check

confirm the old services are gone, the new gpu service is active and show the last 15 lines of its log ( `cpu` / `aux` the same ):

```
# old services gone: both should show nothing ( "0 unit files listed" / "No such file" )
systemctl list-unit-files 'docker_events_*' --no-legend
ls /etc/systemd/system/docker_events_* 2>&1
# new gpu service: should print "active" and "enabled"
systemctl is-active miner-control_gpu
systemctl is-enabled miner-control_gpu
# last 15 lines of the gpu service log
sudo journalctl -u miner-control_gpu.service -n 15 --no-pager
```

## Settings ( `/etc/rigcontrol/miner-control.conf` )

- `ALWAYS_LOGS`, `SCREEN_SESSION` - miner log file, screen session ( true ) or no screen with output in the service journal ( false )
- `DOCKER`, `PODMAN` - which engines to watch, both can be true. both false = no watching, the miner runs while the service is active
- `DOCKER_IGNORED_IMAGES`, `PODMAN_IGNORED_IMAGES` - image prefixes that never start / stop the miner
- `WATCH_CONTAINERS`, `WATCH_IMAGES` - empty = idle mining ( miner runs while no container does ). filled = miner runs only while a matching container runs
- `IDLE_CONFIRM_LOOPS`, `IDLE_CHECK_INTERVAL`, `STOP_EVENT_DELAY` - idle timing, see the comments in the conf

values set in the service `Environment=` override the conf. restart the service after editing.

follow the log: `sudo journalctl -u miner-control_gpu.service -f`
