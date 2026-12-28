[Get started](../README.md#get-started)

# Agent install ( ubuntu worker )

## Description

the agent runs on every worker and sends its stats to the dashboard. the [dashboard server](../rigcontrol_dashboard_server_pi/README.md) must be running first. follow the steps in order on each worker, copy and paste each block. `10.10.0.10` is your dashboard server's IP, replace it with yours. windows workers: see the windows section further down.

## Contents

* [important update notes](../IMPORTANT-UPDATES.md) ( Dec 9, 2026 )

**full install ( new worker with certificates and signed commands )**

* [new or outdated worker: certificates and signed commands](#new-or-outdated-worker-certificates-and-signed-commands)

**before you install**

* [recommended ( pin the network adapter, reserve rental ports, huge pages )](#recommended)
* [overclocking / extras ( py-nvtool, fan control, overclock scripts )](#overclocking--extras)

**agent install ( step-by-step )**

* [step-by-step agent install ( install, certificates, signed commands, octaspace, miner api ports, idle mining )](step-by-step.md)

**other workers and certificates**

* [Windows worker - install](#windows-worker---install)
* [Windows worker - update](#windows-worker---update)
* [Windows worker - run as a service](#windows-worker---run-as-a-service)
* [Windows worker - certificates](#windows-worker---certificates)
* [Windows worker - signed commands](#windows-worker---signed-commands)
* [back to test mode ( start over with new certificates )](#back-to-test-mode--start-over-with-new-certificates-)

**miner scripts and api**

* [miner api port table ( api flags for each miner )](#miner-api-port-table)
* [miner scripts ( install the miner launcher scripts )](#miner-scripts)
* [flightsheet examples ( CPU template miner )](../Miner-scripts/flightsheet-examples.md)
* [scheduler ( run a flightsheet on a schedule )](../scheduler/README.md)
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
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/setup-fixed-link.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/setup-fixed-link.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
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
sudo curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/py-nvtool/py-nvtool.py -o /usr/sbin/py-nvtool && sudo chmod +x /usr/sbin/py-nvtool
sudo py-nvtool
```

this is the RigControl copy of py-nvtool ( upstream v0.2.0 with the offsets applied first when the locked clocks are reset, see [NOTICE.md](../py-nvtool/NOTICE.md) ).

the last line should print the GPU info. if the download is not available, this repo keeps a backup copy, see the [py-nvtool folder](../py-nvtool/py-nvtool-install-usage.txt).

* **fan control** needs py-nvtool: the [fan curve daemon](../Fan-control/README.md) loads it to set the fan speed from the GPU temperature. install py-nvtool first, then follow the Fan-control README. fans can not be controlled while a GPU is passed through to a VM
* **overclocking scripts** are optional: the scripts in [Overclocks](../Overclocks) use py-nvtool to apply and reset core and memory offsets, locked clocks and power limits per GPU model (`gpu_apply_ocs(py-nvtool)-...` and `gpu_reset-Nvidia(py-nvtool).sh`). pick the one for your card, or copy one and edit the values

## New or outdated worker: certificates and signed commands

for a new worker, or an installed worker that still runs in test mode ( user and password only, no certificates, no signing ), when the server already has certificates and signed commands set up (server README steps 4 to 7). run each block where it says, one worker at a time. steps 2 to 5 are the same for both, only step 1 differs.

**1. on the worker**, install the agent. an installed worker: use the update command instead, it keeps the settings ( from the dashboard the orange update agent button does the same ), the agent must be updated first because an old one can not read signed messages:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --update -y; rc=$?; rm -f "$f"; (exit $rc)
```

a new worker:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --server 10.10.0.10 --user admin --pass 'YOUR_MQTT_PASSWORD'; rc=$?; rm -f "$f"; (exit $rc)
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
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/command-signing-keys.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/scripts/command-signing-keys.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

**4. on the worker**, run that command, then enforce:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/command-signing-set.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/command-signing-set.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --require; rc=$?; rm -f "$f"; (exit $rc)
```

**5. check**, the log must say `verify=on`, and `date` from Send Cmd must run:

```
sudo journalctl -u rigcontrol-agent.service -n 200 --no-pager | grep -E "MQTT TLS|Connecting to MQTT"
```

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

1. the first time, download `get-update.bat` into the agent folder ( the folder with `rigcontrol_agent.conf` ), run it, then run `update.bat`, in PowerShell. `get-update.bat` only downloads the newest `update.bat` ( checked against `SHA256SUMS` ) and replaces your copy, so changes to `update.bat` itself are used on the same run:

```
cd C:\rigcontrol
curl.exe -fsSLO https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/windows/get-update.bat
.\get-update.bat
.\update.bat
```

2. every update after that, run `.\get-update.bat` and then `.\update.bat`. it creates the `update` folder and downloads all the agent files from GitHub into it ( `curl.exe` comes with Windows 10 and later ). `.\update.bat --local` skips the download and uses the files already in `update`, for example copied by hand

it does this, in order:

* downloads the files into `update`, any download error stops it before anything is changed
* applies your current settings to the new `rigcontrol_agent.conf`: every value you have set is carried over, options that are new get their defaults, settings that are not in the new file are kept at the bottom, and the connection settings ( broker, port, tls, certificates ) stay exactly as the agent behaved before. this edits the copy in `update`, nothing in the agent folder is changed until it succeeds
* applies your changed `USER FLAGS` values to the new `rigcontrol_telemetry.py` the same way
* stops the running agent, saves the old versions of the files it replaces in `backup\<date-time>`, copies the files from `update`, then checks that every setting and flag is still the same as before
* runs `pip install -r requirements.txt` in `.venv` ( if there is none, `run.bat` installs the packages when it creates it ) and starts `run.bat` in a new window. `.\update.bat --no-start` does everything except starting the agent, the two options can be combined

notes:

* with `--local`, leave `rigcontrol_agent.conf` out of `update` to keep your config file exactly as it is
* never overwritten or downloaded: `start-*.bat` ( your miner launchers ). subfolders of `update`, for example `certs`, are ignored
* the dashboard's Update Agent > Windows runs `get-update.bat --nopause` ( when it is in the agent folder ) and then `update.bat --nopause`, so `update.bat` is the newest version on that run, the output of both is in `update.log`
* `update.bat` is not replaced while it runs, a newer one is saved as `update.bat.new`, rename it after the run, or run `get-update.bat` before `update.bat` so it is already the newest
* a failed merge stops before anything is changed, a failed copy or pip install stops the start and shows the error, fix it and run `update.bat` again
* it needs Python, it uses the one in `.venv`, otherwise `py -3.11`

## Windows worker - run as a service

optional: run only the agent as a Windows service with [NSSM](https://nssm.cc/download), it starts at boot without a login, is restarted 5 seconds after it exits or crashes, and writes its output to `logs\agent.log` ( rotated ). the miners and the fan curve are still started by the agent. run these as administrator in PowerShell, in the agent folder. `install-service.bat` downloads `nssm.exe` itself when it is not found ( the NSSM **2.24-101 pre-release** from nssm.cc, the 2.24 release fails to start services on Windows 10 Creators Update and later; the zip is checked against the SHA1 listed on [nssm.cc/builds](https://nssm.cc/builds) and only `win64\nssm.exe` is kept ), or put your own `nssm.exe` in that folder, in `C:\nssm` or on the PATH. `run.bat` must have created the `.venv` once:

```
.\install-service.bat
powershell Get-Content logs\agent.log -Wait -Tail 50
```

* `remove-service.bat` removes the service, `net stop rigcontrol-agent` / `net start rigcontrol-agent` stop and start it, `kill-service.bat` stops the service and everything it runs ( the miners, the fan curve ) sets the fans back to automatic and disables the service so it does not start at boot, to use it again run `start-service.bat` ( enables the service and starts it, the slots that were running are started again ). `kill-miners-fans.bat` is for when the agent is not running: it stops leftover miners and the fan curve and sets the fans to automatic ( it refuses to run while the agent is running )
* `update.bat` stops the service, updates and starts it again, run it as administrator
* a service has no desktop: the miner consoles are not visible, the dashboard's miner log view still reads them, or set `MINER_CONSOLE=0` in `rigcontrol_agent.conf` to write the miner output to `miner-control\logs\miner-<slot>.log`
* stopping the service may stop the miners with it, a crash restart keeps them and the agent takes them over again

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
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/command-signing-keys.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/scripts/command-signing-keys.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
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
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/certs-unverified.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/certs-unverified.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" -y; rc=$?; rm -f "$f"; (exit $rc)
```

use it before the server certificates are replaced (fresh certificates, in the server README), or on a worker that stopped connecting after a certificate change. run steps 2 and 3 again afterwards to enroll it with the new certificates.

## Miner API port table

the agent reads each miner's stats from its local API. for known miners the api flags below are added to the miner command by the flightsheet builder in the dashboard ( the `api_args` of the miner's template in `miners.json`, not added when the args already set one of them ), and the template's `api_host` / `api_port` are saved in the flightsheet for the agent ( see [step 7](step-by-step.md#7-miner-api-ports-and-discovery) ). default values shown, change them in the Miners tab. `<MINER>_API_PORT` / `<MINER>_API_HOST` in `rigcontrol-agent.conf` is used first for a miner in a docker container, otherwise the flightsheet value wins. the Windows agent is not covered by this. for a custom miner, add the flags to the args yourself.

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
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/write-script-files.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/write-script-files.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

the miner versions are not set on the worker: the flightsheet carries the miner version ( or the template's fallback `version` ), see [miner latest version](../Miner-scripts/README.md#miner-latest-version). there is no `/etc/rigcontrol/miner.conf` any more, an old one is ignored and can be deleted ( `write-miner_conf.sh` is gone ).

see [Miner-scripts](../Miner-scripts) for the launchers. the launchers are for testing / experimental use, read the warning in the Miner-scripts README first.

## Update miner versions on workers

[update_miner_versions.sh](../Miner-scripts/update_miner_versions.sh) checks the latest miner releases on GitHub and prints the complete `sudo tee /etc/rigcontrol/miner.conf` command with the new versions. the workers no longer read `miner.conf`, use the printed versions to update the `version` of the miner templates ( Settings > Miners > Templates ) instead. the dashboard's quick action **C** runs it by default (an existing install keeps its saved quick actions, paste the lines into A, B or C yourself). run it on one worker to get the latest versions, then send the printed command to the workers that need it. with the latest miner versions on ( the default ) `miner.conf` is only the fallback, you do not need this.

1. check that quick action C has the run line. `--output` only prints the command and never writes `miner.conf`, miner names can be added to check only those ( run the same command as `sudo bash "$f" xmrig rigel --output` )

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/update_miner_versions.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/update_miner_versions.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --output; rc=$?; rm -f "$f"; (exit $rc)
```

2. send quick action C to one worker only. the command response shows the version checks and, between the dashed lines, the complete command with the latest versions
3. read the versions from the response and put them into the `version` of the miner templates ( Settings > Miners > Templates > Add/Edit miner template ), then apply the flightsheets again, the workers do not read `miner.conf` any more
4. the miner services are not restarted, restart `miner-control_cpu` / `miner-control_gpu` on the workers after applying the flightsheet to pick up a new version

## Update notes

**download check:** the agent `install.sh`, `rebuild-agent-conf.sh`, the watchdog service script and the Windows `update.bat` download `SHA256SUMS` ( repo root, one `<sha256>  <path>` line for every file in the repo, made by `tools/make-sha256sums.bat` before a push ) and compare each downloaded file with its line, a file that differs is refused and nothing is installed. a file that is not listed or no `SHA256SUMS` is shown as "not verified" and it goes on. the one-line commands in the docs and the dashboard's update buttons check the script itself the same way before they run it ( download to a temp file, compare the sha256, run, remove, they stop when it does not match ). right after a push GitHub can serve the old copy for a moment, run it again. `RIGCONTROL_SKIP_VERIFY=1` skips the check inside the installers ( Linux ).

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
