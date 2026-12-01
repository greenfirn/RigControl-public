[Get started](../README.md#get-started)

# Dashboard server (mosquitto broker, websocket, caddy)

optional Home Assistant setup (separate docker-compose): [ha-docker](ha-docker/README.md)

## Guides

- [Initial setup ( TLS - server cert only )](#initial-setup--tls---server-cert-only-)
- [Worker enrollment setup](#worker-enrollment-setup)
- [Fresh certificates ( start over )](#fresh-certificates--start-over-)
- [Remote access with Tailscale](#remote-access-with-tailscale)
- [Web address](#web-address)
- [Update server](#update-server)
- [Check logs](#check-logs)
- [Bridge to a windows dashboard server](#bridge-to-a-windows-dashboard-server)

## Initial setup ( TLS - server cert only )

encrypted MQTT on port 8883 with the broker's own certificate. `10.10.0.10` below is your dashboard server ip (the broker runs on the same machine), replace it everywhere. the dashboard server and the workers connect in test mode (`MQTT_TLS_INSECURE=1`): encrypted, the broker certificate is not checked, nothing is copied to the workers. verified TLS is the next section.

1. install docker and the compose plugin on the pi (skip if `docker compose version` works):

   ```
   curl -fsSL https://get.docker.com | sudo sh
   ```

2. copy the files of this folder to `~/rigcontrol-server` on the pi (run on the pc, in the folder that contains `rigcontrol_dashboard_server_pi`):

   ```
   ssh user@PI "mkdir -p ~/rigcontrol-server"
   scp -r rigcontrol_dashboard_server_pi/. user@PI:~/rigcontrol-server/
   ```

   the `ha-docker` subfolder is not needed here, it is a separate compose.

   the web page files (`static`) and the color themes (`themes`) live in the repo root, copy them into `rigcontrol-ws` (run on the pc, in the repo root). the image build needs `static` and `accessKeys.csv` (only used for the optional AWS database, the placeholder file is fine):

   ```
   scp -r static themes user@PI:~/rigcontrol-server/rigcontrol-ws/
   ssh user@PI "cd ~/rigcontrol-server/rigcontrol-ws && cp accessKeys.csv.example accessKeys.csv"
   ```

3. create `.env` from `.env.example` and set your values: `MQTT_HOST` (the dashboard ip), `MQTT_PASS` (the broker password from step 6), `CADDY_AUTH_HASH` (password hash for the web login, create it with `docker run --rm -it caddy caddy hash-password`, write every `$` of the hash as `$$` in `.env`) and `RIGCONTROL_PROXY_SECRET` (a random secret shared by Caddy and the dashboard server, create it with `openssl rand -hex 32`, without it every browser counts as remote / view-only). the TLS defaults (`MQTT_PORT=8883`, `MQTT_TLS=true`, `MQTT_TLS_INSECURE=true`) are already set.

   ```
   cd ~/rigcontrol-server && cp .env.example .env && nano .env
   ```

4. create the database files before the first run, docker mounts a missing file as a folder:

   ```
   cd ~/rigcontrol-server/rigcontrol-ws
   touch rigcontrol_config.json rigcontrol_saved_commands.db rigcontrol_flightsheets.db rigcontrol_wallets.db rigcontrol_overclocks.db rigcontrol_watchdog_profiles.db rigcontrol_status_log.db rigcontrol_cmd_history.db
   sudo chown user:user *.db
   ```

5. create the server certificate (the broker's identity, valid 100 years). download the helper script once in `~/rigcontrol-server`, then run it with the dashboard ip:

   ```
   cd ~/rigcontrol-server
   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-server-cert.sh | bash
   sudo bash mosquitto-server-cert.sh 10.10.0.10
   ```

   the certificate only covers the dashboard ip, always connect by that ip (dashboard, workers, browser). keep `ca.key` on the pi.

6. create the mosquitto password file (the broker will not start without it):

   ```
   sudo docker run --rm -it -v ~/rigcontrol-server/mosquitto/config:/mosquitto/config eclipse-mosquitto:2 mosquitto_passwd -c /mosquitto/config/passwd admin
   sudo chown 1883:1883 ~/rigcontrol-server/mosquitto/config/passwd
   sudo chmod 600 ~/rigcontrol-server/mosquitto/config/passwd
   ```

7. start the broker, the dashboard server and caddy (caddy is the only way to open the dashboard, the app itself only listens on the pi). check the broker log (expect `Opening ipv4 listen socket on port 8883`) and the dashboard log (expect `Connecting to 10.10.0.10:8883`):

   ```
   cd ~/rigcontrol-server && sudo docker compose up -d --build mosquitto rigcontrol-ws caddy
   sudo docker logs --tail 20 mosquitto
   sudo docker logs rigcontrol-ws 2>&1 | grep "Mode="
   ```

8. open the [dashboard](#web-address). the workers connect next, in test mode first, then they get their certificates by enrollment (below).

## Worker enrollment setup

each worker creates its own certificate and the server signs it with a one-time code, the private key never leaves the worker. the service is off by default, never starts at boot, and stops by itself after the worker enrolls, after 10 minutes, or after 5 wrong codes.

1. on the server, once: download the enrollment files and install the service (off by default, never starts at boot):

   ```
   mkdir -p ~/rigcontrol-server/enroll && cd ~/rigcontrol-server
   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/enroll/rigcontrol_enroll.py -o enroll/rigcontrol_enroll.py
   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/enroll/install-enroll.sh -o enroll/install-enroll.sh
   sudo bash enroll/install-enroll.sh
   sudo docker compose up -d --force-recreate caddy
   ```

2. for each worker (and the agent on this pi): first install the agent in test mode, run on the worker with your dashboard ip and MQTT user and password (single quotes around the password, add `-y` to skip the questions):

   ```
   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh | sudo bash -s -- --server 10.10.0.10 --user admin --pass 'YOUR_MQTT_PASSWORD'
   ```

   check the worker shows up on the dashboard. then on the server start the enrollment service and read the one-time code and worker command from the log:

   ```
   sudo systemctl start rigcontrol-enroll
   sleep 5
   sudo journalctl -u rigcontrol-enroll -n 12 --no-pager
   ```

3. run the command from the log on the worker (it looks like `curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install-certs.sh | sudo bash -s -- --server 10.10.0.10 --code ABCD-EFGH-JKLM --ca-sha256 FINGERPRINT`). the easiest way is the dashboard Send Cmd box, and from there `-y` must be added to the end of the command, there is no terminal to answer the questions. repeat 2 and 3 for the next worker. the service stops by itself after the worker enrolls, after 10 minutes, or after 5 wrong codes.

4. the dashboard server itself: create its certificate and turn on verified mode in `.env`:

   ```
   cd ~/rigcontrol-server
   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-client-cert.sh | bash
   sudo bash mosquitto-client-cert.sh rigcontrol-dashboard
   sudo sed -i 's/^MQTT_TLS_INSECURE=.*/MQTT_TLS_INSECURE=false/; s/^#\(MQTT_CA_FILE=\)/\1/; s/^#\(MQTT_CLIENT_CERT=\)/\1/; s/^#\(MQTT_CLIENT_KEY=\)/\1/' .env
   sudo docker compose up -d --force-recreate rigcontrol-ws
   sudo docker logs rigcontrol-ws 2>&1 | grep "Mode="
   ```

5. when every worker is enrolled and the dashboard shows them online, require client certificates (clients without a certificate are refused, comment the line out again to roll back):

   ```
   cd ~/rigcontrol-server
   sudo sed -i 's/^#require_certificate true/require_certificate true/' mosquitto/config/mosquitto.conf
   sudo docker compose restart mosquitto
   sudo docker logs --tail 30 mosquitto
   ```

## Fresh certificates ( start over )

new CA and server certificate, workers stay connected: [fresh certificates guide](guides/certs-reset.md)

after a fresh CA the windows browser also needs the new `ca.crt` as a trusted root (the dashboard on `:8081` uses the server certificate), commands are in the guide.

## Remote access with Tailscale

private remote access, free for personal use, no router ports: [Tailscale guide](guides/tailscale.md)

## Web address

- LAN: `https://10.10.0.10:8081/dashboard/` (use the dashboard ip, a hostname shows a certificate warning)
- remote, Tailscale: `https://YOUR_PI_NAME.YOUR_TAILNET.ts.net/dashboard/` (Tailscale certificate, Caddy basic auth login, no router ports, see [Tailscale guide](guides/tailscale.md))
- everything between the browser and the pi is encrypted (https / wss through Caddy, or through Tailscale for remote access). Caddy passes requests on to the dashboard app (`8765`) inside the pi (`127.0.0.1`, set by `API_BIND=127.0.0.1` in `.env`), so nothing travels unencrypted on the network. `API_PORT` must match `reverse_proxy 127.0.0.1:8765` in `caddy/Caddyfile`. keep `API_BIND=127.0.0.1`, `0.0.0.0` would also open that port on the LAN as plain http

the LAN address is encrypted either way, the browser only shows "not secure" because it does not know your CA. to remove the warning (and let the browser verify it is your server) install the broker's `ca.crt` (public) as a trusted root CA for any browser accessing the dashboard (windows commands below, chrome and edge use the windows certificate store). run in cmd on the pc (copies the file from the pi, adds it for your user only, no admin needed, then deletes the file: windows keeps its own copy in the certificate store), then restart the browser:

```
certutil -user -store Root | findstr /i "RigControl"
scp user@10.10.0.10:~/rigcontrol-server/mosquitto/config/certs/ca.crt %USERPROFILE%\ca.crt
certutil -user -addstore Root %USERPROFILE%\ca.crt
certutil -user -store Root | findstr /i "RigControl"
del %USERPROFILE%\ca.crt
```

the `findstr` line should print `RigControl MQTT CA` (imported ok). to check the file is yours before importing compare `certutil -hashfile %USERPROFILE%\ca.crt SHA256` with `openssl x509 -in ~/rigcontrol-server/mosquitto/config/certs/ca.crt -noout -fingerprint -sha256` on the pi. for all users on the pc use an administrator cmd and `certutil -addstore -f "Root"` instead of the `-user` one.

(firefox has its own store: Settings, Privacy & Security, Certificates, View Certificates, Authorities, Import)

if an older RigControl CA is already listed by the first command (after fresh certificates), delete it first or the browser keeps failing: list it with `certutil -user -store Root "RigControl MQTT CA"`, copy its `Cert Hash(sha1)` and run `certutil -user -delstore Root OLD_CERT_HASH` before the `-addstore` line, then close the browser completely and reopen the dashboard.

## Update server

the web page files are in `~/rigcontrol-server/rigcontrol-ws/static` (`index.html`, `js/app.js`, `css/app.css`, `landing.html`, `config/templates.json`) and are copied into the container image when it is built, so after saving new ones to the server rebuild the container (`themes` is mounted into the container, no rebuild needed). run on the pc, in the repo root:

```
scp static/index.html user@PI:~/rigcontrol-server/rigcontrol-ws/static/
scp static/js/app.js user@PI:~/rigcontrol-server/rigcontrol-ws/static/js/
scp static/css/app.css user@PI:~/rigcontrol-server/rigcontrol-ws/static/css/
```

(or `scp -r static user@PI:~/rigcontrol-server/rigcontrol-ws/` for all of them, the dashboard server file `rigcontrol_dashboard_server.py` goes in `~/rigcontrol-server/rigcontrol-ws/` the same way). then rebuild and restart. run docker compose from `~/rigcontrol-server`, not from `rigcontrol-ws` (inside that folder it reads the wrong `.env`):

```
cd ~/rigcontrol-server
docker stop rigcontrol-ws
docker rm rigcontrol-ws
docker compose build rigcontrol-ws
docker compose up -d rigcontrol-ws
```

follow logs:

```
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

[bridge-windows.conf](mosquitto/config/conf.d/bridge-windows.conf) - [mosquitto-bridge mode.txt](mosquitto-bridge%20mode.txt)

- forwards mqtt data to another mqtt broker on windows for development/testing a dashboard server on windows
