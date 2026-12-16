[Get started](../../README.md#get-started)

# Dashboard server manual setup ( TLS options and optional remote access )

the main [server setup](../README.md) uses worker enrollment. this page has the manual and alternative ways.

## Guides

- [Basic TLS](#basic-tls)
- [Advanced TLS](#advanced-tls)
- [No TLS](#no-tls)
- [Remote access with DuckDNS ( optional, less secure )](#remote-access-with-duckdns--optional-less-secure-)

## Basic TLS

the dashboard server and the workers verify the broker certificate with `ca.crt`.

1. workers first: copy `ca.crt` to each worker and switch its conf to verified TLS ([agent basic TLS](../../rigcontrol_agent/manual-setup.md#basic-tls--verify-the-server-only-))

   note: if unsure, or on a first-time setup, make the worker changes from a ssh session on the worker (not from the dashboard), a wrong setting can easily lose its connection to the dashboard.

2. dashboard server: in `~/rigcontrol-server/.env` set `MQTT_TLS_INSECURE=false` and uncomment `#MQTT_CA_FILE=/mqtt-certs/ca.crt` (docker-compose.yml already mounts the certs folder at `/mqtt-certs`), then recreate the container (a plain restart does not re-read `.env`):

   ```
   cd ~/rigcontrol-server && sudo docker compose up -d --force-recreate rigcontrol-ws
   ```

3. tests and details: [basic TLS guide](mosquitto-tls-setup.md)

## Advanced TLS

client certificates (mutual TLS): the broker only accepts clients that present a certificate signed by your CA. each worker, the agent on this pi, the dashboard server and other clients of the broker (zigbee2mqtt) need their own. full steps: [advanced TLS guide](mosquitto-tls-advanced.md)

1. create a certificate for the dashboard server and one per client (helper script [mosquitto-client-cert.sh](../scripts/mosquitto-client-cert.sh), download it once in `~/rigcontrol-server` like the server certificate script):

   ```
   cd ~/rigcontrol-server
   f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-client-cert.sh" -o "$f" \
     && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/scripts/mosquitto-client-cert.sh" {print $1}')  $f" | sha256sum -c - \
     && bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
   sudo bash mosquitto-client-cert.sh rigcontrol-dashboard
   sudo bash mosquitto-client-cert.sh WORKER_NAME
   ```

2. dashboard server: add to `~/rigcontrol-server/.env` and recreate the container:

   ```
   MQTT_CLIENT_CERT=/mqtt-certs/clients/rigcontrol-dashboard.crt
   MQTT_CLIENT_KEY=/mqtt-certs/clients/rigcontrol-dashboard.key
   ```

   ```
   cd ~/rigcontrol-server && sudo docker compose up -d --force-recreate rigcontrol-ws
   ```

3. workers: [agent advanced TLS](../../rigcontrol_agent/manual-setup.md#2-certificates-test-on-one-worker). zigbee2mqtt and other clients: [ha-docker](../ha-docker/README.md)

4. when everything is connected with its certificate, uncomment `require_certificate true` in the 8883 listener of `mosquitto/config/mosquitto.conf` and restart the broker (clients without a certificate are refused, remove the line to roll back):

   ```
   cd ~/rigcontrol-server && sudo docker compose restart mosquitto
   sudo docker logs --tail 30 mosquitto
   ```

## No TLS

plain MQTT on port 1883, no certificates, only the user and password. everything is sent unencrypted, only use it on a network you trust. steps (broker listener, `.env` with `MQTT_TLS=false` and `MQTT_PORT=1883`, workers): [no TLS guide](mosquitto-no-tls-setup.md), workers: [agent no TLS](../../rigcontrol_agent/manual-setup.md#no-tls)

## Remote access with DuckDNS ( optional, less secure )

not part of the default setup, nothing for it is in `.env.example`, `docker-compose.yml` or `caddy/Caddyfile`. prefer [Tailscale](tailscale.md): this opens ports 80 and 443 to the internet, anyone can reach the login page. remote browsers are in [view-only mode](2FA.md) until they unlock with an emailed code (set `GMAIL_USERNAME`, `GMAIL_PASSWORD` and `EMAIL_RECIPIENTS` in `.env`). only the dashboard is exposed, never the broker (8883) or the api (8765).

1. duckdns: sign in at duckdns.org, create a subdomain, copy your token.

2. add to `~/rigcontrol-server/.env`:

   ```
   CADDY_DOMAIN=yoursubdomain.duckdns.org
   CADDY_TLS_EMAIL=your-email@example.com
   DUCKDNS_TOKEN=YOUR_TOKEN
   DUCKDNS_SUBDOMAINS=yoursubdomain
   ```

3. add this service to `docker-compose.yml` (under `services:`):

   ```
     duckdns:
       image: linuxserver/duckdns:latest
       container_name: duckdns
       restart: unless-stopped
       environment:
         - PUID=1000
         - PGID=1000
         - TZ=${TZ}
         - SUBDOMAINS=${DUCKDNS_SUBDOMAINS}
         - TOKEN=${DUCKDNS_TOKEN}
         - INTERVAL=300
       volumes:
         - ./duckdns:/config
       network_mode: host
   ```

4. add this block to the end of `caddy/Caddyfile`. it marks everything coming in here as remote (view-only) and uses the same login (`CADDY_AUTH_USER` / `CADDY_AUTH_HASH`) and secret as the other listeners:

   ```
   {$CADDY_DOMAIN} {
       redir /dashboard /dashboard/ 302
       handle /dashboard/* {
           basic_auth {
               {$CADDY_AUTH_USER} {$CADDY_AUTH_HASH}
           }
           reverse_proxy 127.0.0.1:8765 {
               header_up X-RigControl-Access remote
               header_up X-RigControl-Secret {$RIGCONTROL_PROXY_SECRET}
           }
           header {
               Cache-Control "no-cache, no-store, must-revalidate"
               Pragma "no-cache"
               Expires "0"
           }
       }
       handle /favicon.ico {
           reverse_proxy 127.0.0.1:8765 {
               header_up X-RigControl-Access remote
               header_up X-RigControl-Secret {$RIGCONTROL_PROXY_SECRET}
           }
       }
       handle {
           respond "Forbidden" 403
       }
       tls {$CADDY_TLS_EMAIL}
   }
   ```

5. router: forward TCP ports 80 and 443 to the dashboard ip (Let's Encrypt needs both, see [caddy/Screenshot lets-encrypt-ports.png](../caddy/Screenshot%20lets-encrypt-ports.png)). do not forward anything else.

6. start duckdns, restart caddy, then check the caddy log for the certificate:

   ```
   cd ~/rigcontrol-server && sudo docker compose up -d --force-recreate duckdns caddy
   sudo docker logs --tail 20 caddy
   sudo docker logs --tail 30 duckdns
   ```

7. test from outside your network: `https://yoursubdomain.duckdns.org/dashboard/` asks for the login, then shows the dashboard in view-only mode.
