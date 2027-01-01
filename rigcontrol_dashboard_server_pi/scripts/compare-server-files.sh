#!/usr/bin/env bash
# compare-server-files.sh - compares the server files on this machine with the ones on GitHub
# nothing is changed, the repo is downloaded to a temp folder and removed again, the files are checked against SHA256SUMS first
#   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/compare-server-files.sh | sudo bash
#   ... | sudo bash -s -- --dir /home/user/rigcontrol-server     (default: found automatically)
#   ... | sudo bash -s -- --diff                                  also show what is different
# the exit code is 0 when everything matches, 1 when something differs, 2 on an error
set -uo pipefail

ZIP_URL="${RIGCONTROL_ZIP_URL:-https://github.com/greenfirn/RigControl-public/archive/refs/heads/main.zip}"

# GitHub download, with the token for a private repo ( RIGCONTROL_TOKEN, set by the dashboard from the server's own files, never typed in a command )
ghfetch() {   # ghfetch <url> <outfile>: the token is only ever sent to api.github.com
    local url="$1" out="$2" rest owner repo br path
    if [ -n "${RIGCONTROL_TOKEN:-}" ]; then
        case "$url" in
            https://raw.githubusercontent.com/*)
                rest="${url#https://raw.githubusercontent.com/}"; owner="${rest%%/*}"; rest="${rest#*/}"; repo="${rest%%/*}"; rest="${rest#*/}"; br="${rest%%/*}"; path="${rest#*/}"
                curl -fsSL --retry 2 --connect-timeout 15 -H "Authorization: Bearer $RIGCONTROL_TOKEN" -H "Accept: application/vnd.github.raw" "https://api.github.com/repos/$owner/$repo/contents/$path?ref=$br" -o "$out"; return ;;
            https://github.com/*/archive/refs/heads/*.zip)
                rest="${url#https://github.com/}"; owner="${rest%%/*}"; rest="${rest#*/}"; repo="${rest%%/*}"; br="${rest##*/}"; br="${br%.zip}"
                curl -fsSL --retry 2 --connect-timeout 15 -H "Authorization: Bearer $RIGCONTROL_TOKEN" -H "Accept: application/vnd.github+json" "https://api.github.com/repos/$owner/$repo/zipball/$br" -o "$out"; return ;;
        esac
    fi
    curl -fsSL --retry 2 --connect-timeout 15 "$url" -o "$out"
}
DIR=""; SHOW_DIFF=0
while [ $# -gt 0 ]; do
    case "$1" in
        --dir) DIR="${2:-}"; shift 2 ;;
        --diff) SHOW_DIFF=1; shift ;;
        -h|--help) sed -n 2,8p "$0" 2>/dev/null; exit 0 ;;
        *) echo "unknown option: $1 (use --dir, --diff)"; exit 2 ;;
    esac
done
for c in curl unzip python3 sha256sum; do command -v "$c" >/dev/null 2>&1 || { echo "$c is needed"; exit 2; }; done
if [ -z "$DIR" ]; then
    for d in /home/*/rigcontrol-server /root/rigcontrol-server "$HOME/rigcontrol-server"; do
        [ -f "$d/.env" ] && { DIR="$d"; break; }
    done
fi
[ -n "$DIR" ] && [ -f "$DIR/.env" ] || { echo "rigcontrol-server folder not found, use --dir"; exit 2; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
echo "downloading the files from GitHub ..."
ghfetch "$ZIP_URL" "$TMP/rc.zip" || { echo "download failed: $ZIP_URL"; exit 2; }
unzip -q -o "$TMP/rc.zip" -d "$TMP/rc" || { echo "could not unpack the download"; exit 2; }
TOP="$(find "$TMP/rc" -mindepth 1 -maxdepth 1 -type d | head -n1)"
SRV="$TOP/rigcontrol_dashboard_server_pi"
[ -d "$SRV" ] && [ -d "$TOP/static" ] || { echo "the download does not contain the server files"; exit 2; }
# the unpacked zip is compared with SHA256SUMS ( the sha256 of every file in the repo, downloaded separately from raw, repo root, made by
# tools/make-sha256sums.bat ) before it is used: every listed file must be there with the same sha256 and the zip must have no unlisted file, so the
# comparison is made with the genuine files. a difference = stop ( exit 2 ), SHA256SUMS not available = "not verified" and it goes on.
# RIGCONTROL_SKIP_VERIFY=1 skips the check
verify_tree() {
    local sums="$TMP/SHA256SUMS" line want f got n=0 bad=0 extra
    if [ "${RIGCONTROL_SKIP_VERIFY:-0}" = "1" ]; then echo "download: verify skipped"; return 0; fi
    ghfetch "${RIGCONTROL_SUMS_URL:-${RIGCONTROL_RAW_ROOT:-https://raw.githubusercontent.com/greenfirn/RigControl-public/main}/SHA256SUMS}" "$sums" 2>/dev/null && [ -s "$sums" ] || { echo "download: not verified ( SHA256SUMS is not available )"; return 0; }
    while IFS= read -r line; do
        want="${line%% *}"; f="${line#*  }"
        [ -n "$f" ] || continue
        if [ ! -f "$TOP/$f" ]; then case "${f##*/}" in .gitattributes|.gitignore) continue ;; esac; echo "MISSING $f ( listed in SHA256SUMS, not in the download )" >&2; bad=1; continue; fi
        got="$(sha256sum < "$TOP/$f" | cut -d' ' -f1)"
        if [ "$got" = "$want" ]; then n=$((n + 1)); else echo "REFUSED $f  sha256 DOES NOT MATCH SHA256SUMS ( ${got:0:12}... vs ${want:0:12}... )" >&2; bad=1; fi
    done < "$sums"
    extra="$(comm -13 <(cut -c67- "$sums" | LC_ALL=C sort) <(cd "$TOP" && find . -type f | sed 's|^\./||' | grep -vx 'SHA256SUMS' | LC_ALL=C sort))"
    if [ -n "$extra" ]; then echo "$extra" | sed 's/^/NOT LISTED /' | head -n 20 >&2; bad=1; fi
    [ "$bad" -eq 0 ] || { echo "the download does not match SHA256SUMS, nothing was compared ( run it again, right after a push GitHub can serve an old copy for a moment, RIGCONTROL_SKIP_VERIFY=1 skips the check )" >&2; exit 2; }
    echo "download: all $n files match SHA256SUMS"
}
verify_tree
MERGE="$SRV/scripts/merge_settings.py"
echo "server folder: $DIR"
echo

TOTAL_DIFF=0
sum_line() { printf '  %-34s %s\n' "$1" "$2"; }

# compare_tree <title> <fix> <src dir> <dst dir> [exclude grep -E pattern]
compare_tree() {
    local title="$1" fix="$2" src="$3" dst="$4" excl="${5:-^$}"
    local same=0 diff=0 miss=0 f rel list=()
    if [ ! -d "$src" ]; then return; fi
    while IFS= read -r f; do
        rel="${f#$src/}"
        if echo "$rel" | grep -Eq "$excl"; then continue; fi
        if [ ! -f "$dst/$rel" ]; then miss=$((miss+1)); list+=("MISSING    $rel")
        elif cmp -s "$f" "$dst/$rel"; then same=$((same+1))
        else
            diff=$((diff+1)); list+=("DIFFERENT  $rel")
            if [ "$SHOW_DIFF" -eq 1 ]; then list+=("$(diff -u --label "installed $rel" --label "github $rel" "$dst/$rel" "$f" | sed -n 3,40p | sed 's/^/             /')"); fi
        fi
    done < <(find "$src" -type f -not -path "*/__pycache__/*" -not -name "*.pyc" | sort)
    if [ $((diff+miss)) -eq 0 ]; then
        sum_line "$title" "same ($same files)"
    else
        TOTAL_DIFF=$((TOTAL_DIFF+diff+miss))
        sum_line "$title" "$diff different, $miss missing, $same same   -> $fix"
        local n=0 line
        for line in "${list[@]}"; do
            n=$((n+1)); if [ "$n" -le 25 ] || [ "$SHOW_DIFF" -eq 1 ]; then echo "      $line"; fi
        done
        [ "${#list[@]}" -gt 25 ] && [ "$SHOW_DIFF" -eq 0 ] && echo "      ... $(( ${#list[@]} - 25 )) more (use --diff)"
    fi
}

# compare_file <title> <fix> <src file> <dst file>
compare_file() {
    local title="$1" fix="$2" src="$3" dst="$4"
    if [ ! -f "$dst" ]; then TOTAL_DIFF=$((TOTAL_DIFF+1)); sum_line "$title" "MISSING   -> $fix"
    elif cmp -s "$src" "$dst"; then sum_line "$title" "same"
    else
        TOTAL_DIFF=$((TOTAL_DIFF+1)); sum_line "$title" "DIFFERENT   -> $fix"
        [ "$SHOW_DIFF" -eq 1 ] && diff -u --label "installed $title" --label "github $title" "$dst" "$src" | sed -n 3,60p | sed 's/^/      /'
    fi
}

# compare_conf <title> <fix> <src file> <dst file> <note>: same, ignoring the per-install lines (allowed networks, require_certificate)
compare_conf() {
    local title="$1" fix="$2" src="$3" dst="$4" note="$5"
    local norm='/^[[:space:]]*remote_ip[[:space:]]/d; /^[[:space:]]*#\?[[:space:]]*require_certificate/d'
    if [ ! -f "$dst" ]; then TOTAL_DIFF=$((TOTAL_DIFF+1)); sum_line "$title" "MISSING   -> $fix"
    elif diff -q <(sed "$norm" "$src") <(sed "$norm" "$dst") >/dev/null; then sum_line "$title" "same ($note)"
    else
        TOTAL_DIFF=$((TOTAL_DIFF+1)); sum_line "$title" "DIFFERENT   -> $fix"
        [ "$SHOW_DIFF" -eq 1 ] && diff -u --label "installed $title" --label "github $title" <(sed "$norm" "$dst") <(sed "$norm" "$src") | sed -n 3,60p | sed 's/^/      /'
    fi
}

# compare_settings <title> <kind> <your file> <new file>: lists the new options your file does not have yet
compare_settings() {
    local title="$1" kind="$2" mine="$3" new="$4" out
    if [ ! -f "$mine" ]; then TOTAL_DIFF=$((TOTAL_DIFF+1)); sum_line "$title" "MISSING   -> --update --all"; return; fi
    out="$(python3 "$MERGE" "$kind" "$mine" "$new" --dry 2>&1)"
    if [ -z "$out" ]; then sum_line "$title" "no new options"
    else TOTAL_DIFF=$((TOTAL_DIFF+1)); sum_line "$title" "new options: $out   -> --update --all"; fi
}

echo "web files and the server program (--update):"
compare_tree "static/ (dashboard web files)" "--update" "$TOP/static" "$DIR/rigcontrol-ws/static" '^config/templates\.json$'
compare_file "rigcontrol_dashboard_server.py" "--update" "$SRV/rigcontrol-ws/rigcontrol_dashboard_server.py" "$DIR/rigcontrol-ws/rigcontrol_dashboard_server.py"
echo
echo "other server files (--update --all):"
compare_tree "rigcontrol-ws/ other files" "--update --all" "$SRV/rigcontrol-ws" "$DIR/rigcontrol-ws" '^(static/|rigcontrol_dashboard_server\.py$|rigcontrol_config\.json$|accessKeys\.csv|.*\.db$)'
compare_tree "scripts/" "--update --all" "$SRV/scripts" "$DIR/scripts"
compare_tree "guides/" "--update --all" "$SRV/guides" "$DIR/guides"
for f in install.sh manual-setup.md step-by-step.md README.md .env.example; do
    [ -f "$SRV/$f" ] && compare_file "$f" "--update --all" "$SRV/$f" "$DIR/$f"
done
echo
echo "your settings (new options only, your values are never compared):"
compare_settings ".env" env "$DIR/.env" "$SRV/.env.example"
compare_settings "docker-compose.yml" compose "$DIR/docker-compose.yml" "$SRV/docker-compose.yml"
compare_settings "rigcontrol_config.json" json "$DIR/rigcontrol-ws/rigcontrol_config.json" "$SRV/rigcontrol-ws/rigcontrol_config.json"
compare_settings "static/config/templates.json" json "$DIR/rigcontrol-ws/static/config/templates.json" "$TOP/static/config/templates.json"
compare_settings "static/config/coins.json" json "$DIR/rigcontrol-ws/static/config/coins.json" "$TOP/static/config/coins.json"
compare_settings "static/config/miners.json" json "$DIR/rigcontrol-ws/static/config/miners.json" "$TOP/static/config/miners.json"
compare_settings "static/config/mappings.json" json "$DIR/rigcontrol-ws/static/config/mappings.json" "$TOP/static/config/mappings.json"
compare_settings "static/config/oc_args.json" json "$DIR/rigcontrol-ws/static/config/oc_args.json" "$TOP/static/config/oc_args.json"
compare_settings "static/config/oc_reset.json" json "$DIR/rigcontrol-ws/static/config/oc_reset.json" "$TOP/static/config/oc_reset.json"
compare_settings "static/config/profitability.json" json "$DIR/rigcontrol-ws/static/config/profitability.json" "$TOP/static/config/profitability.json"
echo
echo "optional (only when asked for):"
compare_tree "themes/ (--themes)" "--update --themes" "$TOP/themes" "$DIR/rigcontrol-ws/themes"
compare_conf "caddy/Caddyfile (--caddy)" "--update --caddy" "$SRV/caddy/Caddyfile" "$DIR/caddy/Caddyfile" "ignoring your allowed networks"
compare_conf "mosquitto.conf (--mos)" "--update --mos" "$SRV/mosquitto/config/mosquitto.conf" "$DIR/mosquitto/config/mosquitto.conf" "ignoring your require_certificate setting"

if command -v docker >/dev/null 2>&1 && docker ps --format '{{.Names}}' 2>/dev/null | grep -qx rigcontrol-ws; then
    echo
    echo "running container rigcontrol-ws (the files are copied into the image when it is built):"
    c_py="$(docker exec rigcontrol-ws sha256sum /app/rigcontrol_dashboard_server.py 2>/dev/null | cut -d' ' -f1)"
    d_py="$(sha256sum "$DIR/rigcontrol-ws/rigcontrol_dashboard_server.py" 2>/dev/null | cut -d' ' -f1)"
    if [ -n "$c_py" ] && [ "$c_py" = "$d_py" ]; then sum_line "server program in the container" "same as on disk"
    else TOTAL_DIFF=$((TOTAL_DIFF+1)); sum_line "server program in the container" "NOT the file on disk   -> rebuild: --update"; fi
    c_st="$(docker exec rigcontrol-ws sh -c 'cd /app/static && find . -type f | sort | xargs sha256sum | sha256sum' 2>/dev/null | cut -d' ' -f1)"
    d_st="$(cd "$DIR/rigcontrol-ws/static" 2>/dev/null && find . -type f | sort | xargs sha256sum | sha256sum | cut -d' ' -f1)"
    if [ -n "$c_st" ] && [ "$c_st" = "$d_st" ]; then sum_line "web files in the container" "same as on disk"
    else TOTAL_DIFF=$((TOTAL_DIFF+1)); sum_line "web files in the container" "NOT the files on disk   -> rebuild: --update"; fi
fi

echo
if [ "$TOTAL_DIFF" -eq 0 ]; then echo "everything matches GitHub"; exit 0; fi
echo "$TOTAL_DIFF difference(s). update with:"
echo "f=\$(mktemp); curl -fsSL \"https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh\" -o \"\$f\" && echo \"\$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '\$2==\"rigcontrol_dashboard_server_pi/install.sh\" {print \$1}')  \$f\" | sha256sum -c - && sudo bash \"\$f\" --update; rc=\$?; rm -f \"\$f\"; (exit \$rc)"
echo "(add --all, --themes, --caddy, --mos as listed)"
exit 1
