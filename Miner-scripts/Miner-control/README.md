[Miner-scripts](../README.md)

# Miner-control

> ⚠️ **For testing / experimental purposes only. Use extreme caution with any custom scripts — you're risking your host or account being banned.** OctaSpace gives a clear warning about mining outside of its own idle mining platform, see the header of [miner-control.sh](miner-control.sh). On OctaSpace run the miner as an idle job instead, miner container images: [Container-images](../Container-images).

one script that starts and stops the miner on a worker ( docker, podman or no container ). replaces the separate docker events, podman, no docker and manual install scripts. [install.sh](install.sh) installs / updates `miner-control.sh`, writes `/etc/rigcontrol/miner-control.conf` and the `miner-control_gpu` / `_cpu` / `_aux` services.

Three parts, each on its own or in any combination: **miner** ( start / stop the miner ), **oc** ( apply an overclock profile, and reset it ) and **custom scripts** ( a start script first, a stop script last ).

**Run oc control only** is an option: no miner is started or stopped here ( something else runs it ), miner-control only applies an overclock profile when the miner would start and resets the clocks when it would stop. Set it in the conf with `--miner-start-stop false --oc-algo NAME` ( add `--reset-oc true` to reset the clocks when it stops ), or per flightsheet in the Advanced group of the flightsheet window ( `MINER_START_STOP` = false, `OC_ALGO` = the profile; the flightsheet needs no miner ). A flightsheet value replaces the conf value for that flightsheet, `( conf )` / empty uses the conf value. The same works with only the custom scripts ( `--start-script`, `--stop-script` ). With `MINER_START_STOP` false in the conf a service needs no flightsheet at all: when no rig config exists for it ( `rig-gpu.json` / `rig-cpu.json` / `rig-aux.json` ) it starts and runs with the conf settings only. With `MINER_START_STOP` true a missing rig config is an error and the service exits. With `MINER_START_STOP` false ( conf or flightsheet ) the checks for a miner are skipped: the miner install and versions, cpu threads, algo and api settings, and the miner binary check, so a fresh rig needs only `miner-control.conf`. miner-control can also be installed on its own, without the miner scripts ( `/usr/local/bin/lib`, from `write-script-files.sh` ): with `MINER_START_STOP` false in the conf it runs from `miner-control.conf` only ( no flightsheet, so no per-flightsheet settings ). An overclock profile also needs `gpu_apply_ocs.sh` and the profile files, `RESET_OC_ON_IDLE` needs `gpu_reset_poststop.sh`; custom start / stop scripts need nothing else. With `MINER_START_STOP` true the miner scripts are needed.

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/Miner-control/install.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f" --miner-start-stop false --oc-algo pearlhash --reset-oc true --service gpu --enable; rc=$?; rm -f "$f"; (exit $rc)
```

## Install / update

installs or updates, enables and restarts the gpu service ( `cpu` / `aux` for the other types ). a setting you do not give keeps its current value, a setting never set gets its default. add `--rm-old` the first time, when the worker still has the old `docker_events_*` services.

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/Miner-control/install.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f" --service gpu --enable; rc=$?; rm -f "$f"; (exit $rc)
```

**download check:** `miner-control.sh` and the service scripts are checked against the sha256 listed in `SHA256SUMS` in the repo root ( same as `sha256sum file` compared with its line ), a file that differs is not run, a file that is not listed is shown as "not verified" and goes on. `RIGCONTROL_SKIP_VERIFY=1` skips the check.

## No docker, no podman, just run the miner

no container watching, the miner runs while the service is active.

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/Miner-control/install.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f" --docker false --podman false --service gpu --enable; rc=$?; rm -f "$f"; (exit $rc)
```

## Nosana ( podman )

Nosana runs podman inside a docker container named `podman`. idle mining: the miner runs while no job container runs in it, its `tunnel-api-*` / `frpc-api-*` containers are ignored, checks every 5 seconds.

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/Miner-control/install.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f" --docker false --podman true --podman-in-docker podman --podman-ignored-containers tunnel-api-,frpc-api- --idle-check-interval 5 --service gpu --enable; rc=$?; rm -f "$f"; (exit $rc)
```

## Clore

idle mining: the miner runs while no container runs, Clore's `cloreai/monitoring` container does not stop it.

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/Miner-control/install.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f" --docker true --podman false --docker-ignored-images cloreai/monitoring --service gpu --enable; rc=$?; rm -f "$f"; (exit $rc)
```

### Clore idle job ( watch container + image )

The miner runs only while Clore's idle job container is running ( example names: container `ubuntu_24`, image `clore_idle_job` - check yours with `docker ps` ). The image keyword is **contains**, so `clore_idle_job` also matches a longer image name. When a container list and an image list are both supplied, a container is only watched when its name **and** its image match; with only one of them supplied, that one decides.

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/Miner-control/install.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f" --docker true --podman false --docker-watch-containers ubuntu_24 --docker-watch-images clore_idle_job --service gpu --enable; rc=$?; rm -f "$f"; (exit $rc)
```

## Flightsheet lists

The flightsheet window ( Flightsheets tab ) has four text boxes, sharing one line above `To clipboard` evenly, that override the docker lists of the conf for that flightsheet: `IGNORE_CONTAINER` ( `DOCKER_IGNORED_CONTAINERS` ), `IGNORE_IMAGE` ( `DOCKER_IGNORED_IMAGES` ), `TARGET_CONTAINER` ( `DOCKER_WATCH_CONTAINERS` ), `TARGET_IMAGE` ( `DOCKER_WATCH_IMAGES` ) ( docker names shown ). Comma separated names, same rules as the list flags ( contains match ). A filled box replaces that conf list, an empty box leaves the conf list as it is. The `ENGINE` dropdown on the first line is one or the other: `( conf )` ( the `DOCKER` / `PODMAN` of the conf; the boxes then set the podman lists only when just podman is on there, otherwise the docker lists ), `docker` ( watch docker only ) or `podman` ( watch podman only ). The four boxes always set the lists of that engine. With `podman` the `PODMAN_DOCKER` box shows: the docker container that runs podman inside ( `PODMAN_IN_DOCKER_CONTAINER`, Nosana: `podman` ), empty = the conf value. The other engine's lists are not touched.

The group's first line has the dropdowns `ALWAYS_LOGS` and `SCREEN_SESSION` ( `( conf )` / `true` / `false` ). The line below the four container / image boxes has the four `*_STARTS_WITH` boxes ( `IGNORE_CONTAINER_STARTS_WITH`, `IGNORE_IMAGE_STARTS_WITH`, `TARGET_CONTAINER_STARTS_WITH`, `TARGET_IMAGE_STARTS_WITH` ), the starts-with lists of the chosen engine. Below those a line with the `START_SCRIPT` and `STOP_SCRIPT` boxes ( absolute paths, empty = the conf value ). The next line has the `ENGINE` dropdown and the dropdowns `MINER_START_STOP`, `RESET_OC_ON_IDLE` ( `( conf )` = not set here, the conf value is used, `true`, `false` ) and boxes `OC_ALGO`, `RESET_POWER_LIMIT` ( empty = the conf value ). Each replaces the setting of the same name for that flightsheet; a wrong value is logged and skipped.

With `MINER_START_STOP` set to `false` in the flightsheet a miner is not needed: the flightsheet can be saved and sent without one ( oc profile and / or custom scripts only ), and miner-control starts without a miner. With the conf value `true` and no miner in the flightsheet, miner-control still stops with a "MINER not set" error.

miner-control reads them from the flightsheet file ( `rig-<type>.json` ) when it starts, so they apply the next time miner-control is restarted ( use the flightsheet's Restart option ); nothing restarts it automatically. The rig scripts ( `write-script-files.sh` ) have to be up to date on the worker. `TARGET_CONTAINER` was `TARGET_NAME` before: old flightsheets keep working ( `target_name` is read as `target_container` ) and are saved with the new key.

## Options

every flag with its default.

### List values

a list option ( ignored / watch containers and images ) takes several names separated by commas, no spaces: `--docker-watch-containers ubuntu_24,other_job`. Quotes around the whole value are fine on the command line ( `"ubuntu_24,other_job"` ), the shell removes them; quotes inside the value, spaces and any character other than letters, digits and `. _ / : @ -` are refused. In the conf file each name is written in quotes, separated by spaces: `DOCKER_WATCH_CONTAINERS=("ubuntu_24" "other_job")`.

Within one list a single matching name is enough. When a watch container list and a watch image list are both supplied, a container is watched only when its name matches one entry of the container list **and** its image matches one entry of the image list.

every container / image list comes in two kinds, both without case: the plain list ( `--docker-watch-images` ... ) is **contains**, a keyword matches anywhere in the name ( `octa` matches `octaspace/octa-mining:latest` and `octa_idle_job_286` ), and the `-starts-with` list ( `--docker-watch-images-starts-with` ... ) is **starts with**, the name has to begin with the value ( `octaspace/` matches `octaspace/octa-mining` but not `registry/octaspace/x` ). use both together if you like, a match in either counts. keep a contains keyword specific, a short one matches more containers.

| flag | conf setting | default | what it does |
|---|---|---|---|
| `--docker` | `DOCKER` | `true` | watch docker containers |
| `--podman` | `PODMAN` | `false` | watch podman containers. docker and podman both `false` = no watching, the miner runs while the service is active |
| `--screen` | `SCREEN_SESSION` | `true` | `true` = miner in a screen session ( `sudo screen -r gpu` ), `false` = no screen, output in the service journal |
| `--always-logs` | `ALWAYS_LOGS` | `true` | always write the miner log file ( `/run/rigcontrol/<type>_miner.log` ) |
| `--log-events` | `LOG_EVENTS` | `false` | `true` = every docker / podman event is written to the log ( type, action, container name, image ), also ignored ones and non-container events |
| `--miner-start-stop` | `MINER_START_STOP` | `true` | `true` = the miner is started / stopped with the containers. `false` = miner-control never starts or stops the miner, it only applies the overclock profile ( `--oc-algo` ) when the miner would start and resets the clocks ( `RESET_OC` ) when it would stop |
| `--oc-algo` | `OC_ALGO` | empty | algo name of the overclock profile to apply ( `gpu_apply_ocs.sh <algo>` ) when the miner would start, with or without miner start / stop. empty = only the miner start applies the overclock of its own algo ( flightsheet Apply OC ) |
| `--reset-oc` | `RESET_OC_ON_IDLE` | `false` | `true` = the GPU clocks / power limits are reset ( `gpu_reset_poststop.sh` ) when the miner or the overclock profile is no longer applied, also when the miner's own `RESET_OC` is off |
| `--reset-power-limit` | `RESET_POWER_LIMIT` | empty | power limit ( watts ) sent with the reset: `gpu_reset_poststop.sh <watts>`. Empty = the miner's own `POWER_LIMIT` |
| `--start-script` | `START_SCRIPT` | empty | absolute path of a script ( run with bash ) that runs when the miner would start, **before** the overclock profile and the miner start, once per start spell ( a miner restart by miner-control does not run it again ). Works without a miner ( `--miner-start-stop false` ) and without an OC profile. The environment has `MINER_CONTROL_EVENT=start` and `SERVICE_TYPE`. Output goes to the miner-control log, 60 s limit, a missing script, an error or a timeout is logged and miner-control carries on. Empty = off |
| `--stop-script` | `STOP_SCRIPT` | empty | same for stop: runs **after** the miner stop and the overclock reset, once per stop spell. It also runs once when miner-control starts and nothing is to be started yet, and when the service stops. `MINER_CONTROL_EVENT=stop` |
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
| `--docker-idle-stop-call-events` | `DOCKER_IDLE_STOP_CALL_EVENTS` | `init,start,create,unpause,restart` | comma separated docker event names that call the miner stop, idle mining ( no watch lists ) |
| `--docker-idle-start-call-events` | `DOCKER_IDLE_START_CALL_EVENTS` | `kill,destroy,remove,stop,die,died,pause` | comma separated docker event names that call the miner start, idle mining ( no watch lists ) |
| `--docker-watch-stop-call-events` | `DOCKER_WATCH_STOP_CALL_EVENTS` | `kill,destroy,remove,stop,die,died,pause` | comma separated docker event names that call the miner stop, watch lists |
| `--docker-watch-start-call-events` | `DOCKER_WATCH_START_CALL_EVENTS` | `start,unpause,restart` | comma separated docker event names that call the miner start, watch lists |
| `--podman-idle-stop-call-events` | `PODMAN_IDLE_STOP_CALL_EVENTS` | `init,start,create,unpause,restart` | comma separated podman event names that call the miner stop, idle mining ( no watch lists ) |
| `--podman-idle-start-call-events` | `PODMAN_IDLE_START_CALL_EVENTS` | `kill,destroy,remove,stop,die,died,pause` | comma separated podman event names that call the miner start, idle mining ( no watch lists ) |
| `--podman-watch-stop-call-events` | `PODMAN_WATCH_STOP_CALL_EVENTS` | `kill,destroy,remove,stop,die,died,pause` | comma separated podman event names that call the miner stop, watch lists |
| `--podman-watch-start-call-events` | `PODMAN_WATCH_START_CALL_EVENTS` | `start,unpause,restart` | comma separated podman event names that call the miner start, watch lists |
| `--max-log-bytes` | `MAX_LOG_BYTES` | `10485760` | miner log size limit ( 10 MB ) |
| `--log-check-interval` | `LOG_CHECK_INTERVAL` | `10` | seconds between log size checks |
| `--service gpu,cpu,aux` | - | none | also write these services |
| `--enable` | - | off | enable and restart the services given with `--service` ( leave it out to update while the service keeps running, the new script and conf are used at the next restart ) |
| `--rm-old` | - | off | first stop, disable and remove the old `docker_events_gpu` / `_cpu` / `_aux` services |
| `--reset-conf` | - | off | ignore the existing conf and write the defaults ( the old conf is always saved as `.bak-<date>` ) |
| `--no-script` / `--no-conf` | - | off | skip installing the script / writing the conf |
| `--dry-run` | - | off | print the conf and what would run, change nothing |
