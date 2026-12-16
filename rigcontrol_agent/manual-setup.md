[Get started](../README.md#get-started)

# Manual setup ( ubuntu worker )

the same setup as the [agent install](README.md), done by hand step by step instead of with the install script. the [dashboard server](../rigcontrol_dashboard_server_pi/README.md) must be running first. follow the steps in order on each worker, copy and paste each block. `10.10.0.10` is your dashboard server's IP, replace it with yours. windows workers: see the windows section of the [agent install](README.md#windows-worker---certificates).

## Contents

* [basic TLS ( verify the server only )](#basic-tls--verify-the-server-only-)
* [no TLS ( plain MQTT )](#no-tls--plain-mqtt-)

## 1. Install the agent

on the worker.

1. install python:

   ```
   sudo apt update; sudo apt install -y python3 python3-venv ca-certificates curl
   ```

2. download the agent files into a folder:

   ```
   mkdir -p ~/rigcontrol-agent && cd ~/rigcontrol-agent
   BASE=https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/ubuntu
   for f in rigcontrol-agent-local.sh rigcontrol_cmd.sh rigcontrol_telemetry.sh rigcontrol_agent.sh rigcontrol_agent-service.sh; do
       curl -fsSLO "$BASE/$f" || echo "download failed: $f"
   done
   ls
   ```

3. open `rigcontrol-agent-local.sh` and set your server details: `BROKER_HOST` (the dashboard server IP), `BROKER_USER` (`admin`) and `BROKER_PASS` (the MQTT password you set in the server install). custom service names can be set here too, for example `AUX_SERVICE_NAME=keryxd.service`.

   ```
   nano rigcontrol-agent-local.sh
   ```

   `EXCLUDE_FROM_TOTALS = True` in `rigcontrol_telemetry.sh` keeps the dashboard server itself out of the status totals, set it before running that file.

4. run the files in this order. each one writes its part, the last one starts the agent:

   ```
   bash rigcontrol-agent-local.sh
   bash rigcontrol_cmd.sh
   bash rigcontrol_telemetry.sh
   bash rigcontrol_agent.sh
   bash rigcontrol_agent-service.sh
   ```

after a minute the worker shows on the dashboard. this connection is encrypted but the worker does not check the server yet, steps 2 to 4 add that.

to update later, download the files again (step 2), copy your values into `rigcontrol-agent-local.sh` (step 3) and run them again (step 4), the new `rigcontrol-agent-local.sh` replaces `/etc/rigcontrol/rigcontrol-agent.conf`. the [install script](step-by-step.md#1-install-the-agent) keeps your settings for you.

## 2. Certificates: test on one worker

each worker makes its own key and the server signs it with a one-time code. this needs the enrollment service from the server setup (server README step 4). try it on one worker first, over ssh.

on the dashboard server, start the service and read the code and the CA fingerprint from the log:

```
sudo systemctl start rigcontrol-enroll
sleep 5
sudo journalctl -u rigcontrol-enroll -n 12 --no-pager
```

on the worker, set your values from the log (the code works once, for 10 minutes), download the server's CA and check its fingerprint. it must print `CA fingerprint ok`, if not, stop:

```
SERVER=10.10.0.10
CODE=ABCD-EFGH-JKLM
SHA=CA_FINGERPRINT
NAME=$(hostname)
W=$(mktemp -d)

curl -fsSk -o $W/ca.crt https://$SERVER:8081/enroll/ca
GOT=$(openssl x509 -in $W/ca.crt -noout -fingerprint -sha256 | cut -d= -f2 | tr -d ':' | tr 'A-F' 'a-f')
[ "$GOT" = "${SHA,,}" ] && echo "CA fingerprint ok" || echo "CA fingerprint DOES NOT MATCH, stop here"
```

make the worker's private key and ask the server to sign it. it must print `server answered 200`:

```
openssl genrsa -out $W/client.key 2048
openssl req -new -key $W/client.key -subj "/CN=$NAME" -out $W/client.csr

CODE="$CODE" NAME="$NAME" CSR=$W/client.csr python3 -c 'import json,os;print(json.dumps({"code":os.environ["CODE"],"name":os.environ["NAME"],"csr":open(os.environ["CSR"]).read()}))' \
  | curl -sS --cacert $W/ca.crt -X POST --data-binary @- -o $W/resp.json -w 'server answered %{http_code}\n' https://$SERVER:8081/enroll/sign
```

install the files and update the settings (a backup of the old settings is kept):

```
sudo cp -p /etc/rigcontrol/rigcontrol-agent.conf /etc/rigcontrol/rigcontrol-agent.conf.bak-$(date +%Y%m%d-%H%M%S)
sudo install -m 644 $W/ca.crt /etc/rigcontrol/ca.crt
sudo install -m 600 $W/client.key /etc/rigcontrol/client.key
sudo env W="$W" python3 - <<'PY'
import json, os, re
w = os.environ["W"]; etc = "/etc/rigcontrol"; conf = etc + "/rigcontrol-agent.conf"
r = json.load(open(w + "/resp.json"))
open(etc + "/client.crt", "w").write(r["client_crt"])
want = {"BROKER_USER": r["mqtt_user"], "BROKER_PASS": r["mqtt_pass"], "BROKER_PORT": str(r.get("mqtt_port", 8883)),
        "MQTT_TLS": "1", "MQTT_TLS_INSECURE": "0", "MQTT_CA_FILE": etc + "/ca.crt",
        "MQTT_CLIENT_CERT": etc + "/client.crt", "MQTT_CLIENT_KEY": etc + "/client.key"}
seen, out = set(), []
for ln in open(conf).read().split("\n"):
    m = re.match(r"^#?\s*([A-Z_]+)=", ln)
    if m and m.group(1) in want and m.group(1) not in seen:
        out.append(m.group(1) + "=" + want[m.group(1)]); seen.add(m.group(1))
    else:
        out.append(ln)
open(conf, "w").write("\n".join(out))
print("settings not found in the config:", sorted(set(want) - seen) or "none")
PY
sudo chmod 644 /etc/rigcontrol/client.crt
openssl verify -CAfile /etc/rigcontrol/ca.crt -purpose sslclient /etc/rigcontrol/client.crt
rm -rf $W
```

the last `openssl verify` must print `OK`. restart the agent:

```
sudo systemctl restart rigcontrol-agent.service
```

check the worker is still online in the dashboard.

## 3. Certificates: the rest of the workers

on the dashboard server, start the service for the number of workers left (here 5) and read the new code:

```
sudo systemctl set-environment ENROLL_COUNT=5
sudo systemctl restart rigcontrol-enroll
sleep 5
sudo journalctl -u rigcontrol-enroll -n 12 --no-pager
sudo systemctl unset-environment ENROLL_COUNT
```

then repeat step 2 on each worker, the same code works once per worker until the count is used up. (the quicker way, one command sent from the dashboard to many workers at once, is in the [agent install](step-by-step.md#3-certificates-the-rest-of-the-workers).)

## 4. Check the certificates

on a worker, the log must say `verify=on`:

```
sudo journalctl -u rigcontrol-agent.service -n 200 --no-pager | grep -E "MQTT TLS|Connecting to MQTT"
```

when every worker shows online, finish on the dashboard server with its steps 5 and 6 (verified mode for the dashboard server, require certificates).

to go back to test mode and start over with new certificates, see [back to test mode](README.md#back-to-test-mode--start-over-with-new-certificates-).

## Basic TLS ( verify the server only )

the worker checks the server's certificate but has no certificate of its own (no `require_certificate` on the server). only the public `ca.crt` goes to the worker.

1. on the dashboard server, copy `ca.crt` to each worker:

   ```
   cd ~/rigcontrol-server
   f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-ca-copy.sh" -o "$f" \
     && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/scripts/mosquitto-ca-copy.sh" {print $1}')  $f" | sha256sum -c - \
     && bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
   bash mosquitto-ca-copy.sh user@WORKER [user@WORKER2 ...]
   ```

2. in `/etc/rigcontrol/rigcontrol-agent.conf` on the worker set `MQTT_TLS_INSECURE=0` and uncomment `#MQTT_CA_FILE=/etc/rigcontrol/ca.crt` (windows worker: `#MQTT_CA_FILE=C:\rigcontrol\ca.crt` in `C:\rigcontrol\rigcontrol_agent.conf`).

3. restart the agent, it now verifies the broker certificate:

   ```
   sudo systemctl restart rigcontrol-agent.service
   ```

## No TLS ( plain MQTT )

everything is sent unencrypted, only the user and password protect it.

1. the broker needs a plain 1883 listener: [no TLS guide](../rigcontrol_dashboard_server_pi/guides/mosquitto-no-tls-setup.md)

2. in `/etc/rigcontrol/rigcontrol-agent.conf` on the worker set `BROKER_PORT=1883` and `MQTT_TLS=0`

3. restart the agent:

   ```
   sudo systemctl restart rigcontrol-agent.service
   ```
