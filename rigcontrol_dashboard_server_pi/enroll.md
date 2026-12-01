# Worker enrollment ( one-time code, advanced TLS )

a worker creates its own private key and the server signs it with the broker CA, no copying of key files. the private key never leaves the worker. the same one-time code also hands the worker the broker login (`MQTT_USER` / `MQTT_PASS` / `MQTT_PORT` from the server `.env`), so the worker install command needs no user or password. only for client certificates (advanced TLS, [mosquitto-tls-advanced.md](mosquitto-tls-advanced.md)), basic TLS only needs the public `ca.crt`.

first time? follow the [step-by-step setup](enroll-setup.md).

the enrollment service runs only while you add workers: it is off by default, never starts at boot, and stops by itself after the worker enrolls, after 10 minutes, or after 5 wrong codes.

## Setup ( once )

1. set `MQTT_USER` and `MQTT_PASS` in `~/rigcontrol-server/.env` (the service refuses to start without them, they are only read, never logged).

2. the CA must already exist ([mosquitto-tls-setup.md](mosquitto-tls-setup.md) step 1). certificates the service issues are valid for 100 years, but never longer than the CA itself: a CA made with the older `-days 3650` expires after 10 years and so do the worker certificates, new CAs now use `-days 36500`.

3. copy the folder `enroll` to `~/rigcontrol-server/enroll` and install the service (from the parent folder of mosquitto):

   ```
   cd ~/rigcontrol-server
   sudo bash enroll/install-enroll.sh
   ```

4. restart caddy so it proxies `/enroll/` (LAN only, same subnets as the dashboard):

   ```
   sudo docker compose restart caddy
   ```

## Add a worker

```
sudo systemctl start rigcontrol-enroll
sleep 5
sudo journalctl -u rigcontrol-enroll -n 12 --no-pager
```

the log shows a one-time code and the command to run on the worker (`install-certs.sh`, step 2 of the [agent install](../rigcontrol_agent/README.md#agent-install--ubuntu-server-), after the test install `install.sh` works). the easiest way is to paste it in the dashboard Send Cmd box, from there `-y` must be added to the end of the command (no terminal to answer the questions). start it again for the next worker (or run it for several: `ENROLL_COUNT=3`, set with `sudo systemctl edit rigcontrol-enroll`). to stop early:

```
sudo systemctl stop rigcontrol-enroll
```

## What it does

- `GET /enroll/ca` returns the public CA certificate. the worker checks its sha256 fingerprint (printed in the log) before trusting it.
- `POST /enroll/sign` takes `{"code", "name", "csr"}`. the server checks the code (single use, constant-time compare), validates the request (signature, RSA 2048+ or EC), takes the worker name for the certificate (`CN`) from `name` (letters, digits, `. _ -`, not `rigcontrol-dashboard` / `zigbee2mqtt`) and signs with the CA: client authentication only, not a CA.
- the response also carries `mqtt_user`, `mqtt_pass` and `mqtt_port`. they only travel over the LAN-only TLS connection, which the worker verifies against the CA whose fingerprint it checked first.
- the signed certificate is returned and also kept in `mosquitto/config/certs/clients/<name>.crt`.
- the service listens on `127.0.0.1:8766` only, the only way in is Caddy's LAN-only `:8081` listener. `ca.key` is read by the service as root on the pi and never goes into a container.

## Check

```
sudo systemctl status rigcontrol-enroll
sudo journalctl -u rigcontrol-enroll -n 30 --no-pager
curl -sk https://10.10.0.10:8081/enroll/ca | head -2        # only answers while the service is running
```

## Revoking a worker

certificates are long lived, so remove a worker's access by changing its MQTT password (`mosquitto_passwd`) or add a certificate revocation list to mosquitto, deleting the file in `clients/` does not revoke it.
