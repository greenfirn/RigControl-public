[Get started](../README.md#get-started)

# Manual setup ( dashboard server, Raspberry Pi / Ubuntu )

the same setup as the [install script](step-by-step.md#1-install-the-server), done by hand step by step. steps 1 to 7 are what the script does for you, steps 8 to 12 are the same as in the [README](step-by-step.md#2-open-the-dashboard). the dashboard server runs three docker containers: the MQTT broker (mosquitto), the dashboard itself (rigcontrol-ws) and a web server with a login (caddy). follow the steps in order, copy and paste each block.

what you need: a Pi or Ubuntu machine with a fixed IP address (this guide uses `10.10.0.10`, replace it everywhere with yours). every step runs on the Pi, a PC on the same network is only used to open the dashboard in a browser. `user` is your login on the Pi.

## Contents

* [web address, browser certificate, update the server, check logs, bridge](guides/server-reference.md)
* [fresh certificates ( start over )](guides/certs-reset.md)
* [browser certificate ( install the CA, remove the old one )](guides/browser-certificate.md)
* [remote access with Tailscale](guides/tailscale.md)
* [Home Assistant](ha-docker/README.md)

## 1. Set the time zone and install docker

on the Pi. set your time zone first so the logs and alerts show your local time (`America/Toronto` is an example, find yours with `timedatectl list-timezones`):

```
sudo timedatectl set-timezone America/Toronto
timedatectl
```

then install docker (skip if `docker compose version` already works):

```
curl -fsSL https://get.docker.com | sudo sh
```

## 2. Download the files

on the Pi. this downloads the repo and copies the server files, the web page files and the color themes into `~/rigcontrol-server`:

```
sudo apt install -y unzip
curl -fsSL https://github.com/greenfirn/RigControl-public/archive/refs/heads/main.zip -o /tmp/rc.zip
unzip -q -o /tmp/rc.zip -d /tmp/rc
mkdir -p ~/rigcontrol-server
cp -r /tmp/rc/RigControl-public-main/rigcontrol_dashboard_server_pi/. ~/rigcontrol-server/
cp -r /tmp/rc/RigControl-public-main/static /tmp/rc/RigControl-public-main/themes ~/rigcontrol-server/rigcontrol-ws/
cp ~/rigcontrol-server/rigcontrol-ws/accessKeys.csv.example ~/rigcontrol-server/rigcontrol-ws/accessKeys.csv
rm -rf /tmp/rc /tmp/rc.zip
```

## 3. Create the broker password

on the Pi. it asks for a new password: this is the MQTT password the workers and the dashboard use, write it down:

```
cd ~/rigcontrol-server
sudo docker run --rm -it -v ~/rigcontrol-server/mosquitto/config:/mosquitto/config eclipse-mosquitto:2 mosquitto_passwd -c /mosquitto/config/passwd admin
sudo chown 1883:1883 mosquitto/config/passwd
sudo chmod 600 mosquitto/config/passwd
```

## 4. Create the server certificate

first set a static IP for the server (in your router, reserve an address for the Pi, or set it on the Pi itself). the certificate is tied to this IP, so if the IP changes later the workers and the dashboard stop trusting the server and you have to make new certificates.

this makes the broker's identity (valid 100 years). use your Pi's static IP:

```
cd ~/rigcontrol-server
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-server-cert.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/scripts/mosquitto-server-cert.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
sudo bash mosquitto-server-cert.sh 10.10.0.10
```

always use this IP to connect (workers, dashboard, browser). keep `ca.key` on the Pi.

## 5. Settings

all settings live in one file called `.env`. you copy a template, make two values the file needs, then type your values into it.

### A. copy the template

```
cd ~/rigcontrol-server
cp .env.example .env
```

### B. make the two values

the file needs a password hash and a random secret. run these two commands and copy each value into your notes for later, you paste both into the file in the next part:

```
docker run --rm -it caddy caddy hash-password
```

it asks for a password twice, then prints a long line starting with `$2a$`. that line is the hash of the password. it is the login for the dashboard, on the local network and for remote access through Tailscale. it still has to be set, the server will not start with the placeholder.

```
openssl rand -hex 32
```

this prints a long random text. it is a secret shared by the web server and the dashboard so they trust each other, you never type it anywhere else.

### C. fill in the file

```
nano .env
```

update these four values in `.env` (save in nano with ctrl+o, enter, then exit with ctrl+x):

* `MQTT_HOST` = the Pi's IP
* `MQTT_PASS` = the broker password from step 3
* `CADDY_AUTH_HASH` = the hash from B, but write every `$` in it as `$$` (for example `$2a$14$abc` becomes `$$2a$$14$$abc`)
* `RIGCONTROL_PROXY_SECRET` = the random secret from B

for email notifications and the emailed unlock code (2FA for remote view-only mode), also set your Gmail details in the same file. skip them if you do not need email:

* `GMAIL_USERNAME` = your Gmail address that sends the emails
* `GMAIL_PASSWORD` = a Gmail App Password, not your normal password. create one at `https://myaccount.google.com/apppasswords` (needs 2-step verification turned on in your Google account)
* `EMAIL_RECIPIENTS` = the address(es) that receive the notifications and unlock codes
* `SMTP_SERVER=smtp.gmail.com` and `SMTP_PORT=587` ( standard universal settings, already in `.env`, keep them )
* `VIEW_ONLY_MODE=true` (the default): browsers coming from outside the local network (Tailscale) are view-only until unlocked with the emailed code. the local network is never view-only. set `false` only on a fully private network

## 6. Create the database files

docker turns a missing file into a folder, so create them first:

```
cd ~/rigcontrol-server/rigcontrol-ws
touch rigcontrol_config.json rigcontrol_saved_commands.db rigcontrol_flightsheets.db rigcontrol_wallets.db rigcontrol_overclocks.db rigcontrol_watchdog_profiles.db rigcontrol_status_log.db rigcontrol_cmd_history.db
sudo chown user:user *.db
```

## 7. Start the server

```
cd ~/rigcontrol-server
sudo docker compose up -d --build mosquitto rigcontrol-ws caddy
sudo docker logs --tail 20 mosquitto
sudo docker logs rigcontrol-ws 2>&1 | grep "Mode="
```

the first log should show `Opening ipv4 listen socket on port 8883`, the second `Connecting to 10.10.0.10:8883`.

## 8. Open the dashboard

in a browser on your PC: `https://10.10.0.10:8081/dashboard/`. it asks for the dashboard login (`CADDY_AUTH_USER` from `.env`, default `admin`, and your login password). the browser warns about the certificate (it does not know your CA yet): click Advanced and continue. to remove the warning install the CA, see the [browser certificate guide](guides/browser-certificate.md).

if the page says `Forbidden`, your PC's network is not allowed yet: open `caddy/Caddyfile`, change the `remote_ip` lines under `@lan_only` to your network (for example `192.168.1.0/24`), then restart caddy:

```
cd ~/rigcontrol-server
nano caddy/Caddyfile
sudo docker compose restart caddy
```

## 9. Connect the workers

on every worker (and on the Pi's own agent) run the agent install, see the [agent README](../rigcontrol_agent/README.md). when the workers show on the dashboard, go on.

## 10. Verified certificates ( recommended )

so far everything is encrypted but the workers do not check who they talk to. this gives each worker its own certificate. one time on the server, install the enrollment service:

```
mkdir -p ~/rigcontrol-server/enroll && cd ~/rigcontrol-server
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/enroll/rigcontrol_enroll.py -o enroll/rigcontrol_enroll.py
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/enroll/install-enroll.sh -o enroll/install-enroll.sh
sudo bash enroll/install-enroll.sh
sudo docker compose up -d --force-recreate caddy
```

then enroll the workers: steps 2 and 3 of the [agent README](../rigcontrol_agent/step-by-step.md#2-certificates-test-on-one-worker) (one test worker over ssh, then the rest from the dashboard).

## 11. Verified mode for the dashboard server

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

## 12. Require certificates

when every worker shows online, make the broker refuse clients without a certificate (comment the line out again to roll back):

```
cd ~/rigcontrol-server
sudo sed -i 's/^#require_certificate true/require_certificate true/' mosquitto/config/mosquitto.conf
sudo docker compose restart mosquitto
sudo docker logs --tail 30 mosquitto
```

done. the dashboard and every worker now check each other.

## 13. Share the data with a Windows dashboard server ( optional )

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
