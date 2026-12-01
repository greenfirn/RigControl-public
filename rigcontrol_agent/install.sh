<<<<<<< HEAD
#!/usr/bin/env bash
# RigControl agent master install script (ubuntu workers)
#
#   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh | sudo bash -s -- --server 10.10.0.10 --user admin --pass 'YOUR_MQTT_PASSWORD'
#
# --server  dashboard server (MQTT broker) IPv4 address
# --user    MQTT user
# --pass    MQTT password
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

usage() {
    cat <<USAGE
usage: sudo bash install.sh --server <dashboard ip> --user <mqtt user> --pass <mqtt password>

  --server   dashboard server (MQTT broker) IPv4 address, e.g. 10.10.0.10
  --user     MQTT user
  --pass     MQTT password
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
echo "(download test only, the install steps are not added yet)"
=======
# test
>>>>>>> c52396c8c575db6d5dcc8bf221ae9d0dc4977b58
