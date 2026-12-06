[Get started](../README.md#get-started)

# Dashboard server setup ( Raspberry Pi / Ubuntu )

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

the dashboard server runs three docker containers: the MQTT broker (mosquitto), the dashboard itself (rigcontrol-ws) and a web server with a login (caddy).

what you need: a Pi or Ubuntu machine with a fixed IP address (this guide uses `10.10.0.10`, replace it everywhere with yours). set the static IP first (in your router, reserve an address for the Pi, or set it on the Pi itself): the server certificate is tied to this IP, so if the IP changes later the workers and the dashboard stop trusting the server and you have to make new certificates. every step runs on the Pi, a PC on the same network is only used to open the dashboard in a browser.

## Feature highlights

* **cpu / gpu / aux services:** the dashboard controls three systemd services on each worker, cpu, gpu and aux, for mining or running a node
* **rental platform details:** shows the docker containers running on each worker and their image names
* **OctaSpace node stats:** uses OctaSpace's own worker service stats, so the stats are not collected twice, see [OctaSpace node stats](../rigcontrol_agent/README.md#6-octaspace-node-stats--optional-)
* **email / sms notifications:** worker offline, docker state change and watchdog alerts by email and sms, sms uses Twilio and a paid subscription may be needed after the free trial
* **remote access with Tailscale:** reach the dashboard from anywhere with no router ports opened, behind a login, and view-only until you unlock it with an emailed code, see [Tailscale](guides/tailscale.md) and [2FA](guides/2FA.md)
* **TLS:** the connection between the server and the workers is encrypted, each worker verifies the server's certificate, and the broker requires every worker to present its own certificate, so only your workers connect, see [verified certificates](#4-verified-certificates--recommended-)
* **signed messages:** everything the server sends a worker ( commands, refresh, check, stats requests, settings ) is signed with a key only the server holds, and workers refuse anything that is not signed, see [signed commands](#7-signed-commands--optional-)
* **MQTT topic rules:** the broker only lets each worker use its own topics and read the broadcasts, so workers are isolated from each other, see [broker topic rules](#8-broker-topic-rules--optional-)
* **boot safety:** the server remembers each worker's enabled / disabled services and applied flightsheet and overclock ids, restores the services at boot and disables a service whose flightsheet or overclock id does not match, see the Dec 5, 2026 entry in [important update notes](#important-update-notes)
* **re-send offline worker command:** the last command sent to an offline worker is re-sent when it comes back online, so a flightsheet change sent while it was off is applied on its next boot
* **update from github:** toolbar buttons update the agent on the selected workers and the dashboard server from GitHub, your settings are kept, Ctrl+click compares the files with GitHub without changing anything

## Contents

* [important update notes](#important-update-notes) ( Dec 6, 2026 )

**full install ( certificates and signed commands )**

* [full install](#full-install--certificates-and-signed-commands-)

**step-by-step**

1. **[install the server](#1-install-the-server)**
   * [update the server from github](#update-the-server-from-github)
2. [open the dashboard](#2-open-the-dashboard)
3. [connect the workers](#3-connect-the-workers)
   * [the Pi's own agent ( limited, no GPU telemetry )](#the-pis-own-agent--limited-no-gpu-telemetry-)
4. [verified certificates ( recommended )](#4-verified-certificates--recommended-)
5. [verified mode for the dashboard server](#5-verified-mode-for-the-dashboard-server)
6. [require certificates](#6-require-certificates)
7. [signed commands ( optional )](#7-signed-commands--optional-)
8. [broker topic rules ( optional )](#8-broker-topic-rules--optional-)
9. [share the data with a Windows dashboard server ( optional )](#9-share-the-data-with-a-windows-dashboard-server--optional-)

**flightsheets and miner api**

* [miner api settings ( api flags for each miner, custom miners )](#miner-api-settings)
* [srbminer as custom miner, multi algo raw flightsheet code example](#srbminer-as-custom-miner-multi-algo-raw-flightsheet-code-example)
* [srbminer multi algo, known miner raw flightsheet code example](#srbminer-multi-algo-known-miner-raw-flightsheet-code-example)

**guides**

* [manual setup ( the same steps by hand, without the install script )](manual-setup.md)
* [web address, browser certificate, update the server, check logs, bridge](guides/server-reference.md)
* [broker topic rules ( each worker only its own topics )](guides/mosquitto-acl.md)
* [fresh certificates ( start over )](guides/certs-reset.md)
* [browser certificate ( install the CA, remove the old one )](guides/browser-certificate.md)
* [signed commands ( the next step after the advanced TLS guide )](guides/command-signing.md)
* [remote access with Tailscale](guides/tailscale.md)
* [Home Assistant](ha-docker/README.md)

## Full install ( certificates and signed commands )

a new server with certificates and signed commands from the start. run every block on the dashboard server unless it says worker.

**1. install the server** (more options in step 1):

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh | sudo bash -s -- --ip 10.10.0.10
```

**2. install the enrollment service:**

```
mkdir -p ~/rigcontrol-server/enroll && cd ~/rigcontrol-server
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/enroll/rigcontrol_enroll.py -o enroll/rigcontrol_enroll.py
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/enroll/install-enroll.sh -o enroll/install-enroll.sh
sudo bash enroll/install-enroll.sh
sudo docker compose up -d --force-recreate caddy
```

**3. create the signing key**, it prints the commands that set the public key on the workers:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/command-signing-keys.sh | sudo bash
```

**4. on every worker**, follow [new worker: certificates and signed commands](../rigcontrol_agent/README.md#new-worker-certificates-and-signed-commands). for a Windows worker see the Windows certificates and signed commands sections in the same README.

**5. give the dashboard server its own certificate** and turn verified mode on:

```
cd ~/rigcontrol-server
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-client-cert.sh | bash
sudo bash mosquitto-client-cert.sh rigcontrol-dashboard
sudo sed -i 's/^MQTT_TLS_INSECURE=.*/MQTT_TLS_INSECURE=false/; s/^#\(MQTT_CA_FILE=\)/\1/; s/^#\(MQTT_CLIENT_CERT=\)/\1/; s/^#\(MQTT_CLIENT_KEY=\)/\1/' .env
sudo docker compose up -d --force-recreate rigcontrol-ws
sudo docker logs rigcontrol-ws 2>&1 | grep -E "Mode=|TLS enabled"
```

**6. when every worker shows online, require certificates:**

```
cd ~/rigcontrol-server
sudo sed -i 's/^#require_certificate true/require_certificate true/' mosquitto/config/mosquitto.conf
sudo docker compose restart mosquitto
sudo docker logs --tail 30 mosquitto
```

**7. turn on enforcing**, send `date` to a worker, send this to it with Send Cmd, then send `date` again, it must still run. then send it to the other workers:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/command-signing-set.sh | sudo bash -s -- --require
```

**8. broker topic rules** (optional):

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh | sudo bash
```

if other clients use the broker, for example Home Assistant, run this one instead with their certificate names:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh | sudo bash -s -- --full homeassistant,zigbee2mqtt
```

## 1. Install the server

on the Pi. use the Pi's static IP:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh | sudo bash -s -- --ip 10.10.0.10
```

it asks for your time zone, the MQTT password and the login password (typed hidden), and whether to set up email. everything can also be given as options, put single quotes around passwords:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh | sudo bash -s -- --ip 10.10.0.10 --pass 'YOUR_MQTT_PASSWORD' --web-pass 'YOUR_LOGIN_PASSWORD' --tz America/Toronto
```

what it does, in order:

* sets the time zone and installs docker (skipped if `docker compose` already works)
* downloads the server files into `~/rigcontrol-server`
* creates the broker user `admin` with your MQTT password, this is the password the workers and the dashboard use, write it down
* creates the server certificate for your IP (valid 100 years), keep `ca.key` on the Pi
* writes the settings file `.env`: your IP, passwords, a random secret and the login password hash (the login is for remote access through Tailscale only, the dashboard on your local network has no login)
* allows your local network on the dashboard (the /24 of your IP, or the networks you give with `--lan`)
* creates the database files and starts the three containers

options:

* `--ip` the server's static IP (required)
* `--pass` MQTT password, `--web-pass` login password for remote access: at least 8 characters, letters, digits and `. _ - + = : , @ % ^ * ! ~ ? /` (no spaces, quotes, `$` or `#`)
* `--tz` time zone, for example `America/Toronto` (find yours with `timedatectl list-timezones`, default is the current one)
* `--lan` your local network, for example `192.168.1.0/24`. for several networks (vlans) separate them with commas or repeat the option: `--lan 192.168.1.0/24,192.168.20.0/24`. the default is the /24 of `--ip`, so include the server's own network when you set your own
* `--gmail-user`, `--gmail-pass`, `--email-to` email notifications and the emailed unlock code (2FA for remote view-only mode). `--gmail-pass` is a Gmail App Password, not your normal password, create one at `https://myaccount.google.com/apppasswords` (needs 2-step verification turned on in your Google account). skip them if you do not need email
* `--view-only true|false` (default `true`): browsers coming from outside the local network (Tailscale) are view-only until unlocked with the emailed code. the local network is never view-only. set `false` only on a fully private network
* `--dir` install folder (default `~/rigcontrol-server`), `-y` do not ask questions
* `--all` (with `--update` only) also merge the other server files: the new options are added to your `.env`, `docker-compose.yml` and `rigcontrol_config.json`, your values are kept
* `--themes` (with `--update` only) also copy the themes folder, it is a lot of files so a plain update and `--all` do not copy it
* `--caddy`, `--mos` (with `--update` only) also replace the Caddyfile / `mosquitto.conf` and recreate caddy / mosquitto, for big changes

to update later, a quick update of the web files and the server program (only `rigcontrol-ws` is restarted):

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh | sudo bash -s -- --update
```

a plain update changes only the web files (`static`) and the server program. `.env`, `docker-compose.yml`, `templates.json`, `rigcontrol_config.json`, the Dockerfile and the scripts are not touched.

to also pick up everything else server related, add `--all`. the new options are added to your `.env`, `docker-compose.yml`, `templates.json` and `rigcontrol_config.json`, everything you already set is kept (your values, your own added lines, your comments), a backup of each file is kept as `<file>.bak-<date>`, the scripts are updated and the guides are saved to the server. add `-y` to skip the questions:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh | sudo bash -s -- --update --all
```

the themes folder is a lot of files, so it is only copied with `--themes` (add it to a plain update or to `--update --all` when the themes changed). for a big change to the Caddyfile or `mosquitto.conf`, add `--caddy` and / or `--mos` (with `--update`, or `--update --all`). `--caddy` replaces `caddy/Caddyfile` with the new one (your allowed networks, the `remote_ip` lines, are kept) and recreates caddy. `--mos` replaces `mosquitto/config/mosquitto.conf` with the new one (your `require_certificate` setting is kept) and recreates mosquitto, all the workers reconnect. the old file is kept as `<file>.bak-<date>`, check it for any other changes of your own (for example an enabled `listener 1883`):

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh | sudo bash -s -- --update --caddy --mos
```

what each option updates:

* `--update` (quick update, only `rigcontrol-ws` is restarted)
  * `rigcontrol-ws/static/` the dashboard web files (html, js, css), your `config/templates.json` is not replaced
  * `rigcontrol-ws/rigcontrol_dashboard_server.py` the server program
* `--update --all` (everything above, and also: `rigcontrol-ws`, mosquitto and caddy are brought up, only recreated if their definition changed)
  * `.env` new options are added, your values are kept
  * `docker-compose.yml` new options are merged in, your values and own lines are kept
  * `rigcontrol-ws/static/config/templates.json` new options are added (for example the update commands), your own template edits are kept
  * `rigcontrol-ws/rigcontrol_config.json` new options are added, your thresholds, notification settings and quick actions are kept
  * the other `rigcontrol-ws/` files (Dockerfile, requirements.txt and so on), `scripts/`, `guides/`, `install.sh`, `manual-setup.md`, `README.md` and `.env.example`
  * files that are new in this version and missing on your server are added
* `--themes` (with `--update`, not part of a plain update or `--all` because it is a lot of files)
  * `rigcontrol-ws/themes/` the themes
* `--caddy` (with `--update`)
  * `caddy/Caddyfile` replaced by the new one, your allowed networks (`remote_ip` lines) are kept, caddy is recreated
* `--mos` (with `--update`)
  * `mosquitto/config/mosquitto.conf` replaced by the new one, your `require_certificate` setting is kept, mosquitto is recreated and the workers reconnect

to check what is out of date before updating, run the compare script on the server (nothing is changed, it downloads the files from GitHub to a temp folder and compares them with the installed ones, add `--diff` to see what is different, `--dir` if the server folder is not found). from the dashboard, Ctrl+click the yellow update server button to run it on the server worker. it lists each group with the option that fixes it, and the new options your `.env`, `docker-compose.yml`, `rigcontrol_config.json` and `templates.json` do not have yet:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/compare-server-files.sh | sudo bash
```

backups are kept as `<file>.bak-<date>` for the merged and replaced files. never touched by any option: certificates, the broker password file, `accessKeys.csv`, the databases and `.env` values you set.

certificates, passwords and databases are never changed by an update.

### Update the server from github

updates the dashboard files and the dashboard server program from github and rebuilds the container, run it on the Pi:

```
# update server from github
set -e
SRV=$(ls -d /home/*/rigcontrol-server /root/rigcontrol-server 2>/dev/null | head -1)
[ -n "$SRV" ] || { echo "rigcontrol-server folder not found"; exit 1; }
cd "$SRV/rigcontrol-ws"
mkdir -p static/js static/css static/config
B=https://raw.githubusercontent.com/greenfirn/RigControl-public/main
for f in index.html landing.html favicon.ico js/app.js css/app.css config/templates.json; do curl -fsSL "$B/static/$f" -o "static/$f"; done
curl -fsSL "$B/rigcontrol_dashboard_server_pi/rigcontrol-ws/rigcontrol_dashboard_server.py" -o rigcontrol_dashboard_server.py
cd "$SRV"
docker stop rigcontrol-ws
docker rm rigcontrol-ws
docker compose build rigcontrol-ws
docker compose up -d rigcontrol-ws
#sleep 5
#docker logs --tail 30 rigcontrol-ws
```

## 2. Open the dashboard

in a browser on your PC: `https://10.10.0.10:8081/dashboard/`. there is no login on the local network. the browser warns about the certificate (it does not know your CA yet): click Advanced and continue. to remove the warning install the CA, see the [browser certificate guide](guides/browser-certificate.md).

if the page says `Forbidden`, your PC's network is not allowed yet (the install allows the /24 of the server's IP, or the networks you gave with `--lan`). open `caddy/Caddyfile`, add a `remote_ip` line under `@lan_only` with your network (for example `192.168.1.0/24`), then restart caddy:

```
cd ~/rigcontrol-server
nano caddy/Caddyfile
sudo docker compose restart caddy
```

## 3. Connect the workers

on every worker run the agent install, see the [agent README](../rigcontrol_agent/README.md). for the Pi itself see below. when the workers show on the dashboard, go on.

### the Pi's own agent ( limited, no GPU telemetry )

to show the Pi itself on the dashboard, install the normal agent with `--pi` ( same agent, same service, signed messages included, only the telemetry is limited, no GPU ):

```bash
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh | sudo bash -s -- --server 127.0.0.1 --user admin --pass 'YOUR_MQTT_PASSWORD' --pi
```

to update it later: `... | sudo bash -s -- --update --pi`. keep using `--pi` on every install and update of the Pi, without it the full telemetry is installed. the certificate and signed command steps below are the same as for any worker.

## 4. Verified certificates ( recommended )

so far everything is encrypted but the workers do not check who they talk to. this gives each worker its own certificate. one time on the server, install the enrollment service:

```
mkdir -p ~/rigcontrol-server/enroll && cd ~/rigcontrol-server
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/enroll/rigcontrol_enroll.py -o enroll/rigcontrol_enroll.py
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/enroll/install-enroll.sh -o enroll/install-enroll.sh
sudo bash enroll/install-enroll.sh
sudo docker compose up -d --force-recreate caddy
```

then enroll the workers: steps 2 and 3 of the [agent README](../rigcontrol_agent/README.md#2-certificates-test-on-one-worker) (one test worker over ssh, then the rest from the dashboard).

## 5. Verified mode for the dashboard server

when the workers are enrolled, give the dashboard server its own certificate and turn verified mode on:

```
cd ~/rigcontrol-server
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-client-cert.sh | bash
sudo bash mosquitto-client-cert.sh rigcontrol-dashboard
sudo sed -i 's/^MQTT_TLS_INSECURE=.*/MQTT_TLS_INSECURE=false/; s/^#\(MQTT_CA_FILE=\)/\1/; s/^#\(MQTT_CLIENT_CERT=\)/\1/; s/^#\(MQTT_CLIENT_KEY=\)/\1/' .env
sudo docker compose up -d --force-recreate rigcontrol-ws
sudo docker logs rigcontrol-ws 2>&1 | grep -E "Mode=|TLS enabled"
```

the log should say `TLS enabled (... verify=on)`. if your `.env` has no `MQTT_CA_FILE`, `MQTT_CLIENT_CERT` or `MQTT_CLIENT_KEY` line, add them from `.env.example`.

## 6. Require certificates

when every worker shows online, make the broker refuse clients without a certificate (comment the line out again to roll back):

```
cd ~/rigcontrol-server
sudo sed -i 's/^#require_certificate true/require_certificate true/' mosquitto/config/mosquitto.conf
sudo docker compose restart mosquitto
sudo docker logs --tail 30 mosquitto
```

done. the dashboard and every worker now check each other. optional next: [signed commands](#7-signed-commands--optional-) and [broker topic rules](#8-broker-topic-rules--optional-).

## 7. Signed commands ( optional )

the next step after the certificates. the dashboard server signs everything it sends to a worker (commands, refresh, check, stats requests, settings) with a key only it holds, and the workers only act on messages that carry a valid signature, so a stolen MQTT login can no longer make a worker run a command or send it messages. update the workers first, then the server with `--update --all`, create the key with the curl command in the guide, give the workers the public key (`COMMAND_SIGN_PUBKEY` in `rigcontrol-agent.conf`), test, then turn on `COMMAND_SIGN_REQUIRE=1`. the steps are in the [signed commands guide](guides/command-signing.md).

## 8. Broker topic rules ( optional )

certificates prove a client is one of yours, they do not stop a worker from using another worker's topics. with topic rules the broker only lets a worker use its own topics (`rigcontrol/<worker name>/...`) and read the broadcasts, the dashboard server can use all of `rigcontrol/`. needs step 6 (require certificates). run on the dashboard server, not from Send Cmd, it restarts the broker:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh | sudo bash
```

other clients of the same broker (Home Assistant, zigbee2mqtt) need their certificate names added, they would lose access otherwise:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh | sudo bash -s -- --full homeassistant,zigbee2mqtt
```

check that every worker shows online and a command runs. the script keeps a backup of `mosquitto.conf` and puts it back if the broker does not start, `-s -- --off` removes the rules. the tests and details are in the [broker topic rules guide](guides/mosquitto-acl.md).

## 9. Share the data with a Windows dashboard server ( optional )

the broker can pass all worker data on to a second dashboard server, for example a Windows PC used for testing, so both show the same workers. this is a mosquitto bridge. skip it if you only run one dashboard server. on the Pi:

```
cd ~/rigcontrol-server/mosquitto/config/conf.d
cp bridge-windows.conf.example bridge-windows.conf
nano bridge-windows.conf
```

set `address` to the Windows PC's IP and port `1883` (the Windows broker needs a plain 1883 listener, see [mosquitto-no-tls-setup.md](../rigcontrol_dashboard_server_windows/mosquitto-no-tls-setup.md)) and `remote_password` to the Windows broker's `admin` password. `topic rigcontrol/# both 0` shares in both directions, so the Windows dashboard also receives the commands you send, use `out` instead of `both` to only send the data. then restart the broker and check it connected:

```
sudo docker restart mosquitto
sudo docker logs --tail 20 mosquitto
```

the log should show `Connecting bridge win-mqtt`. to turn it off, delete `bridge-windows.conf` and restart the broker.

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
    * broker topic rules ( optional ): a worker can only use its own topics, steps in the [broker topic rules guide](guides/mosquitto-acl.md)
    * signed commands steps are in the [signed commands guide](guides/command-signing.md)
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
  * update the server: [update the server from github](#update-the-server-from-github)
