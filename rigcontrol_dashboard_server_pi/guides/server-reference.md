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

one command downloads the new files, keeps your settings (`.env`, new settings are added), Caddyfile, certificates, passwords and databases, then rebuilds and restarts the containers. on the Pi:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh | sudo bash -s -- --update
```

### Update by hand

the web page files are copied into the container image when it is built, so after downloading new ones rebuild the container (`themes` is mounted into the container, no rebuild needed). on the Pi:

```
cd ~/rigcontrol-server/rigcontrol-ws
mkdir -p static/js static/css static/config
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/static/index.html -o static/index.html
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/static/landing.html -o static/landing.html
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/static/favicon.ico -o static/favicon.ico
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/static/js/app.js -o static/js/app.js
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/static/css/app.css -o static/css/app.css
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/static/config/templates.json -o static/config/templates.json
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/rigcontrol-ws/rigcontrol_dashboard_server.py -o rigcontrol_dashboard_server.py
```

the last line is the dashboard server program itself, skip it if only the web page changed. then rebuild and restart. run docker compose from `~/rigcontrol-server`, not from `rigcontrol-ws` (inside that folder it reads the wrong `.env`):

```
cd ~/rigcontrol-server
docker stop rigcontrol-ws
docker rm rigcontrol-ws
docker compose build rigcontrol-ws
docker compose up -d rigcontrol-ws
docker logs -f rigcontrol-ws
```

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

the steps are in the [server README](../README.md#7-share-the-data-with-a-windows-dashboard-server--optional-).

[bridge-windows.conf.example](../mosquitto/config/conf.d/bridge-windows.conf.example) - [mosquitto-bridge mode.txt](../mosquitto-bridge%20mode.txt)

- forwards mqtt data to another mqtt broker on windows for development/testing a dashboard server on windows
