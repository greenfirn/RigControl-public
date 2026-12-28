[Server README](../README.md)

# Dashboard server reference

more details for the [server setup](../README.md): web address and browser certificate, updating, logs, bridge to a windows server.

## Web address

- LAN: `https://10.10.0.10:8081/dashboard/` (use the dashboard ip, a hostname shows a certificate warning)
- remote, Tailscale: `https://YOUR_PI_NAME.YOUR_TAILNET.ts.net/dashboard/` (Tailscale certificate, Caddy basic auth login, no router ports, see [Tailscale guide](tailscale.md))
- everything between the browser and the pi is encrypted (https / wss through Caddy, or through Tailscale for remote access). Caddy passes requests on to the dashboard app (`8765`) inside the pi (`127.0.0.1`, set by `API_BIND=127.0.0.1` in `.env`), so nothing travels unencrypted on the network. `API_PORT` must match `reverse_proxy 127.0.0.1:8765` in `caddy/Caddyfile`. keep `API_BIND=127.0.0.1`, `0.0.0.0` would also open that port on the LAN as plain http

the LAN address is encrypted either way, the browser only shows "not secure" because it does not know your CA. install it and remove an old one: [browser certificate guide](browser-certificate.md). to remove the warning (and let the browser verify it is your server) install the broker's `ca.crt` (public) as a trusted root CA for any browser accessing the dashboard (windows commands below, chrome and edge use the windows certificate store). run in cmd on the pc (copies the file from the pi, adds it for your user only, no admin needed, then deletes the file: windows keeps its own copy in the certificate store), then restart the browser:

```
certutil -user -store Root | findstr /i "RigControl"
scp user@10.10.0.10:~/rigcontrol-server/mosquitto/config/certs/ca.crt %USERPROFILE%\ca.crt
certutil -user -addstore Root %USERPROFILE%\ca.crt
certutil -user -store Root | findstr /i "RigControl"
del %USERPROFILE%\ca.crt
```

the `findstr` line should print `RigControl MQTT CA` (imported ok). to check the file is yours before importing compare `certutil -hashfile %USERPROFILE%\ca.crt SHA256` with `openssl x509 -in ~/rigcontrol-server/mosquitto/config/certs/ca.crt -noout -fingerprint -sha256` on the pi. for all users on the pc use an administrator cmd and `certutil -addstore -f "Root"` instead of the `-user` one.

(firefox has its own store: Settings, Privacy & Security, Certificates, View Certificates, Authorities, Import)

run the `scp` line on its own (it asks for the password and swallows any lines pasted after it). if an older RigControl CA is already listed by the first command (after fresh certificates), delete it first or the browser keeps failing: list it with `certutil -user -store Root "RigControl MQTT CA"`, copy its `Cert Hash(sha1)` and run `certutil -user -delstore Root OLD_CERT_HASH` before the `-addstore` line, then close the browser completely and reopen the dashboard.

## Update server

one command downloads the new files and does a quick update of the web files and the server program, then rebuilds and restarts only the `rigcontrol-ws` container. on the Pi:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --update; rc=$?; rm -f "$f"; (exit $rc)
```

a plain update changes only the web files (`static`) and the server program. `.env`, `docker-compose.yml`, `templates.json`, `coins.json`, `miners.json`, `mappings.json`, `rigcontrol_config.json`, the Dockerfile and the scripts are not touched.

**download check:** every update verifies each file it downloads against `SHA256SUMS` ( repo root, the sha256 of every file in the repo ) before anything is copied. a plain `--update` downloads only the web files ( `static/` ) and the server program, `--all`, `--themes`, `--caddy`, `--mos` and a new install download the whole repo as a zip, the files are checked the same way. a changed, missing or unlisted file is refused and nothing is copied. the one-line commands above also check the install script itself before they run it. if `SHA256SUMS` can not be downloaded nothing can be compared: a plain update falls back to the zip and says it is not checked, the other options show `not verified` and go on. right after a push GitHub can serve the old copy for a moment, run it again. `RIGCONTROL_SKIP_VERIFY=1` skips the compare.

add `--all` to also pick up everything else server related: the new options are added to your `.env`, `docker-compose.yml`, `templates.json`, `coins.json`, `miners.json`, `mappings.json`, `profitability.json` and `rigcontrol_config.json`, everything you already set is kept (values, your own added lines, comments), each file gets a backup `<file>.bak-<date>`, the scripts are updated and the guides are saved to the server:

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

certificates, passwords and databases are never changed by an update. what each option updates:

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
  * `rigcontrol-ws/static/config/profitability.json` the sub tabs of the Profitability tab ( api address, key parameter, call limit ), new sub tabs and keys are added, your own edits are kept
  * `rigcontrol-ws/rigcontrol_config.json` new options are added, your thresholds, notification settings and quick actions are kept
  * the other `rigcontrol-ws/` files (Dockerfile, requirements.txt and so on), `scripts/`, `guides/`, `install.sh`, `manual-setup.md`, `README.md` and `.env.example`
  * files that are new in this version and missing on your server are added
* `--themes` (with `--update`, not part of a plain update or `--all` because it is a lot of files)
  * `rigcontrol-ws/themes/` the themes
* `--jsons <list>` (with `--update`, comma separated: `coins.json`, `miners.json`, `mappings.json`, `profitability.json`, `templates.json`)
  * `rigcontrol-ws/static/config/<file>` replaced by the repo version, your own entries are lost, the old file is kept in `json-backups/`
* `--caddy` (with `--update`)
  * `caddy/Caddyfile` replaced by the new one, your allowed networks (`remote_ip` lines) are kept, caddy is recreated
* `--mos` (with `--update`)
  * `mosquitto/config/mosquitto.conf` replaced by the new one, your `require_certificate` setting is kept, mosquitto is recreated and the workers reconnect

to check what is out of date before updating, run the compare script on the server (nothing is changed, it downloads the files from GitHub to a temp folder and compares them with the installed ones, add `--diff` to see what is different, `--dir` if the server folder is not found). from the dashboard, Ctrl+click the yellow update server button to run it on the server worker. it lists each group with the option that fixes it, and the new options your `.env`, `docker-compose.yml`, `rigcontrol_config.json` and `templates.json` do not have yet:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/compare-server-files.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/scripts/compare-server-files.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

backups are kept as `<file>.bak-<date>` for the merged and replaced files. never touched by any option: certificates, the broker password file, `accessKeys.csv`, the databases and `.env` values you set.

`--all`, `--themes`, `--caddy` and `--mos` only work with `--update`, add `-y` to skip the questions.

### Update by hand

the web page files are copied into the container image when it is built, so after downloading new ones rebuild the container (`themes` is mounted into the container, no rebuild needed). on the Pi:

```
cd ~/rigcontrol-server/rigcontrol-ws
mkdir -p static/js static/css static/config
B=https://raw.githubusercontent.com/greenfirn/RigControl-public/main
for f in index.html landing.html favicon.ico js/app.js css/app.css config/templates.json; do curl -fsSL "$B/static/$f" -o "static/$f"; done
curl -fsSL "$B/rigcontrol_dashboard_server_pi/rigcontrol-ws/rigcontrol_dashboard_server.py" -o rigcontrol_dashboard_server.py
```

the last line is the dashboard server program itself, skip it if only the web page changed. then rebuild and restart. run docker compose from `~/rigcontrol-server`, not from `rigcontrol-ws` (inside that folder it reads the wrong `.env`):

```
cd ~/rigcontrol-server
docker stop rigcontrol-ws
docker rm rigcontrol-ws
docker compose build rigcontrol-ws
docker compose up -d rigcontrol-ws
sleep 5
docker logs --tail 30 rigcontrol-ws
```

the dashboard's quick action **B** ("update server from github") does all of this in one go when sent to the Pi with send cmd. it runs as root, so it looks for the `rigcontrol-server` folder under `/home` and `/root`. the dashboard restarts while it runs, so the response may not come back, check with `docker logs --tail 30 rigcontrol-ws` on the Pi. an existing install keeps its saved quick actions, paste the commands into B yourself.

## Check logs

each container logs separately. `--tail 30` shows the last 30 lines, add `-f` to follow live (ctrl+c to stop). run from any folder:

```
sudo docker ps --format '{{.Names}}  {{.Status}}'
sudo docker logs --tail 30 mosquitto
sudo docker logs --tail 30 rigcontrol-ws
sudo docker logs --tail 30 caddy
```

- `mosquitto` (broker): expect `Opening ipv4 listen socket on port 8883` and `New client connected ... u'admin'` lines as workers connect. `Unable to open pwfile` = missing or unreadable `passwd`, `Unable to load server key file` = certificate file owner/permissions (`sudo chown 1883:1883` the certs), `peer did not return a certificate` = a client without a client certificate while `require_certificate true` is on, `certificate verify failed` / `Protocol error` = TLS mismatch (client set to 1883 or no TLS).
- `rigcontrol-ws` (dashboard server): `docker logs rigcontrol-ws 2>&1 | grep "Mode="` shows where it connects, expect `Connecting to 10.10.0.10:8883` and `TLS enabled`. `Connection refused` = the broker is down or the wrong host/port in `.env` (run `docker compose` from `~/rigcontrol-server`, then `--force-recreate rigcontrol-ws`).
- `caddy`: certificate and proxy errors. `502` in the browser = the dashboard server is not running.

the agent on a worker logs through its service: `sudo journalctl -u rigcontrol-agent.service -n 30 --no-pager`

## Bridge to a windows dashboard server

the steps are in the [server README](../step-by-step.md#9-share-the-data-with-a-windows-dashboard-server--optional-).

[bridge-windows.conf.example](../mosquitto/config/conf.d/bridge-windows.conf.example) - [mosquitto-bridge mode.txt](../mosquitto-bridge%20mode.txt)

- forwards mqtt data to another mqtt broker on windows for development/testing a dashboard server on windows
