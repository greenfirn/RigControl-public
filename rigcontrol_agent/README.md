[Get started](../README.md#get-started)

# Agent install ( ubuntu worker )

## Description

the agent runs on every worker and sends its stats to the dashboard. the [dashboard server](../rigcontrol_dashboard_server_pi/README.md) must be running first. follow the steps in order on each worker, copy and paste each block. `10.10.0.10` is your dashboard server's IP, replace it with yours. windows workers: see the windows section further down.

## Contents

* [important update notes](#important-update-notes) ( Dec 6, 2026 )

**full install ( new worker with certificates and signed commands )**

* [new worker: certificates and signed commands](#new-worker-certificates-and-signed-commands)

**before you install**

* [recommended ( pin the network adapter, reserve rental ports )](#recommended)
* [overclocking / extras ( py-nvtool, fan control, overclock scripts )](#overclocking--extras)

**agent install ( step-by-step )**

1. **[install the agent](#1-install-the-agent)**
   * [update an installed agent](reference.md#updating-an-install)
2. [certificates: test on one worker](#2-certificates-test-on-one-worker)
3. [certificates: the rest of the workers](#3-certificates-the-rest-of-the-workers)
4. [check the certificates](#4-check-the-certificates)
5. [signed commands ( optional, the next step )](#5-signed-commands--optional-)
6. [OctaSpace node stats ( optional )](#6-octaspace-node-stats--optional-)
7. [miner api ports ( api.conf )](#7-miner-api-ports--apiconf-)

**other workers and certificates**

* [Windows worker - certificates](#windows-worker---certificates)
* [Windows worker - signed commands](#windows-worker---signed-commands)
* [back to test mode ( start over with new certificates )](#back-to-test-mode--start-over-with-new-certificates-)

**miner scripts and api**

* [miner api port table ( api flags for each miner )](#miner-api-port-table)
* [miner scripts ( install the miner launcher scripts )](#miner-scripts)
* [update miner versions on workers](#update-miner-versions-on-workers)
* [custom api / logs](#custom-api--logs)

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

Raspberry Pi / worker without a GPU: add `--pi` to this install command ( limited telemetry ) and to later agent updates. `--pi` is only for installing and updating the agent, the steps below ( certificates, signing ) are the same for every worker, see [Raspberry Pi / worker without a GPU](reference.md#raspberry-pi--worker-without-a-gpu).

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

on the worker:

```
sudo sed -i 's/^OSN_PRIMARY=.*/OSN_PRIMARY=1/; s/^#\?OSN_ALLOW_MISSING_GPU_STATS=.*/OSN_ALLOW_MISSING_GPU_STATS=1/' /etc/rigcontrol/rigcontrol-agent.conf
sudo systemctl restart rigcontrol-agent.service
grep -E "^#?OSN_" /etc/rigcontrol/rigcontrol-agent.conf
```

the last line shows the two flags as set. to go back to reading the worker itself, set `OSN_PRIMARY=0` the same way.

## 7. Miner API ports ( api.conf )

the agent and the miner launchers read each miner's api host and port from `/etc/rigcontrol/api.conf`, and `<MINER>_API_PORT` / `<MINER>_API_HOST` in `rigcontrol-agent.conf` overrides it. without either the agent shows no stats for a miner. on the worker, write `api.conf` with the default ports (see the [miner api port table](#miner-api-port-table)), note it overwrites the file, so any port you changed there is lost:

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/write-api.conf" | bash
```

API discovery is off by default. turn it on with `API_DISCOVERY=1` in `/etc/rigcontrol/rigcontrol-agent.conf` (read live, no restart):

```
sudo sed -i 's/^API_DISCOVERY=.*/API_DISCOVERY=1/' /etc/rigcontrol/rigcontrol-agent.conf
```

when no port is set (or the set port does not answer) for a custom miner or an unknown binary, the agent then looks at the TCP ports the miner process listens on, tries each one for a JSON api (ports on 127.0.0.1 first, then 0.0.0.0, reached on 127.0.0.1) and uses the first that answers with a hashrate number in it. a port without a hashrate is never saved. the unit is taken from the field name (kh, mh, gh, th), otherwise H/s is assumed. it logs `API discovery ... found 127.0.0.1:<port>`. the same fallback is used by the `cpu.api` / `gpu.api` / `aux.api` commands. a port you set always wins, discovery only runs when it is missing or fails. a port found for a miner that has no setting is added to `api.conf` (`<MINER>_API_HOST` / `<MINER>_API_PORT`), existing settings are never overwritten, so a miner whose port fails for a moment keeps its setting.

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

the agent reads each miner's stats from its local API. the launcher adds the api flags below to the miner args automatically for known miners, using the ports in `api.conf` (default values shown). ports and hosts come only from two files: `/etc/rigcontrol/api.conf` (written by [write-api.conf](../Miner-scripts/write-api.conf)) holds the defaults, and `<MINER>_API_PORT` / `<MINER>_API_HOST` in `rigcontrol-agent.conf` always overrides it. the agent and the launcher both read them this way, never from environment variables or values built into the scripts. write `api.conf` with the curl command in [step 7](#7-miner-api-ports--apiconf-). a miner in neither file gets no api flags from the launcher and no stats in the agent. the Windows agent is not covered by this. for a custom miner, add the flags to the args yourself.

| miner | default port | api flags added |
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

the miner launcher library (`/usr/local/bin/lib`: `00-get_rig_conf.sh`, `01-miner_install.sh`, `02-load_configs.sh`, `03-cpu_threads.sh`, `04-algo_config.sh`) is written by [write-script-files-LATEST.sh](../Miner-scripts/write-script-files-LATEST.sh). to install or refresh it on a worker, curl and run:

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/write-script-files-LATEST.sh" | bash
```

the miner versions are written by [write-miner_conf.sh](../Miner-scripts/write-miner_conf.sh) to `/etc/rigcontrol/miner.conf`. it writes fixed versions that may be out of date, it does not check GitHub. to get the latest versions use [update_miner_versions.sh](../Miner-scripts/update_miner_versions.sh) instead (see [update miner versions on workers](#update-miner-versions-on-workers)).

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/write-miner_conf.sh" | bash
```

see [Miner-scripts](../Miner-scripts) for the launchers. the launchers are for testing / experimental use, read the warning in the Miner-scripts README first.

## Update miner versions on workers

[update_miner_versions.sh](../Miner-scripts/update_miner_versions.sh) checks the latest miner releases on GitHub and prints the complete `sudo tee /etc/rigcontrol/miner.conf` command with the new versions. the dashboard's quick action **A** holds the whole script by default (an existing install keeps its saved quick actions, paste the script into A, B or C yourself). run it on one worker to get the latest versions, then send the printed command to the workers that need it.

1. check that quick action A has the script. it ends with this run line, `--output` only prints the command and never writes `miner.conf`

```
sudo /usr/local/bin/update_miner_versions.sh --output
```

2. send quick action A to one worker only. the command response shows the version checks and, between the dashed lines, the complete command with the latest versions
3. copy that command from the response (the `sudo mkdir -p /etc/rigcontrol` and `sudo tee /etc/rigcontrol/miner.conf ... EOF` lines), paste it into send cmd and send it to any workers needing updating
4. the miner services are not restarted by the update, restart `docker_events_cpu` / `docker_events_gpu` on the workers to pick up the new versions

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

## Important update notes

* **Dec 6, 2026**
  * the Pi limited telemetry agent was using an older agent version, it has been updated to use the same agent as every worker, with a different telemetry file
    * update the Pi with `--pi`: [update the agent on a Raspberry Pi](reference.md#raspberry-pi--worker-without-a-gpu)
* **Dec 5, 2026**
  * boot safety: the server keeps what each worker looked like before it went down and checks it when the worker boots, before the miner services start. this helps a worker that crashes or loses power come back the way you left it, and stops a bad flightsheet or overclock from starting by itself after a boot crash.
    * **remembered per worker:** whether the cpu, gpu, aux and watchdog services are enabled or disabled, the applied flightsheet id of the cpu, gpu and aux service, and the applied overclock id ( ids only, no copies ), saved in `rigcontrol_config.json`
    * **kept up to date from:** what each worker reports, and from the commands sent from the dashboard: `systemctl enable` / `disable`, a flightsheet apply and an overclock apply, also while the worker is offline ( the action output at the top says `worker is offline: ... applied when it boots!` )
    * **at boot:** the server sends enable / disable for each remembered service, so a service you disabled stays off after a crash or power loss
    * **ids differ:** if the worker boots with a different flightsheet or overclock id than the dashboard applied, for example a command that never reached it, that service is disabled instead ( an overclock mismatch disables the gpu service ) and the action output shows `... gpu service disabled, apply the flightsheet again and enable the service!`. the message is kept for 24 hours and shown to a dashboard page that opens later. the service stays disabled, also on later boots, until you apply a flightsheet with the enable option ticked or send an enable command
    * **not triggered when:** a command that is still waiting to be re-sent sets a flightsheet or overclock id for that service ( it is applied when the worker comes back ), nothing is remembered for that service yet, or the worker is not a boot ( an uptime over 10 minutes )
    * **commands for an offline worker:** the last command sent to an offline worker is re-sent whenever it reports back in, with no time limit ( `Command Retry Max Age` is now 0 by default, it was 10 minutes ), so a flightsheet or overclock applied while it was away is applied when it returns. a restart of the server forgets a waiting command
    * **limits:** it only knows what the last refresh or a dashboard command told it, a change made by hand on the worker is not remembered
    * needs the updated agent ( it sends `enabled` per service and the applied ids when it connects ) and server, update the workers and the server in either order, the check only runs once both are updated. set `SERVICE_RESTORE=0` in the server `.env` to turn it off
* **Dec 4, 2026**
  * everything the server sends a worker is now signed, and the broker can limit each worker to its own topics
    * commands, refresh, check, stats requests and settings are all signed, also the ones sent to all workers
    * with `COMMAND_SIGN_REQUIRE=1` on a worker, unsigned messages are refused, so update the server first when it is already on
    * broker topic rules ( optional ): a worker can only use its own topics, steps in the [broker topic rules guide](../rigcontrol_dashboard_server_pi/guides/mosquitto-acl.md)
    * signed commands steps are in the [signed commands guide](../rigcontrol_dashboard_server_pi/guides/command-signing.md)
* **Dec 3, 2026**
  * latest server and agents need updating together
    * workers must be updated first, then the server
    * includes a command / reply design change
    * a new command ack is sent by the worker instantly to acknowledge the command was received, before it runs, and command ids are now more robust and unique
    * a command sent while a worker is offline or rebooting is no longer lost, the server re-sends the last command once the worker reports back in and has not acknowledged it (no time limit by default, set `Command Retry Max Age` in the server settings to limit it, 0 = no limit)
    * agent and cpu, gpu, aux service file update: the cpu, gpu and aux services wait for the agent to establish a server connection before starting
    * the agent now waits up to 30s on boot for a missed message re-send (a command sent while the worker was rebooting) to finish before it counts as started
    * this should help get out of a gpu, cpu or aux boot crash: send a disable command while the worker is booting, the agent runs it before the miner services start
  * update the workers: [update an installed agent](#1-install-the-agent)
  * update the server: [Pi server](../rigcontrol_dashboard_server_pi/README.md#update-the-server-from-github) or [Windows server](../rigcontrol_dashboard_server_windows/README.md#update)
