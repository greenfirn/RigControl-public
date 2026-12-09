#!/usr/bin/env bash
# renames the miner services in /etc/rigcontrol/rigcontrol-agent.conf on this worker: docker_events_cpu|gpu|aux -> miner-control_cpu|gpu|aux
# in the commented example lines ( #GPU_SERVICE_NAME=docker_events_gpu.service ) and in an active CPU_ / GPU_ / AUX_SERVICE_NAME value
#   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/update-service-names.sh | sudo bash
#   ... | sudo bash -s -- --dry-run      show the changed lines, change nothing
#   ... | sudo bash -s -- --restart      also restart rigcontrol-agent ( and rigcontrol_watchdog when it is running ) so the new names are reported
# the old file is kept next to it as rigcontrol-agent.conf.bak-names-<date>. does not touch the services themselves ( see Miner-scripts/Miner-control, --rm-old )
set -Eeuo pipefail
CONF="${RIGCONTROL_CONF:-/etc/rigcontrol/rigcontrol-agent.conf}"
DRY=0; RESTART=0
for a in "$@"; do
    case "$a" in
        --dry-run) DRY=1 ;;
        --restart) RESTART=1 ;;
        *) echo "use --dry-run and / or --restart"; exit 1 ;;
    esac
done
[ -f "$CONF" ] || { echo "$CONF not found, install the agent first"; exit 1; }
NEW="$(mktemp)"
trap 'rm -f "$NEW"' EXIT
sed -E 's/docker_events_(cpu|gpu|aux)/miner-control_\1/g' "$CONF" > "$NEW"
if cmp -s "$CONF" "$NEW"; then
    echo "no docker_events_* service names in $CONF, nothing to change"
else
    echo "changed lines in $CONF:"
    diff <(grep -n "" "$CONF") <(grep -n "" "$NEW") | grep '^>' | sed 's/^> /  /' || true
    if [ "$DRY" -eq 1 ]; then
        echo "dry run, nothing written"
        exit 0
    fi
    BAK="$CONF.bak-names-$(date +%Y%m%d-%H%M%S)"
    cp -p "$CONF" "$BAK"
    cat "$NEW" > "$CONF"
    echo "written, old file kept as $BAK"
fi
if [ "$RESTART" -eq 1 ] && [ "$DRY" -eq 0 ]; then
    systemctl restart rigcontrol-agent && echo "restarted rigcontrol-agent"
    if systemctl is-active --quiet rigcontrol_watchdog 2>/dev/null; then
        systemctl restart rigcontrol_watchdog && echo "restarted rigcontrol_watchdog"
    fi
else
    echo "restart the agent ( sudo systemctl restart rigcontrol-agent ) to report the new names"
fi
