################################################################################
# WARNING - FOR TESTING / EXPERIMENTAL PURPOSES ONLY
# OctaSpace gives a clear warning about mining outside of its own idle mining
# platform (idle jobs). A miner or other heavy workload started on a node any
# other way keeps running during a rental and takes the GPU, CPU or memory the
# renter paid for, and a node caught doing this can be taken off the marketplace.
# https://docs.octa.space/idle-jobs  (section: Do not run workloads outside idle jobs)
# Use at your own risk.
################################################################################
sudo tee /usr/local/bin/manual_start_gpu.sh > /dev/null <<'EOF'
#!/bin/bash
################################################################################
# WARNING - FOR TESTING / EXPERIMENTAL PURPOSES ONLY
# OctaSpace gives a clear warning about mining outside of its own idle mining
# platform (idle jobs). A miner or other heavy workload started on a node any
# other way keeps running during a rental and takes the GPU, CPU or memory the
# renter paid for, and a node caught doing this can be taken off the marketplace.
# https://docs.octa.space/idle-jobs  (section: Do not run workloads outside idle jobs)
# Use at your own risk.
################################################################################
set -Eeuo pipefail
shopt -s inherit_errexit
echo "========================================"
echo "MANUAL MINER START SCRIPT"
echo "========================================"
echo "[init] Loading configuration..."
CFG_FILE="/etc/rigcontrol/rig-gpu.conf"
BASE_DIR="/opt/miners"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
echo "[init] CFG_FILE=$CFG_FILE"
echo "[init] BASE_DIR=$BASE_DIR"
echo "[init] SCRIPT_DIR=$SCRIPT_DIR"
mkdir -p "$BASE_DIR"
: "${MAX_LOG_BYTES:=10485760}"
: "${LOG_CHECK_INTERVAL:=60}"
case "$CFG_FILE" in
    *.json) RIG_GPU_JSON="$CFG_FILE" ;;
    *) RIG_GPU_JSON="${CFG_FILE%.conf}.json" ;;
esac
if [[ ! -f "$CFG_FILE" && ! -f "$RIG_GPU_JSON" ]]; then
    echo "Missing rig config: neither $CFG_FILE nor $RIG_GPU_JSON exists"
    exit 1
fi
for f in \
    "$SCRIPT_DIR/lib/00-get_rig_conf.sh" \
    "$SCRIPT_DIR/lib/01-miner_install.sh" \
    "$SCRIPT_DIR/lib/02-load_configs.sh" \
    "$SCRIPT_DIR/lib/03-cpu_threads.sh" \
    "$SCRIPT_DIR/lib/04-algo_config.sh"
do
    [[ -f "$f" ]] || { echo "Missing include: $f"; exit 1; }
    source "$f"
done
APPLY_OC=$(get_rig_conf "APPLY_OC" "0")
RESET_OC=$(get_rig_conf "RESET_OC" "0")
APPLY_OC="${APPLY_OC//\"/}"
RESET_OC="${RESET_OC//\"/}"
APPLY_OC="${APPLY_OC,,}"
RESET_OC="${RESET_OC,,}"
: "${APPLY_OC:=false}"
: "${RESET_OC:=false}"
echo "[oc] APPLY_OC: $APPLY_OC"
echo "[oc] RESET_OC: $RESET_OC"
# The miner api host / port come from the flightsheet ( api_host / api_port of the item ), the api command line is already part of the miner command.
API_HOST=""; API_PORT=0
if [[ -f "$RIG_GPU_JSON" ]] && command -v jq > /dev/null 2>&1; then
    _api_h=$(jq -r '.items[0].api_host // empty' "$RIG_GPU_JSON" 2>/dev/null || true)
    _api_p=$(jq -r '.items[0].api_port // empty' "$RIG_GPU_JSON" 2>/dev/null || true)
    if [[ "$_api_p" =~ ^[0-9]+$ && "$_api_p" -gt 0 ]]; then
        API_PORT="$_api_p"
        API_HOST="${_api_h:-127.0.0.1}"
    fi
fi
ARGS="${ARGS//%CPU_THREADS%/$CPU_THREADS}"
ARGS="${ARGS//%CPU_AFFINITY%/$CPU_AFFINITY}"
if [[ -n "$WARTHOG_TARGET" ]]; then
    ARGS="${ARGS//%WARTHOG_TARGET%/$WARTHOG_TARGET}"
fi
ARGS="${ARGS//%WORKER_NAME%/$WORKER_NAME}"
MINER_COMMAND="${MINER_COMMAND//%CPU_THREADS%/$CPU_THREADS}"
MINER_COMMAND="${MINER_COMMAND//%CPU_AFFINITY%/$CPU_AFFINITY}"
if [[ -n "$WARTHOG_TARGET" ]]; then
    MINER_COMMAND="${MINER_COMMAND//%WARTHOG_TARGET%/$WARTHOG_TARGET}"
fi
MINER_COMMAND="${MINER_COMMAND//%WORKER_NAME%/$WORKER_NAME}"
WALLET="${WALLET//%WORKER_NAME%/$WORKER_NAME}"
PASS="${PASS//%WORKER_NAME%/$WORKER_NAME}"
POOL="${POOL//%WORKER_NAME%/$WORKER_NAME}"

SERVICE_TYPE="gpu"
echo "========================================"
echo "STARTUP CONFIGURATION SUMMARY"
echo "========================================"
echo "Miner Name:      $MINER_NAME"
echo "Screen Session:  $SERVICE_TYPE"
echo "Worker Name:     $WORKER_NAME"
echo "API:             $API_HOST:$API_PORT"
echo "Wallet:          $WALLET"
echo "Pool:            $POOL"
echo "Apply GPU OC:    $APPLY_OC"
echo "Reset GPU on Stop: $RESET_OC"
echo "========================================"
START_CMD=$(get_start_cmd "$MINER_NAME")
echo "[debug] START_CMD: $START_CMD"
check_api_health() {
    if [[ "$API_PORT" -eq 0 ]]; then
        return 0
    fi
    if timeout 2 bash -c "echo > /dev/tcp/$API_HOST/$API_PORT" 2>/dev/null; then
        return 0
    else
        return 1
    fi
}
is_miner_alive() {
    local pid_file="/run/rigcontrol/${SERVICE_TYPE}_miner.pid"
    [[ -f "$pid_file" ]] || return 1
    local pid
    pid=$(cat "$pid_file" 2>/dev/null)
    [[ -n "$pid" ]] || return 1
    ps -p "$pid" > /dev/null 2>&1
}
start_miner() {
    local pid_file="/run/rigcontrol/${SERVICE_TYPE}_miner.pid"
    local LOG_FILE="/run/rigcontrol/${SERVICE_TYPE}_miner.log"
    if is_miner_alive; then
        echo "[$(date)] Miner already running for $SERVICE_TYPE (PID: $(cat "$pid_file"))"
        echo "[$(date)] To view output: tail -f $LOG_FILE"
        return 0
    elif [[ -f "$pid_file" ]]; then
        echo "[$(date)] Stale PID file found for $SERVICE_TYPE - cleaning up..."
        rm -f "$pid_file"
        echo "[$(date)] Starting fresh miner after cleanup..."
    fi
    if [[ "${APPLY_OC,,}" == "true" ]]; then
        OC_TARGET="${ALGO:-}"
        if [[ -z "$OC_TARGET" || "$OC_TARGET" == "0" ]]; then
            OC_TARGET="${CUSTOM_MINER:-}"
        fi
        if [[ -n "$OC_TARGET" && "$OC_TARGET" != "0" ]]; then
            echo "[$(date)] Applying GPU clocks for '$OC_TARGET'..."
            /usr/local/bin/gpu_apply_ocs.sh "$OC_TARGET"
        else
            echo "[$(date)] Applying GPU clocks skipped - no ALGO or CUSTOM_MINER name available."
        fi
    fi
    echo "[$(date)] Starting $SERVICE_TYPE..."
    echo "[$(date)] API: $API_HOST:$API_PORT"
    echo "[$(date)] Full Command: $START_CMD"
    if [[ "$API_PORT" -gt 0 ]]; then
        echo "[$(date)] Running in API mode (health checks enabled)"
    else
        echo "[$(date)] Running in no-API mode (no known API integration for this miner - health checks disabled; use CUSTOM_MINER_PROCESS_NAME / CUSTOM_MINER_LOG_PATH telemetry log-scraping instead if needed)"
    fi
    mkdir -p /run/rigcontrol
    rm -f "$LOG_FILE"
    setsid bash -c \
        'echo "Miner starting at $(date)"; \
         echo "API: '"$API_HOST:$API_PORT"'"; \
         trap '\''echo "Miner exiting at $(date)"; rm -f "'"$pid_file"'"'\'' EXIT; \
         ( while true; do \
             sleep '"$LOG_CHECK_INTERVAL"'; \
             sz=$(stat -c%s "'"$LOG_FILE"'" 2>/dev/null || echo 0); \
             if [ "$sz" -gt '"$MAX_LOG_BYTES"' ]; then \
                 tail -c '"$MAX_LOG_BYTES"' "'"$LOG_FILE"'" > "'"$LOG_FILE"'.tmp" 2>/dev/null && cat "'"$LOG_FILE"'.tmp" > "'"$LOG_FILE"'" && rm -f "'"$LOG_FILE"'.tmp"; \
             fi; \
           done ) & \
         '"$START_CMD"' 2>&1 | tee -a "'"$LOG_FILE"'"' \
        < /dev/null &
    echo $! > "$pid_file"
    sleep 3
    if is_miner_alive; then
        local miner_pid=$(cat "$pid_file")
        echo "[$(date)] Miner started (PID: $miner_pid)"
        if [[ "$API_PORT" -gt 0 ]]; then
            echo "[$(date)] Waiting for API to start (max 30 seconds)..."
            local max_wait=30
            local waited=0
            while [[ $waited -lt $max_wait ]]; do
                if check_api_health; then
                    echo "[$(date)] API is up and running"
                    break
                fi
                sleep 1
                ((waited++))
            done
            if [[ $waited -ge $max_wait ]]; then
                echo "[$(date)] WARNING: API did not respond after $max_wait seconds"
            fi
        else
            echo "[$(date)] API disabled, skipping health check"
        fi
        echo "[$(date)] ARGS/OCS: $ARGS"
        echo "[$(date)] To view miner output: tail -f $LOG_FILE"
        echo "========================================"
        echo "MINER STARTED SUCCESSFULLY"
        echo "========================================"
        return 0
    else
        echo "[$(date)] ERROR: Failed to start miner process!"
        if [[ -f "$pid_file" ]]; then
            local miner_pid=$(cat "$pid_file")
            echo "[$(date)] Found PID file with PID: $miner_pid"
            if ps -p "$miner_pid" > /dev/null 2>&1; then
                echo "[$(date)] Process $miner_pid is running but health check failed"
            fi
        fi
        return 1
    fi
}
echo "Starting miner..."
start_miner
EOF
sudo chmod +x /usr/local/bin/manual_start_gpu.sh
