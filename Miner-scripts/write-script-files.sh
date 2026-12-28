################################################################################
# WARNING - FOR TESTING / EXPERIMENTAL PURPOSES ONLY
# OctaSpace gives a clear warning about mining outside of its own idle mining
# platform (idle jobs). A miner or other heavy workload started on a node any
# other way keeps running during a rental and takes the GPU, CPU or memory the
# renter paid for, and a node caught doing this can be taken off the marketplace.
# https://docs.octa.space/idle-jobs  (section: Do not run workloads outside idle jobs)
# Use at your own risk.
################################################################################
sudo mkdir -v /usr/local/bin/lib
sudo tee /usr/local/bin/lib/00-get_rig_conf.sh > /dev/null <<'EOF'
################################################################################
# WARNING - FOR TESTING / EXPERIMENTAL PURPOSES ONLY
# OctaSpace gives a clear warning about mining outside of its own idle mining
# platform (idle jobs). A miner or other heavy workload started on a node any
# other way keeps running during a rental and takes the GPU, CPU or memory the
# renter paid for, and a node caught doing this can be taken off the marketplace.
# https://docs.octa.space/idle-jobs  (section: Do not run workloads outside idle jobs)
# Use at your own risk.
################################################################################
if [[ "$CFG_FILE" == *.json ]]; then
    RIG_GPU_JSON="$CFG_FILE"
elif [[ -n "$CFG_FILE" ]]; then
    RIG_GPU_JSON="${CFG_FILE%.conf}.json"
else
    RIG_GPU_JSON="/etc/rigcontrol/rig-gpu.json"
fi
convert_old_miner_name() {
    local name="$1"
    case "$name" in
        wildrig)              echo "wildrig-multi" ;;
        SRBMiner-MULTI)       echo "srbminer" ;;
        SRBMiner-MULTI-cpu)   echo "srbminer-cpu" ;;
        SRBMiner-MULTI-gpu)   echo "srbminer-gpu" ;;
        lolMiner)              echo "lolminer" ;;
        t-rex)                 echo "trex" ;;
        *)       echo "$name" ;;
    esac
}
RIG_GPU_JSON_KEYS=" ALGO PASS ARGS POOL POOL_URLS MINER_COMMAND TPL_MINER TEMPLATE WALLET_ADDR MINER CUSTOM_MINER CUSTOM_MINER_URL CUSTOM_MINER_SHA256_URL MINER_VERSION MINER_VERSION_FALLBACK TARGET_IMAGE TARGET_CONTAINER PODMAN_DOCKER MC_ALWAYS_LOGS MC_SCREEN_SESSION IGNORE_CONTAINER_STARTS_WITH IGNORE_IMAGE_STARTS_WITH TARGET_CONTAINER_STARTS_WITH TARGET_IMAGE_STARTS_WITH MC_ENGINE MC_MINER_START_STOP MC_FAN_ALGO MC_RESET_OC_ON_IDLE MC_OC_ALGO MC_RESET_POWER_LIMIT IGNORE_IMAGE IGNORE_CONTAINER RESET_OC APPLY_OC APPLY_FANS HUGEPAGES CPU_CONFIG TLS CPU MC_START_SCRIPT MC_STOP_SCRIPT "
RIG_GPU_JQ_FILTER=$(cat <<'JQ'
  .items[0] as $it
  | ($it.miner_config // {}) as $mc
  | ($it.miner == "custom") as $is_custom
  | {
      ALGO: ($mc.algo // ""),
      PASS: ($mc.pass // ""),
      ARGS: ($mc.user_config // ""),
      POOL: ($mc.url // ""),
      POOL_URLS: (($it.pool_urls // []) | join("|")),
      MINER_COMMAND: ($it.miner_command // ""),
      TPL_MINER: ($mc.tpl_miner // ""),
      TEMPLATE: ($mc.template // ""),
      WALLET_ADDR: ($mc.wallet_address // ""),
      MINER: (if $is_custom then "" else
          (if (($it.miner_alt // "") | length) > 0 then $it.miner_alt else ($it.miner // "") end)
        end),
      CUSTOM_MINER: (if $is_custom then ($it.miner_alt // $mc.miner // "") else "" end),
      CUSTOM_MINER_URL: (if $is_custom then ($mc.install_url // "") else "" end),
      CUSTOM_MINER_SHA256_URL: (if $is_custom then ($mc.install_sha256_url // "") else "" end),
      MINER_VERSION: (($it.version // "") | tostring),
      MINER_VERSION_FALLBACK: (($it.version_fallback // "") | tostring),
      TARGET_IMAGE: ($it.target_image // ""),
      TARGET_CONTAINER: ($it.target_container // $it.target_name // ""),
      PODMAN_DOCKER: ($it.podman_docker // ""),
      MC_ENGINE: (($it.mc_engine // "") | tostring),
      MC_START_SCRIPT: (($it.mc_start_script // "") | tostring),
      MC_STOP_SCRIPT: (($it.mc_stop_script // "") | tostring),
      MC_ALWAYS_LOGS: (($it.mc_always_logs // "") | tostring),
      MC_SCREEN_SESSION: (($it.mc_screen_session // "") | tostring),
      IGNORE_CONTAINER_STARTS_WITH: (($it.ignore_container_starts_with // "") | tostring),
      IGNORE_IMAGE_STARTS_WITH: (($it.ignore_image_starts_with // "") | tostring),
      TARGET_CONTAINER_STARTS_WITH: (($it.target_container_starts_with // "") | tostring),
      TARGET_IMAGE_STARTS_WITH: (($it.target_image_starts_with // "") | tostring),
      MC_MINER_START_STOP: (($it.mc_miner_start_stop // "") | tostring),
      MC_FAN_ALGO: (($it.mc_fan_algo // "") | tostring),
      MC_RESET_OC_ON_IDLE: (($it.mc_reset_oc_on_idle // "") | tostring),
      MC_OC_ALGO: (($it.mc_oc_algo // "") | tostring),
      MC_RESET_POWER_LIMIT: (($it.mc_reset_power_limit // "") | tostring),
      IGNORE_IMAGE: ($it.ignore_image // ""),
      IGNORE_CONTAINER: ($it.ignore_container // ""),
      RESET_OC: ($it.reset_oc // ""),
      APPLY_OC: ($it.apply_oc // ""),
      APPLY_FANS: ($it.apply_fans // ""),
      HUGEPAGES: (($mc.hugepages // "") | tostring),
      CPU_CONFIG: ($mc.cpu_config // ""),
      TLS: (($mc.tls // "") | tostring),
      CPU: (($mc.cpu // "") | tostring)
    }[$k]
JQ
)
RIG_GPU_JSON_GENERATE_ATTEMPTED=""
generate_rig_gpu_json_from_conf() {
    command -v jq >/dev/null 2>&1 || return 1
    [[ -f "$CFG_FILE" ]] || return 1
    local miner algo pass args pool wallet custom_miner custom_miner_url
    local target_image target_name reset_oc apply_oc
    miner=$(get_rig_conf "MINER" "0")
    miner=$(convert_old_miner_name "$miner")
    algo=$(get_rig_conf "ALGO" "0")
    pass=$(get_rig_conf "PASS" "0")
    args=$(get_rig_conf "ARGS" "0")
    pool=$(get_rig_conf "POOL" "0")
    wallet=$(get_rig_conf "WALLET" "0")
    custom_miner=$(get_rig_conf "CUSTOM_MINER" "0")
    custom_miner_url=$(get_rig_conf "CUSTOM_MINER_URL" "0")
    target_image=$(get_rig_conf "TARGET_IMAGE" "0")
    target_name=$(get_rig_conf "TARGET_CONTAINER" "0")
    [[ -z "$target_name" ]] && target_name=$(get_rig_conf "TARGET_NAME" "0")
    reset_oc=$(get_rig_conf "RESET_OC" "0")
    apply_oc=$(get_rig_conf "APPLY_OC" "0")
    if [[ -z "$miner" && -z "$custom_miner" ]]; then
        return 1
    fi
    local pool_ssl="false"
    local pool_url="$pool"
    case "$pool" in
        stratum+ssl://*) pool_ssl="true";  pool_url="${pool#stratum+ssl://}" ;;
        stratum+tcp://*) pool_ssl="false"; pool_url="${pool#stratum+tcp://}" ;;
    esac
    local miner_field="$miner"
    local miner_alt_field=""
    local mc_miner_field=""
    local install_url_field=""
    if [[ -n "$custom_miner" && "$custom_miner" != "0" ]]; then
        miner_field="custom"
        miner_alt_field="$custom_miner"
        mc_miner_field="$custom_miner"
        install_url_field="$custom_miner_url"
    fi
    mkdir -p "$(dirname "$RIG_GPU_JSON")" 2>/dev/null
    jq -n \
      --arg miner "$miner_field" \
      --arg miner_alt "$miner_alt_field" \
      --argjson pool_ssl "$pool_ssl" \
      --arg url "$pool_url" \
      --arg algo "$algo" \
      --arg pass "$pass" \
      --arg template "$wallet" \
      --arg mc_miner "$mc_miner_field" \
      --arg install_url "$install_url_field" \
      --arg user_config "$args" \
      --arg target_image "$target_image" \
      --arg target_name "$target_name" \
      --arg reset_oc "$reset_oc" \
      --arg apply_oc "$apply_oc" \
      '{
         items: [
           ( {pool_ssl: $pool_ssl, miner: $miner}
             + (if ($miner_alt|length) > 0 then {miner_alt: $miner_alt} else {} end)
             + (if ($target_image|length) > 0 then {target_image: $target_image} else {} end)
             + (if ($target_name|length) > 0 then {target_container: $target_name} else {} end)
             + (if ($reset_oc|length) > 0 then {reset_oc: $reset_oc} else {} end)
             + (if ($apply_oc|length) > 0 then {apply_oc: $apply_oc} else {} end)
             + {
                 miner_config: (
                   {url: $url, algo: $algo, pass: $pass, template: $template}
                   + (if ($mc_miner|length) > 0 then {miner: $mc_miner} else {} end)
                   + (if ($install_url|length) > 0 then {install_url: $install_url} else {} end)
                   + (if ($user_config|length) > 0 then {user_config: $user_config} else {} end)
                 )
               }
           )
         ]
       }' > "${RIG_GPU_JSON}.tmp" 2>/dev/null && mv "${RIG_GPU_JSON}.tmp" "$RIG_GPU_JSON"
}
get_rig_conf() {
    local key=""
    local gpu_id=""
    local cfg_file=""
    if [[ $# -eq 2 ]]; then
        cfg_file="$CFG_FILE"
        key="$1"
        gpu_id="$2"
    elif [[ $# -eq 3 ]]; then
        cfg_file="$1"
        key="$2"
        gpu_id="$3"
    else
        echo "[get_rig_conf] Invalid arguments" >&2
        return 1
    fi
    if [[ ! -f "$RIG_GPU_JSON" && -z "$RIG_GPU_JSON_GENERATE_ATTEMPTED" ]]; then
        RIG_GPU_JSON_GENERATE_ATTEMPTED=1

        generate_rig_gpu_json_from_conf || true
    fi
    if [[ -f "$RIG_GPU_JSON" ]] && command -v jq >/dev/null 2>&1 && [[ "$RIG_GPU_JSON_KEYS" == *" $key "* ]]; then
        local json_val
        if json_val=$(jq -r --arg k "$key" "$RIG_GPU_JQ_FILTER" "$RIG_GPU_JSON" 2>/dev/null); then
            [[ "$json_val" == "null" ]] && json_val=""
            echo "$json_val"
            return
        fi
    fi
    [[ -f "$cfg_file" ]] || { echo ""; return; }
    local selected_value=""
    local file_key file_gpu rest_of_line value col_gpu combined_value
    while read -r file_key file_gpu rest_of_line; do
        [[ -z "$file_key" || "$file_key" =~ ^# ]] && continue
        [[ "$file_key" != "$key" ]] && continue
        if [[ "$file_gpu" == \"* || -z "$rest_of_line" ]]; then
            col_gpu="ALL"
            if [[ -n "$rest_of_line" ]]; then
                combined_value="$file_gpu $rest_of_line"
            else
                combined_value="$file_gpu"
            fi
        else
            col_gpu="$file_gpu"
            combined_value="$rest_of_line"
        fi
        value="$combined_value"
        value="${value#\"}"
        value="${value%\"}"
        if [[ "$col_gpu" == "$gpu_id" ]]; then
            selected_value="$value"
            break
        fi
        if [[ "$col_gpu" == "ALL" ]]; then
            selected_value="$value"
        fi
    done < "$cfg_file"
    echo "$selected_value"
}
resolve_worker_name() {
    local value="$1"
    echo "${value//%WORKER_NAME%/$WORKER_NAME}"
}
resolve_wallet() {
    local value="$1"
    echo "${value//%WALLET%/$WALLET}"
}
resolve_pass() {
    local value="$1"
    echo "${value//%PASS%/$PASS}"
}
resolve_url() {
    local value="$1"
    echo "${value//%URL%/$POOL}"
}
resolve_algo() {
    local value="$1"
    echo "${value//%ALGO%/$ALGO}"
}
resolve_wallet_addr() {
    local value="$1"
    echo "${value//%WAL%/$WALLET_ADDR}"
}
resolve_url_indexed() {
    local value="$1"
    case "$value" in
        *"%URL%["*) ;;
        *) echo "$value"; return ;;
    esac
    local urls=()
    mapfile -t urls < <(get_pool_url_list)
    local idx replacement
    while [[ "$value" =~ %URL%\[([0-9]+)\] ]]; do
        idx="${BASH_REMATCH[1]}"
        replacement="${urls[$idx]:-}"
        value="${value//%URL%\[$idx\]/$replacement}"
    done
    echo "$value"
}
resolve_tokens() {
    local value="$1"
    local before pass
    for pass in 1 2 3 4 5; do
        before="$value"
        if [[ "$value" == *"%WORKER_NAME%"* ]]; then value=$(resolve_worker_name "$value"); fi
        if [[ "$value" == *"%WALLET%"* ]]; then value=$(resolve_wallet "$value"); fi
        if [[ "$value" == *"%WAL%"* ]]; then value=$(resolve_wallet_addr "$value"); fi
        if [[ "$value" == *"%PASS%"* ]]; then value=$(resolve_pass "$value"); fi
        if [[ "$value" == *"%URL%["* ]]; then value=$(resolve_url_indexed "$value"); fi
        if [[ "$value" == *"%URL%"* ]]; then value=$(resolve_url "$value"); fi
        if [[ "$value" == *"%ALGO%"* ]]; then value=$(resolve_algo "$value"); fi
        if [[ "$value" == "$before" ]]; then break; fi
    done
    echo "$value"
}
EOF
sudo tee /usr/local/bin/lib/01-miner_install.sh > /dev/null <<'EOF'
################################################################################
# WARNING - FOR TESTING / EXPERIMENTAL PURPOSES ONLY
# OctaSpace gives a clear warning about mining outside of its own idle mining
# platform (idle jobs). A miner or other heavy workload started on a node any
# other way keeps running during a rental and takes the GPU, CPU or memory the
# renter paid for, and a node caught doing this can be taken off the marketplace.
# https://docs.octa.space/idle-jobs  (section: Do not run workloads outside idle jobs)
# Use at your own risk.
################################################################################
XMRIG_VERSION="0"
BZMINER_VERSION="0"
WILDRIG_VERSION="0"
WILDRIG_NG_VERSION="0"
SRBMINER_VERSION="0"
SRBMINER_CPU_VERSION="0"
RIGEL_VERSION="0"
LOLMINER_VERSION="0"
ONEZEROMINER_VERSION="0"
GMINER_VERSION="0"
TEAMREDMINER_VERSION="0"
TREXMINER_VERSION="0"
CUSTOM_MINER_URL=$(get_rig_conf "$CFG_FILE" "CUSTOM_MINER_URL" "0")
CUSTOM_MINER_SHA256_URL=$(get_rig_conf "$CFG_FILE" "CUSTOM_MINER_SHA256_URL" "0")
CUSTOM_MINER_NAME=$(get_rig_conf "$CFG_FILE" "CUSTOM_MINER" "0")
INSTALL_ALL=false
REQUESTED_MINERS=()
FS_MINER=""
FS_VERSION=""
FS_VERSION_FALLBACK=""
if [ $# -eq 0 ]; then
    CONFIG_MINER=$(get_rig_conf "$CFG_FILE" "MINER" "0")
    CONFIG_MINER=$(convert_old_miner_name "$CONFIG_MINER")
    FS_MINER="$CONFIG_MINER"
    FS_VERSION="$(get_rig_conf "$CFG_FILE" "MINER_VERSION" "0")"
    FS_VERSION_FALLBACK="$(get_rig_conf "$CFG_FILE" "MINER_VERSION_FALLBACK" "0")"
	echo "$CONFIG_MINER from rig.conf"
    if [ -n "$CONFIG_MINER" ] && [ "$CONFIG_MINER" != "0" ]; then
        REQUESTED_MINERS+=("$CONFIG_MINER")
        echo "Using MINER=$CONFIG_MINER from rig.conf"
    else
        INSTALL_ALL=false
        echo "No miner specified in config or arguments - skipping install"
    fi
elif [ $# -eq 1 ] && [ "$(echo "$1" | tr '[:upper:]' '[:lower:]')" = "all" ]; then
    INSTALL_ALL=true
    echo "Installing ALL miners (requested via command line)"
else
    for miner in "$@"; do
        REQUESTED_MINERS+=("$(convert_old_miner_name "$miner")")
    done
fi
echo ""
echo "==============================================="
echo "  Miner version: the flightsheet version, else the latest release ( MINER_LATEST_VERSIONS ), else the fallback version of the flightsheet ( from the miner template )"
echo "==============================================="
if [ -n "$FS_VERSION" ] && [ "$FS_VERSION" != "0" ]; then
    echo "  Flightsheet:  $FS_MINER $FS_VERSION ( overrides MINER_LATEST_VERSIONS and the fallback )"
fi
if [ -n "$FS_VERSION_FALLBACK" ] && [ "$FS_VERSION_FALLBACK" != "0" ]; then
    echo "  Fallback:     $FS_MINER $FS_VERSION_FALLBACK ( used when the latest release can not be looked up )"
fi
if [ -n "$CUSTOM_MINER_URL" ] && [ "$CUSTOM_MINER_URL" != "0" ]; then
    echo "  Custom:       ${CUSTOM_MINER_NAME:-<unset>} <- $CUSTOM_MINER_URL"
fi
echo "==============================================="
if [ "$INSTALL_ALL" = true ]; then
    echo "  Installing: ALL miners"
else
    echo "  Installing: ${REQUESTED_MINERS[*]}"
fi
echo "==============================================="
echo ""
MM_BASE=""
MM_CA=""
MM_CHECKED=0
MM_VERIFY=0
miner_mirror_init() {
    # Settings > Server > Updates > miner downloads: when the dashboard server answers "miners":true the archives come from it
    [ "$MM_CHECKED" = 1 ] && return 0
    MM_CHECKED=1
    local conf="${AGENT_CONF:-/etc/rigcontrol/rigcontrol-agent.conf}" host port mpath ca st
    [ -f "$conf" ] || return 0
    host="$(grep -E '^BROKER_HOST=' "$conf" | tail -n1 | cut -d= -f2- | tr -d "\"' " || true)"
    port="$(grep -E '^MIRROR_PORT=' "$conf" | tail -n1 | cut -d= -f2- | tr -d "\"' " || true)"
    port="${port:-8081}"
    mpath="/dashboard"
    grep -qE '^MIRROR_PATH=' "$conf" && mpath="$(grep -E '^MIRROR_PATH=' "$conf" | tail -n1 | cut -d= -f2- | tr -d "\"' " || true)"
    ca="/etc/rigcontrol/ca.crt"
    [ -n "$host" ] && [ -f "$ca" ] || return 0
    st="$(wget -q -T 8 -O - --ca-certificate="$ca" "https://$host:$port$mpath/mirror/status" 2>/dev/null || true)"
    case "$st" in
        *'"miners":true'*) MM_BASE="https://$host:$port$mpath"; MM_CA="$ca"; echo "  miner downloads come from the dashboard server ( $host )" ;;
    esac
    case "$st" in *'"verify":true'*) MM_VERIFY=1; [ -n "$MM_BASE" ] && echo "  the worker also checks the sha256 ( Settings > Server > Updates )" ;; esac
}
MM_VERIFIED_FILE=""
download_with_retry() {
    local outfile="$1"
    local url="$2"
    local msha="${3:-}" mreq="${4:-0}"
    [ "$msha" = "0" ] && msha=""
    miner_mirror_init
    if [ -n "$MM_BASE" ]; then
        local enc encs
        enc="$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1],safe=""))' "$url")"
        encs="$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1],safe=""))' "$msha")"
        for attempt in 1 2 3; do
            echo "  [Attempt $attempt] Downloading from the dashboard server: $url"
            if wget -q --ca-certificate="$MM_CA" "$MM_BASE/mirror/miner?u=$enc&s=$encs&r=$mreq" -O "$outfile" && [ -s "$outfile" ]; then [ "$MM_VERIFY" = 1 ] || MM_VERIFIED_FILE="$outfile"; return 0; fi
            echo "  Download failed, retrying..."
            sleep 3
        done
        echo "ERROR: the dashboard server could not provide $url ( see the dashboard Action Output ), not downloading it from the miner's host"
        return 1
    fi
    for attempt in 1 2 3; do
        echo "  [Attempt $attempt] Downloading: $url"
        if wget -q "$url" -O "$outfile"; then
            if [ -s "$outfile" ]; then return 0; fi
        fi
        echo "  Download failed, retrying..."
        sleep 2
    done
    echo "ERROR: Could not download $url"
    return 1
}
if [ -z "${MINER_SHA256_REQUIRE:-}" ]; then
    _sha_conf="${AGENT_CONF:-/etc/rigcontrol/rigcontrol-agent.conf}"
    if [ -f "$_sha_conf" ]; then
        MINER_SHA256_REQUIRE="$(grep -E '^MINER_SHA256_REQUIRE=' "$_sha_conf" | tail -n1 | cut -d= -f2- | tr -d "\"' " || true)"
    fi
fi
MINER_SHA256_REQUIRE="${MINER_SHA256_REQUIRE:-none}"
for _w in $(echo "$MINER_SHA256_REQUIRE" | tr 'A-Z,' 'a-z '); do
    case "$_w" in
        all|1|true|0|off|none|custom|xmrig|wildrig-multi|wildrig|wildrig-ng|bzminer|srbminer|srbminer-cpu|rigel|lolminer|onezerominer|gminer|teamredminer|trexminer|trex) ;;
        *) [[ "$_w" =~ ^[a-z0-9._-]+$ ]] || echo "WARNING: MINER_SHA256_REQUIRE: unknown miner '$_w', ignored" ;;
    esac
done
sha256_required() {
    local want n alt=""
    n="$(echo "$1" | tr 'A-Z' 'a-z')"
    want=" $(echo "$MINER_SHA256_REQUIRE" | tr 'A-Z,' 'a-z ') "
    case "$n" in trexminer) alt=trex ;; wildrig-multi) alt=wildrig ;; esac
    case "$want" in *" all "*|*" 1 "*|*" true "*|*" $n "*|*" ${alt:-$n} "*) return 0 ;; esac
    return 1
}
github_digest() {
    local url="$1" rest owner repo tag file
    local auth=()
    case "$url" in https://github.com/*/releases/download/*) ;; *) return 1 ;; esac
    rest="${url#https://github.com/}"
    owner="${rest%%/*}"; rest="${rest#*/}"
    repo="${rest%%/*}"; rest="${rest#*/releases/download/}"
    tag="${rest%%/*}"; file="${rest#*/}"
    if [ -n "${GITHUB_TOKEN:-}" ]; then
        auth=(--header="Authorization: Bearer $GITHUB_TOKEN")
    fi
    wget -q -O - ${auth[@]+"${auth[@]}"} "https://api.github.com/repos/$owner/$repo/releases/tags/$tag" 2>/dev/null | python3 -c '
import json, sys
try:
    for a in json.load(sys.stdin).get("assets", []):
        d = a.get("digest") or ""
        if a.get("name") == sys.argv[1] and d.startswith("sha256:"):
            print(d[7:])
except Exception:
    pass
' "$file"
}
sha_fail() {
    local b="" r=""
    [ -t 2 ] && { b=$'\033[1;31m'; r=$'\033[0m'; }
    echo >&2
    echo "${b}!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!${r}" >&2
    echo "${b}>> FAILED SHA << $1${r}" >&2
    shift
    for l in "$@"; do echo "${b}   $l${r}" >&2; done
    echo "${b}!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!${r}" >&2
    echo >&2
}
if [ -z "${GITHUB_TOKEN:-}" ]; then
    _tok_conf="${AGENT_CONF:-/etc/rigcontrol/rigcontrol-agent.conf}"
    if [ -f "$_tok_conf" ]; then
        GITHUB_TOKEN="$(grep -E '^GITHUB_TOKEN=' "$_tok_conf" | tail -n1 | cut -d= -f2- | tr -d "\"' " || true)"
    fi
fi
if [ -z "${MINER_LATEST_VERSIONS:-}" ]; then
    _lat_conf="${AGENT_CONF:-/etc/rigcontrol/rigcontrol-agent.conf}"
    if [ -f "$_lat_conf" ]; then
        MINER_LATEST_VERSIONS="$(grep -E '^MINER_LATEST_VERSIONS=' "$_lat_conf" | tail -n1 | cut -d= -f2- | tr -d "\"' " || true)"
    fi
fi
case "$(echo "${MINER_LATEST_VERSIONS:-1}" | tr 'A-Z' 'a-z')" in 0|false|no|off|none) MINER_LATEST_VERSIONS=0 ;; *) MINER_LATEST_VERSIONS=1 ;; esac
norm_miner() {
    local n
    n="$(echo "$1" | tr 'A-Z' 'a-z')"
    case "$n" in
        trex|t-rex) n=trexminer ;;
        wildrig) n=wildrig-multi ;;
        srbminer-gpu|srbminer-multi) n=srbminer ;;
        srbminer-multi-cpu) n=srbminer-cpu ;;
    esac
    echo "$n"
}
miner_mirror_init
no_pinned() {
    case "${2:-}" in ""|0) ;; *) return 0 ;; esac
    echo "ERROR: no version for $1: ${3:-MINER_LATEST_VERSIONS is off} and the flightsheet has no fallback version. set the version in the flightsheet, turn on MINER_LATEST_VERSIONS ( agent conf ), or save the flightsheet again ( the miner template version is its fallback )" >&2
    return 1
}
resolve_version() {
    local repo="$1" pinned="$2" strip_v="$3" name="$4" tag="" installed="none" auth=()
    if [ -n "${FS_VERSION_FALLBACK:-}" ] && [ "$FS_VERSION_FALLBACK" != "0" ] && [ -n "${FS_MINER:-}" ] && [ "$(norm_miner "$FS_MINER")" = "$(norm_miner "$name")" ]; then
        pinned="$FS_VERSION_FALLBACK"
    fi
    if [ -n "${FS_VERSION:-}" ] && [ "$FS_VERSION" != "0" ] && [ -n "${FS_MINER:-}" ] && [ "$(norm_miner "$FS_MINER")" = "$(norm_miner "$name")" ]; then
        echo "  version check: $name $FS_VERSION from the flightsheet ( overrides MINER_LATEST_VERSIONS and the fallback )" >&2
        echo "$FS_VERSION"
        return 0
    fi
    if [ "$MINER_LATEST_VERSIONS" != "1" ]; then
        no_pinned "$name" "$pinned" || return 1
        echo "$pinned"
        return 0
    fi
    if [ -f "${BASE_DIR:-/opt/miners}/$name/current/.installed_version" ]; then
        installed="$(cat "${BASE_DIR:-/opt/miners}/$name/current/.installed_version" 2>/dev/null || echo none)"
    fi
    if [ -n "${GITHUB_TOKEN:-}" ]; then
        auth=(--header="Authorization: Bearer $GITHUB_TOKEN")
    fi
    if [ -n "$MM_BASE" ]; then
        # miner downloads from the dashboard server: it looks up the latest release ( and keeps it cached 10 minutes )
        tag="$(wget -q -T 25 -O - --ca-certificate="$MM_CA" "$MM_BASE/mirror/latest?repo=$repo" 2>/dev/null | python3 -c '
import json, sys
try:
    print(json.load(sys.stdin).get("tag") or "")
except Exception:
    pass
' || true)"
        [ -z "$tag" ] && echo "  latest version check: the dashboard server could not look up the latest release of $repo" >&2
    else
        tag="$(wget -q -O - ${auth[@]+"${auth[@]}"} "https://api.github.com/repos/$repo/releases/latest" 2>/dev/null | python3 -c '
import json, sys
try:
    print(json.load(sys.stdin).get("tag_name") or "")
except Exception:
    pass
' || true)"
    fi
    if [ -z "$tag" ]; then
        if [ "$installed" != "none" ] && [ -n "$installed" ]; then
            echo "  latest version check: $name installed $installed, GitHub not reachable ( rate limit or no network ), keeping the installed version" >&2
            echo "$installed"
        else
            no_pinned "$name" "$pinned" "GitHub not reachable ( rate limit or no network )" || return 1
            echo "  latest version check: $name not installed, GitHub not reachable ( rate limit or no network ), using the flightsheet fallback $pinned" >&2
            echo "$pinned"
        fi
        return 0
    fi
    if [ "$strip_v" = "1" ]; then
        tag="${tag#v}"
        tag="${tag#V}"
    fi
    if [ "$tag" = "$installed" ]; then
        echo "  latest version check: $name installed $installed, latest on GitHub $tag: up to date" >&2
    else
        echo "  latest version check: $name installed $installed, latest on GitHub $tag: installing the latest ( fallback: ${pinned:-not set} )" >&2
    fi
    echo "$tag"
}
sha_unit_name() {
    sed -n 's#.*/\([^/]*\.service\)$#\1#p' /proc/self/cgroup 2>/dev/null | head -n1 || true
}
sha_refused() {
    local dir="${SHA_FAIL_DIR:-/var/lib/rigcontrol/sha_fail}" f="$1" n=0 unit
    mkdir -p "$dir" 2>/dev/null || true
    if [ -f "$dir/$f" ]; then
        n="$(cat "$dir/$f" 2>/dev/null || echo 0)"
    fi
    case "$n" in ''|*[!0-9]*) n=0 ;; esac
    n=$((n + 1))
    if [ "$n" -ge 2 ]; then
        rm -f "$dir/$f"
        sha_fail "$f was refused $n times in a row, stopping the service so it does not keep retrying." "fix it ( MINER_SHA256_REQUIRE in the agent conf, or the miner version in miner.conf ) and start the service again"
        unit="$(sha_unit_name)"
        if [ -n "$unit" ]; then
            systemctl stop --no-block "$unit" || true
        fi
    else
        echo "$n" > "$dir/$f" 2>/dev/null || true
    fi
}
verify_sha256() {
    local file="$1" url="$2" name="$3" sha_url="${4:-}" group="${5:-}" expected actual req=no src="GitHub release"
    if [ -n "$MM_VERIFIED_FILE" ] && [ "$file" = "$MM_VERIFIED_FILE" ]; then
        echo "  sha256 of $file was checked by the dashboard server ( it refuses a download that does not match ), not checked again"
        return 0
    fi
    sha256_required "$name" && req=yes
    [ -n "$group" ] && sha256_required "$group" && req=yes
    echo "  Checking sha256 of $file ( $name, required: $req ) ..."
    expected="$(github_digest "$url" 2>/dev/null | tr 'A-Z' 'a-z' || true)"
    if [ -z "$expected" ] && [ -n "$sha_url" ] && [ "$sha_url" != "0" ]; then
        src="published checksum file"
        case "$url" in https://github.com/*/releases/download/*) echo "  GitHub digest not available, using the checksum file" ;; esac
        expected="$(wget -q -O - "$sha_url" 2>/dev/null | tr 'A-Z' 'a-z' | grep -Eo '[0-9a-f]{64}' | head -n1 || true)"
        [ -z "$expected" ] && echo "  checksum file $sha_url could not be downloaded or has no sha256 in it"
    elif [ -z "$expected" ]; then
        [ "$name" = "custom" ] || [ -n "$group" ] && echo "  no checksum link in the flightsheet ( template install_sha256_url, save the flightsheet again ) and $url is not a GitHub release"
    fi
    if [ -z "$expected" ]; then
        if [ "$req" = "yes" ]; then
            sha_fail "$name: no sha256 listed for $file, it is in MINER_SHA256_REQUIRE, not installing it." "MINER_SHA256_REQUIRE=$MINER_SHA256_REQUIRE"
            rm -f "$file"
            sha_refused "$file"
            return 1
        fi
        echo "  sha256 UNVERIFIED: none listed for $file ( not a GitHub release and no checksum file, no digest on the file, rate limit or no network ), continuing"
        return 0
    fi
    actual="$(sha256sum "$file" | cut -d' ' -f1)"
    if [ "$actual" != "$expected" ]; then
        if [ "$req" = "yes" ]; then
            sha_fail "$name: sha256 of $file does not match, not installing it." "expected ( $src ): $expected" "downloaded:                $actual"
            rm -f "$file"
            sha_refused "$file"
            return 1
        fi
        sha_fail "$name: sha256 of $file does not match, installing it anyway ( $name is not in MINER_SHA256_REQUIRE )." "expected ( $src ): $expected" "downloaded:                $actual"
        return 0
    fi
    echo "  sha256 OK, matches the $src: $actual"
    rm -f "${SHA_FAIL_DIR:-/var/lib/rigcontrol/sha_fail}/$file" 2>/dev/null || true
}
install_miner() {
    local name="$1"
    local version="$2"
    local url="$3"
    local file="$4"
    local strip="$5"
    local bin_name="$6"
    local miner_dir="$BASE_DIR/$name/current"
    local bin_path="$miner_dir/$bin_name"
    local version_file="$miner_dir/.installed_version"
    local installed_version=""
    [ -f "$version_file" ] && installed_version="$(cat "$version_file" 2>/dev/null)"
    if [ ! -f "$bin_path" ] || [ "$installed_version" != "$version" ]; then
        echo ""
        echo "==== Installing $name $version (overwriting in place, current is kept as-is otherwise) ===="
        mkdir -p "$miner_dir"
        cd "$miner_dir"
        download_with_retry "$file" "$url" "" "$(sha256_required "$name" && echo 1 || echo 0)"
        verify_sha256 "$file" "$url" "$name" || exit 1
        echo "  Extracting on top of $miner_dir..."
        if ! tar -xf "$file" $strip; then
            echo "ERROR: Extraction failed — file likely invalid."
            rm -f "$file"
            exit 1
        fi
        rm -f "$file"
        if [ ! -f "$bin_name" ]; then
            echo "ERROR: Expected binary '$bin_name' not found!"
            exit 1
        fi
        echo "$version" > "$version_file"
    else
        echo ""
        echo "$name $version already installed (found $bin_name), skipping."
    fi
    echo "  Installed at: $miner_dir"
}
install_custom_miner() {
    local url="$1"
    local bin_name="$2"
    local file
    file="$(basename "$url")"
    local version
    version="$(echo -n "$url" | md5sum | cut -d' ' -f1)"
    local miner_dir="$BASE_DIR/custom/$bin_name/current"
    local bin_path="$miner_dir/$bin_name"
    local version_file="$miner_dir/.installed_version"
    local installed_version=""
    [ -f "$version_file" ] && installed_version="$(cat "$version_file" 2>/dev/null)"
    if [ ! -f "$bin_path" ] || [ "$installed_version" != "$version" ]; then
        echo ""
        echo "==== Installing CUSTOM_MINER ($bin_name), overwriting in place, current is kept as-is otherwise ===="
        mkdir -p "$miner_dir"
        cd "$miner_dir"
        download_with_retry "$file" "$url" "${CUSTOM_MINER_SHA256_URL:-}" "$(sha256_required custom && echo 1 || echo 0)"
        verify_sha256 "$file" "$url" "$bin_name" "${CUSTOM_MINER_SHA256_URL:-}" custom || exit 1
        echo "  Extracting on top of $miner_dir..."
        case "$file" in
            *.tar.gz|*.tgz)  tar -xzf "$file" --strip-components=1 ;;
            *.tar.xz|*.txz)  tar -xJf "$file" --strip-components=1 ;;
            *.tar.bz2)       tar -xjf "$file" --strip-components=1 ;;
            *.tar)           tar -xf  "$file" --strip-components=1 ;;
            *.zip)
                if ! command -v unzip >/dev/null 2>&1; then
                    echo "  unzip is missing, installing it..."
                    if [ "$(id -u)" -eq 0 ]; then apt-get install -y unzip; else sudo apt-get install -y unzip; fi
                fi
                unzip -o -q "$file" ;;
            *)
                echo "  '$file' isn't a recognized archive type - treating it as a direct binary download."
                if [ "$file" != "$bin_name" ]; then
                    mv -f "$file" "$bin_name"
                fi
                ;;
        esac
        if [ ! -f "$bin_name" ]; then
            echo "  Binary not found after stripped extract, retrying flat..."
            case "$file" in
                *.tar.gz|*.tgz)  tar -xzf "$file" ;;
                *.tar.xz|*.txz)  tar -xJf "$file" ;;
                *.tar.bz2)       tar -xjf "$file" ;;
                *.tar)           tar -xf  "$file" ;;
                *.zip)
                    local entries=()
                    for e in "$miner_dir"/*; do
                        [ "$(basename "$e")" = "$file" ] && continue
                        entries+=("$e")
                    done
                    if [ "${#entries[@]}" -eq 1 ] && [ -d "${entries[0]}" ]; then
                        echo "  Flattening single top-level folder: $(basename "${entries[0]}")"
                        cp -a "${entries[0]}"/. "$miner_dir"/
                        rm -rf "${entries[0]}"
                    fi
                    ;;
            esac
        fi
        if [ "$file" != "$bin_name" ]; then
            rm -f "$file"
        fi
        if [ ! -f "$bin_name" ]; then
            echo "ERROR: Expected binary '$bin_name' not found after extracting $url!"
            exit 1
        fi
        chmod +x "$bin_name" 2>/dev/null
        echo "$version" > "$version_file"
    else
        echo ""
        echo "CUSTOM_MINER already installed (found $bin_name), skipping."
    fi
    echo "  Installed at: $miner_dir"
}
should_install() {
    local miner="$1"
    if [ "$INSTALL_ALL" = true ]; then
        return 0
    fi
    for requested in "${REQUESTED_MINERS[@]}"; do
        if [ "$requested" = "$miner" ]; then
            return 0
        fi
    done
    return 1
}
if should_install "xmrig"; then
    XMRIG_VERSION="$(resolve_version xmrig/xmrig "$XMRIG_VERSION" 1 xmrig)"
    XMRIG_TAR="xmrig-${XMRIG_VERSION}-linux-static-x64.tar.gz"
    install_miner "xmrig" "$XMRIG_VERSION" \
      "https://github.com/xmrig/xmrig/releases/download/v${XMRIG_VERSION}/${XMRIG_TAR}" \
      "$XMRIG_TAR" "--strip-components=1" "xmrig"
fi
if should_install "wildrig-multi"; then
    WILDRIG_VERSION="$(resolve_version andru-kun/wildrig-multi "$WILDRIG_VERSION" 0 wildrig-multi)"
    WILDRIG_TAR="wildrig-multi-linux-${WILDRIG_VERSION}.tar.gz"
    install_miner "wildrig-multi" "$WILDRIG_VERSION" \
      "https://github.com/andru-kun/wildrig-multi/releases/download/${WILDRIG_VERSION}/${WILDRIG_TAR}" \
      "$WILDRIG_TAR" "" "wildrig-multi"
fi
if should_install "wildrig-ng"; then
    WILDRIG_NG_VERSION="$(resolve_version andru-kun/wildrig-ng "$WILDRIG_NG_VERSION" 0 wildrig-ng)"
    WILDRIG_NG_TAR="wildrig-ng-linux-${WILDRIG_NG_VERSION}.tar.gz"
    install_miner "wildrig-ng" "$WILDRIG_NG_VERSION" \
      "https://github.com/andru-kun/wildrig-ng/releases/download/${WILDRIG_NG_VERSION}/${WILDRIG_NG_TAR}" \
      "$WILDRIG_NG_TAR" "--strip-components=1" "wildrig-ng"
fi
if should_install "bzminer"; then
    BZMINER_VERSION="$(resolve_version bzminer/bzminer "$BZMINER_VERSION" 0 bzminer)"
    BZ_TAR="bzminer_${BZMINER_VERSION}_linux.tar.gz"
    install_miner "bzminer" "$BZMINER_VERSION" \
      "https://github.com/bzminer/bzminer/releases/download/${BZMINER_VERSION}/${BZ_TAR}" \
      "$BZ_TAR" "--strip-components=1" "bzminer"
fi
if should_install "srbminer"; then
    SRBMINER_VERSION="$(resolve_version doktor83/SRBMiner-Multi "$SRBMINER_VERSION" 0 srbminer)"
    SRB_DASH="${SRBMINER_VERSION//./-}"
    SRB_TAR="SRBMiner-Multi-${SRB_DASH}-Linux.tar.gz"
    install_miner "srbminer" "$SRBMINER_VERSION" \
      "https://github.com/doktor83/SRBMiner-Multi/releases/download/${SRBMINER_VERSION}/${SRB_TAR}" \
      "$SRB_TAR" "--strip-components=1" "SRBMiner-MULTI"
fi
if should_install "srbminer-cpu"; then
    SRBMINER_CPU_VERSION="$(resolve_version doktor83/SRBMiner-Multi "$SRBMINER_CPU_VERSION" 0 srbminer-cpu)"
    SRB_CPU_DASH="${SRBMINER_CPU_VERSION//./-}"
    SRB_CPU_TAR="SRBMiner-Multi-${SRB_CPU_DASH}-Linux.tar.gz"
    install_miner "srbminer-cpu" "$SRBMINER_CPU_VERSION" \
      "https://github.com/doktor83/SRBMiner-Multi/releases/download/${SRBMINER_CPU_VERSION}/${SRB_CPU_TAR}" \
      "$SRB_CPU_TAR" "--strip-components=1" "SRBMiner-MULTI"
fi
if should_install "rigel"; then
    RIGEL_VERSION="$(resolve_version rigelminer/rigel "$RIGEL_VERSION" 0 rigel)"
    RIGEL_TAR="rigel-${RIGEL_VERSION}-linux.tar.gz"
    install_miner "rigel" "$RIGEL_VERSION" \
      "https://github.com/rigelminer/rigel/releases/download/${RIGEL_VERSION}/${RIGEL_TAR}" \
      "$RIGEL_TAR" "--strip-components=1" "rigel"
fi
if should_install "lolminer"; then
    LOLMINER_VERSION="$(resolve_version Lolliedieb/lolMiner-releases "$LOLMINER_VERSION" 0 lolminer)"
    LOL_TAR="lolMiner_v${LOLMINER_VERSION}_Lin64.tar.gz"
    install_miner "lolminer" "$LOLMINER_VERSION" \
      "https://github.com/Lolliedieb/lolMiner-releases/releases/download/${LOLMINER_VERSION}/${LOL_TAR}" \
      "$LOL_TAR" "--strip-components=1" "lolMiner"
fi
if should_install "onezerominer"; then
    ONEZEROMINER_VERSION="$(resolve_version OneZeroMiner/OneZeroMiner "$ONEZEROMINER_VERSION" 1 onezerominer)"
    ONEZERO_TAR="onezerominer-linux-${ONEZEROMINER_VERSION}.tar.gz"
    install_miner "onezerominer" "$ONEZEROMINER_VERSION" \
      "https://github.com/OneZeroMiner/OneZeroMiner/releases/download/v${ONEZEROMINER_VERSION}/${ONEZERO_TAR}" \
      "$ONEZERO_TAR" "--strip-components=1" "onezerominer"
fi
if should_install "gminer"; then
    GMINER_VERSION="$(resolve_version develsoftware/GMinerRelease "$GMINER_VERSION" 0 gminer)"
    GM_U="${GMINER_VERSION//./_}"
    GM_TAR="gminer_${GM_U}_linux64.tar.xz"
    install_miner "gminer" "$GMINER_VERSION" \
      "https://github.com/develsoftware/GMinerRelease/releases/download/${GMINER_VERSION}/${GM_TAR}" \
      "$GM_TAR" "" "miner"
fi
if should_install "teamredminer"; then
    TEAMREDMINER_VERSION="$(resolve_version todxx/teamredminer "$TEAMREDMINER_VERSION" 1 teamredminer)"
    TEAMRED_TAR="teamredminer-v${TEAMREDMINER_VERSION}-linux.tgz"
    install_miner "teamredminer" "$TEAMREDMINER_VERSION" \
      "https://github.com/todxx/teamredminer/releases/download/v${TEAMREDMINER_VERSION}/${TEAMRED_TAR}" \
      "$TEAMRED_TAR" "--strip-components=1" "teamredminer"
fi
if should_install "trex"; then
    TREXMINER_VERSION="$(resolve_version trexminer/T-Rex "$TREXMINER_VERSION" 0 trexminer)"
    TREX_TAR="t-rex-${TREXMINER_VERSION}-linux.tar.gz"
    install_miner "trexminer" "$TREXMINER_VERSION" \
      "https://github.com/trexminer/T-Rex/releases/download/${TREXMINER_VERSION}/${TREX_TAR}" \
      "$TREX_TAR" "" "t-rex"
fi
if [ -n "$CUSTOM_MINER_URL" ] && [ "$CUSTOM_MINER_URL" != "0" ]; then
    if [ -z "$CUSTOM_MINER_NAME" ] || [ "$CUSTOM_MINER_NAME" = "0" ]; then
        echo "ERROR: CUSTOM_MINER_URL is set but CUSTOM_MINER (binary name) is not — skipping custom miner install." >&2
    else
        install_custom_miner "$CUSTOM_MINER_URL" "$CUSTOM_MINER_NAME"
    fi
fi
cat <<EXPORTS > "$BASE_DIR/miner_paths.env"
$(if [ -f "$BASE_DIR/xmrig/current/xmrig" ]; then echo 'XMRIG_BIN="$BASE_DIR/xmrig/current/xmrig"'; fi)
$(if [ -f "$BASE_DIR/wildrig-multi/current/wildrig-multi" ]; then echo 'WILDRIG_BIN="$BASE_DIR/wildrig-multi/current/wildrig-multi"'; fi)
$(if [ -f "$BASE_DIR/wildrig-ng/current/wildrig-ng" ]; then echo 'WILDRIG_NG_BIN="$BASE_DIR/wildrig-ng/current/wildrig-ng"'; fi)
$(if [ -f "$BASE_DIR/bzminer/current/bzminer" ]; then echo 'BZMINER_BIN="$BASE_DIR/bzminer/current/bzminer"'; fi)
$(if [ -f "$BASE_DIR/srbminer/current/SRBMiner-MULTI" ]; then echo 'SRBMINER_BIN="$BASE_DIR/srbminer/current/SRBMiner-MULTI"'; fi)
$(if [ -f "$BASE_DIR/srbminer-cpu/current/SRBMiner-MULTI" ]; then echo 'SRBMINER_CPU_BIN="$BASE_DIR/srbminer-cpu/current/SRBMiner-MULTI"'; fi)
$(if [ -f "$BASE_DIR/rigel/current/rigel" ]; then echo 'RIGEL_BIN="$BASE_DIR/rigel/current/rigel"'; fi)
$(if [ -f "$BASE_DIR/lolminer/current/lolMiner" ]; then echo 'LOLMINER_BIN="$BASE_DIR/lolminer/current/lolMiner"'; fi)
$(if [ -f "$BASE_DIR/onezerominer/current/onezerominer" ]; then echo 'ONEZEROMINER_BIN="$BASE_DIR/onezerominer/current/onezerominer"'; fi)
$(if [ -f "$BASE_DIR/gminer/current/miner" ]; then echo 'GMINER_BIN="$BASE_DIR/gminer/current/miner"'; fi)
$(if [ -f "$BASE_DIR/teamredminer/current/teamredminer" ]; then echo 'TEAMREDMINER_BIN="$BASE_DIR/teamredminer/current/teamredminer"'; fi)
$(if [ -f "$BASE_DIR/trexminer/current/t-rex" ]; then echo 'TREXMINER_BIN="$BASE_DIR/trexminer/current/t-rex"'; fi)
$(if [ -n "$CUSTOM_MINER_NAME" ] && [ "$CUSTOM_MINER_NAME" != "0" ] && [ -f "$BASE_DIR/custom/$CUSTOM_MINER_NAME/current/$CUSTOM_MINER_NAME" ]; then echo "CUSTOM_MINER_BIN=\"\$BASE_DIR/custom/$CUSTOM_MINER_NAME/current/$CUSTOM_MINER_NAME\""; fi)
EXPORTS
echo ""
echo "Miner paths saved to: $BASE_DIR/miner_paths.env"
echo "Load them with: source $BASE_DIR/miner_paths.env"
if [ -f "$BASE_DIR/miner_paths.env" ]; then
    source "$BASE_DIR/miner_paths.env"
fi
echo ""
echo "Installation complete!"
EOF
sudo tee /usr/local/bin/lib/02-load_configs.sh > /dev/null <<'EOF'
################################################################################
# WARNING - FOR TESTING / EXPERIMENTAL PURPOSES ONLY
# OctaSpace gives a clear warning about mining outside of its own idle mining
# platform (idle jobs). A miner or other heavy workload started on a node any
# other way keeps running during a rental and takes the GPU, CPU or memory the
# renter paid for, and a node caught doing this can be taken off the marketplace.
# https://docs.octa.space/idle-jobs  (section: Do not run workloads outside idle jobs)
# Use at your own risk.
################################################################################
get_miner_bin() {
    local name="$1"
    local custom=$(get_rig_conf "CUSTOM_MINER" "0")
    if [[ -n "$custom" && "$custom" != "0" ]]; then
        echo "$BASE_DIR/custom/$custom/current/$custom"
        return
    fi
    case "$name" in
        bzminer)      echo "$BZMINER_BIN" ;;
        wildrig-multi) echo "$WILDRIG_BIN" ;;
        wildrig-ng)   echo "$WILDRIG_NG_BIN" ;;
        xmrig)        echo "$XMRIG_BIN" ;;
        srbminer|srbminer-gpu) echo "$SRBMINER_BIN" ;;
        srbminer-cpu) echo "$SRBMINER_CPU_BIN" ;;
        rigel)        echo "$RIGEL_BIN" ;;
        lolminer)     echo "$LOLMINER_BIN" ;;
        onezerominer) echo "$ONEZEROMINER_BIN" ;;
        gminer)       echo "$GMINER_BIN" ;;
        teamredminer) echo "$TEAMREDMINER_BIN" ;;
		trex)         echo "$TREXMINER_BIN" ;;
        *)
            echo "$(date): ERROR — Unknown miner '$name', no binary path available" >&2
            echo ""
            ;;
    esac
}
get_pool_url_list() {
    local urls=()
    if [[ -n "$POOL_URLS" && "$POOL_URLS" != "0" ]]; then
        local IFS='|'
        read -ra urls <<< "$POOL_URLS"
    fi
    if [[ ${#urls[@]} -eq 0 ]]; then
        urls=("$POOL")
    fi
    printf '%s\n' "${urls[@]}"
}
apply_xmrig_hugepages() {
    local pages="$1"
    [[ -n "$pages" && "$pages" != "0" && "$pages" =~ ^[0-9]+$ ]] || return 0
    if [[ -w /proc/sys/vm/nr_hugepages ]]; then
        echo "$pages" > /proc/sys/vm/nr_hugepages 2>/dev/null
    elif command -v sysctl >/dev/null 2>&1; then
        sysctl -w vm.nr_hugepages="$pages" >/dev/null 2>&1
    fi
    local applied
    applied="$(cat /proc/sys/vm/nr_hugepages 2>/dev/null)"
    if [[ "$applied" != "$pages" ]]; then
        echo "$(date): WARNING — could not set vm.nr_hugepages=$pages (currently $applied - likely missing container privileges/capabilities for this rig - huge pages may be unavailable to xmrig)." >&2
    fi
}
get_start_cmd() {
    local name="$1"
    local cmd=""
    local custom=$(get_rig_conf "CUSTOM_MINER" "0")
    if [[ -n "$custom" && "$custom" != "0" ]]; then
        local tpl_miner=$(get_rig_conf "TPL_MINER" "0")
        if [[ -n "$tpl_miner" && "$tpl_miner" != "0" && -n "$MINER_COMMAND" ]]; then
            cmd="$BASE_DIR/custom/$custom/current/$custom $MINER_COMMAND"
        else
            cmd="$BASE_DIR/custom/$custom/current/$custom $ARGS"
        fi
        echo "$cmd"
        return
    fi

    case "$name" in
        xmrig)
            if [[ -z "$MINER_COMMAND" ]]; then
                echo "[ERROR] MINER_COMMAND is empty for xmrig - re-save the flightsheet in the dashboard." >&2
                return
            fi

            local xmrig_args=""
            if [[ ("$CPU" == "0" || "$CPU" == "false") && "$MINER_COMMAND" != *"--no-cpu"* ]]; then
                xmrig_args="--no-cpu"
            fi
            apply_xmrig_hugepages "$HUGEPAGES"
            cmd="$MINER_BIN $MINER_COMMAND $xmrig_args"
            ;;
        bzminer|wildrig-multi|wildrig-ng|srbminer|srbminer-cpu|srbminer-gpu|rigel|lolminer|onezerominer|gminer|teamredminer|trex)
            if [[ -z "$MINER_COMMAND" ]]; then
                echo "[ERROR] MINER_COMMAND is empty for $name - re-save the flightsheet in the dashboard." >&2
                return
            fi
            cmd="$MINER_BIN $MINER_COMMAND"
            ;;
        *)
            echo "[ERROR] Unknown miner: $name" >&2
            return
            ;;
    esac
    echo "$cmd"
}
WORKER_NAME="$(cat /etc/hostname)"
# WORKER_NAME="${WORKER_NAME//x/X}"
# WORKER_NAME="${WORKER_NAME//t/T}"
# WORKER_NAME="${WORKER_NAME//s/S}"
TARGET_IMAGE=$(get_rig_conf "TARGET_IMAGE" "0")
TARGET_CONTAINER=$(get_rig_conf "TARGET_CONTAINER" "0")
PODMAN_DOCKER=$(get_rig_conf "PODMAN_DOCKER" "0")
MC_ENGINE=$(get_rig_conf "MC_ENGINE" "0")
MC_START_SCRIPT=$(get_rig_conf "MC_START_SCRIPT" "0")
MC_STOP_SCRIPT=$(get_rig_conf "MC_STOP_SCRIPT" "0")
MC_ALWAYS_LOGS=$(get_rig_conf "MC_ALWAYS_LOGS" "0")
MC_SCREEN_SESSION=$(get_rig_conf "MC_SCREEN_SESSION" "0")
IGNORE_CONTAINER_STARTS_WITH=$(get_rig_conf "IGNORE_CONTAINER_STARTS_WITH" "0")
IGNORE_IMAGE_STARTS_WITH=$(get_rig_conf "IGNORE_IMAGE_STARTS_WITH" "0")
TARGET_CONTAINER_STARTS_WITH=$(get_rig_conf "TARGET_CONTAINER_STARTS_WITH" "0")
TARGET_IMAGE_STARTS_WITH=$(get_rig_conf "TARGET_IMAGE_STARTS_WITH" "0")
MC_MINER_START_STOP=$(get_rig_conf "MC_MINER_START_STOP" "0")
MC_FAN_ALGO=$(get_rig_conf "MC_FAN_ALGO" "0")
MC_RESET_OC_ON_IDLE=$(get_rig_conf "MC_RESET_OC_ON_IDLE" "0")
MC_OC_ALGO=$(get_rig_conf "MC_OC_ALGO" "0")
MC_RESET_POWER_LIMIT=$(get_rig_conf "MC_RESET_POWER_LIMIT" "0")
IGNORE_IMAGE=$(get_rig_conf "IGNORE_IMAGE" "0")
IGNORE_CONTAINER=$(get_rig_conf "IGNORE_CONTAINER" "0")
APPLY_OC=$(get_rig_conf "APPLY_OC" "0")
APPLY_FANS=$(get_rig_conf "APPLY_FANS" "0")
RESET_OC=$(get_rig_conf "RESET_OC" "0")
MINER_NAME=$(get_rig_conf "MINER" "0")
MINER_NAME=$(convert_old_miner_name "$MINER_NAME")
CUSTOM_MINER=$(get_rig_conf "CUSTOM_MINER" "0")
if [[ "${MC_MINER_START_STOP:-${MINER_START_STOP:-true}}" == "false" ]]; then
    echo "[miner] miner start / stop is off ( MINER_START_STOP=false ) - no miner binary check"
    MINER_BIN=""
elif [[ -n "$CUSTOM_MINER" && "$CUSTOM_MINER" != "0" ]]; then
    echo "[miner] CUSTOM_MINER set — skipping built-in miner name/binary checks"
    MINER_BIN="$BASE_DIR/custom/$CUSTOM_MINER/current/$CUSTOM_MINER"
    if [[ ! -f "$MINER_BIN" ]]; then
        echo "$(date): ERROR — CUSTOM_MINER binary not found at '$MINER_BIN'. Did 01-miner_install.sh run with CUSTOM_MINER_URL set?" >&2
        return 1 2>/dev/null || exit 1
    fi
else
    if [[ -z "$MINER_NAME" ]]; then
        echo "$(date): ERROR — MINER not set in rig.conf. Please set MINER ALL <miner_name>, or set CUSTOM_MINER instead." >&2
        return 1 2>/dev/null || exit 1
    fi
    MINER_BIN=$(get_miner_bin "$MINER_NAME")
    if [[ -z "$MINER_BIN" ]]; then
        echo "$(date): ERROR — Could not resolve a binary path for MINER='$MINER_NAME'. Aborting." >&2
        return 1 2>/dev/null || exit 1
    fi
fi
[[ -n "$MINER_BIN" ]] && echo "[miner] $MINER_BIN"
TEMPLATE=$(get_rig_conf "TEMPLATE" "0")
TEMPLATE=$(resolve_worker_name "$TEMPLATE")
WALLET_ADDR=$(get_rig_conf "WALLET_ADDR" "0")
WALLET="${TEMPLATE//%WALLET%/$WALLET_ADDR}"
WALLET="${WALLET//%WAL%/$WALLET_ADDR}"
PASS=$(get_rig_conf "PASS" "0")
PASS=$(resolve_worker_name "$PASS")
PASS=$(resolve_wallet "$PASS")
POOL=$(get_rig_conf "POOL" "0")
POOL=$(resolve_worker_name "$POOL")
POOL=$(resolve_wallet "$POOL")
POOL=$(resolve_pass "$POOL")
POOL_URLS=$(get_rig_conf "POOL_URLS" "0")
POOL_URLS=$(resolve_worker_name "$POOL_URLS")
POOL_URLS=$(resolve_wallet "$POOL_URLS")
POOL_URLS=$(resolve_pass "$POOL_URLS")

if [[ "$POOL" == *"%URL%"* ]]; then
    _pool_url_list=()
    mapfile -t _pool_url_list < <(get_pool_url_list)
    _primary_pool_url="${_pool_url_list[0]:-}"

    POOL="${POOL//%URL%/${_primary_pool_url}}"
fi
ALGO=$(get_rig_conf "ALGO" "0")
ALGO=$(resolve_worker_name "$ALGO")
ALGO=$(resolve_wallet "$ALGO")
ALGO=$(resolve_pass "$ALGO")
ALGO=$(resolve_url_indexed "$ALGO")
ALGO=$(resolve_url "$ALGO")
ARGS=$(get_rig_conf "ARGS" "0")
ARGS=$(resolve_tokens "$ARGS")

MINER_COMMAND=$(get_rig_conf "MINER_COMMAND" "0")
MINER_COMMAND=$(resolve_tokens "$MINER_COMMAND")
HUGEPAGES=$(get_rig_conf "HUGEPAGES" "0")
CPU_CONFIG=$(get_rig_conf "CPU_CONFIG" "0")
CPU=$(get_rig_conf "CPU" "0")
EOF
sudo tee /usr/local/bin/lib/03-cpu_threads.sh > /dev/null <<'EOF'
################################################################################
# WARNING - FOR TESTING / EXPERIMENTAL PURPOSES ONLY
# OctaSpace gives a clear warning about mining outside of its own idle mining
# platform (idle jobs). A miner or other heavy workload started on a node any
# other way keeps running during a rental and takes the GPU, CPU or memory the
# renter paid for, and a node caught doing this can be taken off the marketplace.
# https://docs.octa.space/idle-jobs  (section: Do not run workloads outside idle jobs)
# Use at your own risk.
################################################################################
TOTAL_THREADS=$(nproc)
CPU_THREADS=$((TOTAL_THREADS - 1))
CPU_AFFINITY=""
if [[ "$MINER_NAME" == "xmrig" || "$MINER_NAME" == "rabid-miner-cpu" || "$CUSTOM_MINER" == "rabid-miner-cpu" ]]; then
    RX_THREADS=-1
    if [[ "$TOTAL_THREADS" -eq 32 ]]; then
        RX_THREADS=31
        RX_CORES=(0 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31)
    elif [[ "$TOTAL_THREADS" -eq 24 ]]; then
        RX_THREADS=23
        RX_CORES=(0 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23)
    fi
    if [[ "$RX_THREADS" -ne -1 ]]; then
        BITMASK=0
        for core in "${RX_CORES[@]}"; do
            (( BITMASK |= (1 << core) ))
        done
        RX_MASK=$(printf "0x%X" "$BITMASK")
        CPU_AFFINITY="--cpu-affinity=$RX_MASK"
    fi
fi
EOF
sudo tee /usr/local/bin/lib/04-algo_config.sh > /dev/null <<'EOF'
################################################################################
# WARNING - FOR TESTING / EXPERIMENTAL PURPOSES ONLY
# OctaSpace gives a clear warning about mining outside of its own idle mining
# platform (idle jobs). A miner or other heavy workload started on a node any
# other way keeps running during a rental and takes the GPU, CPU or memory the
# renter paid for, and a node caught doing this can be taken off the marketplace.
# https://docs.octa.space/idle-jobs  (section: Do not run workloads outside idle jobs)
# Use at your own risk.
################################################################################
WARTHOG_TARGET=""
if [[ "$ALGO" == "warthog" ]]; then
    if (( TOTAL_THREADS >= 32 )); then
        WARTHOG_TARGET=47000000
    elif (( TOTAL_THREADS >= 24 )); then
        WARTHOG_TARGET=37000000
    else
        WARTHOG_TARGET=30000000
    fi
fi
EOF
ls -lh /usr/local/bin/lib/
