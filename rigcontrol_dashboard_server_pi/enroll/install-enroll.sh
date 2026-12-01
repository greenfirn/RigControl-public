#!/bin/bash
# installs the worker enrollment service (does not start or enable it)
# run from the parent folder of mosquitto, e.g. ~/rigcontrol-server: sudo bash enroll/install-enroll.sh
# CERT_DIR=/path/to/certs overrides the certificate folder (default ./mosquitto/config/certs), ENV_FILE=/path/.env the server .env (default ./.env)
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
CERT_DIR="${CERT_DIR:-$PWD/mosquitto/config/certs}"
ENV_FILE="${ENV_FILE:-$PWD/.env}"
if [ "$(id -u)" -ne 0 ]; then echo "run with sudo: sudo bash enroll/install-enroll.sh"; exit 1; fi
if [ ! -f "$CERT_DIR/ca.crt" ] || [ ! -f "$CERT_DIR/ca.key" ]; then
    echo "ca.crt / ca.key not found in $CERT_DIR (see the server README, initial setup step 5), run this from the parent folder of mosquitto"
    exit 1
fi
if [ ! -f "$ENV_FILE" ]; then echo "$ENV_FILE not found (the server .env, MQTT_USER / MQTT_PASS are handed to enrolled workers)"; exit 1; fi
if ! command -v openssl >/dev/null || ! command -v python3 >/dev/null; then
    echo "python3 and openssl are required (sudo apt install -y python3 openssl)"; exit 1
fi
install -m 755 "$HERE/rigcontrol_enroll.py" /usr/local/bin/rigcontrol_enroll.py
cat > /etc/systemd/system/rigcontrol-enroll.service <<UNIT
[Unit]
Description=RigControl worker enrollment (one-time code) - start only when adding workers
After=network.target

[Service]
Type=simple
User=root
Environment=CERT_DIR=$CERT_DIR
Environment=ENROLL_ENV_FILE=$ENV_FILE
ExecStart=/usr/bin/python3 /usr/local/bin/rigcontrol_enroll.py
Restart=no
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ReadWritePaths=$CERT_DIR
UNIT
systemctl daemon-reload
systemctl disable rigcontrol-enroll.service >/dev/null 2>&1 || true
echo "installed /usr/local/bin/rigcontrol_enroll.py and rigcontrol-enroll.service (not started, not enabled at boot)"
echo "add a worker:  sudo systemctl start rigcontrol-enroll && sleep 5 && sudo journalctl -u rigcontrol-enroll -n 12 --no-pager"
echo "stop early:    sudo systemctl stop rigcontrol-enroll"
