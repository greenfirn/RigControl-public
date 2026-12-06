################################################################################
# WARNING - FOR TESTING / EXPERIMENTAL PURPOSES ONLY
# OctaSpace gives a clear warning about mining outside of its own idle mining
# platform (idle jobs). A miner or other heavy workload started on a node any
# other way keeps running during a rental and takes the GPU, CPU or memory the
# renter paid for, and a node caught doing this can be taken off the marketplace.
# https://docs.octa.space/idle-jobs  (section: Do not run workloads outside idle jobs)
# Use at your own risk.
################################################################################
sudo tee /usr/local/bin/manual_stop_gpu.sh > /dev/null <<'EOF'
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
echo "MANUAL MINER STOP SCRIPT"
echo "========================================"
echo "[init] Loading configuration..."
MINER_CONF="/etc/rigcontrol/miner.conf"
API_CONF="/etc/rigcontrol/api.conf"
CFG_FILE="/etc/rigcontrol/rig-gpu.conf"
BASE_DIR="/opt/miners"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
case "$CFG_FILE" in
    *.json) RIG_GPU_JSON="$CFG_FILE" ;;
    *) RIG_GPU_JSON="${CFG_FILE%.conf}.json" ;;
esac
if [[ -f "$BASE_DIR/miner_paths.env" ]]; then
    echo "[init] Loading miner paths from: $BASE_DIR/miner_paths.env"
    source "$BASE_DIR/miner_paths.env"
else
    echo "[init] WARNING: miner_paths.env not found at $BASE_DIR/miner_paths.env"
    echo "[init] Miner binary locations may not be set correctly"
fi
[[ -f "$CFG_FILE" || -f "$RIG_GPU_JSON" ]] || {
    echo "Missing rig config: neither $CFG_FILE nor $RIG_GPU_JSON exists"
    exit 1
}
[[ -f "$MINER_CONF" ]] || echo "No miner.conf ( $MINER_CONF ), not needed while MINER_LATEST_VERSIONS is on ( the default ) or the flightsheet sets the version"
for f in \
    "$SCRIPT_DIR/lib/00-get_rig_conf.sh" \
    "$SCRIPT_DIR/lib/02-load_configs.sh" \
    "$SCRIPT_DIR/lib/04-algo_config.sh"
do
    [[ -f "$f" ]] || { echo "Missing include: $f"; exit 1; }
    source "$f"
done
SERVICE_TYPE="gpu"
RESET_OC=$(get_rig_conf "RESET_OC" "0")
RESET_OC="${RESET_OC//\"/}"
RESET_OC="${RESET_OC,,}"
: "${RESET_OC:=false}"
: "${POWER_LIMIT:=}"
echo "Miner Name:      $MINER_NAME"
echo "Screen Session:  $SERVICE_TYPE"
echo "Reset GPU on stop: $RESET_OC"
echo "========================================"
is_miner_alive() {
    local pid_file="/run/rigcontrol/${SERVICE_TYPE}_miner.pid"
    [[ -f "$pid_file" ]] || return 1
    local pid
    pid=$(cat "$pid_file" 2>/dev/null)
    [[ -n "$pid" ]] || return 1
    ps -p "$pid" > /dev/null 2>&1
}
kill_by_pid() {
    local pid_file="/run/rigcontrol/${SERVICE_TYPE}_miner.pid"
    if [[ -f "$pid_file" ]]; then
        local miner_pid=$(cat "$pid_file")
        if ps -p "$miner_pid" > /dev/null 2>&1; then
            echo "[$(date)] Sending Ctrl+C (SIGINT) to miner process group (PGID: $miner_pid)..."
            kill -2 -- "-$miner_pid" 2>/dev/null
            local waited=0
            while [[ $waited -lt 10 ]]; do
                if ! ps -p "$miner_pid" > /dev/null 2>&1; then
                    echo "[$(date)] Miner exited gracefully after ${waited}s"
                    break
                fi
                sleep 1
                ((waited++))
            done
            if ps -p "$miner_pid" > /dev/null 2>&1; then
                echo "[$(date)] Miner not responding to SIGINT after 10s - sending SIGKILL..."
                kill -9 -- "-$miner_pid" 2>/dev/null
                sleep 1
                pkill -P "$miner_pid" 2>/dev/null 2>&1 || true
                echo "[$(date)] Miner process group $miner_pid terminated (forcefully)"
            fi
        fi
        rm -f "$pid_file"
    fi
}
stop_miner() {
    echo "[$(date)] Stopping $SERVICE_TYPE miner..."
    local pid_file="/run/rigcontrol/${SERVICE_TYPE}_miner.pid"
    if ! is_miner_alive; then
        echo "[$(date)] No running $SERVICE_TYPE process found - nothing to stop."
        rm -f "$pid_file"
    else
        local miner_pid=$(cat "$pid_file")
        kill_by_pid
        echo "[$(date)] Verifying cleanup..."
        if ps -p "$miner_pid" > /dev/null 2>&1; then
            echo "[$(date)] WARNING: Miner process still exists! Waiting 5s before retrying kill_by_pid..."
            sleep 5
            kill_by_pid
            if ps -p "$miner_pid" > /dev/null 2>&1; then
                echo "[$(date)] WARNING: Miner process still exists after retry!"
            else
                echo "[$(date)] Miner process cleaned up successfully after retry."
                rm -f "$pid_file"
            fi
        else
            echo "[$(date)] Miner process cleaned up successfully."
            rm -f "$pid_file"
        fi
    fi
    if [[ "${RESET_OC,,}" == "true" ]]; then
        echo "[$(date)] Resetting GPU clocks and power limits..."
        /usr/local/bin/gpu_reset_poststop.sh "$POWER_LIMIT"
    fi
    echo "[$(date)] Final sleep 2 seconds..."
    sleep 2
    echo "========================================"
    echo "MINER STOPPED SUCCESSFULLY"
    echo "========================================"
}
if is_miner_alive; then
    miner_pid=$(cat "/run/rigcontrol/${SERVICE_TYPE}_miner.pid")
    echo "Miner is currently running (PID: $miner_pid)"
else
    echo "Miner is not currently running."
    echo "check for orphaned miner process"
fi
stop_miner
EOF
sudo chmod +x /usr/local/bin/manual_stop_gpu.sh
