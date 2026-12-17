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
