[Get started](../README.md#get-started)

# Dashboard server setup ( Raspberry Pi / Ubuntu )

> **re-send last command:**
>
> * sending a flightsheet change while a worker is offline will get applied on its next boot, as long as it is the last command sent to that worker
> * only the last command is kept, in memory, a server restart forgets it, and the re-send has no time limit unless `Command Retry Max Age` is set in the server settings

> **flightsheets:**
>
> * for troubleshooting a flightsheet, click `> Raw Content <` and look at `miner_command`, it is the same as a miner batch file command without the miner name at the start, with `%URL%`, `%WAL%`, the worker name etc. still to be substituted
> * multi algo needs the second algo details added to the args.
> * if you have formatting issues with a known miner, tick the `use args only, ignore other fields` checkbox under args and write the whole command in args. `%URL%`, `%URL%[n]`, `%WAL%`, etc. substitutions can still be used in args.
> * a custom miner needs a download link to a .tar or .zip and a properly spelled extracted miner name ( case sensitive )

> **miner api settings:**
>
> * known miners get api flags added automatically from the server templates ( Settings > Server > Templates )
> * when using a **custom miner**, the api settings need to be added to the args yourself, or the dashboard can't pick up the miner stats. see [miner api settings](#miner-api-settings)
> * on ubuntu workers the agent can also find a custom miner's api port itself, turn on `API_DISCOVERY=1` in `rigcontrol-agent.conf` ( off by default ), see [api discovery](../rigcontrol_agent/step-by-step.md#7-miner-api-ports-and-discovery)

## Description

the dashboard server runs three docker containers: the MQTT broker (mosquitto), the dashboard itself (rigcontrol-ws) and a web server with a login (caddy).

what you need: a Pi or Ubuntu machine with a fixed IP address (this guide uses `10.10.0.10`, replace it everywhere with yours). set the static IP first (in your router, reserve an address for the Pi, or set it on the Pi itself): the server certificate is tied to this IP, so if the IP changes later the workers and the dashboard stop trusting the server and you have to make new certificates. every step runs on the Pi, a PC on the same network is only used to open the dashboard in a browser.

## Feature highlights

See [FEATURES.md](../FEATURES.md).

## Contents

* [important update notes](../IMPORTANT-UPDATES.md) ( Dec 9, 2026 )

**full install ( certificates and signed commands )**

* [full install](#full-install--certificates-and-signed-commands-)
* [upgrade to fully protected mode](#upgrade-an-existing-setup-to-fully-protected-mode--certificates-signed-commands-topic-rules-)

**miner templates**

* [add a miner template ( rabid-miner-cpu example )](#rabid-miner-cpu-template-example)

**step-by-step**

* [step-by-step setup ( install the server, connect the workers, certificates, signed commands, broker topic rules )](step-by-step.md)

**flightsheets and miner api**

* [miner api settings ( api flags for each miner, custom miners )](#miner-api-settings)
* [srbminer as custom miner, multi algo raw flightsheet code example](#srbminer-as-custom-miner-multi-algo-raw-flightsheet-code-example)
* [srbminer multi algo, known miner raw flightsheet code example](#srbminer-multi-algo-known-miner-raw-flightsheet-code-example)

**guides**

* [manual setup ( the same steps by hand, without the install script )](manual-setup.md)
* [web address, browser certificate, update the server, check logs, bridge](guides/server-reference.md)
* [broker topic rules ( each worker only its own topics )](guides/mosquitto-acl.md)
* [fresh certificates ( start over )](guides/certs-reset.md)
* [browser certificate ( install the CA, remove the old one )](guides/browser-certificate.md)
* [signed commands ( the next step after the advanced TLS guide )](guides/command-signing.md)
* [remote access with Tailscale](guides/tailscale.md)
* [Home Assistant](ha-docker/README.md)

## Full install ( certificates and signed commands )

a new server with certificates and signed commands from the start. run every block on the dashboard server unless it says worker.

**1. install the server** (more options in step 1):

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh | sudo bash -s -- --ip 10.10.0.10
```

**2. install the enrollment service:**

```
mkdir -p ~/rigcontrol-server/enroll && cd ~/rigcontrol-server
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/enroll/rigcontrol_enroll.py -o enroll/rigcontrol_enroll.py
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/enroll/install-enroll.sh -o enroll/install-enroll.sh
sudo bash enroll/install-enroll.sh
sudo docker compose up -d --force-recreate caddy
```

**3. create the signing key**, it prints the commands that set the public key on the workers:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/command-signing-keys.sh | sudo bash
```

**4. on every worker**, follow [new worker: certificates and signed commands](../rigcontrol_agent/README.md#new-worker-certificates-and-signed-commands). for a Windows worker see the Windows certificates and signed commands sections in the same README.

**5. give the dashboard server its own certificate** and turn verified mode on:

```
cd ~/rigcontrol-server
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-client-cert.sh | bash
sudo bash mosquitto-client-cert.sh rigcontrol-dashboard
sudo sed -i 's/^MQTT_TLS_INSECURE=.*/MQTT_TLS_INSECURE=false/; s/^#\(MQTT_CA_FILE=\)/\1/; s/^#\(MQTT_CLIENT_CERT=\)/\1/; s/^#\(MQTT_CLIENT_KEY=\)/\1/' .env
sudo docker compose up -d --force-recreate rigcontrol-ws
sudo docker logs rigcontrol-ws 2>&1 | grep -E "Mode=|TLS enabled"
```

**6. when every worker shows online, require certificates:**

```
cd ~/rigcontrol-server
sudo sed -i 's/^#require_certificate true/require_certificate true/' mosquitto/config/mosquitto.conf
sudo docker compose restart mosquitto
sudo docker logs --tail 30 mosquitto
```

**7. turn on enforcing**, send `date` to a worker, send this to it with Send Cmd, then send `date` again, it must still run. then send it to the other workers:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/command-signing-set.sh | sudo bash -s -- --require
```

**8. broker topic rules** (optional):

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh | sudo bash
```

if other clients use the broker, for example Home Assistant, run this one instead with their certificate names:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh | sudo bash -s -- --full homeassistant,zigbee2mqtt
```

## Upgrade an existing setup to fully protected mode ( certificates, signed commands, topic rules )

for a server that is already up to date and workers that already run in test mode ( user and password only, no certificates, no signing ). do the steps in this order, run every block on the dashboard server unless it says worker. nothing is enforced until steps 8 and 9, so the workers keep connecting while you go.

**1. update the server** ( optional, skip it when the server is already up to date, it needs the new options and `cryptography` for signing ):

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh | sudo bash -s -- --update --all
```

**2. update every worker first**, an old agent can not read signed messages. from the dashboard ( the orange update agent button ) or on each worker, your settings are kept ( Windows worker: [update](../rigcontrol_agent/README.md#windows-worker---update) ):

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh | sudo bash -s -- --update -y
```

**3. install the enrollment service** ( once ):

```
mkdir -p ~/rigcontrol-server/enroll && cd ~/rigcontrol-server
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/enroll/rigcontrol_enroll.py -o enroll/rigcontrol_enroll.py
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/enroll/install-enroll.sh -o enroll/install-enroll.sh
sudo bash enroll/install-enroll.sh
sudo docker compose up -d --force-recreate caddy
```

**4. create the signing key**, it prints the command that sets the public key on a worker:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/command-signing-keys.sh | sudo bash
```

**5. give each worker its certificate.** start the enrollment service, then run the command at the end of its log on that worker ( `install-certs.sh`, it makes the worker's key, has the server sign it and switches the worker to verified mode ):

```
sudo systemctl set-environment ENROLL_COUNT=1
sudo systemctl restart rigcontrol-enroll
sleep 5
sudo journalctl -u rigcontrol-enroll -n 12 --no-pager
sudo systemctl unset-environment ENROLL_COUNT
```

**6. on each worker**, set the public key from step 4 ( not enforcing yet, unsigned messages are still accepted ):

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/command-signing-set.sh | sudo bash -s -- --key PASTE_KEY
```

check each worker after steps 5 and 6: it shows online and `date` from Send Cmd runs. more detail in [new worker: certificates and signed commands](../rigcontrol_agent/README.md#new-worker-certificates-and-signed-commands) ( Windows: certificates and signed commands in the same README ).

**7. give the dashboard server its own certificate** and turn verified mode on:

```
cd ~/rigcontrol-server
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-client-cert.sh | bash
sudo bash mosquitto-client-cert.sh rigcontrol-dashboard
sudo sed -i 's/^MQTT_TLS_INSECURE=.*/MQTT_TLS_INSECURE=false/; s/^#\(MQTT_CA_FILE=\)/\1/; s/^#\(MQTT_CLIENT_CERT=\)/\1/; s/^#\(MQTT_CLIENT_KEY=\)/\1/' .env
sudo docker compose up -d --force-recreate rigcontrol-ws
sudo docker logs rigcontrol-ws 2>&1 | grep -E "Mode=|TLS enabled"
```

the log should say `TLS enabled (... verify=on)`.

**8. when every worker shows online, require certificates** on the broker:

```
cd ~/rigcontrol-server
sudo sed -i 's/^#require_certificate true/require_certificate true/' mosquitto/config/mosquitto.conf
sudo docker compose restart mosquitto
sudo docker logs --tail 30 mosquitto
```

**9. enforce signing.** send `date` to one worker, send this to it with Send Cmd, send `date` again, it must still run, then send it to the other workers:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/command-signing-set.sh | sudo bash -s -- --require
```

**10. broker topic rules** ( optional, each worker only its own topics ):

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh | sudo bash
```

with Home Assistant / zigbee2mqtt on the same broker add their certificate names: `... | sudo bash -s -- --full homeassistant,zigbee2mqtt`, see the [broker topic rules guide](guides/mosquitto-acl.md).

**roll back a step:** signing `... command-signing-set.sh | sudo bash -s -- --optional` on the worker; require certificates: put a `#` back in front of `require_certificate true` in `mosquitto.conf` and restart mosquitto; a worker that stopped connecting: [back to test mode](../rigcontrol_agent/README.md#back-to-test-mode--start-over-with-new-certificates-); topic rules: `mosquitto-acl.sh | sudo bash -s -- --off`. for remote access with a login and view-only mode see [Tailscale](guides/tailscale.md) and [2FA](guides/2FA.md).

## Miner API settings

known miners get these api flags added automatically (default ports shown). when using a **custom miner**, the api settings need to be added to the args yourself, or the dashboard can't pick up the miner stats.

```
bzminer       --http_port 4014 --http_address 127.0.0.1  (works as is, no flags needed)
rigel         --api-bind 127.0.0.1:5000
srbminer gpu  --api-enable --api-port 21550
srbminer cpu  --api-enable --api-port 21551
wildrig       --api-port 4000
lolminer      --apiport 8020 --apihost 127.0.0.1
onezerominer  --api-port 3001
gminer        --api 10050
xmrig cpu     --http-host=127.0.0.1 --http-port=18080
xmrig gpu     --http-host=127.0.0.1 --http-port=18081
t-rex         --api-bind 127.0.0.1:4067
```

the api flags are added to the miner command by the flightsheet builder in the dashboard, from the known miner template in `templates.json` ( Settings > Server > Templates: `api_args`, `api_host`, `api_port` ), and the host and port are saved in the flightsheet ( `rig-<gpu|cpu|aux>.json` ) for the agent. there is no `api.conf` and no `add_api_flags` in miner-control any more. `<MINER>_API_PORT` / `<MINER>_API_HOST` in `rigcontrol-agent.conf` still overrides the flightsheet value. a flightsheet made before this change has no api flags / values, apply it again from the dashboard.

### rabid-miner-cpu template example

a miner that is not built in is added as a template. it loads in a flightsheet like a regular miner ( same pool, wallet, algo, pass and args fields ), the dashboard builds the command from the template and saves it as a custom miner for the worker. this is the `rabid-miner-cpu` entry from `templates.json`: paste it in **Add/Edit miner template** ( or add it to `known_miners` in the templates.json text ), press Apply there, then Apply in the Templates tab to save it on the server. the worker checks the download against the checksum file the miner publishes ( `install_sha256_url`, `%INSTALL_URL%` is the install link ), add `rabid-miner-cpu` or `custom` to `MINER_SHA256_REQUIRE` in the agent conf to refuse a failed check, see [TEMPLATES.md](../TEMPLATES.md)

```
{
    "rabid-miner-cpu": {
        "algo_flag": "-a",
        "url_mode": "full",
        "pool_join": "repeat",
        "pool_template": "-o %POOL% -u %WALLET% -p %PASS%",
        "api_host": "127.0.0.1",
        "api_port": "18080",
        "api_port_cpu": "18080",
        "api_args": "--http-host=%API_HOST% --http-port=%API_PORT%",
        "bin": "rabid-miner-cpu",
        "install_url": "https://gitlab.com/api/v4/projects/81073769/packages/generic/rabid-miner-cpu/v%VERSION%/rabid-miner-cpu-%VERSION%-linux-static-x64.tar.gz",
        "install_sha256_url": "%INSTALL_URL%.sha256",
        "version": "6.27.3-rabid"
    }
}
```

### srbminer as custom miner, multi algo raw flightsheet code example

```
# APPLY_TO=5950x-1-5070ti,5950x-2-5070ti,5950x-6-5070ti,5950x-7-5070ti
tee /etc/rigcontrol/rig-gpu.json > /dev/null <<'EOF'
{
  "flightsheetID": "5070ti-nebpearl-0-7001-2960-169592",
  "items": [
    {
      "pool_ssl": false,
      "miner": "custom",
      "miner_alt": "SRBMiner-MULTI",
      "reset_oc": "true",
      "apply_oc": "false",
      "disable": "false",
      "enable": "false",
      "restart": "true",
      "pool_urls": [],
      "miner_config": {
        "url": "%URL%",
        "algo": "neb",
        "pass": "x",
        "template": "%WAL%.%WORKER_NAME%",
        "wallet_address": "neb1q...WALLET",
        "miner": "SRBMiner-MULTI",
        "install_url": "https://github.com/doktor83/SRBMiner-Multi/releases/download/3.9.2/SRBMiner-Multi-3-9-2-Linux.tar.gz",
        "user_config": "--disable-cpu --algorithm-gpu neb_tess --algorithm-gpu pearlhash --pool stratum+ssl://stratum-ca.suprnova.cc:7806 --pool stratum+ssl://prl-us.kryptex.network:8048 --wallet %WAL%.%WORKER_NAME% --wallet prl1p...WALLET.%WORKER_NAME% --gpu-id 0,1 --oc-coffset-delayed --gpu-cclock0 2960 --gpu-coffset0 450 --gpu-mclock0 7001 --gpu-cclock1 2960 --gpu-coffset1 450 --gpu-mclock1 7001 --api-enable"
      }
    }
  ]
}
EOF
sudo systemctl restart miner-control_gpu
```

### srbminer multi algo, known miner raw flightsheet code example

```
# APPLY_TO=5950x-1-5070ti
tee /etc/rigcontrol/rig-gpu.json > /dev/null <<'EOF'
{
  "flightsheetID": "5070ti-neb-pearl-srbminer-184597",
  "items": [
    {
      "coin": "SPRNV",
      "pool_ssl": true,
      "miner": "SRBMiner-MULTI",
      "pool": "suprnova",
      "reset_oc": "true",
      "apply_oc": "false",
      "disable": "false",
      "enable": "false",
      "restart": "true",
      "pool_urls": [
        "stratum+ssl://stratum-ca.suprnova.cc:7806 --pool stratum+ssl://prl-us.kryptex.network:8048"
      ],
      "miner_config": {
        "url": "%URL%",
        "algo": "neb_tess --algorithm pearlhash",
        "pass": "x",
        "template": "%WAL%.%WORKER_NAME%",
        "wallet_address": "neb1q...WALLET.%WORKER_NAME% --wallet prl1p...WALLET",
        "user_config": "--disable-cpu --gpu-id 0,1 --oc-coffset-delayed --gpu-cclock0 2960 --gpu-coffset0 450 --gpu-mclock0 7001 --gpu-cclock1 2960 --gpu-coffset1 450 --gpu-mclock1 7001 --api-enable"
      },
      "miner_command": "--algorithm neb_tess --algorithm pearlhash --pool stratum+ssl://stratum-ca.suprnova.cc:7806 --pool stratum+ssl://prl-us.kryptex.network:8048 --wallet %WALLET% --password %PASS% --disable-cpu --gpu-id 0,1 --oc-coffset-delayed --gpu-cclock0 2960 --gpu-coffset0 450 --gpu-mclock0 7001 --gpu-cclock1 2960 --gpu-coffset1 450 --gpu-mclock1 7001 --api-enable"
    }
  ]
}
EOF
sudo systemctl restart miner-control_gpu
```
