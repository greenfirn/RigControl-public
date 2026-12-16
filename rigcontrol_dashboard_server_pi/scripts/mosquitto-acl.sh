#!/bin/bash
# broker topic rules (ACL): every worker can only use its own topics. optional step after require certificates
# run it on the dashboard server:
#   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh | sudo bash
#   ... | sudo bash -s -- --dashboard NAME[,NAME]   certificate names of dashboard servers, full access to rigcontrol/# (default rigcontrol-dashboard)
#   ... | sudo bash -s -- --full NAME[,NAME]        certificate names of other clients that keep access to every topic (for example homeassistant,zigbee2mqtt)
#   ... | sudo bash -s -- --off                     remove the rules again
# the broker then takes the user name from the client certificate (use_identity_as_username) and an acl file allows a worker
# rigcontrol/<its certificate name>/# and reads of rigcontrol/all/cmd and rigcontrol/all/check
# needs require_certificate true in mosquitto.conf. if the broker does not start afterwards the old mosquitto.conf is put back
# see guides/mosquitto-acl.md
set -e
DASH="rigcontrol-dashboard"; FULL=""; OFF=0
while [ $# -gt 0 ]; do
    case "$1" in
        --dashboard) DASH="${2:-}"; shift 2 ;;
        --full) FULL="${2:-}"; shift 2 ;;
        --off) OFF=1; shift ;;
        -h|--help) sed -n 2,12p "$0" 2>/dev/null; exit 0 ;;
        *) echo "unknown option: $1 (use --dashboard, --full or --off)"; exit 1 ;;
    esac
done
SRV=""
for d in "${SRV_DIR:-}" "$PWD" "$HOME/rigcontrol-server" /home/*/rigcontrol-server /root/rigcontrol-server; do
    [ -n "$d" ] && [ -f "$d/mosquitto/config/mosquitto.conf" ] && { SRV="$d"; break; }
done
[ -n "$SRV" ] || { echo "no rigcontrol-server folder found, set SRV_DIR=/path/to/rigcontrol-server"; exit 1; }
CONF="$SRV/mosquitto/config/mosquitto.conf"
ACL="$SRV/mosquitto/config/acl"
BAK="$CONF.bak-acl-$(date +%Y%m%d-%H%M%S)"
restart_check() {
    ( cd "$SRV" && docker compose restart mosquitto >/dev/null 2>&1 ) || return 1
    sleep 4
    [ "$(docker inspect -f '{{.State.Running}}' mosquitto 2>/dev/null)" = "true" ] || return 1
    ! docker logs --tail 20 mosquitto 2>&1 | grep -q -i "error"
}
if [ "$OFF" = 1 ]; then
    cp -p "$CONF" "$BAK"
    sed -i '/^use_identity_as_username true/d; /^acl_file /d' "$CONF"
    restart_check || { cp -p "$BAK" "$CONF"; ( cd "$SRV" && docker compose restart mosquitto >/dev/null 2>&1 ); echo "the broker did not start, the old mosquitto.conf is back"; exit 1; }
    echo "the rules are off, the broker was restarted (the acl file is kept: $ACL)"
    exit 0
fi
grep -q '^require_certificate true' "$CONF" || { echo "require_certificate true is not on in $CONF, finish the certificate steps first"; exit 1; }
for v in "$DASH" "$FULL"; do
    case "$v" in *[!A-Za-z0-9._,-]*) echo "bad name: $v (letters, digits, . _ - and commas only)"; exit 1 ;; esac
done
[ -n "$DASH" ] || { echo "--dashboard needs a name"; exit 1; }
{
    echo "# written by mosquitto-acl.sh, see guides/mosquitto-acl.md"
    echo "# dashboard server certificates: every rigcontrol topic"
    for n in $(echo "$DASH" | tr ',' ' '); do
        echo "user $n"
        echo "topic readwrite rigcontrol/#"
    done
    if [ -n "$FULL" ]; then
        echo
        echo "# other clients that keep access to every topic"
        for n in $(echo "$FULL" | tr ',' ' '); do
            echo "user $n"
            echo "topic readwrite #"
        done
    fi
    echo
    echo "# every other client, normally a worker: its own topics (the user name is its certificate name) and the broadcasts"
    echo "pattern readwrite rigcontrol/%u/#"
    echo "pattern read rigcontrol/all/cmd"
    echo "pattern read rigcontrol/all/check"
} > "$ACL"
if [ -f "$SRV/mosquitto/config/passwd" ]; then
    chown --reference="$SRV/mosquitto/config/passwd" "$ACL" 2>/dev/null || true
    chmod --reference="$SRV/mosquitto/config/passwd" "$ACL" 2>/dev/null || chmod 644 "$ACL"
else
    chmod 644 "$ACL"
fi
cp -p "$CONF" "$BAK"
sed -i '/^use_identity_as_username true/d; /^acl_file /d' "$CONF"
sed -i '0,/^listener /s//acl_file \/mosquitto\/config\/acl\n\nlistener /' "$CONF"
sed -i '0,/^require_certificate true/s//require_certificate true\nuse_identity_as_username true/' "$CONF"
echo "backup: $BAK"
if restart_check; then
    echo "done. every worker now uses only rigcontrol/<its name>/..., check that they show online and that a command runs."
    echo "back out: f=\$(mktemp); curl -fsSL \"https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh\" -o \"\$f\" && echo \"\$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '\$2==\"rigcontrol_dashboard_server_pi/scripts/mosquitto-acl.sh\" {print \$1}')  \$f\" | sha256sum -c - && sudo bash \"\$f\" --off; rc=\$?; rm -f \"\$f\"; (exit \$rc)"
else
    cp -p "$BAK" "$CONF"
    ( cd "$SRV" && docker compose restart mosquitto >/dev/null 2>&1 ) || true
    echo "the broker did not start with the rules, the old mosquitto.conf is back (see: docker logs mosquitto)"
    exit 1
fi
