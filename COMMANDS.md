# Commands

Copy-paste commands for the agent, watchdog, miner scripts and miner-control. Run them over ssh or from Send Cmd on the worker.

Every command that runs a script from GitHub downloads it to a temp file, compares its sha256 with the line for that file in `SHA256SUMS` ( the sha256 of every file in the repo ), and only runs it when they match, then removes the temp file. a script that does not match, or a `SHA256SUMS` that can not be downloaded or does not list the file, stops the command ( `FAILED` / `no properly formatted SHA256 checksum lines found` ), nothing is run. right after a push GitHub can serve the old copy for a moment, run it again.

## Update the agent

Over ssh ( asks questions ):

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --update; rc=$?; rm -f "$f"; (exit $rc)
```

## Update the agent on a Raspberry Pi ( limited telemetry )

Over ssh ( asks questions ):

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --update --pi; rc=$?; rm -f "$f"; (exit $rc)
```

**[ FOR EXPERIMENTAL USE, TESTING ]**

## Install the watchdog, clean ( fresh config )

Over ssh or from Send Cmd. Overwrites everything: a new empty watchdog config, no backup, the action counts reset.

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/watchdog/rigcontrol_watchdog.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="watchdog/rigcontrol_watchdog.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f" --clean; rc=$?; rm -f "$f"; (exit $rc)
```

## Install py-nvtool ( NVIDIA )

The RigControl copy of [Akisoft41/py-nvtool](https://github.com/Akisoft41/py-nvtool) ( v0.2.0 ). Over ssh or from Send Cmd. It has one change: when a call resets the locked clocks ( `--setcore 0` / `--setmem 0` ) the core and mem offsets are applied first, upstream applies them last. unlocking the mem clock changes the GPU's power profile, and with a very high core offset still on the GPU can need a reset, see [NOTICE.md](py-nvtool/NOTICE.md).

```bash
sudo curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/py-nvtool/py-nvtool.py -o /usr/sbin/py-nvtool && sudo chmod +x /usr/sbin/py-nvtool
```

the upstream original ( old offset order ): `wget https://github.com/Akisoft41/py-nvtool/releases/download/v0.2.0/py-nvtool.py`

### Update py-nvtool on a worker that has it

Replaces the installed py-nvtool with the repo copy, over ssh or from Send Cmd. downloads to a temp file first, so a failed download keeps the old py-nvtool, then replaces `/usr/sbin/py-nvtool` and restarts `fan-curve.service` only if it is active ( the fan daemon loads py-nvtool only when it starts ). the overclock scripts run py-nvtool fresh each time and need nothing.

```bash
sudo curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/py-nvtool/py-nvtool.py -o /usr/sbin/py-nvtool.new && sudo chmod +x /usr/sbin/py-nvtool.new && sudo mv -f /usr/sbin/py-nvtool.new /usr/sbin/py-nvtool && (systemctl is-active --quiet fan-curve.service && sudo systemctl restart fan-curve.service || true)
```

## Install fan control ( NVIDIA )

Over ssh or from Send Cmd, with the example curve of the Fan-control README ( temp°C:fan% points ). Needs py-nvtool ( above ) in `/usr/sbin/py-nvtool` first.

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Fan-control/py-nvtool/install_fan-curve.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Fan-control/py-nvtool/install_fan-curve.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --curve "30:30,45:55,55:65,60:85,65:100"; rc=$?; rm -f "$f"; (exit $rc)
```

## Update the miner scripts

Over ssh or from Send Cmd ( no questions asked, then restart the miner services ):

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/write-script-files.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/write-script-files.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

## Update the miner template versions ( server )

On the dashboard server, shows what would change in `miners.json` ( the `version` of each known miner, from the latest GitHub release ), nothing is written:

```bash
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/update_template_versions.py" -o /tmp/update_template_versions.py
python3 /tmp/update_template_versions.py /path/to/rigcontrol-server/static/config/miners.json
```

Add `--write` to save, `-m xmrig` to check only one template ( repeatable ). Then reload the dashboard ( Ctrl+F5 ), or in Settings > Miners > Templates press Load from server and then Apply. `GITHUB_TOKEN` is used when set ( rate limit ).

## Install / update miner-control

Over ssh or from Send Cmd. Installs or updates `miner-control.sh`, keeps the current conf values ( a setting never set gets its default ). Add flags from the table to change a setting, add `--rm-old` the first time when the worker still has the old `docker_events_*` services. `--help` lists the flags.

Install / update only ( works on any worker, no GPU needed ): writes the script and conf, keeps your conf values, no service is written, enabled or restarted ( restart your miner-control service yourself afterwards ):

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/Miner-control/install.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

Install / update, enables and restarts the GPU service ( `cpu` / `aux` for the other types ):

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/Miner-control/install.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f" --service gpu --enable; rc=$?; rm -f "$f"; (exit $rc)
```

No docker, no podman, just run the miner ( no container watching, the miner runs while the service is active ):

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/Miner-control/install.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f" --docker false --podman false --service gpu --enable; rc=$?; rm -f "$f"; (exit $rc)
```

Nosana ( podman runs inside the docker container `podman`, its tunnel-api- / frpc-api- containers are ignored, checks every 5 seconds ):

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/Miner-control/install.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f" --docker false --podman true --podman-in-docker podman --podman-ignored-containers tunnel-api-,frpc-api- --idle-check-interval 5 --service gpu --enable; rc=$?; rm -f "$f"; (exit $rc)
```

Clore ( the `cloreai/monitoring` container never stops the miner ):

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/Miner-control/install.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f" --docker true --podman false --docker-ignored-images cloreai/monitoring --service gpu --enable; rc=$?; rm -f "$f"; (exit $rc)
```

Clore idle job, watch container + image ( the miner runs only while the idle job container runs; example names: container `ubuntu_24`, image `clore_idle_job` - check yours with `docker ps`; when a container list and an image list are both supplied, a container is watched only when its name **and** its image match ):

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/Miner-control/install.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f" --docker true --podman false --docker-watch-containers ubuntu_24 --docker-watch-images clore_idle_job --service gpu --enable; rc=$?; rm -f "$f"; (exit $rc)
```

| Flag | Conf setting | Default | What it does |
|---|---|---|---|
| `--docker` | `DOCKER` | `true` | watch docker containers |
| `--podman` | `PODMAN` | `false` | watch podman containers. docker and podman both `false` = no watching, the miner runs while the service is active |
| `--screen` | `SCREEN_SESSION` | `true` | `true` = miner in a screen session ( `sudo screen -r gpu` ), `false` = no screen, output in the service journal |
| `--always-logs` | `ALWAYS_LOGS` | `true` | always write the miner log file ( `/run/rigcontrol/<type>_miner.log` ) |
| `--log-events` | `LOG_EVENTS` | `false` | `true` = every docker / podman event is written to the log ( type, action, container name, image ), also ignored ones and non-container events |
| `--miner-start-stop` | `MINER_START_STOP` | `true` | `true` = the miner is started / stopped with the containers. `false` = miner-control never starts or stops the miner, it only applies the overclock profile ( `--oc-algo` ) when the miner would start and resets the clocks ( `RESET_OC` ) when it would stop |
| `--fan-algo` | `FAN_ALGO` | empty | algo name of the fan profile to apply ( `gpu_apply_fans.sh <algo>`, the Fan tab setting ) when the miner would start, with or without miner start / stop, same moment and call limit as `--oc-algo`. Fans only: no overclock ( with `--miner-start-stop false` the `--reset-oc` reset on stop still runs when set ). empty = off: the miner start applies the fans of its own algo when the flightsheet has APPLY_FANS on ( with a `--fan-algo` set that algo is used instead ). A flightsheet can override it ( Advanced, `FAN_ALGO` ) |
| `--oc-algo` | `OC_ALGO` | empty | algo name of the overclock profile to apply ( `gpu_apply_ocs.sh <algo>` ) when the miner would start, with or without miner start / stop. empty = only the miner start applies the overclock of its own algo ( flightsheet Apply OC ) |
| `--reset-oc` | `RESET_OC_ON_IDLE` | `false` | `true` = the GPU clocks / power limits are reset ( `gpu_reset_poststop.sh` ) when the miner or the overclock profile is no longer applied, also when the miner's own `RESET_OC` is off |
| `--reset-power-limit` | `RESET_POWER_LIMIT` | empty | power limit ( watts ) sent with the reset: `gpu_reset_poststop.sh <watts>`. Empty = the miner's own `POWER_LIMIT` |
| `--start-script` | `START_SCRIPT` | empty | absolute path of a script ( bash ) run when the miner would start, **before** the overclock profile and the miner start, once per start spell. Also works without a miner and without an OC profile. 60 s limit, errors are logged and miner-control carries on |
| `--stop-script` | `STOP_SCRIPT` | empty | same for stop: runs **after** the miner stop and the overclock reset, once per stop spell ( also when miner-control starts with nothing to start, and at service stop ) |
| `--docker-ignored-images` | `DOCKER_IGNORED_IMAGES` | empty | docker image keywords that never start / stop the miner |
| `--docker-ignored-images-starts-with` | `DOCKER_IGNORED_IMAGES_STARTS_WITH` | empty | docker image names that start with one of these never start / stop the miner |
| `--docker-ignored-containers` | `DOCKER_IGNORED_CONTAINERS` | empty | docker container name keywords that never start / stop the miner |
| `--docker-ignored-containers-starts-with` | `DOCKER_IGNORED_CONTAINERS_STARTS_WITH` | empty | docker container names that start with one of these never start / stop the miner |
| `--podman-ignored-images` | `PODMAN_IGNORED_IMAGES` | empty | podman image keywords that never start / stop the miner |
| `--podman-ignored-images-starts-with` | `PODMAN_IGNORED_IMAGES_STARTS_WITH` | empty | podman image names that start with one of these never start / stop the miner |
| `--podman-ignored-containers` | `PODMAN_IGNORED_CONTAINERS` | empty | podman container name keywords that never start / stop the miner |
| `--podman-ignored-containers-starts-with` | `PODMAN_IGNORED_CONTAINERS_STARTS_WITH` | empty | podman container names that start with one of these never start / stop the miner |
| `--podman-in-docker` | `PODMAN_IN_DOCKER_CONTAINER` | empty | name of a docker container that runs podman inside ( Nosana: `podman` ), podman is reached with `docker exec`. empty = podman on the host |
| `--docker-watch-containers` | `DOCKER_WATCH_CONTAINERS` | empty | docker container name keywords. all watch lists ( contains and starts with ) empty = idle mining ( the miner runs only while no container does ), any filled = the miner runs only while a matching container runs |
| `--docker-watch-containers-starts-with` | `DOCKER_WATCH_CONTAINERS_STARTS_WITH` | empty | docker container names that start with one of these, same as the contains list above |
| `--docker-watch-images` | `DOCKER_WATCH_IMAGES` | empty | docker image name keywords, same as above |
| `--docker-watch-images-starts-with` | `DOCKER_WATCH_IMAGES_STARTS_WITH` | empty | docker image names that start with one of these, same as the contains list above |
| `--podman-watch-containers` | `PODMAN_WATCH_CONTAINERS` | empty | podman container name keywords, same as above |
| `--podman-watch-containers-starts-with` | `PODMAN_WATCH_CONTAINERS_STARTS_WITH` | empty | podman container names that start with one of these, same as the contains list above |
| `--podman-watch-images` | `PODMAN_WATCH_IMAGES` | empty | podman image name keywords, same as above |
| `--podman-watch-images-starts-with` | `PODMAN_WATCH_IMAGES_STARTS_WITH` | empty | podman image names that start with one of these, same as the contains list above |
| `--idle-confirm-loops` | `IDLE_CONFIRM_LOOPS` | `7` | idle mining: checks in a row with no container before the miner starts |
| `--idle-check-interval` | `IDLE_CHECK_INTERVAL` | `2` | seconds between those checks |
| `--stop-event-delay` | `STOP_EVENT_DELAY` | `3` | seconds to wait after a container stops before acting, lets a restart finish. `0` = act at once |
| `--miner-start-call-limit` | `MINER_START_CALL_LIMIT` | `1` | most times to call the miner process start ( the miner start itself, not the start script or the OC profile ), until the next miner stop, more are skipped and logged. `0` = no limit |
| `--miner-stop-call-limit` | `MINER_STOP_CALL_LIMIT` | `2` | most times to call the miner process stop, until the next miner start. A stop call with no miner running does nothing anyway, the second call is the retry, more are skipped and logged. `0` = no limit |
| `--oc-start-call-limit` | `OC_START_CALL_LIMIT` | `1` | most times to call the OC profile apply ( OC_ALGO ), until the next miner stop, more are skipped and logged. `0` = no limit |
| `--oc-stop-call-limit` | `OC_STOP_CALL_LIMIT` | `1` | most times to call the OC reset ( gpu_reset_poststop.sh with RESET_OC_ON_IDLE ), until the next miner start, more are skipped and logged. `0` = no limit |
| `--script-start-call-limit` | `SCRIPT_START_CALL_LIMIT` | `1` | most times to call the START_SCRIPT, until the next miner stop, more are skipped and logged. `0` = no limit |
| `--script-stop-call-limit` | `SCRIPT_STOP_CALL_LIMIT` | `1` | most times to call the STOP_SCRIPT, until the next miner start, more are skipped and logged. `0` = no limit |
| `--docker-idle-stop-call-events` | `DOCKER_IDLE_STOP_CALL_EVENTS` | `init,start,create,unpause,restart` | comma separated docker event names that call the miner stop, idle mining ( no watch lists ). `LOG_EVENTS` true shows the names |
| `--docker-idle-start-call-events` | `DOCKER_IDLE_START_CALL_EVENTS` | `kill,destroy,remove,stop,die,died,pause` | comma separated docker event names that call the miner start, idle mining ( no watch lists ). `LOG_EVENTS` true shows the names |
| `--docker-watch-stop-call-events` | `DOCKER_WATCH_STOP_CALL_EVENTS` | `kill,destroy,remove,stop,die,died,pause` | comma separated docker event names that call the miner stop, watch lists. `LOG_EVENTS` true shows the names |
| `--docker-watch-start-call-events` | `DOCKER_WATCH_START_CALL_EVENTS` | `start,unpause,restart` | comma separated docker event names that call the miner start, watch lists. `LOG_EVENTS` true shows the names |
| `--podman-idle-stop-call-events` | `PODMAN_IDLE_STOP_CALL_EVENTS` | `init,start,create,unpause,restart` | comma separated podman event names that call the miner stop, idle mining ( no watch lists ). `LOG_EVENTS` true shows the names |
| `--podman-idle-start-call-events` | `PODMAN_IDLE_START_CALL_EVENTS` | `kill,destroy,remove,stop,die,died,pause` | comma separated podman event names that call the miner start, idle mining ( no watch lists ). `LOG_EVENTS` true shows the names |
| `--podman-watch-stop-call-events` | `PODMAN_WATCH_STOP_CALL_EVENTS` | `kill,destroy,remove,stop,die,died,pause` | comma separated podman event names that call the miner stop, watch lists. `LOG_EVENTS` true shows the names |
| `--podman-watch-start-call-events` | `PODMAN_WATCH_START_CALL_EVENTS` | `start,unpause,restart` | comma separated podman event names that call the miner start, watch lists. `LOG_EVENTS` true shows the names |
| `--max-log-bytes` | `MAX_LOG_BYTES` | `10485760` | miner log size limit ( 10 MB ) |
| `--log-check-interval` | `LOG_CHECK_INTERVAL` | `10` | seconds between log size checks |
| `--service gpu,cpu,aux` | - | none | also write these services |
| `--enable` | - | off | enable and restart the services given with `--service` ( leave it out to update while the service keeps running, the new script and conf are used at the next restart ) |
| `--rm-old` | - | off | first stop, disable and remove the old `docker_events_gpu` / `_cpu` / `_aux` services |
| `--reset-conf` | - | off | ignore the existing conf and write the defaults ( the old conf is always saved as `.bak-<date>` ) |
| `--no-script` / `--no-conf` | - | off | skip installing the script / writing the conf |
| `--dry-run` | - | off | print the conf and what would run, change nothing |

## Service files ( write the unit and reload systemd )

GPU:

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/service-files/miner-control_gpu-service.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/Miner-control/service-files/miner-control_gpu-service.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

CPU:

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/service-files/miner-control_cpu-service.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/Miner-control/service-files/miner-control_cpu-service.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

AUX:

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/service-files/miner-control_aux-service.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/Miner-control/service-files/miner-control_aux-service.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```
