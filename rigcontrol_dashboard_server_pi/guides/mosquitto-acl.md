# broker topic rules ( optional )

the last step after [require certificates](../README.md#6-require-certificates). certificates prove a client is one of yours, they do not stop a worker from using another worker's topics. with topic rules the broker takes the user name from the client certificate (the worker name) and only lets a worker use its own topics: `rigcontrol/<worker name>/...`, plus read the broadcasts `rigcontrol/all/cmd` and `rigcontrol/all/check`. the dashboard server certificate (`rigcontrol-dashboard`) can use every `rigcontrol/` topic.

needs `require_certificate true` and every worker online with its certificate. signed commands do not need this, they work with or without it.

## 1. turn the rules on

on the dashboard server:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh | sudo bash
```

it writes `mosquitto/config/acl`, adds `acl_file` and `use_identity_as_username true` to `mosquitto.conf` (a backup is kept as `mosquitto.conf.bak-acl-<date>`) and restarts mosquitto. if the broker does not start, the old `mosquitto.conf` is put back.

other clients on the same broker that use topics outside `rigcontrol/` (Home Assistant, zigbee2mqtt) need their certificate names added, they would lose access otherwise:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh | sudo bash -s -- --full homeassistant,zigbee2mqtt
```

a second dashboard server (for example the Windows one) with its own certificate name: add `--dashboard rigcontrol-dashboard,that-name`.

## 2. check

* every worker shows online, give it a minute, they reconnect
* send `date` to a worker, it runs
* the log has no errors: `sudo docker logs --tail 30 mosquitto`

a worker that is refused does not get an error, its messages are dropped and it shows offline. the worker name must be the name of its certificate, the certificate step uses the host name for both.

## 3. back out

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh | sudo bash -s -- --off
```

* the user name and password of the broker (`admin`) are no longer used by clients on the certificate port, the name in the certificate is their user name
* the enrollment service refuses the worker names `all`, `rigcontrol-dashboard`, `ca`, `server` and `zigbee2mqtt`
