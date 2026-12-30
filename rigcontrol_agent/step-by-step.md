[Get started](../README.md#get-started) | [README](README.md)

# Agent step-by-step ( Ubuntu worker )

install the agent, certificates, signed commands, miner api ports and idle mining, one step after the other. the other parts ( description, full install, miner api settings, templates, notes ) are in the [README](README.md).

## Contents

1. **[install the agent](#1-install-the-agent)**
   * [update an installed agent](reference.md#updating-an-install)
2. [certificates: test on one worker](#2-certificates-test-on-one-worker)
3. [certificates: the rest of the workers](#3-certificates-the-rest-of-the-workers)
4. [check the certificates](#4-check-the-certificates)
5. [signed commands ( optional, the next step )](#5-signed-commands--optional-)
6. [OctaSpace node stats ( optional )](#6-octaspace-node-stats--optional-)
7. [miner api ports and discovery](#7-miner-api-ports-and-discovery)
8. [idle mining in a container](#8-idle-mining-in-a-container)

## 1. Install the agent

on the worker. use your dashboard server's IP, the user `admin` and the MQTT password you set in the server install. put single quotes around the password:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --server 10.10.0.10 --user admin --pass 'YOUR_MQTT_PASSWORD'; rc=$?; rm -f "$f"; (exit $rc)
```

it asks a few questions (answer `y`), installs python, downloads the agent and starts it. after a minute the worker shows on the dashboard. this connection is encrypted but the worker does not check the server yet, steps 2 to 4 add that.

to update an installed agent later (keeps all your settings, more options in [updating an install](reference.md#updating-an-install), for a Raspberry Pi / no GPU worker add `--pi`, see [Raspberry Pi / worker without a GPU](reference.md#raspberry-pi--worker-without-a-gpu)):

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --update; rc=$?; rm -f "$f"; (exit $rc)
```

to update without any questions, add `-y` (replaces all the agent files, also use this for the dashboard Send Cmd, there is no terminal there to answer):

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --update -y; rc=$?; rm -f "$f"; (exit $rc)
```

the miner services are now named `miner-control_gpu` / `_cpu` / `_aux` ( was `docker_events_*` ). an agent update does not change an existing agent conf, this renames the service names in it ( the commented example lines and any `*_SERVICE_NAME` value, the old conf is kept as `.bak-names-<date>`, `--restart` restarts the agent so it reports the new names, `--dry-run` only shows the changed lines ):

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/update-service-names.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/update-service-names.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --restart; rc=$?; rm -f "$f"; (exit $rc)
```

to check whether a worker has the latest agent files, run the compare script on it (nothing is changed, it downloads the files from GitHub to a temp folder and compares them with the installed ones, add `--diff` to see what is different). from the dashboard, Ctrl+click the orange update agent button to run it on the selected workers:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/compare-agent-files.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/compare-agent-files.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

it checks the agent, telemetry, command runner and service files, the new options your `rigcontrol-agent.conf` does not have yet, and the cpu / gpu / aux service files (skipped when not installed).

files the install creates on the worker:

```
/etc/rigcontrol/rigcontrol-agent.conf                settings (server, user, password, certificates, flags)
/usr/local/bin/rigcontrol_agent.py                   the agent
/usr/local/bin/rigcontrol_telemetry.py               collects the stats (your flags are kept on update)
/usr/local/bin/rigcontrol_cmd.sh                     runs the dashboard commands
/etc/systemd/system/rigcontrol-agent.service         the service
/usr/local/lib/rigcontrol-agent/.venv                python environment with the agent's packages
/var/lib/rigcontrol/rigcontrol_stats.db              local stats history
/run/rigcontrol/                                     logs and pid files (cleared at reboot)
/etc/rigcontrol/rigcontrol-agent.conf.bak-<date>     backup of the old settings (new install / update)
/etc/rigcontrol/ca.crt, client.crt, client.key       added by step 2 (certificates)
```

## 2. Certificates: test on one worker

each worker makes its own key and the server signs it with a one-time code. this needs the enrollment service from the server setup (server README step 4). try it on one worker first, over ssh.

on the dashboard server, start the service and read the code (the log ends with the command to run on the worker):

```
sudo systemctl start rigcontrol-enroll
sleep 5
sudo journalctl -u rigcontrol-enroll -n 12 --no-pager
```

ssh to the worker, paste the command from the end of the log and answer `y`.

check the worker is still online in the dashboard.

## 3. Certificates: the rest of the workers

on the dashboard server, start the service again for the number of workers left (here 5) and read the new code:

```
sudo systemctl set-environment ENROLL_COUNT=5
sudo systemctl restart rigcontrol-enroll
sleep 5
sudo journalctl -u rigcontrol-enroll -n 12 --no-pager
sudo systemctl unset-environment ENROLL_COUNT
```

in the dashboard select those workers, open Send Cmd and send the printed command with `-y` added at the end (from the dashboard there is no terminal to answer questions).

each worker restarts its agent a few seconds after the reply and is offline for a moment.

## 4. Check the certificates

on a worker, the log must say `verify=on`:

```
sudo journalctl -u rigcontrol-agent.service -n 200 --no-pager | grep -E "MQTT TLS|Connecting to MQTT"
```

when every worker shows online, finish on the dashboard server with its steps 5 and 6 (verified mode for the dashboard server, require certificates).

on boot the agent waits for a missed command re-send to finish before the miner services start. the wait is `MQTT_READY_WAIT_SECONDS` in `/etc/rigcontrol/rigcontrol-agent.conf` (default `30`, max `90`, `0` = no wait). the miner services wait at most `MQTT_CONNECT_WAIT_SECONDS` in total (default `300`, max `600`, `0` = no wait, long enough to log in locally and fix a boot crash) for the agent to connect to MQTT and finish this wait, then start anyway (for example when the dashboard server is down), read when the agent starts:

```
sudo sed -i 's/^MQTT_READY_WAIT_SECONDS=.*/MQTT_READY_WAIT_SECONDS=15/' /etc/rigcontrol/rigcontrol-agent.conf
sudo systemctl restart rigcontrol-agent.service
```

## 5. Signed commands ( optional )

the next step after the certificates. the dashboard server signs everything it sends to a worker (commands, refresh, check, stats requests, settings) and the worker only acts on messages with a valid signature. details, test and refused-command reasons: [signed commands guide](../rigcontrol_dashboard_server_pi/guides/command-signing.md). the Windows agent has its own [steps](README.md#windows-worker---signed-commands), the Pi (`rasp`) agent does not check signatures yet.

**a. update the agents first** (step 1, or the orange update agent button on the dashboard). this gets the new agent code and the python package `cryptography`, signing is still off.

**b. update the server**, on the dashboard server. `--all` is needed this once:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --update --all; rc=$?; rm -f "$f"; (exit $rc)
```

**c. create the signing key**, on the dashboard server. use the command it prints to set the public key on the workers:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/command-signing-keys.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/scripts/command-signing-keys.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

**d. test and enforce**, with Send Cmd on one worker:

1. send `date`, it should run
2. send this, it makes the worker refuse unsigned commands:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/command-signing-set.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/command-signing-set.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --require; rc=$?; rm -f "$f"; (exit $rc)
```

3. send `date` again, it must still run

when it works, do step 2 on all the workers. to go back, use `--optional` instead of `--require`.

**check** a refused command shows return code 126 in send cmd, and on the worker:

```
sudo journalctl -u rigcontrol-agent.service -n 100 --no-pager | grep -E "REJECTED"
```

## 6. OctaSpace node stats ( optional )

skip this unless the worker runs the OctaSpace node (osn). by default the agent reads GPU, CPU and memory stats from the worker itself. to use the osn metrics instead, turn on both flags together:

* `OSN_PRIMARY=1`: GPU, CPU and memory stats come from osn only, the agent does not read the GPU itself (default `0`, off)
* `OSN_ALLOW_MISSING_GPU_STATS=1`: osn leaves out a few values such as the memory temperature, so the agent also fetches those in a light way (`lspci` / `/proc`, without `nvidia-smi`) (default `1`, on, only used when `OSN_PRIMARY=1`)
* `GPU_SUPPORTED_CLOCKS=1` (default `1`, on; `0` turns it off): read each GPU's supported clocks once (`nvidia-smi -i N -q -d SUPPORTED_CLOCKS`, or the AMD sysfs lists), save them to `/var/lib/rigcontrol/gpu_supported_clocks.json` and send them with every refresh; the dashboard shows them in a popup when you click a GPU name in the GPU's tabs. 50-series (Blackwell) cards are never asked for the supported list (the driver puts them in `GPU requires reset`); they only report their max graphics and memory clock (`clocks.max.sm` / `clocks.max.mem`). Not read while `OSN_PRIMARY=1` (only a cached file is used)

on the worker:

```
sudo sed -i 's/^OSN_PRIMARY=.*/OSN_PRIMARY=1/; s/^#\?OSN_ALLOW_MISSING_GPU_STATS=.*/OSN_ALLOW_MISSING_GPU_STATS=1/' /etc/rigcontrol/rigcontrol-agent.conf
sudo systemctl restart rigcontrol-agent.service
grep -E "^#?OSN_" /etc/rigcontrol/rigcontrol-agent.conf
```

the last line shows the two flags as set. to go back to reading the worker itself, set `OSN_PRIMARY=0` the same way.

## 7. Miner API ports and discovery

each miner's api host and port come from the flightsheet: the known miner template in `miners.json` ( Settings > Miners > Templates: `api_host`, `api_port`, `api_args` ) puts the api flags into the miner command and `api_host` / `api_port` into the worker's `rig-<gpu|cpu|aux>.json`, and the agent reads them from there. there is no `api.conf` any more. `<MINER>_API_PORT` / `<MINER>_API_HOST` in `rigcontrol-agent.conf` is used first for a miner that runs in a docker container ( an OctaSpace idle job, no flightsheet started it, its api port can differ ), for any other miner the flightsheet value is used first and the conf only when the flightsheet has none ( this is also how a custom miner gets its port, add its api flags to its args yourself ). a flightsheet made before this change has no api values: apply it again from the dashboard, until then the agent shows no stats for the miner unless API discovery is on. an old `/etc/rigcontrol/api.conf` is ignored and can be deleted.

a miner that runs in a docker container ( an OctaSpace idle job ) is covered in [8. idle mining in a container](#8-idle-mining-in-a-container).

API discovery is off by default. turn it on with `API_DISCOVERY=1` in `/etc/rigcontrol/rigcontrol-agent.conf` (read live, no restart):

```
sudo sed -i 's/^API_DISCOVERY=.*/API_DISCOVERY=1/' /etc/rigcontrol/rigcontrol-agent.conf
```

when no port is set (or the set port does not answer) for a custom miner or an unknown binary, the agent then looks at the TCP ports the miner process listens on, tries each one for a JSON api (ports on 127.0.0.1 first, then 0.0.0.0, reached on 127.0.0.1) and uses the first that answers with a hashrate number in it. the unit is taken from the field name (kh, mh, gh, th), otherwise H/s is assumed. it logs `API discovery ... found 127.0.0.1:<port>`. the same fallback is used by the `cpu.api` / `gpu.api` / `aux.api` commands. a port you set always wins, discovery only runs when it is missing or fails. a found port is not saved anywhere, it is looked up again ( at most once a minute ) when it is needed.

## 8. Idle mining in a container

for a miner that runs in a docker container, for example an OctaSpace idle job ( `octa_idle_job_286` running `crossedwires/wildrig-ng` ). no flightsheet starts it, so the agent finds it and reads its stats on its own.

**how the agent finds it:** a running container whose image or name contains a known miner name ( xmrig, wildrig, gminer, t-rex, ... ) is a mining container. the miner is shown in the Miner column.

**api port:** there is no flightsheet for it, so give the agent the port in `/etc/rigcontrol/rigcontrol-agent.conf` ( `WILDRIG_API_HOST` / `WILDRIG_API_PORT` and so on, `wildrig-ng` is its own miner with `WILDRIG_NG_API_HOST` / `WILDRIG_NG_API_PORT`, and falls back to the `WILDRIG_` lines when its own are not set ). for a container miner these lines are used first, a flightsheet miner keeps its flightsheet port, so both can use different ports. the quickest way: Settings > Miners > **Copy api cmd**, run what it copies on the worker ( it updates the lines that exist and adds the missing ones ). the api has to be reachable from the host ( host network, or a published port ) and the miner inside has to have its api switched on.

**idle mining container names ( restrict ):** an idle mining container, for example an OctaSpace `octa_idle_job`, is told apart from a rental container that happens to run a known miner image ( and may have open ports ) by its name. in `rigcontrol-agent.conf` ( comma separated words, no case ):

```
MINER_CONTAINER_RESTRICT=1
MINER_CONTAINER_STARTS_WITH=octa_idle_job
```

* `MINER_CONTAINER_RESTRICT`: **on by default** ( `1` ). only a running container whose name is in the lists is accepted as a mining container. `0` = every container counts, the lists are ignored
* `MINER_CONTAINER_CONTAINS`: the container name contains one of the words
* `MINER_CONTAINER_STARTS_WITH`: the container name starts with one of the words
* with the restriction on, a container that is in neither list is ignored: no miner is detected for it, no api calls are made to it and no stats are taken from it, so a worker rental with open ports is never reported as a miner. **both lists empty = no container is accepted at all**, the agent does not look for a miner in docker
* the watchdog action **Restart: Docker** only restarts a container that is in the lists ( the row's own keyword has to match as well ), the others are logged as `[docker-restart] not restarted, not in MINER_CONTAINER_CONTAINS ...`
* a miner started on the host ( flightsheet, screen ) is not affected
* the docker list of the worker row still shows every container
* every miner detection ( each telemetry collection ) the agent logs which restriction it uses while a known miner container is running: `[Telemetry] container name filter ( MINER_CONTAINER_STARTS_WITH=octa_idle_job ): mining container: octa_idle_job_286; ignored: ...`
* the install and update template has `MINER_CONTAINER_RESTRICT=1` and `MINER_CONTAINER_STARTS_WITH=octa_idle_job`. **an agent that is updated without a list in its conf accepts no container miner until a list is set**

**when the api does not answer:** a container miner that does not answer is asked every poll for 120 s ( the api needs time to start ), then the agent stops asking until the container changes ( a new container, or the same one restarted so its start time / uptime changes ) or `rigcontrol-agent.conf` is edited. it logs `api in the container failed` once and the dashboard shows the error. a flightsheet miner is asked every poll as before.
