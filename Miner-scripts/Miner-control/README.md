[Miner-scripts](../README.md)

# Miner-control

> ⚠️ **For testing / experimental purposes only. Use extreme caution with any custom scripts — you're risking your host or account being banned.** OctaSpace gives a clear warning about mining outside of its own idle mining platform, see the header of [miner-control.sh](miner-control.sh). On OctaSpace run the miner as an idle job instead, wildrig-ng image: [Container-images/wildrig-ng/1](../Container-images/wildrig-ng/1).

one script that starts and stops the miner on a worker ( docker, podman or no container ). replaces the separate docker events, podman, no docker and manual install scripts. [install.sh](install.sh) installs / updates `miner-control.sh`, writes `/etc/rigcontrol/miner-control.conf` and the `miner-control_gpu` / `_cpu` / `_aux` services.

## Install / update

installs or updates, enables and restarts the gpu service ( `cpu` / `aux` for the other types ). a setting you do not give keeps its current value, a setting never set gets its default. add `--rm-old` the first time, when the worker still has the old `docker_events_*` services.

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" | bash -s -- --service gpu --enable
```

## No docker, no podman, just run the miner

no container watching, the miner runs while the service is active.

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" | bash -s -- --docker false --podman false --service gpu --enable
```

## Nosana ( podman )

Nosana runs podman inside a docker container named `podman`. idle mining: the miner runs while no job container runs in it, its `tunnel-api-*` / `frpc-api-*` containers are ignored, checks every 5 seconds.

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" | bash -s -- --docker false --podman true --podman-in-docker podman --podman-ignored-containers tunnel-api-,frpc-api- --idle-check-interval 5 --service gpu --enable
```

## Clore

idle mining: the miner runs while no container runs, Clore's `cloreai/monitoring` container does not stop it.

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" | bash -s -- --docker true --podman false --docker-ignored-images cloreai/monitoring --service gpu --enable
```

## Options

every flag with its default. a list option takes comma separated values.

| flag | conf setting | default | what it does |
|---|---|---|---|
| `--docker` | `DOCKER` | `true` | watch docker containers |
| `--podman` | `PODMAN` | `false` | watch podman containers. docker and podman both `false` = no watching, the miner runs while the service is active |
| `--screen` | `SCREEN_SESSION` | `true` | `true` = miner in a screen session ( `sudo screen -r gpu` ), `false` = no screen, output in the service journal |
| `--always-logs` | `ALWAYS_LOGS` | `true` | always write the miner log file ( `/run/rigcontrol/<type>_miner.log` ) |
| `--docker-ignored-images` | `DOCKER_IGNORED_IMAGES` | empty | docker image prefixes that never start / stop the miner |
| `--docker-ignored-containers` | `DOCKER_IGNORED_CONTAINERS` | empty | docker container name prefixes that never start / stop the miner |
| `--podman-ignored-images` | `PODMAN_IGNORED_IMAGES` | empty | podman image prefixes that never start / stop the miner |
| `--podman-ignored-containers` | `PODMAN_IGNORED_CONTAINERS` | empty | podman container name prefixes that never start / stop the miner |
| `--podman-in-docker` | `PODMAN_IN_DOCKER_CONTAINER` | empty | name of a docker container that runs podman inside ( Nosana: `podman` ), podman is reached with `docker exec`. empty = podman on the host |
| `--docker-watch-containers` | `DOCKER_WATCH_CONTAINERS` | empty | docker container names ( exact ). all four watch lists empty = idle mining ( the miner runs only while no container does ), any filled = the miner runs only while a matching container runs |
| `--docker-watch-images` | `DOCKER_WATCH_IMAGES` | empty | docker image name prefixes, same as above |
| `--podman-watch-containers` | `PODMAN_WATCH_CONTAINERS` | empty | podman container names ( exact ), same as above |
| `--podman-watch-images` | `PODMAN_WATCH_IMAGES` | empty | podman image name prefixes, same as above |
| `--idle-confirm-loops` | `IDLE_CONFIRM_LOOPS` | `7` | idle mining: checks in a row with no container before the miner starts |
| `--idle-check-interval` | `IDLE_CHECK_INTERVAL` | `2` | seconds between those checks |
| `--stop-event-delay` | `STOP_EVENT_DELAY` | `3` | seconds to wait after a container stops before acting, lets a restart finish. `0` = act at once |
| `--max-log-bytes` | `MAX_LOG_BYTES` | `10485760` | miner log size limit ( 10 MB ) |
| `--log-check-interval` | `LOG_CHECK_INTERVAL` | `10` | seconds between log size checks |
| `--service gpu,cpu,aux` | - | none | also write these services |
| `--enable` | - | off | enable and restart the services given with `--service` ( leave it out to update while the service keeps running, the new script and conf are used at the next restart ) |
| `--rm-old` | - | off | first stop, disable and remove the old `docker_events_gpu` / `_cpu` / `_aux` services |
| `--reset-conf` | - | off | ignore the existing conf and write the defaults ( the old conf is always saved as `.bak-<date>` ) |
| `--no-script` / `--no-conf` | - | off | skip installing the script / writing the conf |
| `--dry-run` | - | off | print the conf and what would run, change nothing |
