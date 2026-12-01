#!/usr/bin/env bash
# RigControl agent master install script (ubuntu workers)
#
#   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh | sudo bash -s -- --server 10.10.0.10 --user admin --pass 'YOUR_MQTT_PASSWORD'
#
# --server  dashboard server (MQTT broker) IPv4 address
# --user    MQTT user
# --pass    MQTT password
# -y, --yes skip the confirmation question
set -uo pipefail

RAW_BASE="${RIGCONTROL_RAW_BASE:-https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/ubuntu}"
WORK_DIR="${RIGCONTROL_WORK_DIR:-/tmp/rigcontrol-agent-install}"
FILES=(
    rigcontrol-agent-local.sh
    rigcontrol_agent.sh
    rigcontrol_agent-service.sh
    rigcontrol_telemetry.sh
    rigcontrol_cmd.sh
)

SERVER=""
USER_NAME=""
PASSWORD=""
ASSUME_YES=0

usage() {
    cat <<USAGE
usage: sudo bash install.sh --server <dashboard ip> --user <mqtt user> --pass <mqtt password>

  --server   dashboard server (MQTT broker) IPv4 address, e.g. 10.10.0.10
  --user     MQTT user
  --pass     MQTT password
  -y, --yes  do not ask for confirmation
  -h, --help show this help
USAGE
}

errors=()

while [ $# -gt 0 ]; do
    case "$1" in
        --server) if [ $# -ge 2 ]; then SERVER="$2"; shift 2; else errors+=("--server needs a value"); shift; fi ;;
        --user)   if [ $# -ge 2 ]; then USER_NAME="$2"; shift 2; else errors+=("--user needs a value"); shift; fi ;;
        --pass)   if [ $# -ge 2 ]; then PASSWORD="$2"; shift 2; else errors+=("--pass needs a value"); shift; fi ;;
        --server=*) SERVER="${1#*=}"; shift ;;
        --user=*)   USER_NAME="${1#*=}"; shift ;;
        --pass=*)   PASSWORD="${1#*=}"; shift ;;
        -y|--yes) ASSUME_YES=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) errors+=("unknown option: $1"); shift ;;
    esac
done

valid_ipv4() {
    local ip="$1" o
    [[ "$ip" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || return 1
    local IFS=.
    for o in $ip; do
        [ "$((10#$o))" -le 255 ] || return 1
    done
    return 0
}

[ -z "$SERVER" ]    && errors+=("--server is missing (dashboard server ip)")
[ -z "$USER_NAME" ] && errors+=("--user is missing (MQTT user)")
[ -z "$PASSWORD" ]  && errors+=("--pass is missing (MQTT password)")
case "$USER_NAME$PASSWORD" in *$'\n'*) errors+=("--user / --pass can't contain a newline") ;; esac
if [ -n "$SERVER" ] && ! valid_ipv4 "$SERVER"; then
    errors+=("--server '$SERVER' is not a valid IPv4 address (expected e.g. 10.10.0.10)")
fi

if [ ${#errors[@]} -gt 0 ]; then
    echo "error:" >&2
    for e in "${errors[@]}"; do echo "  - $e" >&2; done
    echo >&2
    usage >&2
    exit 1
fi

if [ "$(id -u)" -ne 0 ] && [ -z "${RIGCONTROL_SKIP_ROOT_CHECK:-}" ]; then
    echo "error: run as root, e.g. ... | sudo bash -s -- --server ... --user ... --pass ..." >&2
    exit 1
fi

if ! command -v curl >/dev/null 2>&1; then
    echo "error: curl is required (sudo apt install -y curl)" >&2
    exit 1
fi

echo "== RigControl agent install =="
echo "server: $SERVER   user: $USER_NAME"

echo "== downloading agent files to $WORK_DIR =="
mkdir -p "$WORK_DIR" || { echo "error: cannot create $WORK_DIR" >&2; exit 1; }
failed=0
for f in "${FILES[@]}"; do
    if curl -fsSL --retry 3 --connect-timeout 15 -o "$WORK_DIR/$f" "$RAW_BASE/$f" && [ -s "$WORK_DIR/$f" ]; then
        printf '  ok      %-34s %s bytes\n' "$f" "$(wc -c < "$WORK_DIR/$f")"
    else
        printf '  FAILED  %s (%s/%s)\n' "$f" "$RAW_BASE" "$f" >&2
        rm -f "$WORK_DIR/$f"
        failed=1
    fi
done
if [ "$failed" -ne 0 ]; then
    echo "error: some files could not be downloaded, nothing was installed" >&2
    exit 1
fi

echo "== all ${#FILES[@]} files downloaded to $WORK_DIR =="

echo "== setting server, user and password in rigcontrol-agent-local.sh =="
LOCAL_SH="$WORK_DIR/rigcontrol-agent-local.sh"
RC_SERVER="$SERVER" RC_USER="$USER_NAME" RC_PASS="$PASSWORD" awk '
    /^BROKER_HOST=/ { print "BROKER_HOST=" ENVIRON["RC_SERVER"]; h++; next }
    /^BROKER_USER=/ { print "BROKER_USER=" ENVIRON["RC_USER"];   u++; next }
    /^BROKER_PASS=/ { print "BROKER_PASS=" ENVIRON["RC_PASS"];   p++; next }
    { print }
    END { if (h != 1 || u != 1 || p != 1) exit 3 }
' "$LOCAL_SH" > "$LOCAL_SH.new"
if [ $? -ne 0 ]; then
    rm -f "$LOCAL_SH.new"
    echo "error: could not find exactly one BROKER_HOST / BROKER_USER / BROKER_PASS line in rigcontrol-agent-local.sh" >&2
    exit 1
fi
mv "$LOCAL_SH.new" "$LOCAL_SH"
echo "  BROKER_HOST=$SERVER"
echo "  BROKER_USER=$USER_NAME"
echo "  BROKER_PASS=(set)"

echo
echo "confirm details:"
grep -E '^BROKER_(HOST|USER|PASS)=' "$LOCAL_SH" | sed 's/^/  /'
echo

TTY_FD_OPEN=0
ask() {
    # ask "<question>" -> 0 for yes, 1 for no. --yes skips the question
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

if ! ask "continue will install ?"; then
    echo "cancelled, nothing installed (files are in $WORK_DIR)"
    exit 0
fi

echo "== installing python and ca-certificates (apt update; apt install -y python3 python3-venv ca-certificates) =="
export DEBIAN_FRONTEND=noninteractive
echo "-- apt update"
if ! apt update; then
    echo "error: 'apt update' failed" >&2
    exit 1
fi
echo "-- apt install -y python3 python3-venv ca-certificates"
if ! apt install -y python3 python3-venv ca-certificates; then
    echo "error: 'apt install -y python3 python3-venv ca-certificates' failed" >&2
    exit 1
fi
echo "== python install done =="

echo "== creating /etc/rigcontrol /var/lib/rigcontrol /run/rigcontrol =="
mkdir -p /etc/rigcontrol /var/lib/rigcontrol /run/rigcontrol || { echo "error: could not create the rigcontrol directories" >&2; exit 1; }

run_script() {
    # run_script <n> <total> <file> <what it does>
    echo "== [$1/$2] running $3 ($4) =="
    if ! ( cd "$WORK_DIR" && bash "./$3" ); then
        echo "error: $3 failed, stopping (files are in $WORK_DIR)" >&2
        exit 1
    fi
    echo "   $3 done"
}

run_script 1 4 rigcontrol-agent-local.sh "writes /etc/rigcontrol/rigcontrol-agent.conf"
run_script 2 4 rigcontrol_cmd.sh "writes /usr/local/bin/rigcontrol_cmd.sh"
run_script 3 4 rigcontrol_telemetry.sh "writes /usr/local/bin/rigcontrol_telemetry.py"
run_script 4 4 rigcontrol_agent.sh "writes /usr/local/bin/rigcontrol_agent.py"

echo
echo "next: rigcontrol_agent-service.sh (creates the python venv and the systemd service)"
echo "      the agent service will start / re-start the agent"
if ! ask "continue ?"; then
    echo "stopped before the agent service, the files above are installed but the agent was not started"
    echo "to finish later run: sudo bash $WORK_DIR/rigcontrol_agent-service.sh"
    exit 0
fi
echo "== running rigcontrol_agent-service.sh (venv + systemd service) =="
if ! ( cd "$WORK_DIR" && bash ./rigcontrol_agent-service.sh ); then
    echo "error: rigcontrol_agent-service.sh failed (files are in $WORK_DIR)" >&2
    exit 1
fi

echo "== verifying service status =="
if systemctl is-active --quiet rigcontrol-agent.service; then
    echo "rigcontrol-agent.service is active"
else
    echo "WARNING: rigcontrol-agent.service is NOT active - check 'sudo systemctl status rigcontrol-agent.service'" >&2
    exit 1
fi
echo "== install complete =="
