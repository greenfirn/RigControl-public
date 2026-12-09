[Miner-scripts](../README.md)

# Miner-control

> ⚠️ **For testing / experimental purposes only. Use extreme caution with any custom scripts — you're risking your host or account being banned.** OctaSpace gives a clear warning about mining outside of its own idle mining platform, see the header of [miner-control.sh](miner-control.sh).

one script that starts and stops the miner on a worker. replaces the separate docker events, podman, no docker and manual install scripts.

- [miner-control.sh](miner-control.sh) - writes `/usr/local/bin/miner-control.sh`
- [miner-control.conf.sh](miner-control.conf.sh) - writes `/etc/rigcontrol/miner-control.conf` ( the settings )
- [service-files](service-files) - writes the `miner-control_gpu` / `_cpu` / `_aux` services, run once per type

## Install / update

one command installs or updates `miner-control.sh`, writes the conf from options and writes the services. a setting that is not given keeps its current value in an existing conf, with no value yet its default is written ( an empty value also means the default ).

defaults ( written for a setting that was never set, an empty value also means the default ):

- `--docker` true, `--podman` false
- `--screen` true, `--always-logs` true
- `--docker-ignored-images`, `--podman-ignored-images`, `--docker-watch-containers`, `--docker-watch-images`, `--podman-watch-containers`, `--podman-watch-images` empty ( idle mining: the miner runs only while no container does )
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
- `--docker-ignored-images`, `--podman-ignored-images`, `--docker-watch-containers`, `--docker-watch-images`, `--podman-watch-containers`, `--podman-watch-images` ( comma separated )
- `--idle-confirm-loops`, `--idle-check-interval`, `--stop-event-delay`, `--max-log-bytes`, `--log-check-interval` ( numbers )
- `--service gpu[,cpu,aux]` writes the services, `--enable` enables and restarts them
- `--rm-old` first stops, disables and removes the old `docker_events_gpu` / `_cpu` / `_aux` services ( run it once when moving to miner-control )
- `--no-script`, `--no-conf` skip that part, `--reset-conf` start the conf from the defaults, `--dry-run` prints the conf and what would run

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

update while the gpu service keeps running: run it without `--enable` ( and without `--rm-old` ). `miner-control.sh` is written to a new file and moved over the old one, so the running service keeps running the old script and the old conf, the miner is not stopped and nothing restarts. the new script and conf are used at the next restart of the service ( from the dashboard, or `sudo systemctl restart miner-control_gpu` ), a restart stops the miner and the service starts it again as the conf says.

update with no changes to the settings ( the current conf values are kept, the old conf is saved as `miner-control.conf.bak-<date>`, the service keeps running; `--no-conf` leaves the conf file completely alone ):

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" | bash
```

give an option to change only that setting, a list given as an empty value ( `--docker-watch-images ""` ) is cleared ( a true / false or number given empty gets its default ), `--reset-conf` ignores the existing conf and writes the defaults.

a hand-added line in the conf ( for example `MINER_CONF` ) is not carried over, it stays in the saved `.bak` file. the three scripts can also be run one by one:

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

every setting, the `install.sh` option that writes it and the default ( used when the setting is empty or missing ):

| setting | install.sh option | default | what it does |
|---|---|---|---|
| `ALWAYS_LOGS` | `--always-logs` | `true` | always write the miner log file ( `/run/rigcontrol/<type>_miner.log` ), also for miners with an api |
| `SCREEN_SESSION` | `--screen` | `true` | `true` = miner in a screen session ( `sudo screen -r gpu` ), `false` = no screen, output in the service journal |
| `DOCKER` | `--docker` | `true` | watch docker containers |
| `DOCKER_IGNORED_IMAGES` | `--docker-ignored-images` | empty | docker image prefixes that never start / stop the miner |
| `DOCKER_WATCH_CONTAINERS` | `--docker-watch-containers` | empty | docker container names ( exact ), see below |
| `DOCKER_WATCH_IMAGES` | `--docker-watch-images` | empty | docker image name prefixes, see below |
| `PODMAN` | `--podman` | `false` | watch podman containers. `DOCKER` and `PODMAN` both `false` = no watching, the miner runs while the service is active |
| `PODMAN_IGNORED_IMAGES` | `--podman-ignored-images` | empty | podman image prefixes that never start / stop the miner |
| `PODMAN_WATCH_CONTAINERS` | `--podman-watch-containers` | empty | podman container names ( exact ), see below |
| `PODMAN_WATCH_IMAGES` | `--podman-watch-images` | empty | podman image name prefixes, see below |
| `IDLE_CONFIRM_LOOPS` | `--idle-confirm-loops` | `7` | idle mining: checks in a row with no container before the miner starts |
| `IDLE_CHECK_INTERVAL` | `--idle-check-interval` | `2` | seconds between those checks |
| `STOP_EVENT_DELAY` | `--stop-event-delay` | `3` | seconds to wait after a container stops ( stop / die / kill / destroy ) before acting, lets a restart finish. `0` = act at once |
| `MAX_LOG_BYTES` | `--max-log-bytes` | `10485760` | miner log size limit ( 10 MB ), the oldest part is cut |
| `LOG_CHECK_INTERVAL` | `--log-check-interval` | `10` | seconds between log size checks |

the four watch lists ( `DOCKER_WATCH_*`, `PODMAN_WATCH_*` ) all empty = idle mining: the miner runs only while no container does ( ignored images do not count ). any of them filled = the miner runs only while a matching container runs, matched on the engine it runs on, and stops when none does, other containers are ignored ( an engine with empty lists matches nothing while the other engine has a list ). the ignored images are checked first.

set only in `miner-control.conf.sh` / by hand, not an `install.sh` option ( defaults shown ):

| setting | default | what it does |
|---|---|---|
| `MINER_CONTROL_CONF` | `/etc/rigcontrol/miner-control.conf` | path of this conf, set in the service `Environment=` |
| `MINER_CONF` | `/etc/rigcontrol/miner.conf` | miner versions, not needed while the latest version lookup is on |
| `API_CONF` | `/etc/rigcontrol/api.conf` | miner api host / port |
| `AGENT_CONF` | `/etc/rigcontrol/rigcontrol-agent.conf` | agent conf, its api values override `api.conf` |

values set in the service `Environment=` override the conf. restart the service after editing.

follow the log: `sudo journalctl -u miner-control_gpu.service -f`
