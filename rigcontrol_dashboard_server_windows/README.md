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
* **email / sms notifications:** worker offline, docker state change and watchdog alerts by email and sms, sms uses Twilio and a paid subscription may be needed after the free trial
* **TLS:** the connection between the server and the workers is encrypted, each worker verifies the server's certificate, and the broker requires every worker to present its own certificate, so only your workers connect, see [the server certificate](#3-create-the-server-certificate)
* **signed messages:** everything the server sends a worker ( commands, refresh, check, stats requests, settings ) is signed with a key only the server holds, and workers refuse anything that is not signed, see [signed commands guide](../rigcontrol_dashboard_server_pi/guides/command-signing.md)
* **boot safety:** the server remembers each worker's enabled / disabled services and applied flightsheet and overclock ids, restores the services at boot and disables a service whose flightsheet or overclock id does not match, see the Dec 5, 2026 entry in [important update notes](#important-update-notes)
* **re-send offline worker command:** the last command sent to an offline worker is re-sent when it comes back online, so a flightsheet change sent while it was off is applied on its next boot

## Contents

* [important update notes](#important-update-notes) ( Dec 6, 2026 )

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

the flags are added by the `add_api_flags` function in the launcher scripts, for example [no-container-docker_events_monitor--LATEST-log.sh](../Miner-scripts/Docker-Events/no-container-docker_events_monitor--LATEST-log.sh), [idle-image-docker_events_monitor.sh](../Miner-scripts/Docker-Events/idle-image-docker_events_monitor.sh) and [no-docker_launcher.sh](../Miner-scripts/no-docker_launcher.sh) (the other launchers in [Miner-scripts](../Miner-scripts) have the same function). on ubuntu workers the api host and port for each miner come from only two files. `/etc/rigcontrol/api.conf` (written by [write-api.conf](../Miner-scripts/write-api.conf)) holds the defaults, and `<MINER>_API_PORT` / `<MINER>_API_HOST` in `rigcontrol-agent.conf` always overrides it. the launchers and the agent both read them this way, environment variables are not used. there are no api values built into the scripts. `api.conf` is written on the worker with write-api.conf (step 6 in the agent readme). if a miner is in neither file, the launcher adds no api flags and the agent shows no stats for it.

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
sudo systemctl restart docker_events_gpu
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
sudo systemctl restart docker_events_gpu
```


## Notes

* `accessKeys.csv` (copied from `accessKeys.csv.example`) is only used with an Amazon connection
* to run without the built-in broker start (not on Windows, or mosquitto started another way) remove the mosquitto start function near the top of `rigcontrol_dashboard_server.py` and the `if` statement near the bottom

## Important update notes

* **Dec 6, 2026**
  * the Pi limited telemetry agent was using an older agent version, it has been updated to use the same agent as every worker, with a different telemetry file
    * update the Pi with `--pi`: [update the agent on a Raspberry Pi](../rigcontrol_agent/reference.md#raspberry-pi--worker-without-a-gpu)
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
  * update the workers: [update an installed agent](../rigcontrol_agent/README.md#1-install-the-agent)
  * update the server: [update](#update)
