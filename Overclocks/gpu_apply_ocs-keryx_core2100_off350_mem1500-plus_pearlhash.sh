sudo tee /usr/local/bin/gpu_apply_ocs.sh > /dev/null <<'EOF'
#!/bin/bash
# gpu_apply_ocs.sh <algo_name> / <custom miner name>
# Generated from the dashboard's Overclock module - edit there, not by hand.
# Note: a row's Algorithm field can list multiple comma-separated algo names
# (e.g. keryxhash,keryx-miner,keryx-minerx) - they're combined into one case
# pattern below, joined by '|', so they all share this row's OC settings.

ALGO="${1:-}"
if [[ -z "$ALGO" ]]; then
    echo "Usage: $0 <algo_name>"
    exit 1
fi

ALGO_LOWER=$(echo "$ALGO" | tr '[:upper:]' '[:lower:]')

case "$ALGO_LOWER" in
    keryxhash|keryx-miner|keryx-minerx)
        CORE=2100
        CORE_OFFSET=350
        MEM=0
        MEM_OFFSET=1500
        POWER_LIMIT=0
        FAN_MODE="none"
        FAN_VALUE=""
        echo "Copying escrow.cert into place for keryx-miner..."
        if cp -v --update=none /escrow.cert /opt/miners/custom/keryx-miner/current/; then
            echo "escrow.cert: success, file exists at /opt/miners/custom/keryx-miner/current/escrow.cert"
        else
            echo "escrow.cert: copy failed"
        fi
        ;;
    pearlhash)
        CORE=2550
        CORE_OFFSET=325
        MEM=7001
        MEM_OFFSET=0
        POWER_LIMIT=0
        FAN_MODE="none"
        FAN_VALUE=""
        ;;
    *)
        echo "No OC profile defined for algo '$ALGO' - add a row for it in the dashboard's Overclock module"
        exit 1
        ;;
esac

echo "Setting GPU OC for algo '$ALGO': core=$CORE (+$CORE_OFFSET) mem=$MEM (+$MEM_OFFSET) power_limit=$POWER_LIMIT fan=$FAN_MODE:$FAN_VALUE"
py-nvtool --setmem "$MEM"
py-nvtool --setmemoffset "$MEM_OFFSET"
py-nvtool --setcore "$CORE"
py-nvtool --setcoreoffset "$CORE_OFFSET"
if [[ -n "$POWER_LIMIT" ]]; then
    py-nvtool --setpl "$POWER_LIMIT"
fi
if [[ "$FAN_MODE" == "percent" ]]; then
    # fan-curve.service polls temps and re-asserts its OWN fan speed on its own
    # schedule - left running, it fights (and eventually overrides) the static
    # percent we're about to set, so stop it first whenever this algo wants a
    # fixed percent instead of the curve. Waits (up to 5s, checking every 0.25s)
    # for systemd to actually report it inactive before running py-nvtool below -
    # `systemctl stop` returns as soon as the stop is REQUESTED, not once the
    # daemon has actually exited, so running --setfan immediately after could still
    # race a curve poll that's already in flight and get overwritten right after.
    if systemctl is-active --quiet fan-curve.service 2>/dev/null; then
        echo "Fan mode is 'percent' - stopping fan-curve.service so it doesn't override the fan percent..."
        systemctl stop fan-curve.service
        for _ in $(seq 1 20); do
            systemctl is-active --quiet fan-curve.service 2>/dev/null || break
            sleep 0.25
        done
    fi
fi
if [[ "$FAN_MODE" == "percent" ]]; then
    py-nvtool --setfan "$FAN_VALUE"
fi


# fan-curve.service is installed ONCE, separately (Fan-control/py-nvtool/install_fan-curve.sh) -
# this only ever updates its --curve value in place, and only restarts the already-running daemon
# when that value actually changed, instead of rewriting/bouncing the whole service on every single
# miner (re)start regardless of whether the curve differs from before.
if [[ "$FAN_MODE" == "curve" ]]; then
    FAN_SVC=/etc/systemd/system/fan-curve.service
    if [[ -f "$FAN_SVC" ]]; then
        CURRENT_CURVE=$(sed -n 's/.*--curve "\([^"]*\)".*/\1/p' "$FAN_SVC")
        if [[ "$CURRENT_CURVE" != "$FAN_VALUE" ]]; then
            echo "Fan curve changed - updating fan-curve.service and restarting it..."
            sed -i "s|--curve \"[^\"]*\"|--curve \"$FAN_VALUE\"|" "$FAN_SVC"
            systemctl daemon-reload
            systemctl restart fan-curve.service
        fi
    else
        echo "WARNING: fan-curve.service is not installed - run Fan-control/py-nvtool/install_fan-curve.sh once to set it up, then re-apply OC"
    fi
fi
EOF
sudo chmod +x /usr/local/bin/gpu_apply_ocs.sh
