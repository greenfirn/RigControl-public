#!/bin/bash
# start over with fresh TLS certificates: new CA + new broker (server) certificate, 100 years
# run it from the parent folder of mosquitto, e.g. ~/rigcontrol-server:
#   sudo bash mosquitto-certs-reset.sh <dashboard-server-ip> [more ips or hostnames]
# guide with the steps that keep the workers connected: certs-reset.md
#   -y, --yes      do not ask for confirmation
#   --no-restart   do not restart mosquitto / caddy / rigcontrol-ws afterwards
# CERT_DIR=/path/to/certs overrides the certificate folder (default ./mosquitto/config/certs)
set -uo pipefail

ASSUME_YES=0; RESTART=1; ARGS=()
for a in "$@"; do
    case "$a" in
        -y|--yes) ASSUME_YES=1 ;;
        --no-restart) RESTART=0 ;;
        -h|--help) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) ARGS+=("$a") ;;
    esac
done
if [ ${#ARGS[@]} -lt 1 ]; then
    echo "usage: sudo bash $0 <dashboard-server-ip> [more ips or hostnames] [-y] [--no-restart]   (run from the parent folder of mosquitto)" >&2
    exit 1
fi
IP="${ARGS[0]}"
if ! [[ "$IP" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]]; then echo "error: '$IP' is not an IPv4 address" >&2; exit 1; fi
SAN="IP:$IP"
for A in "${ARGS[@]:1}"; do
    if [[ "$A" =~ ^[0-9.]+$ ]]; then SAN="$SAN,IP:$A"; else SAN="$SAN,DNS:$A"; fi
done
if [ "$(id -u)" -ne 0 ] && [ -z "${RIGCONTROL_SKIP_ROOT_CHECK:-}" ]; then echo "error: run with sudo" >&2; exit 1; fi
command -v openssl >/dev/null || { echo "error: openssl is required (sudo apt install -y openssl)" >&2; exit 1; }

CERT_DIR="${CERT_DIR:-$PWD/mosquitto/config/certs}"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="$CERT_DIR.backup-$STAMP"

echo "== fresh TLS certificates =="
echo "folder:        $CERT_DIR"
echo "addresses:     $SAN"
if [ -f "$CERT_DIR/ca.crt" ]; then
    echo "old CA:        $(openssl x509 -in "$CERT_DIR/ca.crt" -noout -fingerprint -sha256 2>/dev/null | cut -d= -f2)"
    echo "old files go to $BACKUP"
fi
echo
echo "this replaces the CA and the server certificate."
echo "workers that verify the server (MQTT_TLS_INSECURE=0) or use client certificates stop connecting until they are enrolled again."
echo "workers in test mode (MQTT_TLS_INSECURE=1) stay connected. see certs-reset.md first."
if [ "$ASSUME_YES" -ne 1 ]; then
    read -r -p "continue ? (y / n) " ans < "${RIGCONTROL_TTY:-/dev/tty}" || ans="n"
    case "$ans" in y|Y|yes) ;; *) echo "cancelled, nothing changed"; exit 0 ;; esac
fi

mkdir -p "$CERT_DIR"
if ls "$CERT_DIR"/ca.* "$CERT_DIR"/server.* "$CERT_DIR"/clients >/dev/null 2>&1; then
    mkdir -p "$BACKUP" || { echo "error: cannot create $BACKUP" >&2; exit 1; }
    for f in ca.crt ca.key ca.srl server.crt server.key server.csr san.ext clients; do
        [ -e "$CERT_DIR/$f" ] && mv "$CERT_DIR/$f" "$BACKUP/"
    done
    chmod 700 "$BACKUP"
    echo "  old certificates moved to $BACKUP"
fi

cd "$CERT_DIR" || exit 1
openssl genrsa -out ca.key 4096 2>/dev/null || { echo "error: CA key generation failed" >&2; exit 1; }
openssl req -x509 -new -nodes -key ca.key -sha256 -days 36500 -subj "/CN=RigControl MQTT CA $(date +%Y-%m-%d)" -out ca.crt || { echo "error: CA creation failed" >&2; exit 1; }
openssl genrsa -out server.key 2048 2>/dev/null || { echo "error: server key generation failed" >&2; exit 1; }
openssl req -new -key server.key -subj "/CN=$IP" -out server.csr || exit 1
printf "subjectAltName=%s" "$SAN" > san.ext
openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out server.crt -days 36499 -sha256 -extfile san.ext 2>/dev/null || { echo "error: server certificate signing failed" >&2; exit 1; }
rm -f server.csr
chown 1883:1883 server.key server.crt ca.crt 2>/dev/null || echo "note: chown 1883:1883 failed, run it manually on server.key server.crt ca.crt"
chmod 640 server.key
chmod 644 server.crt ca.crt
chmod 600 ca.key
chown root:root ca.key 2>/dev/null || true

openssl verify -CAfile ca.crt server.crt >/dev/null 2>&1 || { echo "error: new server certificate does not verify" >&2; exit 1; }
openssl x509 -in server.crt -noout -ext subjectAltName 2>/dev/null | grep -q "IP Address:$IP" || { echo "error: server certificate does not contain IP $IP" >&2; exit 1; }
echo "  new CA and server certificate created ($(openssl x509 -in ca.crt -noout -enddate | cut -d= -f2))"
echo "  new CA sha256: $(openssl x509 -in ca.crt -noout -fingerprint -sha256 | cut -d= -f2)"

cd - >/dev/null || true
if [ "$RESTART" -eq 1 ]; then
    if command -v docker >/dev/null 2>&1 && [ -f docker-compose.yml ]; then
        echo "== restarting mosquitto caddy rigcontrol-ws =="
        docker compose restart mosquitto caddy rigcontrol-ws || echo "WARNING: restart failed, run: sudo docker compose restart mosquitto caddy rigcontrol-ws" >&2
        sleep 4
        if timeout 10 openssl s_client -connect "$IP:8883" -CAfile "$CERT_DIR/ca.crt" -verify_ip "$IP" -verify_return_error </dev/null 2>&1 | grep -q "Verify return code: 0"; then
            echo "  broker 8883 now presents the new certificate, verified against the new CA"
        else
            echo "  WARNING: could not verify $IP:8883 against the new CA yet, check: sudo docker logs --tail 30 mosquitto" >&2
        fi
    else
        echo "no docker-compose.yml here, restart manually: sudo docker compose restart mosquitto caddy rigcontrol-ws"
    fi
else
    echo "not restarted, run: sudo docker compose restart mosquitto caddy rigcontrol-ws"
fi
echo "== done =="
echo "workers in test mode stay connected. to verify them again enroll each one (install-certs.sh, see certs-reset.md)"
