Separate docker-compose for the non-RigControl containers: homeassistant, nodered, zigbee2mqtt. Copy this folder to `~/ha-docker` on the Pi. The RigControl containers (mosquitto, rigcontrol-ws, caddy, duckdns) run from `~/rigcontrol-server` ([docker-compose.yml](../docker-compose.yml)).

```
cp .env.example .env
```

set the real dongle path in `docker-compose.yml` (replace `CHANGE_ME`, from `ls /dev/serial/by-id/`), then:

```
sudo docker compose up -d
```

zigbee2mqtt uses the broker in `rigcontrol-server`. In `zigbee2mqtt/data/configuration.yaml`:

```
mqtt:
  server: mqtts://10.10.0.10:8883
  user: admin
  password: YOUR_PASSWORD
  ca: /app/data/ca.crt
```

`ca.crt` = `~/rigcontrol-server/mosquitto/config/certs/ca.crt` copied to `~/ha-docker/zigbee2mqtt/data/ca.crt` (or use `reject_unauthorized: false` instead of `ca:` for test mode). zigbee2mqtt needs stop then start, not restart:

```
sudo docker stop zigbee2mqtt && sudo docker start zigbee2mqtt
```

if the broker has `require_certificate true` in `mosquitto.conf`, zigbee2mqtt also needs a client certificate, add these under `mqtt:`:

```
  cert: /app/data/zigbee2mqtt.crt
  key: /app/data/zigbee2mqtt.key
```

### new certs for zigbee2mqtt

needed after a [certs reset](../guides/certs-reset.md), the old `ca.crt` and client certificate no longer match the new CA and zigbee2mqtt logs `self-signed certificate in certificate chain` and keeps restarting. the broker log shows a `Protocol error` line each time it retries.

```
C=~/rigcontrol-server/mosquitto/config/certs
D=~/ha-docker/zigbee2mqtt/data
sudo cp $C/ca.crt $D/ca.crt
sudo openssl genrsa -out $D/zigbee2mqtt.key 2048
sudo openssl req -new -key $D/zigbee2mqtt.key -subj "/CN=zigbee2mqtt" -out /tmp/z2m.csr
sudo openssl x509 -req -in /tmp/z2m.csr -CA $C/ca.crt -CAkey $C/ca.key -CAcreateserial -out $D/zigbee2mqtt.crt -days 3650 -sha256
sudo chmod 644 $D/ca.crt $D/zigbee2mqtt.crt $D/zigbee2mqtt.key
sudo rm -f /tmp/z2m.csr
sudo docker stop zigbee2mqtt && sudo docker start zigbee2mqtt
```

check it connected, the log should show `MQTT publish` lines and no certificate error:

```
sudo docker logs --tail 10 zigbee2mqtt
```

check the broker has no more probes, this should print `0`:

```
sudo docker logs --since 2m mosquitto 2>&1 | grep -c "Protocol error"
```

home assistant and node-red need the same new `ca.crt` (and a client certificate made the same way, with a different `CN`) if they connect over tls.

### access from the internet ( Tailscale )

reach home assistant from anywhere over your tailnet, no router ports opened. needs Tailscale installed and signed in on the Pi and on your phone / laptop, and HTTPS certificates turned on for the tailnet, see [Remote access with Tailscale](../guides/tailscale.md) steps 1 to 3. home assistant runs in host network mode on port 8123, publish it on its own https port ( 443 stays for the dashboard ):

```
sudo tailscale serve --bg --https=8443 http://127.0.0.1:8123
tailscale serve status
```

open `https://<machine>.tailXXXX.ts.net:8443/` ( the name is shown by `tailscale serve status` ), only devices signed in to your tailnet can reach it and the home assistant login still applies. turn it off:

```
sudo tailscale serve --https=8443 off
```

without HTTPS, `http://<the Pi's tailscale ip>:8123/` also works over the tailnet ( `tailscale ip -4` ).

if the page shows `400: Bad Request`, home assistant refuses the proxied requests, add this to its `configuration.yaml` and restart home assistant:

```
http:
  use_x_forwarded_for: true
  trusted_proxies:
    - 127.0.0.1
    - ::1
```

do not use `tailscale funnel` for this, funnel publishes it on the public internet.
