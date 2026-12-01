[Get started](../README.md#get-started)

## Agent install ( ubuntu server )

- [Step 1 - install / update, test connection without certificates](#step-1---install--update-test-connection-without-certificates)
- [Step 2 - advanced certificates ( optional )](#step-2---advanced-certificates--optional-)
- [Windows worker - advanced certificates](#windows-worker---advanced-certificates)
- [Back to test mode ( create new certs )](#back-to-test-mode--create-new-certs-)

## Guides

- [Recommended](#recommended)
- [Custom api / logs](#custom-api--logs)
- [Update notes](#update-notes)

## Step 1 - install / update, test connection without certificates

run the install script on a worker. when an install already exists it asks: **new install** (writes a new config, test mode without certificates, the old config is backed up) or **update** (downloads the new files and applies your current settings to them).

new install, with your dashboard server ip, MQTT user and password:

* use single quotes around password to handle special characters
* add `-y` to skip the confirmation questions

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh | sudo bash -s -- --server 10.10.0.10 --user admin --pass 'YOUR_MQTT_PASSWORD'
```

update an existing install (new files from github, your current settings and certificates are kept, no server, user or password needed):

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh | sudo bash -s -- --update
```

* an update asks: replace (a) all agent files, or (f) ask y / n for each file (config, cmd, telemetry, agent, service). files you skip stay as they are, and if the service file is skipped the agent is not re-started (`sudo systemctl restart rigcontrol-agent.service` uses the new files). `-y` replaces all
* your current settings never change: every setting in `/etc/rigcontrol/rigcontrol-agent.conf` (server, user, password, certificates, service names, custom keys) and your changed flags in `rigcontrol_telemetry.py` (for example `EXCLUDE_FROM_TOTALS = True`) are written onto the new files line by line
* the connection settings stay exactly the same: server, port, user, password, TLS, certificate check and certificates. a connection setting your config never set keeps the way the agent behaved before, not the new default, and the script checks the connection is identical afterwards
* new options added in the new files appear in the new config with their defaults, the script lists them so you can set them later
* the old config is backed up (`rigcontrol-agent.conf.bak-<date>`) and the script checks that every old setting is in the new config

* `--new` / `--update` choose the mode without the question, `-y` needs one of them when an install exists
* a new install on a worker that has certificates turns them off (test mode), use `--update` to keep them

the agent connects with user and password, encrypted, certificate not checked (test mode). check the worker shows up on the dashboard before step 2.

## Step 2 - advanced certificates ( optional )

each worker creates its own key and the server signs it with a one-time code. the broker login is taken from the server. the enrollment service on the server is off until you start it, and stops by itself after the worker enrolls, after 10 minutes, or after 5 wrong codes.

### 1. test on one worker ( ssh )

on the dashboard server start the service and read the code and the command:

```
sudo systemctl start rigcontrol-enroll
sleep 5
sudo journalctl -u rigcontrol-enroll -n 12 --no-pager
```

ssh to the worker and run the command it prints, answer `y` to the questions:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install-certs.sh | sudo bash -s -- --server 10.10.0.10 --code ABCD-EFGH-JKLM --ca-sha256 CA_FINGERPRINT
```

check the worker shows online in the dashboard.

### 2. remaining workers ( dashboard Send Cmd )

on the server start the service again for the number of workers left (here 5) and read the new code:

```
sudo systemctl set-environment ENROLL_COUNT=5
sudo systemctl restart rigcontrol-enroll
sleep 5
sudo journalctl -u rigcontrol-enroll -n 12 --no-pager
sudo systemctl unset-environment ENROLL_COUNT
```

in the dashboard select those workers, open Send Cmd and send the printed command with `-y` added to the end (there is no terminal to answer the questions):

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install-certs.sh | sudo bash -s -- --server 10.10.0.10 --code ABCD-EFGH-JKLM --ca-sha256 CA_FINGERPRINT -y
```

each worker restarts its agent a few seconds after the reply and is offline briefly.

### 3. require certificates

when every worker has its certificate and shows online, on the dashboard server (comment the line out again to roll back):

```
cd ~/rigcontrol-server
sudo sed -i 's/^#require_certificate true/require_certificate true/' mosquitto/config/mosquitto.conf
sudo docker compose restart mosquitto
```

### 4. verify

on an ubuntu worker, the log must say `verify=on` and the config must have the certificate files:

```
sudo journalctl -u rigcontrol-agent.service -n 200 --no-pager | grep -E "MQTT TLS|Connecting to MQTT"
grep -E "^(MQTT_TLS_INSECURE|MQTT_CA_FILE|MQTT_CLIENT_CERT|MQTT_CLIENT_KEY)=" /etc/rigcontrol/rigcontrol-agent.conf
```

expected: `MQTT TLS = ON (ca=/etc/rigcontrol/ca.crt, verify=on)` and `MQTT_TLS_INSECURE=0`. on a windows worker (PowerShell) the same lines are in the agent window, and:

```
Get-Content C:\rigcontrol\rigcontrol_agent.conf | Select-String "^(MQTT_TLS_INSECURE|MQTT_CA_FILE|MQTT_CLIENT_CERT|MQTT_CLIENT_KEY)="
```

on the dashboard server, the dashboard and the broker (after step 3 the broker refuses clients without a certificate):

```
cd ~/rigcontrol-server
sudo docker logs rigcontrol-ws 2>&1 | grep -E "\[MQTT\] (Mode|TLS enabled)" | tail -2
sudo docker logs --tail 30 mosquitto
openssl s_client -connect 10.10.0.10:8883 -CAfile mosquitto/config/certs/ca.crt </dev/null 2>&1 | grep -E "Verify return code|alert"
```

expected: `TLS enabled (ca=..., verify=on)` for the dashboard, and for the last command `Verify return code: 0 (ok)`. with `require_certificate true` active it also prints an `alert certificate required` line, because that test sends no client certificate: workers and the dashboard server connect fine because they send theirs.

* `--name NAME` uses another certificate name than the worker hostname
* the script checks the CA fingerprint first, writes `/etc/rigcontrol/ca.crt`, `client.crt`, `client.key` (old files are backed up) and sets the certificate paths, `MQTT_TLS_INSECURE=0` and the broker login in `rigcontrol-agent.conf`

## Windows worker - advanced certificates

same enrollment as step 2, done by hand in PowerShell, in the folder of the windows agent, `C:\rigcontrol` (the folder with `rigcontrol_agent.conf`). the agent must already connect in test mode. needs Windows 10+ (has `curl.exe`) and `openssl` (comes with Git for Windows, step 1).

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
* only the server and the worker's own `client.key` matter: keep `client.key` on the worker

## Back to test mode ( create new certs )

turn off client certificates on the server first: if `require_certificate true` is active in `mosquitto/config/mosquitto.conf` on the dashboard server, put a `#` in front of it and restart the broker, otherwise a worker without a certificate is rejected and cannot connect:

```
cd ~/rigcontrol-server
sudo sed -i 's/^require_certificate true/#require_certificate true/' mosquitto/config/mosquitto.conf
sudo docker compose restart mosquitto
```

then run this on each worker to undo step 2: it goes back to the step 1 test mode (user and password, certificate not checked) and keeps connecting:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/certs-unverified.sh | sudo bash -s -- -y
```

use it before the server certificates are replaced (fresh certificates, in the server README), or on a worker that stopped connecting after a certificate change. run step 2 again afterwards to enroll it with the new certificates.

## Telemetry flow (each poll)

- **Agent start:** one full local GPU read (unless the GPUs are in passthrough / blocked), cached: power limits (min/default/max), vbios, board partner, architecture, PCI slot, VRAM total. Reused on every poll; never repeated on refresh.
- **1. Local passthrough check:** GPUs bound to `vfio-pci` (sysfs) belong to a VM. Runs first, before osn is asked, and cannot be overridden. GPU values are reported as `0`, no GPU tool is called.
- **2. osn is asked** (always, if installed): `osn_gpu_passthrough_active=1` gives the same result as step 1.
- **3. Docker rules:** a running container matching `BLOCK_LIST` always skips GPU stats (values `0`). Optional `DOCKER_SKIP_GPU_STATS=1` also skips while any non-miner container runs (empty GPU list).
- **4. GPU stats source:**
  - `OSN_PRIMARY=0` (default): local `nvidia-smi` / `rocm-smi` / gputemps through the GPU tool guard.
  - `OSN_PRIMARY=1`: GPU, CPU and memory come from osn only, no local GPU fallback. Static values are filled from the start-up cache; osn unreachable gives `-1` values.
- **GPU tool guard:** every local GPU call has a 5s timeout. A timeout blocks the tool until the agent restarts; any other failure pauses it 30s, and a second failure in a row blocks it. Paused or blocked tools report `-1` values (`stats_failed` / `stats_error` say why).
- **5. Miner stats** always come from the miner APIs / logs. Load, network, uptime, docker and service status are collected locally.
- **6. Reply:** one universal payload (`gpus[]` with temp, util, `power_watts` + `power_limit`, clocks, `coreoffset`, VRAM, ...). The dashboard combines used/limit watts for display. The log's "Stats source" line shows where each part came from.

Value meaning on the dashboard: `0` = intentionally not read (passthrough / `BLOCK_LIST`), `-1` = read failed, `--` = not reported.

## Recommended

reserve the port range used for rental services (replace 51000-52000 with yours), so outgoing connections like the agent's mqtt never use a rental port. services can still bind these ports.

```
echo "net.ipv4.ip_local_reserved_ports = 51000-52000" | sudo tee /etc/sysctl.d/99-rental-ports.conf
sudo sysctl --system
cat /proc/sys/net/ipv4/ip_local_reserved_ports
```

Useful commands:

```bash
# show service status
systemctl status rigcontrol-agent.service --no-pager

# follow the agent log: ctrl+c to break/exit
journalctl -u rigcontrol-agent.service -f

# show the last 100 log lines
journalctl -u rigcontrol-agent.service -n 100 --no-pager

# reload systemd after editing the service file
sudo systemctl daemon-reload

# enable start on boot
sudo systemctl enable rigcontrol-agent.service

# disable start on boot
sudo systemctl disable rigcontrol-agent.service

# start the agent
sudo systemctl start rigcontrol-agent.service

# stop the agent
sudo systemctl stop rigcontrol-agent.service

# restart the agent
sudo systemctl restart rigcontrol-agent.service
```

![test-windows](../images/Screenshot-test-windows.png)

## Custom api / logs

[rigcontrol-agent-local.sh](ubuntu/rigcontrol-agent-local.sh)... keryxd node: aux service name,binary location,log,log type

```
AUX_SERVICE_NAME=keryxd.service
CUSTOM_MINER_BIN_AUX=/opt/miners/keryx-node/keryxd
KERYXD_LOG_PATH=/run/rigcontrol/aux_miner.log
KERYXD_LOG_STYLE=blocks
```

[rigcontrol-agent-local.sh](ubuntu/rigcontrol-agent-local.sh)... KERYX_MINER_API

```
KERYX_MINER_API_HOST=127.0.0.1
KERYX_MINER_API_PORT=3338
KERYX_MINER_SUPR_API_HOST=127.0.0.1
KERYX_MINER_SUPR_API_PORT=3338
```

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
