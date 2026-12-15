[Get started](../README.md#get-started)

# Dashboard server setup ( Windows )

> **re-send last command:**
>
> * sending a flightsheet change while a worker is offline will get applied on its next boot, as long as it is the last command sent to that worker
> * only the last command is kept, in memory, a server restart forgets it, and the re-send has no time limit unless `Command Retry Max Age` is set in the server settings

> **flightsheets:**
>
> * for troubleshooting a flightsheet, click `> Raw Content <` and look at `miner_command`, it is the same as a miner batch file command without the miner name at the start, with `%URL%`, `%WAL%`, the worker name etc. still to be substituted
> * multi algo needs the second algo details added to the args.
> * if you have formatting issues with a known miner, tick the `use args only, ignore other fields` checkbox under args and write the whole command in args. `%URL%`, `%URL%[n]`, `%WAL%`, etc. substitutions can still be used in args.
> * a custom miner needs a download link to a .tar or .zip and a properly spelled extracted miner name ( case sensitive )

> **miner api settings:**
>
> * known miners get api flags added automatically
> * when using a **custom miner**, the api settings need to be added to the args yourself, or the dashboard can't pick up the miner stats. see [miner api settings](#miner-api-settings)
> * on ubuntu workers the agent can also find a custom miner's api port itself, turn on `API_DISCOVERY=1` in `rigcontrol-agent.conf` ( off by default ), see [api discovery](../rigcontrol_agent/README.md#7-miner-api-ports--apiconf-)

## Description

the dashboard server runs the MQTT broker (mosquitto) and the dashboard itself on a Windows PC. a fresh PC is fine, the install adds what is missing. this server is for testing, the [Pi / Ubuntu server](../rigcontrol_dashboard_server_pi/README.md) is the main one. to test with real workers without moving them, the Pi can share their data with this PC, see [step 8 ( bridge )](#8-test-with-real-workers--bridge-from-the-pi-optional-). follow the steps in order, copy and paste each block into an administrator PowerShell (right click PowerShell, Run as administrator).

what you need: a Windows 10 / 11 PC with a fixed IP address (this guide uses `10.10.0.10`, replace it everywhere with yours). the certificate is tied to this IP, so if the IP changes later the workers stop trusting the server and you have to make new certificates.

## Feature highlights

* **cpu / gpu / aux services:** the dashboard controls three services on each worker, cpu, gpu and aux, for mining or running a node
* **email / sms notifications:** worker offline, docker state change and watchdog alerts by email and sms, sms uses Twilio and a paid subscription may be needed after the free trial ( [Twilio sign up and free trial docs](https://www.twilio.com/docs/usage/trials) )
* **TLS:** the connection between the server and the workers is encrypted, each worker verifies the server's certificate, and the broker requires every worker to present its own certificate, so only your workers connect, see [the server certificate](#3-create-the-server-certificate)
* **signed messages:** everything the server sends a worker ( commands, refresh, check, stats requests, settings ) is signed with a key only the server holds, and workers refuse anything that is not signed, see [signed commands guide](../rigcontrol_dashboard_server_pi/guides/command-signing.md)
* **boot safety:** the server remembers each worker's enabled / disabled services and applied flightsheet and overclock ids, restores the services at boot and disables a service whose flightsheet or overclock id does not match, see the Dec 5, 2026 entry in [important update notes](../IMPORTANT-UPDATES.md)
* **re-send offline worker command:** the last command sent to an offline worker is re-sent when it comes back online, so a flightsheet change sent while it was off is applied on its next boot

## Contents

* [important update notes](../IMPORTANT-UPDATES.md) ( Dec 9, 2026 )

**miner templates**

* [add a miner template ( rabid-miner-cpu example )](#rabid-miner-cpu-template-example)

**server install ( start here )**

1. **[install the server](#1-install-the-server)**
2. [create the broker password](#2-create-the-broker-password)
3. [create the server certificate](#3-create-the-server-certificate)
4. [set up the broker and the firewall](#4-set-up-the-broker-and-the-firewall)
5. [start the server](#5-start-the-server)
6. [start at logon](#6-start-at-logon)
7. [connect the workers](#7-connect-the-workers)
8. [test with real workers ( bridge from the Pi, optional )](#8-test-with-real-workers--bridge-from-the-pi-optional-)

**after install**

* [update](#update)
* [notes](#notes)

**flightsheets and miner api**

* [miner api settings ( api flags for each miner, custom miners )](#miner-api-settings)
* [srbminer as custom miner, multi algo raw flightsheet code example](#srbminer-as-custom-miner-multi-algo-raw-flightsheet-code-example)
* [srbminer multi algo, known miner raw flightsheet code example](#srbminer-multi-algo-known-miner-raw-flightsheet-code-example)

**guides**

* [manual setup ( the older step-by-step, one program and file at a time )](manual-setup.md)
* [encrypted MQTT ( TLS ), verified TLS with `ca.crt`](mosquitto-tls-setup.md)
* [client certificates ( advanced )](mosquitto-tls-advanced.md)
* [plain MQTT, no encryption](mosquitto-no-tls-setup.md)

## 1. Install the server

download the install script and run it. use this PC's static IP:

```
curl.exe -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_windows/install.ps1 -o install.ps1
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Ip 10.10.0.10
```

it asks for the MQTT password (typed hidden): this is the password the workers and the dashboard use, write it down. everything can also be given as options, put single quotes around passwords:

```
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Ip 10.10.0.10 -Pass 'YOUR_MQTT_PASSWORD'
```

what it does, in order:

* installs Python 3.11, Mosquitto and Git for Windows (it provides `openssl` for the certificates), skipping what is already installed. the Mosquitto windows service is removed, the dashboard server starts the broker itself
* downloads the server files into `C:\rigcontrol-server`
* writes the settings file `.env` with your IP and password
* creates the python environment and installs the packages

options:

* `-Ip` this PC's static IP (required), `-Pass` MQTT password: at least 8 characters, letters, digits and `. _ - + = : , @ % ^ * ! ~ ? /` (no spaces, quotes, `$` or `#`)
* `-GmailUser`, `-GmailPass`, `-EmailTo` email notifications and the emailed unlock code (2FA for remote view-only mode). `-GmailPass` is a Gmail App Password, not your normal password, create one at `https://myaccount.google.com/apppasswords` (needs 2-step verification turned on in your Google account). skip them if you do not need email
* `-ViewOnly true|false` (default `true`): browsers coming from outside the local network are view-only until unlocked with the emailed code. set `false` only on a fully private network
* `-Dir` install folder (default `C:\rigcontrol-server`)

the script is new and has not been tested on every Windows version, if it stops, the [manual setup](manual-setup.md) does the same by hand.

## 2. Create the broker password

use the same password as in step 1:

```
New-Item -ItemType Directory -Force C:\mosquitto\data | Out-Null
& "$env:ProgramFiles\mosquitto\mosquitto_passwd.exe" -c -b C:\mosquitto\pwfile admin 'YOUR_MQTT_PASSWORD'
```

## 3. Create the server certificate

this makes the broker's identity (valid 100 years) for your IP. keep `ca.key` on this PC, only `ca.crt` is ever copied to workers:

```
$ip  = "10.10.0.10"
$ssl = "$env:ProgramFiles\Git\usr\bin\openssl.exe"
New-Item -ItemType Directory -Force C:\mosquitto-certs | Out-Null
Set-Location C:\mosquitto-certs
& $ssl genrsa -out ca.key 4096
& $ssl req -x509 -new -nodes -key ca.key -sha256 -days 36500 -subj "/CN=RigControl MQTT CA" -out ca.crt
& $ssl genrsa -out server.key 2048
& $ssl req -new -key server.key -subj "/CN=$ip" -out server.csr
[IO.File]::WriteAllText("$PWD\san.ext", "subjectAltName=IP:$ip")
& $ssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out server.crt -days 36500 -sha256 -extfile san.ext
```

always use this IP to connect (workers, dashboard, browser).

## 4. Set up the broker and the firewall

writes the broker settings (the old `mosquitto.conf` is kept as `mosquitto.conf.bak`) and opens the two ports, 8883 for the workers and 8765 for the dashboard page:

```
$m = "$env:ProgramFiles\mosquitto"
Copy-Item "$m\mosquitto.conf" "$m\mosquitto.conf.bak" -ErrorAction SilentlyContinue
@"
listener 8883
protocol mqtt
cafile C:\mosquitto-certs\ca.crt
certfile C:\mosquitto-certs\server.crt
keyfile C:\mosquitto-certs\server.key
tls_version tlsv1.2
allow_anonymous false

password_file C:\mosquitto\pwfile

persistence true
persistence_location C:\mosquitto\data\

log_dest file C:\mosquitto\mosquitto.log
log_type all
"@ | Set-Content "$m\mosquitto.conf" -Encoding ascii

New-NetFirewallRule -DisplayName "RigControl MQTT 8883" -Direction Inbound -Protocol TCP -LocalPort 8883 -Action Allow
New-NetFirewallRule -DisplayName "RigControl dashboard 8765" -Direction Inbound -Protocol TCP -LocalPort 8765 -Action Allow
```

## 5. Start the server

```
Set-Location C:\rigcontrol-server
.\run.bat
```

the window shows the server log, it starts the broker itself. check the broker is up:

```
Get-Process mosquitto
netstat -an | findstr 8883
```

then open the dashboard in a browser on any PC on the network: `http://10.10.0.10:8765/`. there is no login, keep this server on a network you trust.

## 6. Start at logon

so the server starts by itself after a reboot (the PC must log on, for a server enable automatic sign-in). this adds a task that runs the server hidden with the highest privileges:

```
$a = New-ScheduledTaskAction -Execute "powershell.exe" -Argument '-NoProfile -WindowStyle Hidden -Command "Set-Location C:\rigcontrol-server; & .\.venv\Scripts\python.exe rigcontrol_dashboard_server.py"'
$t = New-ScheduledTaskTrigger -AtLogOn
$p = New-ScheduledTaskPrincipal -UserId $env:USERNAME -RunLevel Highest
Register-ScheduledTask -TaskName "RigControl Dashboard Server" -Action $a -Trigger $t -Principal $p -Force
```

close the server window from step 5 first, so it does not run twice.

## 7. Connect the workers

on every worker run the agent install, see the [agent README](../rigcontrol_agent/README.md). use this PC's IP, the user `admin` and your MQTT password. the one-time-code enrollment (steps 2 and 3 of the agent README) needs the Linux server, on this Windows server give each worker `ca.crt` instead: the verified TLS steps are in [mosquitto-tls-setup.md](mosquitto-tls-setup.md) (step 6).

## 8. Test with real workers ( bridge from the Pi, optional )

the easiest way to test this server with real workers: leave the workers connected to the Pi and let the Pi's broker pass all their data on to this PC (a mosquitto bridge). both dashboards then show the same workers, nothing changes on the workers.

1. on this PC: add a plain 1883 listener for the bridge and open that port for the Pi only (replace `10.10.0.20` with the Pi's IP). the bridge is not encrypted, use it on a network you trust:

```
$pi = "10.10.0.20"
Add-Content "$env:ProgramFiles\mosquitto\mosquitto.conf" @"

listener 1883
protocol mqtt
"@
New-NetFirewallRule -DisplayName "RigControl MQTT bridge 1883" -Direction Inbound -Protocol TCP -LocalPort 1883 -RemoteAddress $pi -Action Allow
```

2. restart the broker so it reads the new listener, close the server window and start it again (it starts the broker itself):

```
Stop-Process -Name mosquitto -Force -ErrorAction SilentlyContinue
Set-Location C:\rigcontrol-server
.\run.bat
```

3. on the Pi: turn the bridge on, [step 7 of the Pi server README](../rigcontrol_dashboard_server_pi/README.md#7-share-the-data-with-a-windows-dashboard-server--optional-). use this PC's IP with port `1883` as the address and this PC's MQTT password (step 1) as the remote password.

the workers appear on this dashboard within a few seconds. the bridge shares both ways by default, so commands sent from this dashboard also reach the workers, change `both` to `out` in the Pi's `bridge-windows.conf` for a view only copy. to stop, delete `bridge-windows.conf` on the Pi and restart its broker.

## Update

downloads the new files, keeps your `.env`, `rigcontrol_config.json`, certificates, password and databases. close the server window (or end the python process) first, then run it and start the server again:

```
curl.exe -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_windows/install.ps1 -o install.ps1
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Update
```

## Miner API settings

known miners get these api flags added automatically (default ports shown). when using a **custom miner**, the api settings need to be added to the args yourself, or the dashboard can't pick up the miner stats.

```
bzminer       --http_port 4014 --http_address 127.0.0.1  (works as is, no flags needed)
rigel         --api-bind 127.0.0.1:5000
srbminer gpu  --api-enable --api-port 21550
srbminer cpu  --api-enable --api-port 21551
wildrig       --api-port 4000
lolminer      --apiport 8020 --apihost 127.0.0.1
onezerominer  --api-port 3001
gminer        --api 10050
xmrig cpu     --http-host=127.0.0.1 --http-port=18080
xmrig gpu     --http-host=127.0.0.1 --http-port=18081
t-rex         --api-bind 127.0.0.1:4067
```

the api flags are added to the miner command by the flightsheet builder in the dashboard, from the known miner template in `templates.json` ( Settings > Server > Templates: `api_args`, `api_host`, `api_port` ), and the host and port are saved in the flightsheet ( `rig-<gpu|cpu|aux>.json` ) for the agent. there is no `api.conf` and no `add_api_flags` in miner-control any more. `<MINER>_API_PORT` / `<MINER>_API_HOST` in `rigcontrol-agent.conf` still overrides the flightsheet value. a flightsheet made before this change has no api flags / values, apply it again from the dashboard.

### rabid-miner-cpu template example

a miner that is not built in is added as a template. it loads in a flightsheet like a regular miner ( same pool, wallet, algo, pass and args fields ), the dashboard builds the command from the template and saves it as a custom miner for the worker. this is the `rabid-miner-cpu` entry from `templates.json`: paste it in **Add/Edit miner template** ( or add it to `known_miners` in the templates.json text ), press Apply there, then Apply in the Templates tab to save it on the server. the worker checks the download against the checksum file the miner publishes ( `install_sha256_url`, `%INSTALL_URL%` is the install link ), add `rabid-miner-cpu` or `custom` to `MINER_SHA256_REQUIRE` in the agent conf to refuse a failed check, see [TEMPLATES.md](../TEMPLATES.md)

```
{
    "rabid-miner-cpu": {
        "algo_flag": "-a",
        "url_mode": "full",
        "pool_join": "repeat",
        "pool_template": "-o %POOL% -u %WALLET% -p %PASS%",
        "api_host": "127.0.0.1",
        "api_port": "18080",
        "api_port_cpu": "18080",
        "api_args": "--http-host=%API_HOST% --http-port=%API_PORT%",
        "bin": "rabid-miner-cpu",
        "install_url": "https://gitlab.com/api/v4/projects/81073769/packages/generic/rabid-miner-cpu/v%VERSION%/rabid-miner-cpu-%VERSION%-linux-static-x64.tar.gz",
        "install_sha256_url": "%INSTALL_URL%.sha256",
        "version": "6.27.3-rabid"
    }
}
```

### srbminer as custom miner, multi algo raw flightsheet code example

```
# APPLY_TO=5950x-1-5070ti,5950x-2-5070ti,5950x-6-5070ti,5950x-7-5070ti
tee /etc/rigcontrol/rig-gpu.json > /dev/null <<'EOF'
{
  "flightsheetID": "5070ti-nebpearl-0-7001-2960-169592",
  "items": [
    {
      "pool_ssl": false,
      "miner": "custom",
      "miner_alt": "SRBMiner-MULTI",
      "reset_oc": "true",
      "apply_oc": "false",
      "disable": "false",
      "enable": "false",
      "restart": "true",
      "pool_urls": [],
      "miner_config": {
        "url": "%URL%",
        "algo": "neb",
        "pass": "x",
        "template": "%WAL%.%WORKER_NAME%",
        "wallet_address": "neb1q...WALLET",
        "miner": "SRBMiner-MULTI",
        "install_url": "https://github.com/doktor83/SRBMiner-Multi/releases/download/3.9.2/SRBMiner-Multi-3-9-2-Linux.tar.gz",
        "user_config": "--disable-cpu --algorithm-gpu neb_tess --algorithm-gpu pearlhash --pool stratum+ssl://stratum-ca.suprnova.cc:7806 --pool stratum+ssl://prl-us.kryptex.network:8048 --wallet %WAL%.%WORKER_NAME% --wallet prl1p...WALLET.%WORKER_NAME% --gpu-id 0,1 --oc-coffset-delayed --gpu-cclock0 2960 --gpu-coffset0 450 --gpu-mclock0 7001 --gpu-cclock1 2960 --gpu-coffset1 450 --gpu-mclock1 7001 --api-enable"
      }
    }
  ]
}
EOF
sudo systemctl restart miner-control_gpu
```

### srbminer multi algo, known miner raw flightsheet code example

```
# APPLY_TO=5950x-1-5070ti
tee /etc/rigcontrol/rig-gpu.json > /dev/null <<'EOF'
{
  "flightsheetID": "5070ti-neb-pearl-srbminer-184597",
  "items": [
    {
      "coin": "SPRNV",
      "pool_ssl": true,
      "miner": "SRBMiner-MULTI",
      "pool": "suprnova",
      "reset_oc": "true",
      "apply_oc": "false",
      "disable": "false",
      "enable": "false",
      "restart": "true",
      "pool_urls": [
        "stratum+ssl://stratum-ca.suprnova.cc:7806 --pool stratum+ssl://prl-us.kryptex.network:8048"
      ],
      "miner_config": {
        "url": "%URL%",
        "algo": "neb_tess --algorithm pearlhash",
        "pass": "x",
        "template": "%WAL%.%WORKER_NAME%",
        "wallet_address": "neb1q...WALLET.%WORKER_NAME% --wallet prl1p...WALLET",
        "user_config": "--disable-cpu --gpu-id 0,1 --oc-coffset-delayed --gpu-cclock0 2960 --gpu-coffset0 450 --gpu-mclock0 7001 --gpu-cclock1 2960 --gpu-coffset1 450 --gpu-mclock1 7001 --api-enable"
      },
      "miner_command": "--algorithm neb_tess --algorithm pearlhash --pool stratum+ssl://stratum-ca.suprnova.cc:7806 --pool stratum+ssl://prl-us.kryptex.network:8048 --wallet %WALLET% --password %PASS% --disable-cpu --gpu-id 0,1 --oc-coffset-delayed --gpu-cclock0 2960 --gpu-coffset0 450 --gpu-mclock0 7001 --gpu-cclock1 2960 --gpu-coffset1 450 --gpu-mclock1 7001 --api-enable"
    }
  ]
}
EOF
sudo systemctl restart miner-control_gpu
```


## Notes

* `accessKeys.csv` (copied from `accessKeys.csv.example`) is only used with an Amazon connection
* to run without the built-in broker start (not on Windows, or mosquitto started another way) remove the mosquitto start function near the top of `rigcontrol_dashboard_server.py` and the `if` statement near the bottom
