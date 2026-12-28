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
