# Worker enrollment setup ( first time, step by step )

do this once on the dashboard server pi. afterwards adding a worker is two commands, see [enroll.md](enroll.md) for details.

## Before you start

- TLS certificates exist ( `ca.crt` and `ca.key` in `~/rigcontrol-server/mosquitto/config/certs` ), see initial setup step 5 in the [server README](../README.md) or [certs-reset.md](certs-reset.md)
- `MQTT_USER` and `MQTT_PASS` are set in `~/rigcontrol-server/.env`

## 1. download the enrollment files

```
mkdir -p ~/rigcontrol-server/enroll && cd ~/rigcontrol-server
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/enroll/rigcontrol_enroll.py -o enroll/rigcontrol_enroll.py
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/enroll/install-enroll.sh -o enroll/install-enroll.sh
```

## 2. install the service

```
cd ~/rigcontrol-server
sudo bash enroll/install-enroll.sh
```

it installs a systemd service that is off by default and never starts at boot.

## 3. let caddy proxy it

updated `caddy/Caddyfile` and `docker-compose.yml` from the repo are needed ( the `/enroll/` route on the LAN-only `:8081` listener ), then:

```
cd ~/rigcontrol-server
sudo docker compose up -d --force-recreate caddy
```

## 4. start it and get the code

```
sudo systemctl start rigcontrol-enroll
sleep 5
sudo journalctl -u rigcontrol-enroll -n 12 --no-pager
```

the log shows a one-time code and the command to run on the worker.

## 5. run it on the worker

first run the test install ( `install.sh` step 1 ) on the worker, then paste the command from the log ( `install-certs.sh`, step 2 of the [agent install](../../rigcontrol_agent/README.md#agent-install--ubuntu-server-) ).

## 6. next workers

repeat steps 4 and 5 for each one. the service stops by itself after the worker enrolls, after 10 minutes, or after 5 wrong codes. to stop it early:

```
sudo systemctl stop rigcontrol-enroll
```

## 7. turn on client certificates ( last, once all workers are enrolled )

see the last steps of the enrollment section in the [server README](../README.md) ( the dashboard server's own certificate, then `require_certificate true` ).

## Check

```
sudo systemctl status rigcontrol-enroll
curl -sk https://10.10.0.10:8081/enroll/ca | head -2
```

the `curl` only answers while the service is running.
