#!/usr/bin/env bash
# put a worker back in test mode: encrypted, server certificate NOT verified, no client certificate
# the worker keeps connecting (user + password) while the server certificates are replaced
#
#   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/certs-unverified.sh | sudo bash
#   (add  -s -- -y  after "bash" to skip the question)
#
# sets MQTT_TLS_INSECURE=1 and comments out MQTT_CA_FILE / MQTT_CLIENT_CERT / MQTT_CLIENT_KEY in
# /etc/rigcontrol/rigcontrol-agent.conf, then restarts the agent. the certificate files stay on the worker.
set -uo pipefail

CONF="${RIGCONTROL_CONF:-/etc/rigcontrol/rigcontrol-agent.conf}"
ASSUME_YES=0
for a in "$@"; do
    case "$a" in
        -y|--yes) ASSUME_YES=1 ;;
        -h|--help) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "error: unknown option: $a" >&2; exit 1 ;;
    esac
done

if [ "$(id -u)" -ne 0 ] && [ -z "${RIGCONTROL_SKIP_ROOT_CHECK:-}" ]; then
    echo "error: run as root, e.g. ... | sudo bash" >&2
    exit 1
fi
if [ ! -f "$CONF" ]; then
    echo "error: $CONF not found (is the agent installed?)" >&2
    exit 1
fi

echo "== worker back to test mode (encrypted, certificate not verified) =="
echo "current settings:"
grep -E '^(BROKER_HOST|BROKER_PORT|MQTT_TLS|MQTT_TLS_INSECURE|MQTT_CA_FILE|MQTT_CLIENT_CERT|MQTT_CLIENT_KEY)=' "$CONF" | sed 's/^/  /'
echo
echo "will set MQTT_TLS_INSECURE=1 and comment out MQTT_CA_FILE, MQTT_CLIENT_CERT, MQTT_CLIENT_KEY, then restart the agent"
if [ "$ASSUME_YES" -ne 1 ]; then
    TTY="${RIGCONTROL_TTY:-/dev/tty}"
    if ! { : < "$TTY"; } 2>/dev/null; then
        echo "error: no terminal to ask for confirmation, add -y (... | sudo bash -s -- -y)" >&2
        exit 1
    fi
    read -r -p "continue ? (y / n) " ans < "$TTY" || ans="n"
    case "$ans" in y|Y|yes) ;; *) echo "cancelled, nothing changed"; exit 0 ;; esac
fi

STAMP="$(date +%Y%m%d-%H%M%S)"
cp -p "$CONF" "$CONF.bak-$STAMP" || { echo "error: could not back up $CONF" >&2; exit 1; }
python3 - "$CONF" <<'PY'
import re, sys
path = sys.argv[1]
out, seen = [], False
for ln in open(path).read().split("\n"):
    m = re.match(r"^(#?)\s*([A-Z_]+)=", ln)
    if m and m.group(2) == "MQTT_TLS_INSECURE" and not m.group(1):
        out.append("MQTT_TLS_INSECURE=1"); seen = True
    elif m and m.group(2) in ("MQTT_CA_FILE", "MQTT_CLIENT_CERT", "MQTT_CLIENT_KEY") and not m.group(1):
        out.append("#" + ln)
    else:
        out.append(ln)
if not seen:
    sys.exit("MQTT_TLS_INSECURE line not found in " + path)
open(path, "w").write("\n".join(out))
PY
if [ $? -ne 0 ]; then
    echo "error: could not update $CONF (backup: $CONF.bak-$STAMP)" >&2
    exit 1
fi
echo "new settings (backup: $CONF.bak-$STAMP):"
grep -E '^(BROKER_HOST|BROKER_PORT|MQTT_TLS|MQTT_TLS_INSECURE|MQTT_CA_FILE|MQTT_CLIENT_CERT|MQTT_CLIENT_KEY)=' "$CONF" | sed 's/^/  /'

echo "== restarting rigcontrol-agent.service =="
systemctl restart rigcontrol-agent.service
sleep 3
if systemctl is-active --quiet rigcontrol-agent.service; then
    echo "rigcontrol-agent.service is active (test mode)"
else
    echo "WARNING: rigcontrol-agent.service is NOT active - check 'sudo journalctl -u rigcontrol-agent.service -n 30'" >&2
    exit 1
fi
