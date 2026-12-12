################################################################################
# WARNING - FOR TESTING / EXPERIMENTAL PURPOSES ONLY
# OctaSpace gives a clear warning about mining outside of its own idle mining
# platform (idle jobs). A miner or other heavy workload started on a node any
# other way keeps running during a rental and takes the GPU, CPU or memory the
# renter paid for, and a node caught doing this can be taken off the marketplace.
# https://docs.octa.space/idle-jobs  (section: Do not run workloads outside idle jobs)
# On OctaSpace run the miner as an idle job instead: Miner-scripts/Container-images ( miner container images ).
# Use at your own risk.
################################################################################
sudo tee /usr/local/bin/miner-control.sh.new > /dev/null <<'EOF'
#!/bin/bash
################################################################################
# WARNING - FOR TESTING / EXPERIMENTAL PURPOSES ONLY
# OctaSpace gives a clear warning about mining outside of its own idle mining
# platform (idle jobs). A miner or other heavy workload started on a node any
# other way keeps running during a rental and takes the GPU, CPU or memory the
# renter paid for, and a node caught doing this can be taken off the marketplace.
# https://docs.octa.space/idle-jobs  (section: Do not run workloads outside idle jobs)
# On OctaSpace run the miner as an idle job instead: Miner-scripts/Container-images ( miner container images ).
# Use at your own risk.
################################################################################
set -Eeuo pipefail
shopt -s inherit_errexit
: "${MINER_CONTROL_CONF:=/etc/rigcontrol/miner-control.conf}"
if [[ -f "$MINER_CONTROL_CONF" ]]; then
    source "$MINER_CONTROL_CONF"
    echo "[init] Loaded $MINER_CONTROL_CONF"
else
    echo "[init] No $MINER_CONTROL_CONF, using defaults / service Environment values"
fi
: "${POWER_LIMIT:=}"
: "${DOCKER:=true}"
: "${PODMAN:=false}"
SHUTDOWN_REQUESTED=0
: "${IDLE_CONFIRM_LOOPS:=7}"
: "${MAX_LOG_BYTES:=10485760}"
: "${LOG_CHECK_INTERVAL:=10}"
: "${ALWAYS_LOGS:=true}"
: "${LOG_EVENTS:=false}"
: "${MINER_STOP_CALL_LIMIT:=2}"
: "${MINER_START_CALL_LIMIT:=1}"
: "${OC_START_CALL_LIMIT:=1}"
: "${OC_STOP_CALL_LIMIT:=1}"
: "${SCRIPT_START_CALL_LIMIT:=1}"
: "${SCRIPT_STOP_CALL_LIMIT:=1}"
: "${DOCKER_IDLE_STOP_CALL_EVENTS:=init,start,create,unpause,restart}"
: "${DOCKER_IDLE_START_CALL_EVENTS:=kill,destroy,remove,stop,die,died,pause}"
: "${DOCKER_WATCH_STOP_CALL_EVENTS:=kill,destroy,remove,stop,die,died,pause}"
: "${DOCKER_WATCH_START_CALL_EVENTS:=start,unpause,restart}"
: "${PODMAN_IDLE_STOP_CALL_EVENTS:=init,start,create,unpause,restart}"
: "${PODMAN_IDLE_START_CALL_EVENTS:=kill,destroy,remove,stop,die,died,pause}"
: "${PODMAN_WATCH_STOP_CALL_EVENTS:=kill,destroy,remove,stop,die,died,pause}"
: "${PODMAN_WATCH_START_CALL_EVENTS:=start,unpause,restart}"
: "${SCREEN_SESSION:=true}"
: "${MINER_START_STOP:=true}"
: "${OC_ALGO:=}"
: "${RESET_OC_ON_IDLE:=false}"
: "${RESET_POWER_LIMIT:=}"
: "${START_SCRIPT:=}"
: "${STOP_SCRIPT:=}"
_reset_pl() { if [[ "${RESET_OC_ON_IDLE,,}" == "true" && -n "$RESET_POWER_LIMIT" ]]; then echo "$RESET_POWER_LIMIT"; else echo "$POWER_LIMIT"; fi; }
kill_tree() {
    local sig="$1" pid="$2" c
    for c in $(pgrep -P "$pid" 2>/dev/null); do
        kill_tree "$sig" "$c"
    done
    kill "-$sig" "$pid" 2>/dev/null || true
}
kill_children() {
    local sig="$1" c
    for c in $(pgrep -P $$ 2>/dev/null); do
        kill_tree "$sig" "$c"
    done
}
handle_signal() {
    local sig=$1
    echo "$(date): Received signal $sig - initiating graceful shutdown..."
    SHUTDOWN_REQUESTED=1
    echo "$(date): Stopping miner if running..."
    stop_miner || true

    kill_children TERM
    sleep 0.3
    kill_children KILL
    exit 0
}
trap 'handle_signal TERM' TERM
trap 'handle_signal INT' INT
trap 'handle_signal HUP' HUP
BASE_DIR="/opt/miners"
readonly BASE_DIR
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
echo "[init] SCRIPT_DIR=$SCRIPT_DIR"
echo "[init] BASE_DIR=$BASE_DIR"
mkdir -p "$BASE_DIR"
: "${PODMAN_IN_DOCKER_CONTAINER:=}"
ctr() {
    local e="$1"; shift
    if [[ "$e" == podman && -n "$PODMAN_IN_DOCKER_CONTAINER" ]]; then
        docker exec "$PODMAN_IN_DOCKER_CONTAINER" podman "$@"
    else
        "$e" "$@"
    fi
}

: "${OC_FILE:?OC_FILE is not set}"
CFG_FILE="$OC_FILE"
export CFG_FILE
case "$CFG_FILE" in
    *.json) RIG_GPU_JSON="$CFG_FILE" ;;
    *) RIG_GPU_JSON="${CFG_FILE%.conf}.json" ;;
esac
if [[ ! -f "$CFG_FILE" && ! -f "$RIG_GPU_JSON" ]]; then
    if [[ "${MINER_START_STOP,,}" == "false" ]]; then
        echo "No rig config ( $CFG_FILE / $RIG_GPU_JSON ), MINER_START_STOP=false - running with the miner-control.conf settings only"
    else
        echo "Missing rig config: neither $CFG_FILE nor $RIG_GPU_JSON exists"
        echo "set MINER_START_STOP false to run the miner-control.conf settings without a flightsheet"
        exit 1
    fi
fi

: "${MINER_CONF:=/etc/rigcontrol/miner.conf}"
STANDALONE=""
if [[ -f "$SCRIPT_DIR/lib/00-get_rig_conf.sh" ]]; then
    source "$SCRIPT_DIR/lib/00-get_rig_conf.sh"
elif [[ "${MINER_START_STOP,,}" == "false" ]]; then
    STANDALONE=1
    get_rig_conf() { echo ""; }
    echo "[init] no miner scripts ( $SCRIPT_DIR/lib ) and MINER_START_STOP=false - running from miner-control.conf only, no flightsheet"
else
    echo "Missing include: $SCRIPT_DIR/lib/00-get_rig_conf.sh ( the miner scripts )"
    echo "set MINER_START_STOP false to run miner-control without the miner scripts, using the miner-control.conf settings only"
    exit 1
fi
# MINER_START_STOP false ( conf or flightsheet ): no miner is started, so the miner install / versions, cpu threads, algo and api checks are skipped.
NO_MINER_MODE=""
_ms="$(get_rig_conf "MC_MINER_START_STOP" "0" || true)"
[[ "${_ms:-$MINER_START_STOP}" == [Ff][Aa][Ll][Ss][Ee] ]] && NO_MINER_MODE=1
TOTAL_THREADS=0; CPU_THREADS=0; AUTOFILL_CPU=""; WARTHOG_TARGET=""
if [[ -n "$STANDALONE" ]]; then
    NO_MINER_MODE=1
    INCLUDES=()
    MINER_NAME=""; CUSTOM_MINER=""; MINER_BIN=""; MINER_COMMAND=""; ARGS=""; WALLET=""; PASS=""; POOL=""; ALGO=""; TEMPLATE=""; WORKER_NAME=""
    for _v in $(echo "MC_ENGINE MC_ALWAYS_LOGS MC_SCREEN_SESSION MC_MINER_START_STOP MC_RESET_OC_ON_IDLE MC_OC_ALGO MC_RESET_POWER_LIMIT MC_START_SCRIPT MC_STOP_SCRIPT PODMAN_DOCKER TARGET_IMAGE TARGET_CONTAINER IGNORE_IMAGE IGNORE_CONTAINER IGNORE_IMAGE_STARTS_WITH IGNORE_CONTAINER_STARTS_WITH TARGET_IMAGE_STARTS_WITH TARGET_CONTAINER_STARTS_WITH"); do printf -v "$_v" ''; done
elif [[ -n "$NO_MINER_MODE" ]]; then
    echo "[init] MINER_START_STOP=false - skipping the miner install, miner versions, cpu threads, algo and api checks"
    INCLUDES=("$SCRIPT_DIR/lib/02-load_configs.sh")
else
    [[ -f "$MINER_CONF" ]] || echo "No miner.conf ( $MINER_CONF ), not needed while MINER_LATEST_VERSIONS is on ( the default ) or the flightsheet sets the version"
    INCLUDES=("$SCRIPT_DIR/lib/01-miner_install.sh" "$SCRIPT_DIR/lib/02-load_configs.sh" "$SCRIPT_DIR/lib/03-cpu_threads.sh" "$SCRIPT_DIR/lib/04-algo_config.sh")
fi
for f in "${INCLUDES[@]}"; do
    [[ -f "$f" ]] || { echo "Missing include: $f"; exit 1; }
    source "$f"
done
# Flightsheet lists ( comma separated ) replace the matching docker list from the conf, when filled.
# TARGET_IMAGE / TARGET_CONTAINER = watch, IGNORE_IMAGE / IGNORE_CONTAINER = ignored ( contains ). Empty = the conf list stays.
_fs_list_override() {
    local var="$1" val="${2:-}" a
    [[ -z "$val" ]] && return 0
    if [[ ! "$val" =~ ^[A-Za-z0-9._/:@,-]+$ ]]; then
        echo "$(date): flightsheet value for $var ignored ( only letters, digits . _ / : @ - and commas allowed ): $val"
        return 0
    fi
    IFS=, read -ra a <<< "$val"
    declare -ga "$var=()"
    local -n _dst="$var"
    _dst=("${a[@]}")
    unset -n _dst
    echo "$(date): flightsheet sets $var = ${a[*]}"
}
# Engine: the flightsheet's ENGINE ( docker / podman ) switches watching to that engine only, empty = the conf DOCKER / PODMAN.
# The lists below are those of that engine ( with the conf: podman only when only PODMAN is on, otherwise docker ).
case "${MC_ENGINE:-}" in
    docker) DOCKER=true; PODMAN=false; _FS_ENGINE=DOCKER; echo "$(date): flightsheet sets engine = docker" ;;
    podman) DOCKER=false; PODMAN=true; _FS_ENGINE=PODMAN; echo "$(date): flightsheet sets engine = podman" ;;
    "")
        _FS_ENGINE=DOCKER
        [[ "$PODMAN" == "true" && "$DOCKER" != "true" ]] && _FS_ENGINE=PODMAN ;;
    *) echo "$(date): flightsheet value for ENGINE ignored ( docker or podman ): $MC_ENGINE"
       _FS_ENGINE=DOCKER
       [[ "$PODMAN" == "true" && "$DOCKER" != "true" ]] && _FS_ENGINE=PODMAN ;;
esac
_fs_list_override "${_FS_ENGINE}_WATCH_IMAGES" "${TARGET_IMAGE:-}"
_fs_list_override "${_FS_ENGINE}_WATCH_CONTAINERS" "${TARGET_CONTAINER:-}"
_fs_list_override "${_FS_ENGINE}_IGNORED_IMAGES" "${IGNORE_IMAGE:-}"
_fs_list_override "${_FS_ENGINE}_IGNORED_CONTAINERS" "${IGNORE_CONTAINER:-}"
_fs_list_override "${_FS_ENGINE}_WATCH_IMAGES_STARTS_WITH" "${TARGET_IMAGE_STARTS_WITH:-}"
_fs_list_override "${_FS_ENGINE}_WATCH_CONTAINERS_STARTS_WITH" "${TARGET_CONTAINER_STARTS_WITH:-}"
_fs_list_override "${_FS_ENGINE}_IGNORED_IMAGES_STARTS_WITH" "${IGNORE_IMAGE_STARTS_WITH:-}"
_fs_list_override "${_FS_ENGINE}_IGNORED_CONTAINERS_STARTS_WITH" "${IGNORE_CONTAINER_STARTS_WITH:-}"
if [[ "$_FS_ENGINE" == PODMAN && -n "${PODMAN_DOCKER:-}" ]]; then
    if [[ "$PODMAN_DOCKER" =~ ^[A-Za-z0-9._-]+$ ]]; then
        PODMAN_IN_DOCKER_CONTAINER="$PODMAN_DOCKER"
        echo "$(date): flightsheet sets PODMAN_IN_DOCKER_CONTAINER = $PODMAN_DOCKER"
    else
        echo "$(date): flightsheet value for PODMAN_DOCKER ignored ( only letters, digits . _ - allowed ): $PODMAN_DOCKER"
    fi
fi
# Flightsheet true / false and value settings replace the conf values when filled.
_fs_bool_override() {
    local var="$1" val="${2:-}"
    [[ -z "$val" ]] && return 0
    if [[ "$val" == true || "$val" == false ]]; then
        printf -v "$var" '%s' "$val"
        echo "$(date): flightsheet sets $var = $val"
    else
        echo "$(date): flightsheet value for $var ignored ( true or false ): $val"
    fi
}
_fs_bool_override ALWAYS_LOGS "${MC_ALWAYS_LOGS:-}"
_fs_bool_override SCREEN_SESSION "${MC_SCREEN_SESSION:-}"
_fs_bool_override MINER_START_STOP "${MC_MINER_START_STOP:-}"
_fs_bool_override RESET_OC_ON_IDLE "${MC_RESET_OC_ON_IDLE:-}"
for _pair in "START_SCRIPT:${MC_START_SCRIPT:-}" "STOP_SCRIPT:${MC_STOP_SCRIPT:-}"; do
    _n="${_pair%%:*}"; _v="${_pair#*:}"
    [[ -z "$_v" ]] && continue
    if [[ "$_v" =~ ^(/[A-Za-z0-9._@:+-]+)+$ ]]; then printf -v "$_n" '%s' "$_v"; echo "$(date): flightsheet sets $_n = $_v"
    else echo "$(date): flightsheet value for $_n ignored ( absolute path, letters digits . _ @ : + - / only ): $_v"; fi
done
if [[ -n "${MC_OC_ALGO:-}" ]]; then
    if [[ "$MC_OC_ALGO" =~ ^[A-Za-z0-9._-]+$ ]]; then OC_ALGO="$MC_OC_ALGO"; echo "$(date): flightsheet sets OC_ALGO = $OC_ALGO"
    else echo "$(date): flightsheet value for OC_ALGO ignored ( letters, digits . _ - only ): $MC_OC_ALGO"; fi
fi
if [[ -n "${MC_RESET_POWER_LIMIT:-}" ]]; then
    if [[ "$MC_RESET_POWER_LIMIT" =~ ^[0-9]+$ ]]; then RESET_POWER_LIMIT="$MC_RESET_POWER_LIMIT"; echo "$(date): flightsheet sets RESET_POWER_LIMIT = $RESET_POWER_LIMIT"
    else echo "$(date): flightsheet value for RESET_POWER_LIMIT ignored ( whole number ): $MC_RESET_POWER_LIMIT"; fi
fi
CTRS=()
[[ "$DOCKER" == "true" ]] && CTRS+=(docker)
[[ "$PODMAN" == "true" ]] && CTRS+=(podman)
if [[ ${#CTRS[@]} -eq 0 ]]; then
    echo "[init] DOCKER and PODMAN are both false - no container watching, miner runs while this service is active"
fi
for c in "${CTRS[@]}"; do
    need="$c"
    [[ "$c" == podman && -n "$PODMAN_IN_DOCKER_CONTAINER" ]] && need=docker
    command -v "$need" > /dev/null 2>&1 || { echo "[init] $need needed for $c but not installed"; exit 1; }
done
[[ -n "$PODMAN_IN_DOCKER_CONTAINER" ]] && echo "[init] podman runs inside the docker container $PODMAN_IN_DOCKER_CONTAINER"
[[ ${#CTRS[@]} -gt 0 ]] && echo "[init] Watching: ${CTRS[*]}"
: "${API_CONF:=/etc/rigcontrol/api.conf}"
PORTS_CONF="$API_CONF"
unset API_PORT API_HOST
API_LOOKUP_NAME="$MINER_NAME"
if [[ -n "${CUSTOM_MINER:-}" && "$CUSTOM_MINER" != "0" ]]; then
    API_LOOKUP_NAME="$CUSTOM_MINER"
fi
: "${AGENT_CONF:=/etc/rigcontrol/rigcontrol-agent.conf}"
_read_agent_conf_val() {
    local key="$1"
    [[ -f "$AGENT_CONF" ]] || return 0
    grep -E "^${key}=" "$AGENT_CONF" | tail -n1 | cut -d= -f2- || true
}

for _sw in DOCKER_IGNORED_IMAGES_STARTS_WITH DOCKER_IGNORED_CONTAINERS_STARTS_WITH DOCKER_WATCH_CONTAINERS_STARTS_WITH DOCKER_WATCH_IMAGES_STARTS_WITH PODMAN_IGNORED_IMAGES_STARTS_WITH PODMAN_IGNORED_CONTAINERS_STARTS_WITH PODMAN_WATCH_CONTAINERS_STARTS_WITH PODMAN_WATCH_IMAGES_STARTS_WITH; do
    declare -p "$_sw" > /dev/null 2>&1 || declare -a "$_sw=()"
done
declare -p DOCKER_IGNORED_IMAGES > /dev/null 2>&1 || DOCKER_IGNORED_IMAGES=()
declare -p DOCKER_IGNORED_CONTAINERS > /dev/null 2>&1 || DOCKER_IGNORED_CONTAINERS=()
declare -p PODMAN_IGNORED_CONTAINERS > /dev/null 2>&1 || PODMAN_IGNORED_CONTAINERS=()
declare -p PODMAN_IGNORED_IMAGES > /dev/null 2>&1 || PODMAN_IGNORED_IMAGES=()
if [[ -n "$NO_MINER_MODE" ]]; then
    API_PORT=0; API_HOST=""
else
MINER_LOOKUP_BASE=$(echo "$API_LOOKUP_NAME" | sed -E 's/-linux-x86_64$//I; s/-[0-9][0-9A-Za-z_.]*$//')
MINER_UPPER=$(printf '%s' "$MINER_LOOKUP_BASE" | tr '[:lower:]' '[:upper:]' | tr -c '[:alnum:]' '_')
[[ "$MINER_UPPER" == "T_REX" ]] && MINER_UPPER="TREX"
MINER_API_PORT_VAR="${MINER_UPPER}_API_PORT"
MINER_API_HOST_VAR="${MINER_UPPER}_API_HOST"
if [[ ! -f "$PORTS_CONF" ]]; then
    echo "[api] WARNING: $PORTS_CONF not found"
else
    echo "[api] Loading API settings from $PORTS_CONF"
    source "$PORTS_CONF"
fi
_API_PORT_SRC="$PORTS_CONF"
_API_HOST_SRC="$PORTS_CONF"
_AGENT_OVERRIDE_PORT="$(_read_agent_conf_val "$MINER_API_PORT_VAR")"
if [[ -n "$_AGENT_OVERRIDE_PORT" ]]; then
    printf -v "$MINER_API_PORT_VAR" '%s' "$_AGENT_OVERRIDE_PORT"
    _API_PORT_SRC="$AGENT_CONF"
    echo "[api] $MINER_API_PORT_VAR=$_AGENT_OVERRIDE_PORT (from $AGENT_CONF, overrides $PORTS_CONF)"
fi
_AGENT_OVERRIDE_HOST="$(_read_agent_conf_val "$MINER_API_HOST_VAR")"
if [[ -n "$_AGENT_OVERRIDE_HOST" ]]; then
    printf -v "$MINER_API_HOST_VAR" '%s' "$_AGENT_OVERRIDE_HOST"
    _API_HOST_SRC="$AGENT_CONF"
    echo "[api] $MINER_API_HOST_VAR=$_AGENT_OVERRIDE_HOST (from $AGENT_CONF, overrides $PORTS_CONF)"
fi
if [[ -n "${!MINER_API_PORT_VAR:-}" ]]; then
    API_PORT="${!MINER_API_PORT_VAR}"
    echo "[api] Found specific API_PORT: $MINER_API_PORT_VAR=$API_PORT (from $_API_PORT_SRC)"
else
    AGENT_CONF_PORT="$(_read_agent_conf_val "$MINER_API_PORT_VAR")"
    if [[ -n "$AGENT_CONF_PORT" ]]; then
        API_PORT="$AGENT_CONF_PORT"
        echo "[api] Found specific API_PORT: $MINER_API_PORT_VAR=$API_PORT (from $AGENT_CONF, not in $PORTS_CONF)"
    else
        API_PORT=0
        echo "[api] No $MINER_API_PORT_VAR found in $PORTS_CONF or $AGENT_CONF, API disabled"
    fi
fi
if [[ -n "${!MINER_API_HOST_VAR:-}" ]]; then
    API_HOST="${!MINER_API_HOST_VAR}"
    echo "[api] Found specific API_HOST: $MINER_API_HOST_VAR=$API_HOST (from $_API_HOST_SRC)"
else
    AGENT_CONF_HOST="$(_read_agent_conf_val "$MINER_API_HOST_VAR")"
    if [[ -n "$AGENT_CONF_HOST" ]]; then
        API_HOST="$AGENT_CONF_HOST"
        echo "[api] Found specific API_HOST: $MINER_API_HOST_VAR=$API_HOST (from $AGENT_CONF, not in $PORTS_CONF)"
    else
        API_HOST=""
        echo "[api] No $MINER_API_HOST_VAR found in $PORTS_CONF or $AGENT_CONF"
    fi
fi
if [[ "$API_PORT" -ne 0 && -z "$API_HOST" ]]; then
    echo "[api] WARNING: no API host for $API_LOOKUP_NAME in $PORTS_CONF or $AGENT_CONF, API disabled"
    API_PORT=0
fi
echo "[api] Final API settings for $API_LOOKUP_NAME:"
echo "[api]   API_HOST=$API_HOST"
echo "[api]   API_PORT=$API_PORT"
fi
add_api_flags() {
    local miner_name="$1"
    local api_host="$2"
    local api_port="$3"
    local current_args="$4"
    if [[ "$api_port" -eq 0 ]]; then
        echo "$current_args"
        return
    fi
    case "$miner_name" in
        "xmrig"|"xmrig-cpu"|"xmrig-gpu")
            echo "$current_args --http-host=$api_host --http-port=$api_port"
            ;;
        "rigel")
            echo "$current_args --api-bind $api_host:$api_port"
            ;;
        "srbminer"|"srbminer-cpu"|"srbminer-gpu"|"srbminer-multi")
            echo "$current_args --api-enable --api-port $api_port"
            ;;
        "lolminer")
            echo "$current_args --apiport $api_port --apihost $api_host"
            ;;
        "wildrig"|"wildrig-multi"|"wildrig-ng")
            echo "$current_args --api-port $api_port"
            ;;
        "gminer")
            echo "$current_args --api $api_port"
            ;;
        "bzminer")
            echo "$current_args --http_port $api_port --http_address $api_host"
            ;;
        "onezerominer")
            echo "$current_args --api-port $api_port"
            ;;
        "t-rex")
            echo "$current_args --api-bind $api_host:$api_port"
            ;;
        "teamredminer")
            echo "$(date): teamredminer API flags added"
            echo "$current_args --api_listen=$api_host:$api_port"
            ;;
        "nbminer")
            echo "$current_args --api $api_host:$api_port"
            ;;
        "keryx-miner"|"keryx_miner")
            echo "$current_args"
            ;;
        *)
            echo "[api] Miner '$miner_name' has no known API integration (unknown/custom miner) - starting without API flags, no API health check possible. If this miner exposes no stats API at all, telemetry log-scraping is the fallback for monitoring it instead (see CUSTOM_MINER_PROCESS_NAME / CUSTOM_MINER_LOG_PATH in rigcloud_telemetry.py)." >&2
            echo "$current_args"
            ;;
    esac
}
if [[ -n "$AUTOFILL_CPU" ]]; then
    ARGS="${ARGS//%CPU_THREADS%/$AUTOFILL_CPU}"
else
    ARGS="${ARGS//%CPU_THREADS%/$CPU_THREADS}"
fi
if [[ -n "$WARTHOG_TARGET" ]]; then
    ARGS="${ARGS//%WARTHOG_TARGET%/$WARTHOG_TARGET}"
fi
ARGS="${ARGS//%WORKER_NAME%/$WORKER_NAME}"
WALLET="${WALLET//%WORKER_NAME%/$WORKER_NAME}"
PASS="${PASS//%WORKER_NAME%/$WORKER_NAME}"
POOL="${POOL//%WORKER_NAME%/$WORKER_NAME}"

if [[ "$API_PORT" -gt 0 ]]; then
    if [[ -n "${CUSTOM_MINER:-}" && "$CUSTOM_MINER" != "0" ]]; then
        ARGS=$(add_api_flags "$API_LOOKUP_NAME" "$API_HOST" "$API_PORT" "$ARGS")
    else
        MINER_COMMAND=$(add_api_flags "$API_LOOKUP_NAME" "$API_HOST" "$API_PORT" "$MINER_COMMAND")
    fi
fi
START_CMD=""
[[ -n "$MINER_BIN" ]] && START_CMD=$(get_start_cmd "$MINER_NAME")
case "$OC_FILE" in
    *rig-gpu*) SERVICE_TYPE="gpu" ;;
    *rig-cpu*) SERVICE_TYPE="cpu" ;;
    *rig-aux*) SERVICE_TYPE="aux" ;;
esac
check_api_health() {
    if [[ "$API_PORT" -eq 0 ]]; then
        return 0
    fi
    return 0
}
kill_by_pid() {
    local pid_file="/run/rigcontrol/${SERVICE_TYPE}_miner.pid"
    if [[ -f "$pid_file" ]]; then
        local miner_pid=$(cat "$pid_file")
        if ps -p "$miner_pid" > /dev/null 2>&1; then
            echo "$(date): WARNING: Miner process still alive after screen quit - forcing kill (PID: $miner_pid)..."
            kill -15 "$miner_pid" 2>/dev/null
            sleep 2
            if ps -p "$miner_pid" > /dev/null 2>&1; then
                echo "$(date): Miner not responding to SIGTERM - sending SIGKILL..."
                kill -9 "$miner_pid" 2>/dev/null
                sleep 1
            fi
            pkill -P "$miner_pid" 2>/dev/null 2>&1 || true
            echo "$(date): Miner process $miner_pid terminated (forcefully)"
        fi
        rm -f "$pid_file"
    fi
}
is_docker_running() {
    local c
    for c in "${CTRS[@]}"; do
        ctr "$c" ps > /dev/null 2>&1 || return 1
    done
    return 0
}
WATCH_MODE=0
for _w in DOCKER_WATCH_CONTAINERS DOCKER_WATCH_IMAGES PODMAN_WATCH_CONTAINERS PODMAN_WATCH_IMAGES DOCKER_WATCH_CONTAINERS_STARTS_WITH DOCKER_WATCH_IMAGES_STARTS_WITH PODMAN_WATCH_CONTAINERS_STARTS_WITH PODMAN_WATCH_IMAGES_STARTS_WITH; do
    declare -p "$_w" > /dev/null 2>&1 || declare -a "$_w=()"
    declare -n _wl="$_w"
    [[ ${#_wl[@]} -gt 0 ]] && WATCH_MODE=1
    unset -n _wl
done
# contains: a keyword anywhere in the image / container name, no case
_kw_match() {
    local text="${1,,}" kw
    shift
    for kw in "$@"; do
        [[ -n "$kw" && "$text" == *"${kw,,}"* ]] && return 0
    done
    return 1
}
# starts with: the image / container name begins with one of the values, no case
_sw_match() {
    local text="${1,,}" kw
    shift
    for kw in "$@"; do
        [[ -n "$kw" && "$text" == "${kw,,}"* ]] && return 0
    done
    return 1
}
should_ignore_image() {
    local image="$1" name="${2:-}" engine="${3:-docker}"
    local -n ignored="${engine^^}_IGNORED_IMAGES"
    local -n ignc="${engine^^}_IGNORED_CONTAINERS"
    local -n wcont="${engine^^}_WATCH_CONTAINERS"
    local -n wimg="${engine^^}_WATCH_IMAGES"
    local -n ignored_s="${engine^^}_IGNORED_IMAGES_STARTS_WITH"
    local -n ignc_s="${engine^^}_IGNORED_CONTAINERS_STARTS_WITH"
    local -n wcont_s="${engine^^}_WATCH_CONTAINERS_STARTS_WITH"
    local -n wimg_s="${engine^^}_WATCH_IMAGES_STARTS_WITH"
    if [[ -n "$image" ]]; then
        _kw_match "$image" "${ignored[@]}" && return 0
        _sw_match "$image" "${ignored_s[@]}" && return 0
    fi
    if [[ -n "$name" ]]; then
        _kw_match "$name" "${ignc[@]}" && return 0
        _sw_match "$name" "${ignc_s[@]}" && return 0
    fi
    if [[ $WATCH_MODE -eq 1 ]]; then
        # container list and image list both supplied: the container must match both
        # only one of them supplied: that one decides
        local has_c=0 has_i=0 m_c=0 m_i=0
        [[ ${#wcont[@]} -gt 0 || ${#wcont_s[@]} -gt 0 ]] && has_c=1
        [[ ${#wimg[@]} -gt 0 || ${#wimg_s[@]} -gt 0 ]] && has_i=1
        if [[ -n "$name" ]] && { _kw_match "$name" "${wcont[@]}" || _sw_match "$name" "${wcont_s[@]}"; }; then m_c=1; fi
        if [[ -n "$image" ]] && { _kw_match "$image" "${wimg[@]}" || _sw_match "$image" "${wimg_s[@]}"; }; then m_i=1; fi
        if [[ $has_c -eq 1 && $has_i -eq 1 ]]; then
            [[ $m_c -eq 1 && $m_i -eq 1 ]] && return 1
        elif [[ $has_c -eq 1 ]]; then
            [[ $m_c -eq 1 ]] && return 1
        elif [[ $has_i -eq 1 ]]; then
            [[ $m_i -eq 1 ]] && return 1
        fi
        return 0
    fi
    return 1
}
any_container_running() {
    local c containers=""
    for c in "${CTRS[@]}"; do
        while IFS= read -r line; do
            [[ -n "$line" ]] && containers+="$c|$line"$'\n'
        done < <(ctr "$c" ps --format "{{.Names}}:{{.Image}}" 2>/dev/null)
    done
    containers="${containers%$'\n'}"
    if [ -z "$containers" ]; then
        echo "$(date): No containers running"
        return 1
    fi
    while IFS= read -r container_info; do
        [[ -z "$container_info" ]] && continue
        local engine="${container_info%%|*}"
        container_info="${container_info#*|}"
        local container_name="${container_info%%:*}"
        local image_name="${container_info#*:}"
        if should_ignore_image "$image_name" "$container_name" "$engine"; then
            echo "$(date): Ignoring: $container_name with $image_name"
            continue
        fi
        echo "$(date): Found: $container_name with $image_name"
        return 0
    done <<< "$containers"
    echo "$(date): No non-ignored containers running"
    return 1
}
confirm_no_containers_running() {
    local loops=${1:-$IDLE_CONFIRM_LOOPS}
    local check_interval=${IDLE_CHECK_INTERVAL:-2}
    echo "$(date): Confirming no containers are running (checking $loops times, $check_interval second intervals)..."
    for ((i=1; i<=loops; i++)); do
        echo "$(date): No-container check $i/$loops..."
        if [[ $SHUTDOWN_REQUESTED -eq 1 ]]; then
            echo "$(date): Shutdown requested during confirmation, aborting..."
            return 1
        fi
        if ! is_docker_running; then
            echo "$(date): Container runtime not running → UNAVAILABLE → BREAKING (cannot confirm)"
            return 1
        fi
        if any_container_running; then
            echo "$(date): Containers found running → BREAKING (containers exist)"
            return 1
        else
            echo "$(date): No containers running → continue checking"
        fi
        if [ $i -lt $loops ]; then
            echo "$(date): Waiting $check_interval seconds for next check..."
            sleep $check_interval
        fi
    done
    echo "$(date): Confirmed no containers running after $loops consecutive checks"
    return 0
}
_evt_in() {
    local ev="${1,,}" list=",${2,,}," 
    list="${list// /}"
    [[ "$list" == *",$ev,"* ]]
}
process_docker_event() {
    local container_name="$1"
    local status="$2"
    local image="$3"
    local engine="${4:-docker}"
    local stop_ev start_ev _m=IDLE; [[ $WATCH_MODE -eq 1 ]] && _m=WATCH
    local _sv="${engine^^}_${_m}_STOP_CALL_EVENTS" _tv="${engine^^}_${_m}_START_CALL_EVENTS"
    echo "$(date): Docker event - Container: $container_name, Action: $status, Image: $image"
    if [[ $WATCH_MODE -eq 1 ]]; then
        stop_ev="${!_sv}"
        start_ev="${!_tv}"
        if _evt_in "$status" "$start_ev"; then
            echo "$(date): Watched container started ($container_name) → start_miner"
            start_miner || true
        elif _evt_in "$status" "$stop_ev"; then
            if [[ "$(_st_get custom)" == stopped ]]; then
                echo "$(date): Docker STOP event ($status) → already stopped, no counter"
                return 0
            fi
            echo "$(date): Docker STOP event ($status) → Checking if the watched container is gone..."
            sleep "${STOP_EVENT_DELAY:-3}"
            if any_container_running; then
                echo "$(date): Watched container still running → no action"
            elif confirm_no_containers_running $IDLE_CONFIRM_LOOPS; then
                echo "$(date): Confirmed no watched container running → stop_miner"
                stop_miner || true
            else
                echo "$(date): Watched container is back → no action"
            fi
        fi
        return 0
    fi
    stop_ev="${!_sv}"
    start_ev="${!_tv}"
    if _evt_in "$status" "$stop_ev"; then
        echo "$(date): ANY Docker START event ($status) → IMMEDIATE stop_miner"
        stop_miner || true
    elif _evt_in "$status" "$start_ev"; then
        if [[ "$(_st_get custom)" == started ]]; then
            echo "$(date): Docker STOP event ($status) → already started, no counter"
            return 0
        fi
        echo "$(date): Docker STOP event ($status) → Checking if all containers stopped..."
        sleep "${STOP_EVENT_DELAY:-3}"
        if confirm_no_containers_running $IDLE_CONFIRM_LOOPS; then
            echo "$(date): Confirmed no containers running → START miner"
            start_miner || true
        else
            echo "$(date): Containers still running → no action"
        fi
    else
        echo "$(date): Unhandled Docker action: $status for $container_name"
    fi
}
kill_by_pid_plain() {
    local pid_file="/run/rigcontrol/${SERVICE_TYPE}_miner.pid"
    if [[ -f "$pid_file" ]]; then
        local miner_pid=$(cat "$pid_file")
        if ps -p "$miner_pid" > /dev/null 2>&1; then
            echo "$(date): Sending Ctrl+C (SIGINT) to miner process group (PGID: $miner_pid)..."
            kill -2 -- "-$miner_pid" 2>/dev/null
            local waited=0
            while [[ $waited -lt 10 ]]; do
                if ! ps -p "$miner_pid" > /dev/null 2>&1; then
                    echo "$(date): Miner exited gracefully after ${waited}s"
                    break
                fi
                sleep 1
                ((waited++))
            done
            if ps -p "$miner_pid" > /dev/null 2>&1; then
                echo "$(date): Miner not responding to SIGINT after 10s - sending SIGKILL..."
                kill -9 -- "-$miner_pid" 2>/dev/null
                sleep 1
                pkill -P "$miner_pid" 2>/dev/null 2>&1 || true
                echo "$(date): Miner process group $miner_pid terminated (forcefully)"
            fi
        fi
    fi
    return 0
}
is_miner_alive() {
    local pid_file="/run/rigcontrol/${SERVICE_TYPE}_miner.pid"
    [[ -f "$pid_file" ]] || return 1
    local pid
    pid=$(cat "$pid_file" 2>/dev/null)
    [[ -n "$pid" ]] || return 1
    ps -p "$pid" > /dev/null 2>&1
}
start_miner_plain() {
    local pid_file="/run/rigcontrol/${SERVICE_TYPE}_miner.pid"
    local LOG_FILE="/run/rigcontrol/${SERVICE_TYPE}_miner.log"
    if is_miner_alive; then
        echo "$(date): Miner already running for $SERVICE_TYPE (PID: $(cat "$pid_file"))"
        echo "$(date): Miner output goes to this service's journal (journalctl -f)"
        return 0
    elif [[ -f "$pid_file" ]]; then
        echo "$(date): Stale PID file found for $SERVICE_TYPE - cleaning up..."
        stop_miner_plain || true
        echo "$(date): Starting fresh miner after cleanup..."
    fi
    if [[ "${APPLY_OC,,}" == "true" ]]; then
        OC_TARGET="${OC_ALGO:-${ALGO:-}}"
        if [[ -z "$OC_TARGET" || "$OC_TARGET" == "0" ]]; then
            OC_TARGET="${CUSTOM_MINER:-}"
        fi
        if [[ -n "$OC_TARGET" && "$OC_TARGET" != "0" ]]; then
            echo "$(date): Applying GPU clocks for '$OC_TARGET'..."
            /usr/local/bin/gpu_apply_ocs.sh "$OC_TARGET"
        else
            echo "$(date): Applying GPU clocks skipped - no ALGO or CUSTOM_MINER name available."
        fi
    fi
    echo "$(date): Starting $SERVICE_TYPE..."
    echo "$(date): API: $API_HOST:$API_PORT"
    echo "$(date): Command: $START_CMD"
    mkdir -p /run/rigcontrol
    if [[ "$API_PORT" -gt 0 && "${ALWAYS_LOGS,,}" != "true" ]]; then
        echo "$(date): Known miner with API - starting without log file (nothing reads it)"
        setsid bash -c \
            'echo "Miner starting at $(date)"; \
             echo "API: '"$API_HOST:$API_PORT"'"; \
             trap '\''echo "Miner exiting at $(date)"; rm -f "'"$pid_file"'"'\'' EXIT; \
             '"$START_CMD"'' \
            < /dev/null &
        echo $! > "$pid_file"
    else
        if [[ "$API_PORT" -gt 0 ]]; then
            echo "$(date): ALWAYS_LOGS enabled - starting with log file for easier review of miner output (API is still used for stats, this is redundant with the service journal but kept for consistency/override-ability)"
        else
            echo "$(date): No API for this miner - still writing $LOG_FILE (needed for log-scraping telemetry), in addition to the service journal"
        fi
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
    fi
    sleep 2
    if is_miner_alive; then
        local miner_pid=$(cat "$pid_file")
        echo "$(date): Miner started (PID: $miner_pid)"
        if [[ "$API_PORT" -gt 0 ]]; then
            echo "$(date): Waiting for API to start (max 30 seconds)..."
            local max_wait=30
            local waited=0
            while [[ $waited -lt $max_wait ]]; do
                if check_api_health; then
                    echo "$(date): API is up and running"
                    break
                fi
                sleep 1
                ((waited++))
            done
            if [[ $waited -ge $max_wait ]]; then
                echo "$(date): WARNING: API did not respond after $max_wait seconds"
            fi
        fi
        echo "$(date): ARGS/OCS: $ARGS"
        echo "$(date): To view miner output: journalctl -u <service-name> -f"
        return 0
    else
        echo "$(date): ERROR: Failed to start miner!"
        return 1
    fi
}
stop_miner_plain() {
    echo "$(date): Stopping $SERVICE_TYPE miner..."
    local pid_file="/run/rigcontrol/${SERVICE_TYPE}_miner.pid"
    if ! is_miner_alive; then
        echo "$(date): No running $SERVICE_TYPE process found - nothing to stop."
        rm -f "$pid_file"
        return 0
    fi
    local miner_pid=$(cat "$pid_file")
    kill_by_pid_plain
    if [[ "${RESET_OC,,}" == "true" ]]; then
        echo "$(date): Resetting GPU clocks and power limits..."
        /usr/local/bin/gpu_reset_poststop.sh "$(_reset_pl)"
    fi
    echo "$(date): Verifying cleanup..."
    if ps -p "$miner_pid" > /dev/null 2>&1; then
        echo "$(date): WARNING: Miner process still exists! Waiting 5s before retrying kill_by_pid..."
        sleep 5
        kill_by_pid_plain
        if ps -p "$miner_pid" > /dev/null 2>&1; then
            echo "$(date): WARNING: Miner process still exists after retry!"
            return 1
        else
            echo "$(date): Miner process cleaned up successfully after retry."
            rm -f "$pid_file"
        fi
    else
        echo "$(date): Miner process cleaned up successfully."
        rm -f "$pid_file"
    fi
    echo "$(date): Final sleep 2 seconds..."
    sleep 2
}
start_miner_screen() {
    if screen -list | grep -q "$SERVICE_TYPE"; then
        echo "$(date): Screen session exists for $SERVICE_TYPE - checking if miner is alive..."
        local pid_file="/run/rigcontrol/${SERVICE_TYPE}_miner.pid"
        if [[ -f "$pid_file" ]]; then
            local miner_pid=$(cat "$pid_file")
            if ps -p "$miner_pid" > /dev/null 2>&1; then
                echo "$(date): Miner already running in screen session: $SERVICE_TYPE"
                echo "$(date): To view: sudo screen -r $SERVICE_TYPE"
                return 0
            else
                echo "$(date): Miner process is dead but screen session exists - cleaning up..."
                stop_miner_screen || true
                echo "$(date): Starting fresh miner after cleanup..."
            fi
        else
            echo "$(date): Screen session exists but no PID file found - cleaning up..."
            stop_miner_screen || true
            echo "$(date): Starting fresh miner after cleanup..."
        fi
    fi
    if [[ "${APPLY_OC,,}" == "true" ]]; then
        OC_TARGET="${OC_ALGO:-${ALGO:-}}"
        if [[ -z "$OC_TARGET" || "$OC_TARGET" == "0" ]]; then
            OC_TARGET="${CUSTOM_MINER:-}"
        fi
        if [[ -n "$OC_TARGET" && "$OC_TARGET" != "0" ]]; then
            echo "$(date): Applying GPU clocks for '$OC_TARGET'..."
            /usr/local/bin/gpu_apply_ocs.sh "$OC_TARGET"
        else
            echo "$(date): Applying GPU clocks skipped - no ALGO or CUSTOM_MINER name available."
        fi
    fi
    echo "$(date): Starting $SERVICE_TYPE..."
    echo "$(date): API: $API_HOST:$API_PORT"
    echo "$(date): Command: $START_CMD"
    mkdir -p /run/rigcontrol
    if [[ "$API_PORT" -gt 0 && "${ALWAYS_LOGS,,}" != "true" ]]; then
        echo "$(date): Known miner with API - starting without log file (nothing reads it)"
        screen -fn -dmS "$SERVICE_TYPE" bash -c \
            'echo "Miner starting at $(date)"; \
             echo "API: '"$API_HOST:$API_PORT"'"; \
             echo "$$" > "'"/run/rigcontrol/${SERVICE_TYPE}_miner.pid"'"; \
             trap '\''echo "Miner exiting at $(date)"; rm -f "'"/run/rigcontrol/${SERVICE_TYPE}_miner.pid"'"'\'' EXIT; \
             '"$START_CMD"''
    else
        if [[ "$API_PORT" -gt 0 ]]; then
            echo "$(date): ALWAYS_LOGS enabled - starting with log file for easier review of miner output (API is still used for stats)"
        else
            echo "$(date): No API for this miner - starting with log file (needed for log-scraping telemetry)"
        fi
        if [[ "${START_CMD,,}" == *"keryx-miner "* ]]; then
            LOG_FILE="/run/rigcontrol/${SERVICE_TYPE}_miner.log"
            SCRAP_LOG="/run/rigcontrol/${SERVICE_TYPE}_miner.scrap.log"
            rm -f "$LOG_FILE" "$SCRAP_LOG"
            touch "$LOG_FILE"
            screen -fn -dmS "$SERVICE_TYPE" -L -Logfile "$SCRAP_LOG" bash -c \
                'stty rows 50 cols 250; \
                 echo "Miner starting at $(date)"; \
                 echo "API: '"$API_HOST:$API_PORT"'"; \
                 echo "$$" > "'"/run/rigcontrol/${SERVICE_TYPE}_miner.pid"'"; \
                 trap '\''echo "Miner exiting at $(date)"; rm -f "'"/run/rigcontrol/${SERVICE_TYPE}_miner.pid"'"'\'' EXIT; \
                 ( while true; do \
                     sed -u -r "s/\x1b\[[0-9]+;[0-9]+[Hf]/\n/g; s/\x1b\][^\x07]*\x07//g; s/\x1b[()][A-Za-z0-9]//g; s/\x1b\[\??[0-9;]*[a-zA-Z]//g" "'"$SCRAP_LOG"'" 2>/dev/null | grep -Pao "[0-9]{4}-[0-9]{2}-[0-9]{2}\s[0-9]{2}:[0-9]{2}:[0-9]{2}\sUTC\s\[[A-Z]+\s*\].*?(?=[0-9]{4}-[0-9]{2}-[0-9]{2}\s[0-9]{2}:[0-9]{2}:[0-9]{2}\sUTC\s\[|$)" 2>/dev/null | sed -r "s/ +$//" | awk '\''!seen[$0]++'\'' > "'"$LOG_FILE"'.tmp" 2>/dev/null && mv -f "'"$LOG_FILE"'.tmp" "'"$LOG_FILE"'"; \
                     sz=$(stat -c%s "'"$SCRAP_LOG"'" 2>/dev/null || echo 0); \
                     if [ "$sz" -gt '"$MAX_LOG_BYTES"' ]; then \
                         tail -c '"$MAX_LOG_BYTES"' "'"$SCRAP_LOG"'" > "'"$SCRAP_LOG"'.tmp" 2>/dev/null && cat "'"$SCRAP_LOG"'.tmp" > "'"$SCRAP_LOG"'" && rm -f "'"$SCRAP_LOG"'.tmp"; \
                     fi; \
                     sleep '"$LOG_CHECK_INTERVAL"'; \
                   done ) & \
                 '"$START_CMD"''
        else
            LOG_FILE="/run/rigcontrol/${SERVICE_TYPE}_miner.log"
            SCRAP_LOG="/run/rigcontrol/${SERVICE_TYPE}_miner.scrap.log"
            rm -f "$LOG_FILE" "$SCRAP_LOG"
            touch "$LOG_FILE"
            screen -fn -dmS "$SERVICE_TYPE" -L -Logfile "$SCRAP_LOG" bash -c \
                'stty rows 50 cols 250; \
                 echo "Miner starting at $(date)"; \
                 echo "API: '"$API_HOST:$API_PORT"'"; \
                 echo "$$" > "'"/run/rigcontrol/${SERVICE_TYPE}_miner.pid"'"; \
                 trap '\''echo "Miner exiting at $(date)"; rm -f "'"/run/rigcontrol/${SERVICE_TYPE}_miner.pid"'"'\'' EXIT; \
                 ( while true; do \
                     sed -u -r "s/\x1b\[[0-9]+;[0-9]+[Hf]/\n/g; s/\x1b\][^\x07]*\x07//g; s/\x1b[()][A-Za-z0-9]//g; s/\x1b\[\??[0-9;]*[a-zA-Z]//g" "'"$SCRAP_LOG"'" 2>/dev/null | tr -d "\r" | awk '\''!seen[$0]++'\'' > "'"$LOG_FILE"'.tmp" 2>/dev/null && mv -f "'"$LOG_FILE"'.tmp" "'"$LOG_FILE"'"; \
                     sz=$(stat -c%s "'"$SCRAP_LOG"'" 2>/dev/null || echo 0); \
                     if [ "$sz" -gt '"$MAX_LOG_BYTES"' ]; then \
                         tail -c '"$MAX_LOG_BYTES"' "'"$SCRAP_LOG"'" > "'"$SCRAP_LOG"'.tmp" 2>/dev/null && cat "'"$SCRAP_LOG"'.tmp" > "'"$SCRAP_LOG"'" && rm -f "'"$SCRAP_LOG"'.tmp"; \
                     fi; \
                     sleep '"$LOG_CHECK_INTERVAL"'; \
                   done ) & \
                 '"$START_CMD"''
        fi
    fi
    sleep 2
    if screen -list | grep -q "$SERVICE_TYPE"; then
        echo "$(date): Miner started in screen session: $SERVICE_TYPE"
        if [[ -f "/run/rigcontrol/${SERVICE_TYPE}_miner.pid" ]]; then
            local miner_pid=$(cat "/run/rigcontrol/${SERVICE_TYPE}_miner.pid")
            echo "$(date): Miner process PID: $miner_pid"
        fi
        if [[ "$API_PORT" -gt 0 ]]; then
            echo "$(date): Waiting for API to start (max 30 seconds)..."
            local max_wait=30
            local waited=0
            while [[ $waited -lt $max_wait ]]; do
                if check_api_health; then
                    echo "$(date): API is up and running"
                    break
                fi
                sleep 1
                ((waited++))
            done
            if [[ $waited -ge $max_wait ]]; then
                echo "$(date): WARNING: API did not respond after $max_wait seconds"
            fi
        fi
        echo "$(date): ARGS/OCS: $ARGS"
        echo "$(date): To view miner output: sudo screen -r $SERVICE_TYPE"
        return 0
    else
        echo "$(date): ERROR: Failed to start screen session!"
        return 1
    fi
}
stop_miner_screen() {
    echo "$(date): Stopping $SERVICE_TYPE miner..."
    if ! screen -list | grep -q "$SERVICE_TYPE"; then
        echo "$(date): No $SERVICE_TYPE screen session found - nothing to stop."
        return 0
    fi
    local pid_file="/run/rigcontrol/${SERVICE_TYPE}_miner.pid"
    echo "$(date): Sending Ctrl+C to screen session (lets the miner unwind/flush state and release its API port before we tear anything down)..."
    screen -S "$SERVICE_TYPE" -X stuff $'\003'
    echo "$(date): Waiting 8 seconds for graceful exit..."
    sleep 8
    if [[ -f "$pid_file" ]] && ps -p "$(cat "$pid_file")" > /dev/null 2>&1; then
        echo "$(date): Still running after Ctrl+C - sending clean quit to screen session..."
        screen -S "$SERVICE_TYPE" -X quit
        echo "$(date): Waiting 10 seconds for miner cleanup..."
        sleep 10
    else
        echo "$(date): Miner exited cleanly after Ctrl+C."
    fi
    if [[ -f "$pid_file" ]]; then
        local miner_pid=$(cat "$pid_file")
        if ps -p "$miner_pid" > /dev/null 2>&1; then
            echo "$(date): Miner still running after screen quit - using force cleanup..."
            kill_by_pid
        else
            echo "$(date): Miner exited cleanly after screen quit."
            rm -f "$pid_file"
        fi
    fi
    local screen_pids=$(pgrep -f "SCREEN.*$SERVICE_TYPE" 2>/dev/null || true)
    if [[ -n "$screen_pids" ]]; then
        echo "$(date): Cleaning up leftover screen processes..."
        kill -15 $screen_pids 2>/dev/null
        sleep 2
        kill -9 $screen_pids 2>/dev/null 2>&1 || true
    fi
    if [[ "${RESET_OC,,}" == "true" ]]; then
        echo "$(date): Resetting GPU clocks and power limits..."
        /usr/local/bin/gpu_reset_poststop.sh "$(_reset_pl)"
    fi
    echo "$(date): Verifying cleanup..."
    if screen -list | grep -q "$SERVICE_TYPE"; then
        echo "$(date): WARNING: Screen session still exists!"
        return 1
    else
        echo "$(date): Screen session cleaned up successfully."
    fi
    rm -f "$pid_file"
    echo "$(date): Final sleep 2 seconds..."
    sleep 2
}
is_miner_alive_any() { if [[ "${SCREEN_SESSION,,}" == "true" ]]; then screen -list | grep -q "$SERVICE_TYPE"; else is_miner_alive; fi; }
_start_miner_proc() { if [[ "${SCREEN_SESSION,,}" == "true" ]]; then start_miner_screen "$@"; else start_miner_plain "$@"; fi; }
_stop_miner_proc() { if [[ "${SCREEN_SESSION,,}" == "true" ]]; then stop_miner_screen "$@"; else stop_miner_plain "$@"; fi; }
# The event watchers run in background subshells, so the state is kept in files ( shared by all watchers, kept when a watcher restarts ).
MC_STATE_DIR="/run/rigcontrol"
mkdir -p "$MC_STATE_DIR" 2>/dev/null || true
_st_get() { local v=""; [[ -f "$MC_STATE_DIR/${SERVICE_TYPE}_mc_$1" ]] && v=$(< "$MC_STATE_DIR/${SERVICE_TYPE}_mc_$1"); echo "$v"; }
_st_set() { printf '%s' "$2" > "$MC_STATE_DIR/${SERVICE_TYPE}_mc_$1" 2>/dev/null || true; }
_st_set custom ""
_st_set oc_only 0
_st_set miner_stop_calls 0
_st_set oc_stop_calls 0
_st_set script_stop_calls 0
_st_set miner_start_calls 0
_st_set oc_start_calls 0
_st_set script_start_calls 0
_run_custom_script() {
    local label="$1" path="$2" event="$3" rc
    [[ -z "$path" ]] && return 0
    if [[ ! -f "$path" ]]; then
        echo "$(date): $label $path not found - skipped"
        return 0
    fi
    echo "$(date): Running $label $path ..."
    MINER_CONTROL_EVENT="$event" timeout 60 bash "$path"
    rc=$?
    if [[ $rc -eq 124 ]]; then echo "$(date): $label timed out after 60 s"
    elif [[ $rc -ne 0 ]]; then echo "$(date): $label failed (exit $rc)"
    else echo "$(date): $label done"; fi
    return 0
}
_apply_oc_algo() {
    echo "$(date): Applying GPU clocks for '$OC_ALGO' (OC_ALGO)..."
    /usr/local/bin/gpu_apply_ocs.sh "$OC_ALGO" || echo "$(date): gpu_apply_ocs.sh '$OC_ALGO' failed (exit $?)"
}
_call_ok() {
    local lim="${2:-1}" n
    [[ "$lim" -gt 0 && $SHUTDOWN_REQUESTED -eq 0 ]] || return 0
    n=$(_st_get "$1"); n=${n:-0}
    [[ $n -ge $lim ]] && return 1
    _st_set "$1" $((n+1))
    return 0
}
start_miner() {
    _st_set miner_stop_calls 0; _st_set oc_stop_calls 0; _st_set script_stop_calls 0
    _st_set custom started
    if _call_ok script_start_calls "$SCRIPT_START_CALL_LIMIT"; then
        _run_custom_script START_SCRIPT "$START_SCRIPT" start
    else
        echo "$(date): Script start call limit ( $SCRIPT_START_CALL_LIMIT ) reached - no START_SCRIPT"
    fi
    if [[ "${MINER_START_STOP,,}" == "true" ]]; then
        if [[ -n "$OC_ALGO" && "${APPLY_OC,,}" != "true" ]] && ! is_miner_alive_any; then
            if _call_ok oc_start_calls "$OC_START_CALL_LIMIT"; then _apply_oc_algo
            else echo "$(date): OC start call limit ( $OC_START_CALL_LIMIT ) reached - no OC profile apply"; fi
        fi
        if _call_ok miner_start_calls "$MINER_START_CALL_LIMIT"; then
            _start_miner_proc "$@"
        else
            echo "$(date): Miner start call limit ( $MINER_START_CALL_LIMIT ) reached - no miner start until the next miner stop"
        fi
    elif [[ -n "$OC_ALGO" ]]; then
        if _call_ok oc_start_calls "$OC_START_CALL_LIMIT"; then
            echo "$(date): MINER_START_STOP=false - no miner start, only the overclock profile"
            _apply_oc_algo
            _st_set oc_only 1
        else
            echo "$(date): OC start call limit ( $OC_START_CALL_LIMIT ) reached - no OC profile apply"
        fi
    fi
    return 0
}
stop_miner() {
    _st_set miner_start_calls 0; _st_set oc_start_calls 0; _st_set script_start_calls 0
    if [[ "${MINER_START_STOP,,}" == "true" ]]; then
        if _call_ok miner_stop_calls "$MINER_STOP_CALL_LIMIT"; then
            _stop_miner_proc "$@"
        else
            echo "$(date): Miner stop call limit ( $MINER_STOP_CALL_LIMIT ) reached - no miner stop until the next miner start"
        fi
        if [[ "${RESET_OC_ON_IDLE,,}" == "true" && "${RESET_OC,,}" != "true" ]]; then
            if _call_ok oc_stop_calls "$OC_STOP_CALL_LIMIT"; then
                echo "$(date): RESET_OC_ON_IDLE - resetting GPU clocks and power limits..."
                /usr/local/bin/gpu_reset_poststop.sh "$(_reset_pl)" || true
            else
                echo "$(date): OC stop call limit ( $OC_STOP_CALL_LIMIT ) reached - no OC reset"
            fi
        fi
    elif [[ "$(_st_get oc_only)" == 1 ]]; then
        if [[ "${RESET_OC,,}" == "true" || "${RESET_OC_ON_IDLE,,}" == "true" ]]; then
            if _call_ok oc_stop_calls "$OC_STOP_CALL_LIMIT"; then
                echo "$(date): MINER_START_STOP=false - no miner stop, resetting GPU clocks and power limits..."
                /usr/local/bin/gpu_reset_poststop.sh "$(_reset_pl)" || true
            else
                echo "$(date): OC stop call limit ( $OC_STOP_CALL_LIMIT ) reached - no OC reset"
            fi
        fi
    fi
    _st_set custom stopped
    if _call_ok script_stop_calls "$SCRIPT_STOP_CALL_LIMIT"; then
        _run_custom_script STOP_SCRIPT "$STOP_SCRIPT" stop
    else
        echo "$(date): Script stop call limit ( $SCRIPT_STOP_CALL_LIMIT ) reached - no STOP_SCRIPT"
    fi
    return 0
}
if [[ ${#CTRS[@]} -eq 0 ]]; then
    echo "$(date): No container watching → start_miner and keep it running until the service stops"
    start_miner || true
    while [[ $SHUTDOWN_REQUESTED -eq 0 ]]; do
        sleep 5 &
        wait $! 2>/dev/null || true
        if [[ $SHUTDOWN_REQUESTED -eq 0 && "${MINER_START_STOP,,}" == "true" ]] && ! is_miner_alive_any; then
            echo "$(date): Miner not running → restarting"
            _st_set miner_start_calls 0; _st_set oc_start_calls 0
            start_miner || true
        fi
    done
    echo "$(date): Performing final cleanup..."
    stop_miner || true
    exit 0
fi
echo "$(date): Performing initial Docker container check..."
if [[ $WATCH_MODE -eq 1 ]]; then
    if any_container_running; then
        echo "$(date): Watched container running at startup → start_miner"
        start_miner || true
    else
        echo "$(date): No watched container at startup → stop_miner"
        stop_miner || true
    fi
elif any_container_running; then
    echo "$(date): Containers found running at startup → stop_miner (do not start miner)"
    stop_miner || true
else
    echo "$(date): No containers running at startup → start_miner"
    start_miner || true
fi
watch_events() {
    local c="$1"
    echo "$(date): Connecting to $c events stream..."
    local fmt='{{.Type}} {{.Action}} {{.Actor.Attributes.name}} {{.Actor.Attributes.image}}'
    [[ "$c" == podman ]] && fmt='{{.Type}} {{.Status}} {{.Name}} {{.Image}}'
    ctr "$c" events --format "$fmt" 2>&1 | \
    while read -r type action name image; do
        if [[ $SHUTDOWN_REQUESTED -eq 1 ]]; then
            echo "$(date): Shutdown requested, breaking event loop..."
            break
        fi
        if [[ "${LOG_EVENTS,,}" == "true" ]]; then
            echo "$(date): event [$c]: type=$type action=$action name=$name image=$image"
        fi
        if [ "$type" != "container" ]; then
            continue
        fi
        if should_ignore_image "$image" "$name" "$c"; then
            echo "$(date): Skipping: $image (container: $name, $action)"
            continue
        fi
        process_docker_event "$name" "$action" "$image" "$c"
    done
}
echo "$(date): Starting container event monitor (${CTRS[*]})..."
while [[ $SHUTDOWN_REQUESTED -eq 0 ]]; do
    EVENT_PIDS=()
    for c in "${CTRS[@]}"; do
        watch_events "$c" &
        EVENT_PIDS+=($!)
    done
    wait -n "${EVENT_PIDS[@]}" 2>/dev/null || true
    if [[ $SHUTDOWN_REQUESTED -eq 1 ]]; then
        echo "$(date): Shutdown requested, exiting main loop..."
        break
    fi
    kill "${EVENT_PIDS[@]}" 2>/dev/null || true
    for _p in "${EVENT_PIDS[@]}"; do kill_tree TERM "$_p"; done
    wait "${EVENT_PIDS[@]}" 2>/dev/null || true
    if ! is_docker_running; then
        echo "$(date): ERROR: Container runtime (${CTRS[*]}) not responding. Waiting 30 seconds..."
        sleep 30
        continue
    fi
    echo "$(date): Events stream ended, restarting monitor in 5 seconds..."
    sleep 5
done
echo "$(date): Performing final cleanup..."
stop_miner || true
kill_children TERM
echo "$(date): Container event monitor stopped gracefully"
EOF
sudo chmod +x /usr/local/bin/miner-control.sh.new
sudo mv -f /usr/local/bin/miner-control.sh.new /usr/local/bin/miner-control.sh
