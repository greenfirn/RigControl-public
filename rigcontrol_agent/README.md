[Get started](../README.md#get-started)

# Agent install ( ubuntu worker )

## Description

the agent runs on every worker and sends its stats to the dashboard. the [dashboard server](../rigcontrol_dashboard_server_pi/README.md) must be running first. follow the steps in order on each worker, copy and paste each block. `10.10.0.10` is your dashboard server's IP, replace it with yours. windows workers: see the windows section further down.

## Contents

* [important update notes](../IMPORTANT-UPDATES.md) ( Dec 9, 2026 )

**full install ( new worker with certificates and signed commands )**

* [new worker: certificates and signed commands](#new-worker-certificates-and-signed-commands)

**before you install**

* [recommended ( pin the network adapter, reserve rental ports, huge pages )](#recommended)
* [overclocking / extras ( py-nvtool, fan control, overclock scripts )](#overclocking--extras)

**agent install ( step-by-step )**

1. **[install the agent](#1-install-the-agent)**
   * [update an installed agent](reference.md#updating-an-install)
2. [certificates: test on one worker](#2-certificates-test-on-one-worker)
3. [certificates: the rest of the workers](#3-certificates-the-rest-of-the-workers)
4. [check the certificates](#4-check-the-certificates)
5. [signed commands ( optional, the next step )](#5-signed-commands--optional-)
6. [OctaSpace node stats ( optional )](#6-octaspace-node-stats--optional-)
7. [miner api ports and discovery](#7-miner-api-ports-and-discovery)
8. [idle mining in a container](#8-idle-mining-in-a-container)

**other workers and certificates**

* [Windows worker - install](#windows-worker---install)
* [Windows worker - update](#windows-worker---update)
* [Windows worker - certificates](#windows-worker---certificates)
* [Windows worker - signed commands](#windows-worker---signed-commands)
* [back to test mode ( start over with new certificates )](#back-to-test-mode--start-over-with-new-certificates-)

**miner scripts and api**

* [miner api port table ( api flags for each miner )](#miner-api-port-table)
* [miner scripts ( install the miner launcher scripts )](#miner-scripts)
* [update miner versions on workers](#update-miner-versions-on-workers)
* [custom api / logs](#custom-api--logs)

**watchdog**

* [watchdog ( install, update, --clean )](../watchdog/README.md)

**reference**

* [update notes](#update-notes)
* [telemetry flow (each poll)](#telemetry-flow-each-poll)
* [updating, useful commands](reference.md)

## Recommended

on each worker, before the install.

### 1. Pin the network adapter name

linux can rename the network adapter (for example `enp3s0` to `enp4s0`) when you change hardware, add or remove a GPU or another PCIe card, or update the kernel. the network settings (static IP, netplan) then no longer match and the worker drops off the network. [setup-fixed-link.sh](setup-fixed-link.sh) pins the adapter's current name to its MAC address so the name stays the same. it finds the first wired adapter and writes `/etc/systemd/network/10-fixed.link`:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/setup-fixed-link.sh | bash
sudo bash ~/setup-fixed-link.sh
```

check the file it wrote, the name applies after the next reboot:

```
cat /etc/systemd/network/10-fixed.link
ip -br link
```

### 2. Reserve rental ports

if the worker rents out services on a port range, reserve that range so the agent's own outgoing connections never use one of those ports. services can still bind them. on the worker, replace `51000-52000` with your range:

```
echo "net.ipv4.ip_local_reserved_ports = 51000-52000" | sudo tee /etc/sysctl.d/99-rental-ports.conf
sudo sysctl --system
cat /proc/sys/net/ipv4/ip_local_reserved_ports
```

the last line should print your range.

to change the range later, write the new range over the old one and reload, replace `52001-53000` with your new range:

```
echo "net.ipv4.ip_local_reserved_ports = 52001-53000" | sudo tee /etc/sysctl.d/99-rental-ports.conf
sudo sysctl --system
cat /proc/sys/net/ipv4/ip_local_reserved_ports
```

to remove the reservation:

```
sudo rm /etc/sysctl.d/99-rental-ports.conf
echo "" | sudo tee /proc/sys/net/ipv4/ip_local_reserved_ports
```

### 3. Huge pages for cpu mining

cpu miners that use huge pages ( xmrig and its forks, randomx algos ) are faster with them, and a miner started without them prints a "huge pages" warning. this sets 1280 huge pages ( 2 MB each, about 2.5 GB of memory ) on every boot, the number of pages is a value you can change in the command. it removes any other `vm.nr_hugepages` line from `/etc/sysctl.conf` and `/etc/sysctl.d/*.conf` first so nothing overrides it, writes `/etc/sysctl.d/99-hugepages.conf`, applies it and prints the huge pages status:

```
sudo sed -i '/^[[:space:]]*vm\.nr_hugepages[[:space:]]*=/d' /etc/sysctl.conf /etc/sysctl.d/*.conf; echo 'vm.nr_hugepages=1280' | sudo tee /etc/sysctl.d/99-hugepages.conf && sudo sysctl -p /etc/sysctl.d/99-hugepages.conf && grep HugePages_ /proc/meminfo
```

`HugePages_Total` should print `1280`. `HugePages_Free` goes down while a miner is using them. if `HugePages_Total` is lower than you set, there was not enough free memory in one block, reboot and run the last line again.

## Overclocking / Extras

optional, for NVIDIA workers. both use [py-nvtool](../py-nvtool/py-nvtool-install-usage.txt) (Akisoft41), a small command line tool for clocks, offsets, power limit and fans. install it on the worker once:

```
wget https://github.com/Akisoft41/py-nvtool/releases/download/v0.2.0/py-nvtool.py
chmod +x py-nvtool.py
sudo cp py-nvtool.py /usr/sbin/py-nvtool
sudo py-nvtool
```

the last line should print the GPU info. if the download is not available, this repo keeps a backup copy, see the [py-nvtool folder](../py-nvtool/py-nvtool-install-usage.txt).

* **fan control** needs py-nvtool: the [fan curve daemon](../Fan-control/README.md) loads it to set the fan speed from the GPU temperature. install py-nvtool first, then follow the Fan-control README. fans can not be controlled while a GPU is passed through to a VM
* **overclocking scripts** are optional: the scripts in [Overclocks](../Overclocks) use py-nvtool to apply and reset core and memory offsets, locked clocks and power limits per GPU model (`gpu_apply_ocs(py-nvtool)-...` and `gpu_reset-Nvidia(py-nvtool).sh`). pick the one for your card, or copy one and edit the values

## New worker: certificates and signed commands

for a new worker when the server already has certificates and signed commands set up (server README steps 4 to 7). run each block where it says.

**1. on the worker**, install the agent:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh | sudo bash -s -- --server 10.10.0.10 --user admin --pass 'YOUR_MQTT_PASSWORD'
```

> **note, Raspberry Pi / worker without a GPU:** add `--pi` to the install command above ( limited telemetry ) and to later agent updates, `--pi` is only for the agent install / update. follow the same steps below for certificates, signing etc. [more on the Pi install and update](reference.md#raspberry-pi--worker-without-a-gpu)

**2. on the dashboard server**, start the enrollment service, then run the command at the end of its log on the worker:

```
sudo systemctl set-environment ENROLL_COUNT=1
sudo systemctl restart rigcontrol-enroll
sleep 5
sudo journalctl -u rigcontrol-enroll -n 12 --no-pager
sudo systemctl unset-environment ENROLL_COUNT
```

**3. on the dashboard server**, get the command that sets the public key on the worker:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/command-signing-keys.sh | sudo bash
```

**4. on the worker**, run that command, then enforce:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/command-signing-set.sh | sudo bash -s -- --require
```

**5. check**, the log must say `verify=on`, and `date` from Send Cmd must run:

```
sudo journalctl -u rigcontrol-agent.service -n 200 --no-pager | grep -E "MQTT TLS|Connecting to MQTT"
```

## 1. Install the agent

on the worker. use your dashboard server's IP, the user `admin` and the MQTT password you set in the server install. put single quotes around the password:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh | sudo bash -s -- --server 10.10.0.10 --user admin --pass 'YOUR_MQTT_PASSWORD'
```

it asks a few questions (answer `y`), installs python, downloads the agent and starts it. after a minute the worker shows on the dashboard. this connection is encrypted but the worker does not check the server yet, steps 2 to 4 add that.

to update an installed agent later (keeps all your settings, more options in [updating an install](reference.md#updating-an-install), for a Raspberry Pi / no GPU worker add `--pi`, see [Raspberry Pi / worker without a GPU](reference.md#raspberry-pi--worker-without-a-gpu)):

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh | sudo bash -s -- --update
```

to update without any questions, add `-y` (replaces all the agent files, also use this for the dashboard Send Cmd, there is no terminal there to answer):

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh | sudo bash -s -- --update -y
```

the miner services are now named `miner-control_gpu` / `_cpu` / `_aux` ( was `docker_events_*` ). an agent update does not change an existing agent conf, this renames the service names in it ( the commented example lines and any `*_SERVICE_NAME` value, the old conf is kept as `.bak-names-<date>`, `--restart` restarts the agent so it reports the new names, `--dry-run` only shows the changed lines ):

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/update-service-names.sh | sudo bash -s -- --restart
```

to check whether a worker has the latest agent files, run the compare script on it (nothing is changed, it downloads the files from GitHub to a temp folder and compares them with the installed ones, add `--diff` to see what is different). from the dashboard, Ctrl+click the orange update agent button to run it on the selected workers:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/compare-agent-files.sh | sudo bash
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

the next step after the certificates. the dashboard server signs everything it sends to a worker (commands, refresh, check, stats requests, settings) and the worker only acts on messages with a valid signature. details, test and refused-command reasons: [signed commands guide](../rigcontrol_dashboard_server_pi/guides/command-signing.md). the Windows agent has its own [steps](#windows-worker---signed-commands), the Pi (`rasp`) agent does not check signatures yet.

**a. update the agents first** (step 1, or the orange update agent button on the dashboard). this gets the new agent code and the python package `cryptography`, signing is still off.

**b. update the server**, on the dashboard server. `--all` is needed this once:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh | sudo bash -s -- --update --all
```

**c. create the signing key**, on the dashboard server. use the command it prints to set the public key on the workers:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/command-signing-keys.sh | sudo bash
```

**d. test and enforce**, with Send Cmd on one worker:

1. send `date`, it should run
2. send this, it makes the worker refuse unsigned commands:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/command-signing-set.sh | sudo bash -s -- --require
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

each miner's api host and port come from the flightsheet: the known miner template in `templates.json` ( Settings > Server > Templates, `api_host`, `api_port`, `api_args` ) puts the api flags into the miner command and `api_host` / `api_port` into the worker's `rig-<gpu|cpu|aux>.json`, and the agent reads them from there. there is no `api.conf` any more. `<MINER>_API_PORT` / `<MINER>_API_HOST` in `rigcontrol-agent.conf` is used first for a miner that runs in a docker container ( an OctaSpace idle job, no flightsheet started it, its api port can differ ), for any other miner the flightsheet value is used first and the conf only when the flightsheet has none ( this is also how a custom miner gets its port, add its api flags to its args yourself ). a flightsheet made before this change has no api values: apply it again from the dashboard, until then the agent shows no stats for the miner unless API discovery is on. an old `/etc/rigcontrol/api.conf` is ignored and can be deleted.

a miner that runs in a docker container ( an OctaSpace idle job ) is covered in [8. idle mining in a container](#8-idle-mining-in-a-container).

API discovery is off by default. turn it on with `API_DISCOVERY=1` in `/etc/rigcontrol/rigcontrol-agent.conf` (read live, no restart):

```
sudo sed -i 's/^API_DISCOVERY=.*/API_DISCOVERY=1/' /etc/rigcontrol/rigcontrol-agent.conf
```

when no port is set (or the set port does not answer) for a custom miner or an unknown binary, the agent then looks at the TCP ports the miner process listens on, tries each one for a JSON api (ports on 127.0.0.1 first, then 0.0.0.0, reached on 127.0.0.1) and uses the first that answers with a hashrate number in it. the unit is taken from the field name (kh, mh, gh, th), otherwise H/s is assumed. it logs `API discovery ... found 127.0.0.1:<port>`. the same fallback is used by the `cpu.api` / `gpu.api` / `aux.api` commands. a port you set always wins, discovery only runs when it is missing or fails. a found port is not saved anywhere, it is looked up again ( at most once a minute ) when it is needed.

## 8. Idle mining in a container

for a miner that runs in a docker container, for example an OctaSpace idle job ( `octa_idle_job_286` running `crossedwires/wildrig-ng` ). no flightsheet starts it, so the agent finds it and reads its stats on its own.

**how the agent finds it:** a running container whose image or name contains a known miner name ( xmrig, wildrig, gminer, t-rex, ... ) is a mining container. the miner is shown in the Miner column.

**api port:** there is no flightsheet for it, so give the agent the port in `/etc/rigcontrol/rigcontrol-agent.conf` ( `WILDRIG_API_HOST` / `WILDRIG_API_PORT` and so on, `wildrig-ng` is its own miner with `WILDRIG_NG_API_HOST` / `WILDRIG_NG_API_PORT`, and falls back to the `WILDRIG_` lines when its own are not set ). for a container miner these lines are used first, a flightsheet miner keeps its flightsheet port, so both can use different ports. the quickest way: Settings > Server > Templates > **Copy api cmd**, run what it copies on the worker ( it updates the lines that exist and adds the missing ones ). the api has to be reachable from the host ( host network, or a published port ) and the miner inside has to have its api switched on.

**idle mining container name filtering:** every container whose image matches a known miner counts as a mining container, including rental containers that happen to run one. to limit it to your idle container set a name filter in `rigcontrol-agent.conf` ( comma separated words, no case, read live, no restart, empty = every container ):

```
MINER_CONTAINER_STARTS_WITH=octa_idle_job
```

* `MINER_CONTAINER_CONTAINS`: the container name contains one of the words
* `MINER_CONTAINER_STARTS_WITH`: the container name starts with one of the words
* with a filter set, a container whose name matches neither is ignored: no miner is detected for it and no api calls are made to it. with no matching container running the agent does not look for a miner in docker at all
* a miner started on the host ( flightsheet, screen ) is not affected by the filter
* every miner detection ( each telemetry collection ) the agent logs which filter it uses while a known miner container is running: `[Telemetry] container name filter ( MINER_CONTAINER_STARTS_WITH=octa_idle_job ): mining container: octa_idle_job_286; ignored: rental_gminer`, `( none, every container counts )` when no filter is set, `mining container: none, no miner is looked for in docker` when none matches. with a filter set and no known miner container running it logs `no known miner container running`, with no filter and no container nothing
* the install and update template has both lines commented out ( `#MINER_CONTAINER_STARTS_WITH=octa_idle_job` ), remove the `#` to turn the filter on. an update does not turn it on

**when the api does not answer:** a container miner that does not answer is asked every poll for 120 s ( the api needs time to start ), then the agent stops asking until the container changes ( a new container, or the same one restarted so its start time / uptime changes ) or `rigcontrol-agent.conf` is edited. it logs `api in the container failed` once and the dashboard shows the error. a flightsheet miner is asked every poll as before.

## Windows worker - install

installs the agent on a new Windows worker with the same `update.bat` used for updates. needs Windows 10 or later and Python 3.11 ( `py -3.11` ). replace `10.10.0.10` with your dashboard server's IP and use your broker user and password. in PowerShell:

* for passwords with special characters: edit the config yourself: run `.\update.bat` without the flags, it downloads and copies the files and does not start the agent. then edit `C:\rigcontrol\rigcontrol_agent.conf`, set `BROKER_HOST`, `BROKER_USER` and `BROKER_PASS`, and run `run.bat`.

```
mkdir C:\rigcontrol
cd C:\rigcontrol
curl.exe -fsSLO https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/windows/update.bat
.\update.bat --install --server 10.10.0.10 --user admin --pass YOUR_PASSWORD
```

it downloads the files, writes the server, user and password into `rigcontrol_agent.conf` and starts the agent ( `run.bat` creates the `.venv` and installs the packages on its first start ). the agent connects in test mode ( encrypted, certificate not checked ). then continue with [Windows worker - certificates](#windows-worker---certificates) and [Windows worker - signed commands](#windows-worker---signed-commands), the same steps as for every worker.

* `--install` replaces an existing `rigcontrol_agent.conf` with a new one ( the old one is saved in `backup\<date-time>` ), do not use it to update an installed worker, use `.\update.bat` ( see [update](#windows-worker---update) )
* add `--no-start` to not start the agent
* the password is given on the command line, so it can stay in the PowerShell history, and a `%` in it does not work, edit the config yourself, see the note above the command

## Windows worker - update

updates the agent files on an installed Windows worker the same way `install.sh --update` does on Ubuntu: your settings in `rigcontrol_agent.conf` and your flags in `rigcontrol_telemetry.py` are carried over, certificates stay. uses `update.bat` and `update_merge.py` from `rigcontrol_agent/windows`.

1. the first time, download `update.bat` into the agent folder ( the folder with `rigcontrol_agent.conf` ) and run it, in PowerShell:

```
cd C:\rigcontrol
curl.exe -fsSLO https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/windows/update.bat
.\update.bat
```

2. every update after that, just run `.\update.bat`. it creates the `update` folder and downloads all the agent files from GitHub into it ( `curl.exe` comes with Windows 10 and later ). `.\update.bat --local` skips the download and uses the files already in `update`, for example copied by hand

it does this, in order:

* downloads the files into `update`, any download error stops it before anything is changed
* applies your current settings to the new `rigcontrol_agent.conf`: every value you have set is carried over, options that are new get their defaults, settings that are not in the new file are kept at the bottom, and the connection settings ( broker, port, tls, certificates ) stay exactly as the agent behaved before. this edits the copy in `update`, nothing in the agent folder is changed until it succeeds
* applies your changed `USER FLAGS` values to the new `rigcontrol_telemetry.py` the same way
* stops the running agent, saves the old versions of the files it replaces in `backup\<date-time>`, copies the files from `update`, then checks that every setting and flag is still the same as before
* runs `pip install -r requirements.txt` in `.venv` ( if there is none, `run.bat` installs the packages when it creates it ) and starts `run.bat` in a new window. `.\update.bat --no-start` does everything except starting the agent, the two options can be combined

notes:

* with `--local`, leave `rigcontrol_agent.conf` out of `update` to keep your config file exactly as it is
* never overwritten or downloaded: `start-*.bat` ( your miner launchers ). subfolders of `update`, for example `certs`, are ignored
* `update.bat` is not replaced while it runs, a newer one is saved as `update.bat.new`, rename it after the run
* a failed merge stops before anything is changed, a failed copy or pip install stops the start and shows the error, fix it and run `update.bat` again
* it needs Python, it uses the one in `.venv`, otherwise `py -3.11`

## Windows worker - certificates

same enrollment as steps 2 and 3, done by hand in PowerShell, in the folder of the windows agent, `C:\rigcontrol` (the folder with `rigcontrol_agent.conf`). the agent must already connect in test mode. needs Windows 10+ (has `curl.exe`) and `openssl` (comes with Git for Windows, step 1).

1. once per worker, install Git for Windows (it provides `openssl`). in PowerShell:

```
winget install --id Git.Git -e
```

or download the installer from git-scm.com and accept the defaults. open a new PowerShell window afterwards and check that this prints a version:

```
& "C:\Program Files\Git\usr\bin\openssl.exe" version
```

2. on the dashboard server start the enrollment service and read the code and CA fingerprint from the log:

```
sudo systemctl start rigcontrol-enroll
sleep 5
sudo journalctl -u rigcontrol-enroll -n 12 --no-pager
```

3. on the worker, open PowerShell, set your values from the log (the code works once, for 10 minutes) and run the block:

```
$Server = "10.10.0.10"
$Code   = "ABCD-EFGH-JKLM"
$Sha    = "CA_FINGERPRINT"
$Name   = $env:COMPUTERNAME.ToLower()

cd C:\rigcontrol

$env:Path += ";C:\Program Files\Git\usr\bin"
$Dir  = (Get-Location).Path
$Cert = "$Dir\certs"
New-Item -ItemType Directory -Force $Cert | Out-Null
$Base = "https://${Server}:8081"
$utf8 = New-Object System.Text.UTF8Encoding($false)

curl.exe -fsSk --ssl-no-revoke -o "$Cert\ca.crt" "$Base/enroll/ca"
$got = (((& openssl x509 -in "$Cert\ca.crt" -noout -fingerprint -sha256) -split "=")[1] -replace ":", "").ToLower()
if ($got -ne $Sha.ToLower()) { throw "CA fingerprint does not match: $got" }

openssl genrsa -out "$Cert\client.key" 2048
openssl req -new -key "$Cert\client.key" -subj "/CN=$Name" -out "$Cert\client.csr"
$body = @{ code = $Code; name = $Name; csr = [IO.File]::ReadAllText("$Cert\client.csr") } | ConvertTo-Json
[IO.File]::WriteAllText("$Cert\req.json", $body, $utf8)
$r = curl.exe -sS --ssl-no-revoke --cacert "$Cert\ca.crt" -X POST --data-binary "@$Cert\req.json" "$Base/enroll/sign" | ConvertFrom-Json
if (-not $r.client_crt) { throw "the server refused: $($r | ConvertTo-Json)" }
[IO.File]::WriteAllText("$Cert\client.crt", $r.client_crt, $utf8)
openssl verify -CAfile "$Cert\ca.crt" -purpose sslclient "$Cert\client.crt"
Remove-Item "$Cert\req.json", "$Cert\client.csr"

Copy-Item rigcontrol_agent.conf "rigcontrol_agent.conf.bak-$(Get-Date -Format yyyyMMdd-HHmmss)"
$conf = [IO.File]::ReadAllText("$Dir\rigcontrol_agent.conf")
$set = [ordered]@{
  MQTT_CA_FILE = "$Cert\ca.crt"; MQTT_CLIENT_CERT = "$Cert\client.crt"; MQTT_CLIENT_KEY = "$Cert\client.key"
  MQTT_TLS_INSECURE = "0"; BROKER_USER = $r.mqtt_user; BROKER_PASS = $r.mqtt_pass; BROKER_PORT = "$($r.mqtt_port)"
}
foreach ($k in $set.Keys) {
  $line = "$k=$($set[$k])"
  if ($conf -match "(?m)^#?$k=") { $conf = [regex]::Replace($conf, "(?m)^#?$k=[^\r\n]*", { param($m) $line }) }
  else { $conf += "`r`n$line" }
}
[IO.File]::WriteAllText("$Dir\rigcontrol_agent.conf", $conf, $utf8)
```

4. stop and start the agent. it should connect with `verify=on` in its log.

* the block checks the CA fingerprint first, writes `ca.crt`, `client.crt`, `client.key` in `C:\rigcontrol\certs`, backs up `rigcontrol_agent.conf` and sets `MQTT_CA_FILE`, `MQTT_CLIENT_CERT`, `MQTT_CLIENT_KEY`, `MQTT_TLS_INSECURE=0`, `BROKER_USER`, `BROKER_PASS`, `BROKER_PORT`
* to go back to test mode set `MQTT_TLS_INSECURE=1` and put a `#` in front of the three certificate lines in `rigcontrol_agent.conf`
* the worker keeps all three files in `C:\rigcontrol\certs`: `ca.crt` (to check the server), `client.crt` and `client.key` (to prove who it is). `client.key` is private and never leaves the worker, the server only keeps a copy of `client.crt`

## Windows worker - signed commands

the same signed commands as step 5, for a Windows worker. do the Windows certificates first, the agent must connect and the dashboard server must have its signing key (step 5c).

run every PowerShell command here from the rigcontrol folder, `cd C:\rigcontrol` first.

1. copy the new `rigcontrol_agent_win.py` and `requirements.txt` from `rigcontrol_agent/windows` into `C:\rigcontrol`, install the new package, then stop and start the agent. in PowerShell:

```
cd C:\rigcontrol
python -m pip install -r requirements.txt
```

2. on the dashboard server, get the command that sets the public key on the worker:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/command-signing-keys.sh | sudo bash
```

run the PowerShell one it prints (under "windows workers") in PowerShell on the worker.

3. with Send Cmd on the worker:

* send `hostname`, it should run
* turn on enforcing in PowerShell on the worker
* send `hostname` again, it must still run

```
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/windows/command-signing-set.ps1))) -Require
```

the agent log shows `Signature OK` for every signed command, and `Command REJECTED` with the reason for a refused one (return code 126 in Send Cmd). `-Optional` turns enforcing off again. the options are `COMMAND_SIGN_PUBKEY` and `COMMAND_SIGN_REQUIRE` in `rigcontrol_agent.conf`, read for every command, no restart needed.

## Back to test mode ( start over with new certificates )

turn off client certificates on the server first: if `require_certificate true` is active in `mosquitto/config/mosquitto.conf` on the dashboard server, put a `#` in front of it and restart the broker, otherwise a worker without a certificate is rejected and cannot connect:

```
cd ~/rigcontrol-server
sudo sed -i 's/^require_certificate true/#require_certificate true/' mosquitto/config/mosquitto.conf
sudo docker compose restart mosquitto
```

then run this on each worker to undo the certificates: it goes back to the test mode of step 1 (user and password, certificate not checked) and keeps connecting:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/certs-unverified.sh | sudo bash -s -- -y
```

use it before the server certificates are replaced (fresh certificates, in the server README), or on a worker that stopped connecting after a certificate change. run steps 2 and 3 again afterwards to enroll it with the new certificates.

## Miner API port table

the agent reads each miner's stats from its local API. for known miners the api flags below are added to the miner command by the flightsheet builder in the dashboard ( the `api_args` of the miner's template in `templates.json`, not added when the args already set one of them ), and the template's `api_host` / `api_port` are saved in the flightsheet for the agent ( see [step 7](#7-miner-api-ports-and-discovery) ). default values shown, change them in the Templates tab. `<MINER>_API_PORT` / `<MINER>_API_HOST` in `rigcontrol-agent.conf` is used first for a miner in a docker container, otherwise the flightsheet value wins. the Windows agent is not covered by this. for a custom miner, add the flags to the args yourself.

| miner | default port | api flags added by the flightsheet |
|---|---|---|
| BzMiner | 4014 | `--http_port 4014 --http_address 127.0.0.1` (works as is, no flags needed) |
| Rigel | 5000 | `--api-bind 127.0.0.1:5000` |
| SRBMiner GPU | 21550 | `--api-enable --api-port 21550` |
| SRBMiner CPU | 21551 | `--api-enable --api-port 21551` |
| WildRig | 4000 | `--api-port 4000` |
| lolMiner | 8020 | `--apiport 8020 --apihost 127.0.0.1` |
| OneZeroMiner | 3001 | `--api-port 3001` |
| GMiner | 10050 | `--api 10050` |
| XMRig CPU | 18080 | `--http-host=127.0.0.1 --http-port=18080` |
| XMRig GPU | 18081 | `--http-host=127.0.0.1 --http-port=18081` |
| T-Rex | 4067 | `--api-bind 127.0.0.1:4067` |
| Keryx miner / Keryx supr | 3338 | set in the conf, see [keryx.md](../Miner-scripts/keryx/keryx.md) |

## Custom api / logs

keryx miner and keryxd node settings ( aux service, log, api ): [keryx.md](../Miner-scripts/keryx/keryx.md)

## Miner scripts

the miner launcher library (`/usr/local/bin/lib`: `00-get_rig_conf.sh`, `01-miner_install.sh`, `02-load_configs.sh`, `03-cpu_threads.sh`, `04-algo_config.sh`) is written by [write-script-files.sh](../Miner-scripts/write-script-files.sh). to install or refresh it on a worker, curl and run:

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/write-script-files.sh" | bash
```

the miner versions are not set on the worker: the flightsheet carries the miner version ( or the template's fallback `version` ), see [miner latest version](../Miner-scripts/README.md#miner-latest-version). there is no `/etc/rigcontrol/miner.conf` any more, an old one is ignored and can be deleted ( `write-miner_conf.sh` is gone ).

see [Miner-scripts](../Miner-scripts) for the launchers. the launchers are for testing / experimental use, read the warning in the Miner-scripts README first.

## Update miner versions on workers

[update_miner_versions.sh](../Miner-scripts/update_miner_versions.sh) checks the latest miner releases on GitHub and prints the complete `sudo tee /etc/rigcontrol/miner.conf` command with the new versions. the workers no longer read `miner.conf`, use the printed versions to update the `version` of the miner templates ( Settings > Server > Templates ) instead. the dashboard's quick action **C** runs it by default (an existing install keeps its saved quick actions, paste the lines into A, B or C yourself). run it on one worker to get the latest versions, then send the printed command to the workers that need it. with the latest miner versions on ( the default ) `miner.conf` is only the fallback, you do not need this.

1. check that quick action C has the run line. `--output` only prints the command and never writes `miner.conf`, miner names can be added to check only those ( `... | sudo bash -s -- xmrig rigel --output` )

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/update_miner_versions.sh | sudo bash -s -- --output
```

2. send quick action C to one worker only. the command response shows the version checks and, between the dashed lines, the complete command with the latest versions
3. read the versions from the response and put them into the `version` of the miner templates ( Settings > Server > Templates > Add/Edit ), then apply the flightsheets again, the workers do not read `miner.conf` any more
4. the miner services are not restarted, restart `miner-control_cpu` / `miner-control_gpu` on the workers after applying the flightsheet to pick up a new version

## Update notes

** update.. 'OSN_PRIMARY=0' (default): local GPU/CPU/memory stats. Set 'OSN_PRIMARY=1' to use OctaSpace node (osn) metrics instead. **

** updated agent to use .venv virtual environment, uninstall not needed requirements from system **

Ubuntu 24.04:

```
sudo python3 -m pip uninstall -y aiomqtt typing_extensions paho-mqtt --break-system-packages
```

Ubuntu 22.04:

```
sudo python3 -m pip uninstall -y aiomqtt typing_extensions paho-mqtt
```

## Telemetry flow (each poll)

- **Agent start:** one full local GPU read (unless the GPUs are in passthrough / blocked), cached: power limits (min/default/max), vbios, board partner, architecture, PCI slot, VRAM total. Reused on every poll; never repeated on refresh.
- **1. Local passthrough check:** GPUs bound to `vfio-pci` (sysfs) belong to a VM. Runs first, before osn is asked, and cannot be overridden. GPU values are reported as `0`, no GPU tool is called. See [OctaSpace VM mode: GPU passthrough](https://docs.octa.space/vm-mode-gpu-passthrough). Not tested yet on a real OctaSpace VM rental.
- **2. osn is asked** (always, if installed): `osn_gpu_passthrough_active=1` gives the same result as step 1.
- **3. Docker rules:** a running container matching `BLOCK_LIST` always skips GPU stats (values `0`). Optional `DOCKER_SKIP_GPU_STATS=1` also skips while any non-miner container runs (empty GPU list).
- **4. GPU stats source:**
  - `OSN_PRIMARY=0` (default): local `nvidia-smi` / `rocm-smi` / gputemps through the GPU tool guard.
  - `OSN_PRIMARY=1`: GPU, CPU and memory come from osn only, no local GPU fallback. Static values are filled from the start-up cache; osn unreachable gives `-1` values.
- **GPU tool guard:** every local GPU call has a 5s timeout. A timeout blocks the tool until the agent restarts; any other failure pauses it 30s, and a second failure in a row blocks it. Paused or blocked tools report `-1` values (`stats_failed` / `stats_error` say why).
- **5. Miner stats** always come from the miner APIs / logs. Load, network, uptime, docker and service status are collected locally.
- **6. Reply:** one universal payload (`gpus[]` with temp, util, `power_watts` + `power_limit`, clocks, `coreoffset`, VRAM, ...). The dashboard combines used/limit watts for display. The log's "Stats source" line shows where each part came from.

Value meaning on the dashboard: `0` = intentionally not read (passthrough / `BLOCK_LIST`), `-1` = read failed, `--` = not reported.
