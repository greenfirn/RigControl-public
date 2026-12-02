################################################################################
# WARNING - FOR TESTING / EXPERIMENTAL PURPOSES ONLY
# OctaSpace gives a clear warning about mining outside of its own idle mining
# platform (idle jobs). A miner or other heavy workload started on a node any
# other way keeps running during a rental and takes the GPU, CPU or memory the
# renter paid for, and a node caught doing this can be taken off the marketplace.
# https://docs.octa.space/idle-jobs  (section: Do not run workloads outside idle jobs)
# Use at your own risk.
################################################################################
sudo apt update -qq
sudo apt install -y jq
sudo tee /usr/local/bin/update_miner_versions.sh > /dev/null <<'EOF'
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
: "${MINER_CONF:=/etc/rigcontrol/miner.conf}"

UA="rigcloud-version-updater"
AUTH_HEADER=()
if [[ -n "${GITHUB_TOKEN:-}" ]]; then
    AUTH_HEADER=(-H "Authorization: Bearer $GITHUB_TOKEN")
fi
declare -A REPO=(
    [XMRIG_VERSION]="xmrig/xmrig"
    [BZMINER_VERSION]="bzminer/bzminer"
    [WILDRIG_VERSION]="andru-kun/wildrig-multi"
    [SRBMINER_VERSION]="doktor83/SRBMiner-Multi"
    [SRBMINER-CPU_VERSION]="doktor83/SRBMiner-Multi"
    [RIGEL_VERSION]="rigelminer/rigel"
    [LOLMINER_VERSION]="Lolliedieb/lolMiner-releases"
    [ONEZEROMINER_VERSION]="OneZeroMiner/OneZeroMiner"
    [GMINER_VERSION]="develsoftware/GMinerRelease"
    [TEAMREDMINER_VERSION]="todxx/teamredminer"
    [TREXMINER_VERSION]="trexminer/T-Rex"
)
KEY_ORDER=(
    XMRIG_VERSION
    BZMINER_VERSION
    WILDRIG_VERSION
    SRBMINER_VERSION
    SRBMINER-CPU_VERSION
    RIGEL_VERSION
    LOLMINER_VERSION
    ONEZEROMINER_VERSION
    GMINER_VERSION
    TEAMREDMINER_VERSION
    TREXMINER_VERSION
)
declare -A NAME_TO_KEY=(
    [xmrig]="XMRIG_VERSION"
    [xmrig-cpu]="XMRIG_VERSION"
    [xmrig-gpu]="XMRIG_VERSION"
    [bzminer]="BZMINER_VERSION"
    [wildrig]="WILDRIG_VERSION"
    [srbminer]="SRBMINER_VERSION"
    [srbminer-gpu]="SRBMINER_VERSION"
    [srbminer-multi]="SRBMINER_VERSION"
    [srbminer-cpu]="SRBMINER-CPU_VERSION"
    [rigel]="RIGEL_VERSION"
    [lolminer]="LOLMINER_VERSION"
    [onezerominer]="ONEZEROMINER_VERSION"
    [gminer]="GMINER_VERSION"
    [teamredminer]="TEAMREDMINER_VERSION"
    [t-rex]="TREXMINER_VERSION"
    [trex]="TREXMINER_VERSION"
    [trexminer]="TREXMINER_VERSION"
)
OUTPUT_ONLY=false
POS_ARGS=()
for arg in "$@"; do
    if [[ "$arg" == "--output" ]]; then
        OUTPUT_ONLY=true
    else
        POS_ARGS+=("$arg")
    fi
done
set -- ${POS_ARGS[@]+"${POS_ARGS[@]}"}
usage() {
    echo "Usage: $(basename "$0") [--output] [miner_name ...]"
    echo ""
    echo "  No arguments      - check/update ALL known miners"
    echo "  miner_name ...    - check/update only the named miner(s), leaving all others untouched"
    echo "  --output          - only show the copy/paste miner.conf command, never write $MINER_CONF (no question asked)"
    echo "                      without --output, when versions changed, you are asked: update miner.conf or just show the output"
    echo ""
    echo "Valid miner names: xmrig, bzminer, wildrig, srbminer, srbminer-cpu, rigel, lolminer, onezerominer, gminer, teamredminer, t-rex (aliases: trex, trexminer)"
}
if [[ $# -eq 1 && ( "$1" == "-h" || "$1" == "--help" ) ]]; then
    usage
    exit 0
fi
SELECTED_KEYS=()
if [[ $# -eq 0 ]]; then
    SELECTED_KEYS=("${KEY_ORDER[@]}")
else
    for arg in "$@"; do
        arg_lower=$(echo "$arg" | tr '[:upper:]' '[:lower:]')
        key="${NAME_TO_KEY[$arg_lower]:-}"
        if [[ -z "$key" ]]; then
            echo "[warn] Unknown miner name: '$arg' - skipping" >&2
            continue
        fi

        already_selected=false
        for k in "${SELECTED_KEYS[@]:-}"; do
            [[ "$k" == "$key" ]] && already_selected=true && break
        done
        [[ "$already_selected" == true ]] || SELECTED_KEYS+=("$key")
    done
    if [[ ${#SELECTED_KEYS[@]} -eq 0 ]]; then
        echo "[error] No valid miner names given." >&2
        usage
        exit 1
    fi
fi
STRIP_V_KEYS=("XMRIG_VERSION" "ONEZEROMINER_VERSION" "TEAMREDMINER_VERSION")
should_strip_v() {
    local key="$1"
    local k
    for k in "${STRIP_V_KEYS[@]}"; do
        [[ "$k" == "$key" ]] && return 0
    done
    return 1
}
get_latest_tag() {
    local repo="$1"
    local response
    response=$(curl -fsSL --max-time 15 "${AUTH_HEADER[@]}" \
        -H "Accept: application/vnd.github+json" \
        -H "User-Agent: $UA" \
        "https://api.github.com/repos/$repo/releases/latest" 2>/dev/null) || return 1
    local tag
    if command -v jq > /dev/null 2>&1; then
        tag=$(echo "$response" | jq -r '.tag_name // empty' 2>/dev/null)
    else
        tag=$(echo "$response" | grep -oP '"tag_name":\s*"\K[^"]+' | head -1)
    fi
    [[ -n "$tag" ]] || return 1
    echo "$tag"
}
get_current_version() {
    local key="$1"
    [[ -f "$MINER_CONF" ]] || { echo ""; return; }
    local file_key file_gpu rest_of_line combined value
    while read -r file_key file_gpu rest_of_line; do
        [[ -z "$file_key" || "$file_key" =~ ^# ]] && continue
        [[ "$file_key" != "$key" ]] && continue
        if [[ "$file_gpu" == \"* || -z "$rest_of_line" ]]; then
            combined="$file_gpu${rest_of_line:+ $rest_of_line}"
        else
            combined="$rest_of_line"
        fi
        value="${combined#\"}"
        value="${value%\"}"
        echo "$value"
        return
    done < "$MINER_CONF"
    echo ""
}
print_tee_cmd() {
    echo "sudo mkdir -p /etc/rigcontrol"
    echo "sudo tee $MINER_CONF > /dev/null <<'EOF'"
    local k
    for k in "${KEY_ORDER[@]}"; do
        echo "$k \"${NEW_VERSION[$k]}\""
    done
    echo "EOF"
}
echo "========================================"
echo "MINER VERSION UPDATE (from GitHub releases)"
echo "========================================"
echo "$(date): miner.conf = $MINER_CONF"
declare -A NEW_VERSION
declare -A OLD_VERSION
CHANGED=0
FAILED=0
for key in "${KEY_ORDER[@]}"; do
    NEW_VERSION[$key]="$(get_current_version "$key")"
done
if [[ ${#SELECTED_KEYS[@]} -eq ${#KEY_ORDER[@]} ]]; then
    echo "$(date): Checking ALL miners"
else
    echo "$(date): Checking: ${SELECTED_KEYS[*]}"
fi
for key in "${SELECTED_KEYS[@]}"; do
    repo="${REPO[$key]}"
    old="${NEW_VERSION[$key]}"
    OLD_VERSION[$key]="$old"
    echo "[check] $key ($repo): current = ${old:-<unset>}"
    if ! tag="$(get_latest_tag "$repo")"; then
        echo "[check]   WARNING: could not fetch latest release for $repo - keeping current value" >&2
        NEW_VERSION[$key]="$old"
        ((FAILED++)) || true
        continue
    fi
    if should_strip_v "$key"; then
        tag="${tag#v}"
        tag="${tag#V}"
    fi
    NEW_VERSION[$key]="$tag"
    if [[ "$tag" != "$old" ]]; then
        echo "[check]   -> new version available: ${old:-<unset>} -> $tag"
        ((CHANGED++)) || true
    else
        echo "[check]   -> already up to date"
    fi
done
echo "========================================"
if [[ $FAILED -gt 0 ]]; then
    echo "$(date): WARNING - $FAILED miner(s) could not be checked (see warnings above); their existing versions were kept as-is."
fi
if [[ $CHANGED -eq 0 ]]; then
    echo "$(date): No version changes - $MINER_CONF left untouched."
    echo "$(date): Current versions as a copy/paste command:"
    echo "----------------------------------------"
    print_tee_cmd
    echo "----------------------------------------"
    exit 0
fi
if [[ "$OUTPUT_ONLY" != true && -t 0 ]]; then
    echo "$(date): $CHANGED version(s) changed."
    read -r -p "Update $MINER_CONF now, or just show the output? [U]pdate / [s]how output: " ANSWER
    case "${ANSWER:-u}" in
        s|S|show|output) OUTPUT_ONLY=true ;;
    esac
fi
if [[ "$OUTPUT_ONLY" == true ]]; then
    echo "$(date): $CHANGED version(s) changed - $MINER_CONF NOT written, copy/paste command with the new versions:"
    echo "----------------------------------------"
    print_tee_cmd
    echo "----------------------------------------"
    exit 0
fi
echo "$(date): Writing updated $MINER_CONF ($CHANGED version(s) changed)..."
mkdir -p /etc/rigcontrol
tee "$MINER_CONF" > /dev/null <<CONF
XMRIG_VERSION "${NEW_VERSION[XMRIG_VERSION]}"
BZMINER_VERSION "${NEW_VERSION[BZMINER_VERSION]}"
WILDRIG_VERSION "${NEW_VERSION[WILDRIG_VERSION]}"
SRBMINER_VERSION "${NEW_VERSION[SRBMINER_VERSION]}"
SRBMINER-CPU_VERSION "${NEW_VERSION[SRBMINER-CPU_VERSION]}"
RIGEL_VERSION "${NEW_VERSION[RIGEL_VERSION]}"
LOLMINER_VERSION "${NEW_VERSION[LOLMINER_VERSION]}"
ONEZEROMINER_VERSION "${NEW_VERSION[ONEZEROMINER_VERSION]}"
GMINER_VERSION "${NEW_VERSION[GMINER_VERSION]}"
TEAMREDMINER_VERSION "${NEW_VERSION[TEAMREDMINER_VERSION]}"
TREXMINER_VERSION "${NEW_VERSION[TREXMINER_VERSION]}"
CONF
echo "========================================"
echo "MINER VERSIONS UPDATED"
echo "========================================"
echo "$(date): Complete command with the new versions (copy/paste to update miner.conf on other rigs):"
echo "----------------------------------------"
print_tee_cmd
echo "----------------------------------------"
echo "$(date): Services NOT restarted automatically - restart docker_events_cpu/gpu manually to pick up the new version(s)."
echo "$(date): Done."
EOF
sudo chmod +x /usr/local/bin/update_miner_versions.sh
sudo /usr/local/bin/update_miner_versions.sh --output
