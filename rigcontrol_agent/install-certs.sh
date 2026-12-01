#!/usr/bin/env bash
# RigControl agent step 2: advanced TLS certificates (ubuntu workers)
# run after install.sh (step 1, test install without certificates) works.
#
#   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install-certs.sh | sudo bash -s -- --server 10.10.0.10 --code ABCD-EFGH-JKLM --ca-sha256 <fingerprint>
#
# the server prints the code and the fingerprint when you start the enrollment service
# (sudo systemctl start rigcontrol-enroll, see rigcontrol_dashboard_server_pi/enroll.md)
#
# --server     dashboard server IPv4 address
# --code       one-time code from the server
# --ca-sha256  CA fingerprint from the server (checked before anything is trusted)
# --name       certificate name, default: this worker's hostname
# -y, --yes    skip the confirmation question
set -uo pipefail

ETC_DIR="${RIGCONTROL_ETC_DIR:-/etc/rigcontrol}"
CONF="${RIGCONTROL_CONF:-$ETC_DIR/rigcontrol-agent.conf}"
ENROLL_BASE_OVERRIDE="${RIGCONTROL_ENROLL_BASE:-}"
ENROLL_PORT="${RIGCONTROL_ENROLL_PORT:-8081}"

SERVER=""; CODE=""; CA_SHA=""; NAME=""; ASSUME_YES=0
errors=()

usage() {
    cat <<USAGE
usage: sudo bash install-certs.sh --server <dashboard ip> --code <one-time code> --ca-sha256 <fingerprint> [--name <name>] [-y]

  --server      dashboard server IPv4 address, e.g. 10.10.0.10
  --code        one-time code printed by the server (XXXX-XXXX-XXXX)
  --ca-sha256   CA sha256 fingerprint printed by the server
  --name        certificate name (default: hostname)
  -y, --yes     do not ask for confirmation
  -h, --help    show this help
USAGE
}

while [ $# -gt 0 ]; do
    case "$1" in
        --server)    if [ $# -ge 2 ]; then SERVER="$2"; shift 2; else errors+=("--server needs a value"); shift; fi ;;
        --code)      if [ $# -ge 2 ]; then CODE="$2"; shift 2; else errors+=("--code needs a value"); shift; fi ;;
        --ca-sha256) if [ $# -ge 2 ]; then CA_SHA="$2"; shift 2; else errors+=("--ca-sha256 needs a value"); shift; fi ;;
        --name)      if [ $# -ge 2 ]; then NAME="$2"; shift 2; else errors+=("--name needs a value"); shift; fi ;;
        --server=*)    SERVER="${1#*=}"; shift ;;
        --code=*)      CODE="${1#*=}"; shift ;;
        --ca-sha256=*) CA_SHA="${1#*=}"; shift ;;
        --name=*)      NAME="${1#*=}"; shift ;;
        -y|--yes) ASSUME_YES=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) errors+=("unknown option: $1"); shift ;;
    esac
done

valid_ipv4() {
    local ip="$1" o
    [[ "$ip" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || return 1
    local IFS=.
    for o in $ip; do [ "$((10#$o))" -le 255 ] || return 1; done
    return 0
}

[ -z "$NAME" ] && NAME="$(hostname)"
CA_SHA="$(printf '%s' "$CA_SHA" | tr -d ': ' | tr 'A-F' 'a-f')"
[ -z "$SERVER" ] && errors+=("--server is missing (dashboard server ip)")
[ -z "$CODE" ]   && errors+=("--code is missing (one-time code from the server)")
[ -z "$CA_SHA" ] && errors+=("--ca-sha256 is missing (CA fingerprint from the server)")
if [ -n "$SERVER" ] && ! valid_ipv4 "$SERVER"; then errors+=("--server '$SERVER' is not a valid IPv4 address"); fi
if [ -n "$CA_SHA" ] && ! [[ "$CA_SHA" =~ ^[0-9a-f]{64}$ ]]; then errors+=("--ca-sha256 must be 64 hex characters"); fi
if [ -n "$CODE" ] && ! [[ "$CODE" =~ ^[A-Za-z0-9-]{8,20}$ ]]; then errors+=("--code looks wrong (expected e.g. ABCD-EFGH-JKLM)"); fi
if ! [[ "$NAME" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,62}$ ]]; then errors+=("--name '$NAME' is not valid (letters, digits, . _ - only)"); fi

if [ ${#errors[@]} -gt 0 ]; then
    echo "error:" >&2
    for e in "${errors[@]}"; do echo "  - $e" >&2; done
    echo >&2
    usage >&2
    exit 1
fi

if [ "$(id -u)" -ne 0 ] && [ -z "${RIGCONTROL_SKIP_ROOT_CHECK:-}" ]; then
    echo "error: run as root, e.g. ... | sudo bash -s -- --server ... --code ... --ca-sha256 ..." >&2
    exit 1
fi
for c in curl openssl python3; do
    command -v "$c" >/dev/null 2>&1 || { echo "error: $c is required (sudo apt install -y $c)" >&2; exit 1; }
done
if [ ! -f "$CONF" ]; then
    echo "error: $CONF not found, run install.sh (step 1) first" >&2
    exit 1
fi

BASE="${ENROLL_BASE_OVERRIDE:-https://$SERVER:$ENROLL_PORT}"

TTY_FD_OPEN=0
ask() {
    [ "$ASSUME_YES" -eq 1 ] && return 0
    if [ "$TTY_FD_OPEN" -eq 0 ]; then
        if ! { exec 3< "${RIGCONTROL_TTY:-/dev/tty}"; } 2>/dev/null; then
            echo "error: no terminal to ask for confirmation, re-run with --yes to skip the questions" >&2
            exit 1
        fi
        TTY_FD_OPEN=1
    fi
    local answer
    while true; do
        read -r -p "$1 (y / n) " answer <&3 || answer="n"
        case "$answer" in
            y|Y|yes|YES) return 0 ;;
            n|N|no|NO) return 1 ;;
            *) echo "please answer y or n" ;;
        esac
    done
}

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "== RigControl agent certificates (step 2) =="
echo "server: $SERVER   name: $NAME"

echo "== fetching the CA certificate and checking its fingerprint =="
if ! curl -fsSk --connect-timeout 15 --retry 2 -o "$WORK/ca.crt" "$BASE/enroll/ca"; then
    echo "error: could not fetch $BASE/enroll/ca - is the enrollment service running on the server (sudo systemctl start rigcontrol-enroll)?" >&2
    exit 1
fi
GOT="$(openssl x509 -in "$WORK/ca.crt" -noout -fingerprint -sha256 2>/dev/null | cut -d= -f2 | tr -d ':' | tr 'A-F' 'a-f')"
if [ -z "$GOT" ]; then
    echo "error: the server did not return a valid CA certificate" >&2
    exit 1
fi
if [ "$GOT" != "$CA_SHA" ]; then
    echo "error: CA fingerprint does not match" >&2
    echo "  expected $CA_SHA" >&2
    echo "  got      $GOT" >&2
    echo "  nothing was changed, do not continue unless you can explain the difference" >&2
    exit 1
fi
echo "  CA fingerprint ok"

echo "== creating the private key and certificate request on this worker =="
openssl genrsa -out "$WORK/client.key" 2048 2>/dev/null || { echo "error: key generation failed" >&2; exit 1; }
openssl req -new -key "$WORK/client.key" -subj "/CN=$NAME" -out "$WORK/client.csr" || { echo "error: could not create the certificate request" >&2; exit 1; }

echo "== requesting the signed certificate from the server =="
REQ="$(CODE="$CODE" NAME="$NAME" CSR="$WORK/client.csr" python3 -c 'import json,os;print(json.dumps({"code":os.environ["CODE"],"name":os.environ["NAME"],"csr":open(os.environ["CSR"]).read()}))')"
HTTP="$(printf '%s' "$REQ" | curl -sS --cacert "$WORK/ca.crt" --connect-timeout 15 -o "$WORK/resp.json" -w '%{http_code}' -X POST --data-binary @- "$BASE/enroll/sign")"
if [ "$HTTP" != "200" ]; then
    echo "error: the server answered $HTTP: $(python3 -c 'import json,sys;print(json.load(open(sys.argv[1])).get("error",""))' "$WORK/resp.json" 2>/dev/null || cat "$WORK/resp.json" 2>/dev/null)" >&2
    exit 1
fi
if ! python3 - "$WORK/resp.json" "$WORK" <<'PY'
import json, sys
r = json.load(open(sys.argv[1])); w = sys.argv[2]
open(w + "/signed.crt", "w").write(r["client_crt"])
open(w + "/ca_resp.crt", "w").write(r["ca_crt"])
open(w + "/creds", "w").write("\n".join([r["mqtt_user"], r["mqtt_pass"], str(r.get("mqtt_port", "8883"))]) + "\n")
PY
then
    echo "error: unexpected answer from the server" >&2
    exit 1
fi
if ! cmp -s "$WORK/ca.crt" "$WORK/ca_resp.crt" && [ "$(openssl x509 -in "$WORK/ca_resp.crt" -noout -fingerprint -sha256 | cut -d= -f2 | tr -d ':' | tr 'A-F' 'a-f')" != "$CA_SHA" ]; then
    echo "error: the CA in the answer does not match the checked fingerprint" >&2
    exit 1
fi
openssl verify -CAfile "$WORK/ca.crt" -purpose sslclient "$WORK/signed.crt" >/dev/null 2>&1 || { echo "error: the signed certificate does not verify against the CA" >&2; exit 1; }
KEY_MOD="$(openssl rsa -in "$WORK/client.key" -noout -modulus 2>/dev/null | openssl md5)"
CRT_MOD="$(openssl x509 -in "$WORK/signed.crt" -noout -modulus 2>/dev/null | openssl md5)"
[ "$KEY_MOD" = "$CRT_MOD" ] || { echo "error: the signed certificate does not match the private key" >&2; exit 1; }
echo "  certificate ok: $(openssl x509 -in "$WORK/signed.crt" -noout -subject | sed 's/^subject=//') until $(openssl x509 -in "$WORK/signed.crt" -noout -enddate | cut -d= -f2)"

echo
echo "this will write to $ETC_DIR: ca.crt, client.crt, client.key"
echo "and set in $CONF: MQTT_CA_FILE, MQTT_CLIENT_CERT, MQTT_CLIENT_KEY, MQTT_TLS_INSECURE=0, BROKER_USER, BROKER_PASS, BROKER_PORT"
if ! ask "continue ?"; then
    echo "cancelled, nothing was changed"
    exit 0
fi

mkdir -p "$ETC_DIR"
STAMP="$(date +%Y%m%d-%H%M%S)"
for f in ca.crt client.crt client.key; do
    [ -f "$ETC_DIR/$f" ] && cp -p "$ETC_DIR/$f" "$ETC_DIR/$f.bak-$STAMP"
done
cp -p "$CONF" "$CONF.bak-$STAMP"
install -m 644 "$WORK/ca.crt" "$ETC_DIR/ca.crt"
install -m 644 "$WORK/signed.crt" "$ETC_DIR/client.crt"
install -m 600 "$WORK/client.key" "$ETC_DIR/client.key"
chown root:root "$ETC_DIR/ca.crt" "$ETC_DIR/client.crt" "$ETC_DIR/client.key" 2>/dev/null || true
echo "  wrote $ETC_DIR/ca.crt, client.crt, client.key (backups: *.bak-$STAMP)"

echo "== updating $CONF =="
{ read -r B_USER; read -r B_PASS; read -r B_PORT; } < "$WORK/creds"
B_USER="$B_USER" B_PASS="$B_PASS" B_PORT="$B_PORT" ETC_DIR="$ETC_DIR" python3 - "$CONF" <<'PY'
import os, re, sys
path = sys.argv[1]
etc = os.environ["ETC_DIR"]
lines = open(path).read().split("\n")
want = {
    "BROKER_USER": os.environ["B_USER"],
    "BROKER_PASS": os.environ["B_PASS"],
    "BROKER_PORT": os.environ["B_PORT"],
    "MQTT_TLS": "1",
    "MQTT_TLS_INSECURE": "0",
    "MQTT_CA_FILE": etc + "/ca.crt",
    "MQTT_CLIENT_CERT": etc + "/client.crt",
    "MQTT_CLIENT_KEY": etc + "/client.key",
}
seen = set()
out = []
for ln in lines:
    m = re.match(r"^#?\s*([A-Z_]+)=", ln)
    if m and m.group(1) in want and m.group(1) not in seen:
        k = m.group(1)
        out.append(f"{k}={want[k]}")
        seen.add(k)
    elif m and m.group(1) in want:
        if not ln.startswith("#"):
            continue
        out.append(ln)
    else:
        out.append(ln)
missing = [k for k in want if k not in seen]
if missing:
    sys.exit("could not find these settings in the config: " + ", ".join(missing))
open(path, "w").write("\n".join(out))
PY
if [ $? -ne 0 ]; then
    echo "error: could not update $CONF (backup: $CONF.bak-$STAMP)" >&2
    exit 1
fi
grep -E '^(BROKER_HOST|BROKER_PORT|BROKER_USER|MQTT_TLS|MQTT_TLS_INSECURE|MQTT_CA_FILE|MQTT_CLIENT_CERT|MQTT_CLIENT_KEY)=' "$CONF" | sed 's/^/  /'
echo "  BROKER_PASS=(set)"

echo "== checking the broker TLS connection =="
if command -v timeout >/dev/null 2>&1 && timeout 10 openssl s_client -connect "$SERVER:$B_PORT" -CAfile "$ETC_DIR/ca.crt" -cert "$ETC_DIR/client.crt" -key "$ETC_DIR/client.key" -verify_ip "$SERVER" -verify_return_error </dev/null 2>&1 | grep -q "Verify return code: 0"; then
    echo "  broker certificate verified against the CA"
else
    echo "  WARNING: could not verify the broker certificate on $SERVER:$B_PORT (server certificate must contain IP $SERVER, see mosquitto-tls-setup.md), continuing" >&2
fi

if ask "restart the agent now (rigcontrol-agent.service) ?"; then
    if [ ! -t 1 ] && command -v systemd-run >/dev/null 2>&1 && systemd-run --quiet --on-active=15 --unit="rigcontrol-agent-restart-$$" systemctl restart rigcontrol-agent.service; then
        echo "== agent restart scheduled in 15 seconds (run from the dashboard: the reply is sent first, the worker is offline for a few seconds) =="
    else
        echo "== restarting rigcontrol-agent.service =="
        systemctl restart rigcontrol-agent.service
        sleep 3
        if systemctl is-active --quiet rigcontrol-agent.service; then
            echo "rigcontrol-agent.service is active"
        else
            echo "WARNING: rigcontrol-agent.service is NOT active - check 'sudo journalctl -u rigcontrol-agent.service -n 30'" >&2
            exit 1
        fi
    fi
else
    echo "not restarted, apply later with: sudo systemctl restart rigcontrol-agent.service"
fi
echo "== certificates installed =="
echo "next on the server: set 'require_certificate true' in mosquitto.conf when all workers have a certificate (mosquitto-tls-advanced.md)"
