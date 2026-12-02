# Fresh certificates ( start over, workers stay connected )

creates a new CA and a new broker (server) certificate, valid 100 years, and sets the workers up again. workers in test mode (`MQTT_TLS_INSECURE=1`, encrypted, certificate not checked) do not look at the server certificate, so they stay connected while it is replaced. workers that verify the server or use client certificates would stop, so they go back to test mode first and are enrolled again afterwards.

## 1. put everything in test mode

1. broker: comment out `require_certificate true` in `mosquitto/config/mosquitto.conf` and restart (workers with certificates keep connecting, the broker just stops requiring them):

   ```
   cd ~/rigcontrol-server
   sudo sed -i 's/^require_certificate true/#require_certificate true/' mosquitto/config/mosquitto.conf
   sudo docker compose restart mosquitto
   ```

2. every worker, including the agent on the dashboard pi itself. the agent restarts, it is back in a few seconds:

   ```
   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/certs-unverified.sh | sudo bash -s -- -y
   ```

   it sets `MQTT_TLS_INSECURE=1`, comments out `MQTT_CA_FILE`, `MQTT_CLIENT_CERT`, `MQTT_CLIENT_KEY` in `/etc/rigcontrol/rigcontrol-agent.conf` (a backup is kept) and keeps user and password. workers that were never given certificates are already in test mode, skip them.

3. the dashboard server itself: skip the certificate check and comment out its certificate lines in `.env`, then recreate it:

   ```
   cd ~/rigcontrol-server
   sudo sed -i 's/^MQTT_TLS_INSECURE=.*/MQTT_TLS_INSECURE=true/; s/^MQTT_CA_FILE=/#MQTT_CA_FILE=/; s/^MQTT_CLIENT_CERT=/#MQTT_CLIENT_CERT=/; s/^MQTT_CLIENT_KEY=/#MQTT_CLIENT_KEY=/' .env
   sudo docker compose up -d --force-recreate rigcontrol-ws
   ```

   other clients that use certificates (for example zigbee2mqtt) need the same, set them to skip verification for now.

4. open the dashboard and check that every worker shows as online before going on.

## 2. create the fresh certificates

replace `10.10.0.10` with your dashboard ip (add more addresses or hostnames after it if clients use them):

```
cd ~/rigcontrol-server
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-certs-reset.sh | sudo tee mosquitto-certs-reset.sh >/dev/null
sudo bash mosquitto-certs-reset.sh 10.10.0.10
```

it asks first, moves the old files to `mosquitto/config/certs.backup-<date>` (old CA, server certificate and `clients/`), creates the new CA and server certificate, checks them, and restarts `mosquitto`, `caddy` and `rigcontrol-ws`. add `--no-restart` to restart yourself, `-y` to skip the question. it prints the new CA fingerprint.

check, workers in test mode stay online and the broker uses the new certificate:

```
openssl s_client -connect 10.10.0.10:8883 -CAfile ~/rigcontrol-server/mosquitto/config/certs/ca.crt -verify_ip 10.10.0.10 </dev/null | grep "Verify return code"
```

expect `Verify return code: 0 (ok)`. the old CA key is in the backup folder: delete the folder when you no longer need it (`sudo rm -r ~/rigcontrol-server/mosquitto/config/certs.backup-*`).

### windows pc browser: replace the old CA

the dashboard on `https://10.10.0.10:8081/` uses the server certificate too, so after a fresh CA every windows pc that trusted the old CA shows a certificate error until the old CA is removed and the new one installed. on each pc:

1. open cmd as administrator (Start, type cmd, right click, Run as administrator).

2. find the old CA. it can be in the machine store, your user store, or both (a store without it prints "not found", that is fine). the old one is the one that does not expire in 2126:

```
certutil -store Root "RigControl MQTT CA" | findstr /i "Hash NotAfter"
certutil -user -store Root "RigControl MQTT CA" | findstr /i "Hash NotAfter"
```

3. delete each old one by its `Cert Hash(sha1)` (use `-user` for one found by the second command):

```
certutil -delstore Root OLD_CERT_HASH
certutil -user -delstore Root OLD_CERT_HASH
```

4. download the new CA. run this line on its own, it asks for the password and swallows any lines pasted after it:

```
scp user@10.10.0.10:~/rigcontrol-server/mosquitto/config/certs/ca.crt %USERPROFILE%\ca.crt
```

5. install it and check (the check must print `2126`, `curl` prints nothing when trusted):

```
certutil -addstore -f Root %USERPROFILE%\ca.crt
del %USERPROFILE%\ca.crt
certutil -store Root "RigControl MQTT CA" | findstr /i "NotAfter"
curl.exe -sS --ssl-no-revoke -o NUL https://10.10.0.10:8081/
```

6. close the browser completely (all windows) and open the dashboard again. if it still shows an error, clear the SSL state (Windows Internet Options, Content, Clear SSL state). if the address bar says you turned off security warnings for the site, click Turn on warnings. Firefox has its own store: Settings, Privacy & Security, Certificates, View Certificates, Authorities, delete the old RigControl CA and import the new `ca.crt`.

new CAs made by the reset script carry the date in their name (`RigControl MQTT CA 2026-12-01`), so old and new are easy to tell apart.

## 3. verify the workers again ( optional )

on the pi start the [enrollment service](enroll.md) and run step 2 on each worker ([agent install](../../rigcontrol_agent/README.md#agent-install--ubuntu-server-)). each worker then verifies the server and presents its own certificate. when all are done:

- dashboard server: create its client certificate pair (`sudo bash mosquitto-client-cert.sh rigcontrol-dashboard`), then turn verification and the certificate lines back on in `.env` and recreate it:

  ```
  cd ~/rigcontrol-server
  sudo sed -i 's/^MQTT_TLS_INSECURE=.*/MQTT_TLS_INSECURE=false/; s/^#MQTT_CA_FILE=/MQTT_CA_FILE=/; s/^#MQTT_CLIENT_CERT=/MQTT_CLIENT_CERT=/; s/^#MQTT_CLIENT_KEY=/MQTT_CLIENT_KEY=/' .env
  sudo docker compose up -d --force-recreate rigcontrol-ws
  ```

- broker: require certificates again and restart:

  ```
  cd ~/rigcontrol-server
  sudo sed -i 's/^#require_certificate true/require_certificate true/' mosquitto/config/mosquitto.conf
  sudo docker compose restart mosquitto
  ```

## Go back to the old certificates

```
cd ~/rigcontrol-server/mosquitto/config
sudo mv certs certs.new
sudo mv certs.backup-<date> certs
cd ~/rigcontrol-server && sudo docker compose restart mosquitto caddy rigcontrol-ws
```

workers enrolled under the new CA need `certs-unverified.sh` (step 1) and then enrolling again.

## Workers that already lost the connection

a worker that verifies the old CA and stopped connecting is fixed with the same command, run it on that worker (ssh): `certs-unverified.sh` puts it in test mode and it connects again, then enroll it.
