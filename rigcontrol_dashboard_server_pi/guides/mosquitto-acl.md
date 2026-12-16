# broker topic rules ( optional )

the last step after [require certificates](../step-by-step.md#6-require-certificates). certificates prove a client is one of yours, they do not stop a worker from using another worker's topics. with topic rules the broker takes the user name from the client certificate (the worker name) and only lets a worker use its own topics: `rigcontrol/<worker name>/...`, plus read the broadcasts `rigcontrol/all/cmd` and `rigcontrol/all/check`. the dashboard server certificate (`rigcontrol-dashboard`) can use every `rigcontrol/` topic.

needs `require_certificate true` and every worker online with its certificate. signed commands do not need this, they work with or without it.

## 1. turn the rules on

on the dashboard server:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

it writes `mosquitto/config/acl`, adds `acl_file` and `use_identity_as_username true` to `mosquitto.conf` (a backup is kept as `mosquitto.conf.bak-acl-<date>`) and restarts mosquitto. if the broker does not start, the old `mosquitto.conf` is put back.

other clients on the same broker that use topics outside `rigcontrol/` (Home Assistant, zigbee2mqtt) need their certificate names added, they would lose access otherwise:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --full homeassistant,zigbee2mqtt; rc=$?; rm -f "$f"; (exit $rc)
```

a second dashboard server (for example the Windows one) with its own certificate name: add `--dashboard rigcontrol-dashboard,that-name`.

## 2. check

* every worker shows online, give it a minute, they reconnect
* send `date` to a worker, it runs
* the log has no errors: `sudo docker logs --tail 30 mosquitto`

a worker that is refused does not get an error, its messages are dropped and it shows offline. the worker name must be the name of its certificate, the certificate step uses the host name for both.

to see the rules block something, on a worker install `mosquitto-clients` (`sudo apt install -y mosquitto-clients`). the broker answers every subscribe with success, the test is whether a message is delivered or not.

1. on the server, wait for messages on the worker's own topic and on a topic of nobody (replace `<worker name>`, the paths are the certificate files the dashboard server uses):

```
sudo docker exec mosquitto mosquitto_sub -v -W 25 -h localhost -p 8883 --insecure --cafile /mosquitto/config/certs/ca.crt --cert /mosquitto/config/certs/clients/rigcontrol-dashboard.crt --key /mosquitto/config/certs/clients/rigcontrol-dashboard.key -t 'rigcontrol/acl-test/#' -t 'rigcontrol/<worker name>/ctl'
```

2. on the worker, within 25 seconds, publish to both:

```
sudo bash -c 'for t in rigcontrol/<worker name>/ctl rigcontrol/acl-test/y; do mosquitto_pub -h <server ip> -p 8883 --cafile /etc/rigcontrol/ca.crt --cert /etc/rigcontrol/client.crt --key /etc/rigcontrol/client.key -t $t -m hello; done'
```

only `rigcontrol/<worker name>/ctl hello` should show on the server, the publish to `rigcontrol/acl-test/y` is dropped. to test the reading side the other way round: subscribe on the worker to `rigcontrol/<worker name>/#` and `rigcontrol/acl-test/#` and publish to both from the server, the worker only receives its own topic.

## 3. back out

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --off; rc=$?; rm -f "$f"; (exit $rc)
```

* the user name and password of the broker (`admin`) are no longer used by clients on the certificate port, the name in the certificate is their user name
* the enrollment service refuses the worker names `all`, `rigcontrol-dashboard`, `ca`, `server` and `zigbee2mqtt`
