[Get started](../README.md#get-started) | [README](README.md)

# Dashboard server step-by-step ( Raspberry Pi / Ubuntu )

the dashboard server install, connect the workers, certificates, signed commands and broker topic rules, one step after the other. the other parts ( description, full install, miner api settings, templates, notes ) are in the [README](README.md).

## Contents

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

## 1. Install the server

on the Pi. use the Pi's static IP:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --ip 10.10.0.10; rc=$?; rm -f "$f"; (exit $rc)
```

it asks for your time zone, the MQTT password and the login password (typed hidden), and whether to set up email. everything can also be given as options, put single quotes around passwords:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --ip 10.10.0.10 --pass 'YOUR_MQTT_PASSWORD' --web-pass 'YOUR_LOGIN_PASSWORD' --tz America/Toronto; rc=$?; rm -f "$f"; (exit $rc)
```

what it does, in order:

* sets the time zone and installs docker (skipped if `docker compose` already works)
* downloads the server files into `~/rigcontrol-server`
* creates the broker user `admin` with your MQTT password, this is the password the workers and the dashboard use, write it down
* creates the server certificate for your IP (valid 100 years), keep `ca.key` on the Pi
* writes the settings file `.env`: your IP, passwords, a random secret and the login password hash (the login is for the dashboard, on your local network and for remote access through Tailscale)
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
* `--themes` (with `--update` only) copy the themes folder, it is a lot of files so a plain update and `--all` do not copy it. On its own (`--update --themes`) only the theme files are copied and nothing is rebuilt or restarted
* `--jsons a.json,b.json` (with `--update`) replace those json files of `static/config` ( `coins.json`, `miners.json`, `mappings.json`, `oc_args.json`, `oc_reset.json`, `profitability.json`, `templates.json` ) on the server with the version from the repo, your own entries in them are lost, the old files are kept in `json-backups/`. Works with a plain update. In the dashboard: Update Server dialog > replace json(s) with latest
* `--caddy`, `--mos` (with `--update` only) also replace the Caddyfile / `mosquitto.conf` and recreate caddy / mosquitto, for big changes

to update later, a quick update of the web files and the server program (only `rigcontrol-ws` is restarted):

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --update; rc=$?; rm -f "$f"; (exit $rc)
```

a plain update changes only the web files (`static`) and the server program. `.env`, `docker-compose.yml`, `templates.json`, `coins.json`, `miners.json`, `mappings.json`, `rigcontrol_config.json`, the Dockerfile and the scripts are not touched.

to also pick up everything else server related, add `--all`. the new options are added to your `.env`, `docker-compose.yml`, `templates.json`, `coins.json`, `miners.json`, `mappings.json`, `profitability.json` and `rigcontrol_config.json`, everything you already set is kept (your values, your own added lines, your comments), a backup of each file is kept as `<file>.bak-<date>`, the scripts are updated and the guides are saved to the server. add `-y` to skip the questions:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --update --all; rc=$?; rm -f "$f"; (exit $rc)
```

the themes folder is a lot of files, so it is only copied with `--themes`. `--update --themes` on its own only copies the theme files, nothing is rebuilt or restarted (add it to `--update --all`, `--caddy` or `--mos` to copy the themes as part of that update). for a big change to the Caddyfile or `mosquitto.conf`, add `--caddy` and / or `--mos` (with `--update`, or `--update --all`). `--caddy` replaces `caddy/Caddyfile` with the new one (your allowed networks, the `remote_ip` lines, are kept) and recreates caddy. `--mos` replaces `mosquitto/config/mosquitto.conf` with the new one (your `require_certificate` setting is kept) and recreates mosquitto, all the workers reconnect. the old file is kept as `<file>.bak-<date>`, check it for any other changes of your own (for example an enabled `listener 1883`):

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --update --caddy --mos; rc=$?; rm -f "$f"; (exit $rc)
```

what each option updates:

* `--update` (quick update, only `rigcontrol-ws` is restarted)
  * `rigcontrol-ws/static/` the dashboard web files (html, js, css), your `config/templates.json`, `coins.json`, `miners.json`, `mappings.json` and `profitability.json` are not replaced
  * `rigcontrol-ws/rigcontrol_dashboard_server.py` the server program
* `--update --all` (everything above, and also: `rigcontrol-ws`, mosquitto and caddy are brought up, only recreated if their definition changed)
  * `.env` new options are added, your values are kept
  * `docker-compose.yml` new options are merged in, your values and own lines are kept
  * `rigcontrol-ws/static/config/templates.json` new options are added (for example the update commands), your own template edits are kept
  * `rigcontrol-ws/static/config/coins.json` the coin definitions of Settings > Coins ( sources, algos, fee ), new coins and keys are added, your own edits are kept
  * `rigcontrol-ws/static/config/miners.json` the known miner templates of Settings > Miners > Templates ( moved out of `templates.json` ), new miners and keys are added, your own edits are kept
  * `rigcontrol-ws/static/config/mappings.json` the flightsheet coin mappings of Settings > Miners > Mappings ( moved out of `templates.json` ), new entries are added, your own edits are kept
  * `rigcontrol-ws/static/config/oc_args.json` the miner overclock flags of Settings > Mappings ( which flag of each miner sets the core lock, offsets, power limit ... ), read by the worker panel OC tuning tab. It has its own volume line in `docker-compose.yml`, so the first update needs `--update --all`. New entries are added, your own edits are kept
  * `rigcontrol-ws/static/config/oc_reset.json` the GPU reset methods of the OC Reset tab ( one entry per method: label and the script that is written as `gpu_reset_poststop.sh` on the workers ). It has its own volume line in `docker-compose.yml` ( the first update needs `--update --all` ), new entries are added, your own edits are kept
  * `rigcontrol-ws/static/config/profitability.json` the sub tabs of the Profitability tab ( api address, key parameter, call limit ), new sub tabs and keys are added, your own edits are kept
  * `rigcontrol-ws/rigcontrol_config.json` new options are added, your thresholds, notification settings and quick actions are kept
  * the other `rigcontrol-ws/` files (Dockerfile, requirements.txt and so on), `scripts/`, `guides/`, `install.sh`, `manual-setup.md`, `README.md` and `.env.example`
  * files that are new in this version and missing on your server are added
* `--themes` (with `--update`, not part of a plain update or `--all` because it is a lot of files)
  * `rigcontrol-ws/themes/` the themes
* `--caddy` (with `--update`)
  * `caddy/Caddyfile` replaced by the new one, your allowed networks (`remote_ip` lines) are kept, caddy is recreated
* `--mos` (with `--update`)
  * `mosquitto/config/mosquitto.conf` replaced by the new one, your `require_certificate` setting is kept, mosquitto is recreated and the workers reconnect

**download check:** every update verifies each file it downloads against `SHA256SUMS` ( repo root, the sha256 of every file in the repo ) before anything is copied. a plain `--update` downloads only the web files ( `static/` ) and the server program, `--all`, `--themes`, `--caddy`, `--mos` and a new install download the whole repo as a zip, the files are checked the same way. a changed, missing or unlisted file is refused and nothing is copied. the one-line commands above also check the install script itself before they run it. if `SHA256SUMS` can not be downloaded nothing can be compared: a plain update falls back to the zip and says it is not checked, the other options show `not verified` and go on. right after a push GitHub can serve the old copy for a moment, run it again. `RIGCONTROL_SKIP_VERIFY=1` skips the compare.

to check what is out of date before updating, run the compare script on the server (nothing is changed, it downloads the files from GitHub to a temp folder and compares them with the installed ones, add `--diff` to see what is different, `--dir` if the server folder is not found). from the dashboard, Ctrl+click the yellow update server button to run it on the server worker. it lists each group with the option that fixes it, and the new options your `.env`, `docker-compose.yml`, `rigcontrol_config.json` and `templates.json` do not have yet:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/compare-server-files.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/scripts/compare-server-files.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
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

in a browser on your PC: `https://10.10.0.10:8081/dashboard/`. it asks for the dashboard login (user `admin`, the login password you chose). the browser warns about the certificate (it does not know your CA yet): click Advanced and continue. to remove the warning install the CA, see the [browser certificate guide](guides/browser-certificate.md).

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
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --server 127.0.0.1 --user admin --pass 'YOUR_MQTT_PASSWORD' --pi; rc=$?; rm -f "$f"; (exit $rc)
```

to update it later run the same command with `--update --pi` as the arguments ( after `bash "$f"` ). keep using `--pi` on every install and update of the Pi, without it the full telemetry is installed. the certificate and signed command steps below are the same as for any worker.

## 4. Verified certificates ( recommended )

so far everything is encrypted but the workers do not check who they talk to. this gives each worker its own certificate. one time on the server, install the enrollment service:

```
mkdir -p ~/rigcontrol-server/enroll && cd ~/rigcontrol-server
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/enroll/rigcontrol_enroll.py -o enroll/rigcontrol_enroll.py
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/enroll/install-enroll.sh -o enroll/install-enroll.sh
sudo bash enroll/install-enroll.sh
sudo docker compose up -d --force-recreate caddy
```

then enroll the workers: steps 2 and 3 of the [agent README](../rigcontrol_agent/step-by-step.md#2-certificates-test-on-one-worker) (one test worker over ssh, then the rest from the dashboard).

## 5. Verified mode for the dashboard server

when the workers are enrolled, give the dashboard server its own certificate and turn verified mode on:

```
cd ~/rigcontrol-server
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-client-cert.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/scripts/mosquitto-client-cert.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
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
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

other clients of the same broker (Home Assistant, zigbee2mqtt) need their certificate names added, they would lose access otherwise:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --full homeassistant,zigbee2mqtt; rc=$?; rm -f "$f"; (exit $rc)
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
