#!/usr/bin/env bash
# RigControl dashboard server install / update (Raspberry Pi / Ubuntu)
#
# new install (docker, files, broker password, server certificate, settings, start):
#   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh | sudo bash -s -- --ip 10.10.0.10
# update an existing install (new files, keeps your settings, passwords, certificates and databases):
#   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh | sudo bash -s -- --update
#
# anything not given as an option is asked (passwords are typed hidden), the manual steps are in manual-setup.md
#
# --ip          the server's static IPv4 address (the certificate is made for it)
# --pass        MQTT password for the workers and the dashboard
# --web-pass    login password for the dashboard (the local network and remote access through Tailscale)
# --tz          time zone, for example America/Toronto (default: keep the current one)
# --lan         your local network(s), for example 192.168.1.0/24, several with commas or repeated: --lan 192.168.1.0/24,192.168.20.0/24 (default: the /24 of --ip)
# --gmail-user  Gmail address that sends the emails      (optional, all three for email)
# --gmail-pass  Gmail App Password (not your normal one) (optional)
# --email-to    address(es) that receive the emails      (optional)
# --view-only   true (default) / false, see guides/2FA.md
# --dir         install folder (default: ~/rigcontrol-server of the user running sudo)
# --new         new install, replaces the settings and passwords
# --update      quick update: the web files and the server program, only rigcontrol-ws is restarted. only those files are downloaded, each checked against SHA256SUMS ( the other options download the whole repo as a zip and every file SHA256SUMS lists is checked after it is unpacked )
# --all         with --update: also merge all the other server files: the new options are added to your .env, docker-compose.yml and
#               rigcontrol_config.json, your values are kept, a backup of each is made
# --themes      with --update: copy the themes folder (a lot of files, so it is not part of a plain update or --all). on its own (--update --themes) only the
#               theme files are copied, nothing is rebuilt or restarted; together with --all, --caddy or --mos it is part of that update
# --jsons       with --update: comma separated list of json files in static/config ( coins.json,miners.json,mappings.json,oc_args.json,oc_reset.json,profitability.json,templates.json ):
#               each one on the server is replaced with the version from the repo ( your own entries in it are lost, the old file is kept in json-backups/ ). works with a plain update
# --caddy       with --update: also replace caddy/Caddyfile with the new one (your allowed networks are kept, backup made) and recreate caddy
# --mos         with --update: also replace mosquitto/config/mosquitto.conf with the new one (your require_certificate setting is kept, backup made) and recreate mosquitto
# -y            do not ask for confirmation
set -uo pipefail

ZIP_URL="${RIGCONTROL_ZIP_URL:-https://github.com/greenfirn/RigControl-public/archive/refs/heads/main.zip}"

IP=""; MQTT_PASS=""; WEB_PASS=""; TZ_WANT=""; LAN_CIDR=""
GMAIL_USER=""; GMAIL_PASS=""; EMAIL_TO=""; VIEW_ONLY=""; DIR=""
MODE=""; ASSUME_YES=0; MERGE_ALL=0; DO_CADDY=0; DO_MOS=0; DO_THEMES=0; JSONS=""

usage() {
    cat <<USAGE
usage: new install:  sudo bash install.sh --ip <server ip> [--pass <mqtt password>] [--web-pass <login password>]
       update:       sudo bash install.sh --update

  --ip          the server's static IPv4 address, e.g. 10.10.0.10
  --pass        MQTT password (asked if missing)
  --web-pass    login password for the dashboard, local network and remote access (asked if missing)
  --tz          time zone, e.g. America/Toronto (default: keep the current one)
  --lan         local network(s) allowed on the dashboard, e.g. 192.168.1.0/24, several (vlans) with commas or repeated:
                --lan 192.168.1.0/24,192.168.20.0/24 (default: the /24 of --ip, include it when you set your own)
  --gmail-user  Gmail address that sends the emails (optional)
  --gmail-pass  Gmail App Password (optional)
  --email-to    address(es) that receive the emails (optional)
  --view-only   true (default) or false
  --dir         install folder (default: ~/rigcontrol-server)
  --new         new install, replaces the settings and passwords
  --update      quick update: the web files and the server program, only rigcontrol-ws is restarted
  --all         with --update: also merge all the other server files (.env, docker-compose.yml, rigcontrol_config.json): the new
                options are added to yours, your existing values are kept, a backup of each is kept as <file>.bak-<date>
  --themes      with --update: copy the themes folder (a lot of files, so it is not part of a plain update or --all); on its own
                (--update --themes) only the theme files are copied, nothing is restarted
  --jsons       with --update: comma separated list of json files in static/config (coins.json, miners.json, mappings.json, oc_args.json, oc_reset.json,
                profitability.json, templates.json): each one on the server is replaced with the repo version, your own entries in
                it are lost, the old file is kept in json-backups/
  --caddy       with --update: also replace caddy/Caddyfile with the new one (your allowed networks are kept) and recreate caddy,
                for big changes, the old file is kept as Caddyfile.bak-<date>
  --mos         with --update: also replace mosquitto/config/mosquitto.conf with the new one (your require_certificate setting
                is kept) and recreate mosquitto, for big changes, all workers reconnect, the old file is kept as mosquitto.conf.bak-<date>
  -y, --yes     do not ask for confirmation
  -h, --help    this help
USAGE
}

errors=()

set_opt() {
    case "$1" in
        --ip) IP="$2" ;;
        --pass) MQTT_PASS="$2" ;;
        --web-pass) WEB_PASS="$2" ;;
        --tz) TZ_WANT="$2" ;;
        --lan) LAN_CIDR="${LAN_CIDR:+$LAN_CIDR,}$2" ;;
        --gmail-user) GMAIL_USER="$2" ;;
        --gmail-pass) GMAIL_PASS="$2" ;;
        --email-to) EMAIL_TO="$2" ;;
        --view-only) VIEW_ONLY="$2" ;;
        --dir) DIR="$2" ;;
        *) errors+=("unknown option: $1") ;;
    esac
}

while [ $# -gt 0 ]; do
    case "$1" in
        --new)    if [ "$MODE" = "update" ]; then errors+=("--new and --update can't be used together"); fi; MODE="new"; shift ;;
        --update) if [ "$MODE" = "new" ]; then errors+=("--new and --update can't be used together"); fi; MODE="update"; shift ;;
        -y|--yes) ASSUME_YES=1; shift ;;
        --all) MERGE_ALL=1; shift ;;
        --themes) DO_THEMES=1; shift ;;
        --caddy) DO_CADDY=1; shift ;;
        --mos) DO_MOS=1; shift ;;
        --jsons) if [ $# -ge 2 ]; then JSONS="${JSONS:+$JSONS,}$2"; shift 2; else errors+=("--jsons needs a value"); shift; fi ;;
        --jsons=*) JSONS="${JSONS:+$JSONS,}${1#--jsons=}"; shift ;;
        -h|--help) usage; exit 0 ;;
        --*=*) set_opt "${1%%=*}" "${1#*=}"; shift ;;
        --ip|--pass|--web-pass|--tz|--lan|--gmail-user|--gmail-pass|--email-to|--view-only|--dir)
            if [ $# -ge 2 ]; then set_opt "$1" "$2"; shift 2; else errors+=("$1 needs a value"); shift; fi ;;
        *) errors+=("unknown option: $1"); shift ;;
    esac
done

valid_ipv4() {
    local ip="$1" o
    [[ "$ip" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || return 1
    local IFS=.
    for o in $ip; do [ "$((10#$o))" -le 255 ] || return 1; done
    return 0
}
valid_cidr() { [[ "$1" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}/[0-9]{1,2}$ ]] && valid_ipv4 "${1%/*}" && [ "${1#*/}" -le 32 ]; }
valid_pass() { [ "${#1}" -ge 8 ] && [[ "$1" =~ ^[A-Za-z0-9._+=:,@%^*!~?/-]+$ ]]; }
PASS_RULE="at least 8 characters: letters, digits and . _ - + = : , @ % ^ * ! ~ ? / (no spaces, quotes, \$ or #)"

[ -n "$IP" ] && ! valid_ipv4 "$IP" && errors+=("--ip '$IP' is not a valid IPv4 address")
LAN_CIDR="${LAN_CIDR// /}"
if [ -n "$LAN_CIDR" ]; then
    IFS=',' read -r -a LAN_LIST <<< "$LAN_CIDR"
    for c in "${LAN_LIST[@]}"; do valid_cidr "$c" || errors+=("--lan '$c' is not a network like 192.168.1.0/24"); done
fi
JSON_LIST=""
if [ -n "$JSONS" ]; then
    IFS=',' read -r -a JSON_ARR <<< "${JSONS// /}"
    for j in "${JSON_ARR[@]}"; do
        [ -n "$j" ] || continue
        case "$j" in *.json) ;; *) j="$j.json" ;; esac
        case "$j" in
            coins.json|miners.json|mappings.json|oc_args.json|oc_reset.json|profitability.json|templates.json) case " $JSON_LIST " in *" $j "*) ;; *) JSON_LIST="${JSON_LIST:+$JSON_LIST }$j" ;; esac ;;
            *) errors+=("--jsons '$j' is not one of: coins.json, miners.json, mappings.json, oc_args.json, oc_reset.json, profitability.json, templates.json") ;;
        esac
    done
    [ -n "$JSON_LIST" ] || [ ${#errors[@]} -gt 0 ] || errors+=("--jsons needs at least one file name")
fi
[ -n "$MQTT_PASS" ] && ! valid_pass "$MQTT_PASS" && errors+=("--pass must be $PASS_RULE")
[ -n "$WEB_PASS" ] && ! valid_pass "$WEB_PASS" && errors+=("--web-pass must be $PASS_RULE")
[ -n "$VIEW_ONLY" ] && [ "$VIEW_ONLY" != "true" ] && [ "$VIEW_ONLY" != "false" ] && errors+=("--view-only must be true or false")
GMAIL_PASS="${GMAIL_PASS// /}"
if [ ${#errors[@]} -gt 0 ]; then
    echo "error:" >&2
    for e in "${errors[@]}"; do echo "  - $e" >&2; done
    echo >&2; usage >&2; exit 1
fi

if [ "$(id -u)" -ne 0 ] && [ -z "${RIGCONTROL_SKIP_ROOT_CHECK:-}" ]; then
    echo "error: run as root, e.g. ... | sudo bash -s -- --ip 10.10.0.10   (or --update)" >&2
    exit 1
fi

RUN_USER="${SUDO_USER:-}"
[ "$RUN_USER" = "root" ] && RUN_USER=""
if [ -z "$DIR" ]; then
    if [ -n "$RUN_USER" ]; then HOME_DIR="$(getent passwd "$RUN_USER" | cut -d: -f6)"; else HOME_DIR="${HOME:-/root}"; fi
    DIR="$HOME_DIR/rigcontrol-server"
    if [ ! -f "$DIR/.env" ]; then
        FOUND="$(ls -d /home/*/rigcontrol-server /root/rigcontrol-server 2>/dev/null | while read -r d; do [ -f "$d/.env" ] && echo "$d" && break; done)"
        [ -n "$FOUND" ] && DIR="$FOUND"
    fi
fi
if [ -z "$RUN_USER" ] && [ -d "$DIR" ]; then
    DIR_OWNER="$(stat -c %U "$DIR" 2>/dev/null || true)"
    [ -n "$DIR_OWNER" ] && [ "$DIR_OWNER" != "root" ] && RUN_USER="$DIR_OWNER"
fi
ENVFILE="$DIR/.env"
STAMP="$(date +%Y%m%d-%H%M%S)"

TTY_FD_OPEN=0
open_tty() {
    if [ "$TTY_FD_OPEN" -eq 0 ]; then
        if ! { exec 3< "${RIGCONTROL_TTY:-/dev/tty}"; } 2>/dev/null; then
            echo "error: no terminal to ask questions, give all values as options and add --yes" >&2
            exit 1
        fi
        TTY_FD_OPEN=1
    fi
}
ask() {   # ask "<question>" -> 0 yes, 1 no. --yes skips the question
    [ "$ASSUME_YES" -eq 1 ] && return 0
    open_tty
    local a
    while true; do
        read -r -p "$1 (y / n) " a <&3 || a="n"
        case "$a" in y|Y|yes|YES) return 0 ;; n|N|no|NO) return 1 ;; *) echo "please answer y or n" ;; esac
    done
}
ask_optional() {   # like ask, but --yes means no
    [ "$ASSUME_YES" -eq 1 ] && return 1
    ask "$1"
}
read_secret() {   # read_secret "<label>" -> prints the password, asked twice
    open_tty
    local a b
    while true; do
        read -rs -p "$1: " a <&3; echo >&2
        if ! valid_pass "$a"; then echo "  must be $PASS_RULE" >&2; continue; fi
        read -rs -p "$1 again: " b <&3; echo >&2
        [ "$a" = "$b" ] && { printf '%s' "$a"; return; }
        echo "  they do not match, try again" >&2
    done
}
read_line() {   # read_line "<question>" "<default>"
    open_tty
    local a
    read -r -p "$1 " a <&3 || a=""
    printf '%s' "${a:-$2}"
}
die() { echo "error: $*" >&2; exit 1; }
step() { echo; echo "== $* =="; }

# existing install ?
EXISTING=0
[ -f "$ENVFILE" ] && EXISTING=1
if [ -z "$MODE" ]; then
    if [ "$EXISTING" -eq 1 ]; then
        echo "an install already exists in $DIR"
        echo "  u = update the files, keep your settings, passwords, certificates and databases"
        echo "  n = new install, replaces the settings and passwords (certificates and databases are kept)"
        open_tty
        while true; do
            read -r -p "update or new install ? (u / n / q to quit) " a <&3 || a="q"
            case "$a" in u|U) MODE="update"; break ;; n|N) MODE="new"; break ;; q|Q) echo "cancelled"; exit 0 ;; esac
        done
    else
        MODE="new"
    fi
fi
if [ "$MERGE_ALL" -eq 1 ] && [ "$MODE" != "update" ]; then die "--all only works with --update"; fi
if { [ "$DO_CADDY" -eq 1 ] || [ "$DO_MOS" -eq 1 ] || [ "$DO_THEMES" -eq 1 ] || [ -n "$JSON_LIST" ]; } && [ "$MODE" != "update" ]; then die "--themes, --caddy, --mos and --jsons only work with --update"; fi
if [ "$MODE" = "update" ] && [ "$EXISTING" -eq 0 ]; then die "no existing install found in $DIR (looked for .env), run a new install with --ip"; fi
if [ "$MODE" = "new" ] && [ "$EXISTING" -eq 1 ]; then
    echo "WARNING: this replaces the settings in $DIR/.env (a backup is kept) and the MQTT and login passwords, the workers must be given the new MQTT password"
    ask "continue ?" || { echo "cancelled, nothing was changed"; exit 0; }
fi

# ---------- values for a new install ----------
if [ "$MODE" = "new" ]; then
    if [ -z "$IP" ]; then
        open_tty
        while true; do
            IP="$(read_line "server static IP address (for example 10.10.0.10):" "")"
            valid_ipv4 "$IP" && break
            echo "  not a valid IPv4 address"
        done
    fi
    [ -z "$MQTT_PASS" ] && { echo "MQTT password (the workers and the dashboard use it, write it down):"; MQTT_PASS="$(read_secret "MQTT password")"; }
    [ -z "$WEB_PASS" ] && { echo "login password for the dashboard (local network and remote access):"; WEB_PASS="$(read_secret "login password")"; }
    [ -z "$LAN_CIDR" ] && LAN_CIDR="${IP%.*}.0/24"
    if [ -z "$GMAIL_USER$GMAIL_PASS$EMAIL_TO" ] && ask_optional "set up email notifications and the emailed unlock code (Gmail) now ?"; then
        GMAIL_USER="$(read_line "Gmail address that sends the emails:" "")"
        echo "Gmail App Password (not your normal password, create one at https://myaccount.google.com/apppasswords):"
        open_tty; read -rs -p "App Password: " GMAIL_PASS <&3; echo; GMAIL_PASS="${GMAIL_PASS// /}"
        EMAIL_TO="$(read_line "address(es) that receive the emails [$GMAIL_USER]:" "$GMAIL_USER")"
    fi
    if [ -n "$GMAIL_USER$GMAIL_PASS$EMAIL_TO" ]; then
        [ -z "$GMAIL_USER" ] && die "email needs --gmail-user"
        [ -z "$GMAIL_PASS" ] && die "email needs --gmail-pass"
        [ -z "$EMAIL_TO" ] && EMAIL_TO="$GMAIL_USER"
    fi
fi

# ---------- tools ----------
need=()
for c in curl unzip openssl python3; do command -v "$c" >/dev/null 2>&1 || need+=("$c"); done
if [ ${#need[@]} -gt 0 ]; then
    step "installing ${need[*]}"
    apt-get update -y && apt-get install -y "${need[@]}" ca-certificates || die "could not install ${need[*]}"
fi

# ---------- time zone and docker (new install) ----------
if [ "$MODE" = "new" ]; then
    step "1/7 time zone and docker"
    CUR_TZ="$(timedatectl show -p Timezone --value 2>/dev/null || cat /etc/timezone 2>/dev/null || echo UTC)"
    if [ -z "$TZ_WANT" ]; then
        if [ "$ASSUME_YES" -eq 1 ]; then TZ_WANT="$CUR_TZ"
        else TZ_WANT="$(read_line "time zone [$CUR_TZ] (enter keeps it, list: timedatectl list-timezones):" "$CUR_TZ")"; fi
    fi
    if [ "$TZ_WANT" != "$CUR_TZ" ]; then
        timedatectl list-timezones 2>/dev/null | grep -qx "$TZ_WANT" || die "unknown time zone '$TZ_WANT' (list: timedatectl list-timezones)"
        timedatectl set-timezone "$TZ_WANT" || die "could not set the time zone"
    fi
    echo "  time zone: $TZ_WANT"
    if docker compose version >/dev/null 2>&1; then
        echo "  docker compose already installed"
    else
        curl -fsSL https://get.docker.com | sh || die "docker install failed"
        docker compose version >/dev/null 2>&1 || die "docker compose is not available after the install"
    fi
fi
docker compose version >/dev/null 2>&1 || die "docker compose is not installed (run a new install first)"

# ---------- download ----------
if [ "$MODE" = "new" ]; then step "2/7 downloading the files"; else step "downloading the new files"; fi
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
RAW_ROOT="${RIGCONTROL_RAW_ROOT:-https://raw.githubusercontent.com/greenfirn/RigControl-public/main}"
SRV_PY="rigcontrol_dashboard_server_pi/rigcontrol-ws/rigcontrol_dashboard_server.py"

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

# plain --update only needs static/ and the server program: download those files one by one and check each against the sha256 in SHA256SUMS
# ( repo root, made by tools/make-sha256sums.bat ). returns 1 ( = use the full zip download ) when SHA256SUMS is not available / does not list
# the web files / a download fails. a file that does not match is refused and nothing is copied. RIGCONTROL_SKIP_VERIFY=1 skips the compare
fast_download() {
    local sums="$TMP/SHA256SUMS" list f want got bad=0 n=0 vmsg
    ghfetch "$RAW_ROOT/SHA256SUMS" "$sums" 2>/dev/null && [ -s "$sums" ] || { echo "  SHA256SUMS is not available"; return 1; }
    list="$(awk -v py="$SRV_PY" '$2 ~ /^static\// || $2 == py {print $2}' "$sums")"
    printf '%s\n' "$list" | grep -qx 'static/index.html' && printf '%s\n' "$list" | grep -qx "$SRV_PY" || { echo "  SHA256SUMS does not list the web files"; return 1; }
    for f in $list; do
        mkdir -p "$TMP/fast/$(dirname "$f")"
        ghfetch "$RAW_ROOT/$f" "$TMP/fast/$f" 2>/dev/null && [ -s "$TMP/fast/$f" ] || { echo "  could not download $f"; return 1; }
        n=$((n + 1))
    done
    vmsg="sha256 ok"
    if [ "${RIGCONTROL_SKIP_VERIFY:-0}" = "1" ]; then vmsg="verify skipped"
    elif ! command -v sha256sum >/dev/null 2>&1; then vmsg="not verified ( no sha256sum )"
    fi
    for f in $list; do
        if [ "$vmsg" = "sha256 ok" ]; then
            want="$(awk -v p="$f" '$2 == p {print $1; exit}' "$sums")"
            got="$(sha256sum < "$TMP/fast/$f" | cut -d' ' -f1)"
            if [ "$got" != "$want" ]; then
                echo "  REFUSED $f  sha256 DOES NOT MATCH SHA256SUMS ( ${got:0:12}... vs ${want:0:12}... )" >&2; bad=1; continue
            fi
        fi
        printf '  ok  %-60s %s\n' "$f" "$vmsg"
    done
    [ "$bad" -eq 0 ] || die "a downloaded file does not match SHA256SUMS, nothing was copied ( run it again, right after a push GitHub can serve an old copy for a moment, SHA256SUMS is made by tools/make-sha256sums.bat. RIGCONTROL_SKIP_VERIFY=1 skips the check )"
    echo "  $n files downloaded"
    return 0
}

FAST=0
if [ "$MODE" = "update" ] && [ "$MERGE_ALL" -eq 0 ] && [ "$DO_THEMES" -eq 0 ] && [ "$DO_CADDY" -eq 0 ] && [ "$DO_MOS" -eq 0 ] && [ -z "${RIGCONTROL_FULL_DOWNLOAD:-}" ]; then
    echo "  plain update: downloading only the web files and the server program, checked against SHA256SUMS"
    if fast_download; then
        FAST=1; TOP="$TMP/fast"; SRV="$TMP/fast/rigcontrol_dashboard_server_pi"
    else
        echo "  using the full download instead ( not checked against SHA256SUMS )"
    fi
fi
# the zip is unpacked, then it is compared with SHA256SUMS ( the sha256 of every file in the repo, downloaded separately from raw, not from the zip )
# before anything is copied: every listed file must be there with the same sha256 and the zip must have no file that is not listed. a difference is
# refused, SHA256SUMS not available = "not verified" and it goes on. RIGCONTROL_SKIP_VERIFY=1 skips the check
verify_tree() {
    local sums="$TMP/SHA256SUMS.tree" line want f got n=0 bad=0 extra
    if [ "${RIGCONTROL_SKIP_VERIFY:-0}" = "1" ]; then echo "  verify skipped"; return 0; fi
    command -v sha256sum >/dev/null 2>&1 || { echo "  not verified ( no sha256sum )"; return 0; }
    ghfetch "$RAW_ROOT/SHA256SUMS" "$sums" 2>/dev/null && [ -s "$sums" ] || { echo "  not verified ( SHA256SUMS is not available )"; return 0; }
    while IFS= read -r line; do
        want="${line%% *}"; f="${line#*  }"
        [ -n "$f" ] || continue
        if [ ! -f "$TOP/$f" ]; then case "${f##*/}" in .gitattributes|.gitignore) continue ;; esac; echo "  MISSING $f ( listed in SHA256SUMS, not in the download )" >&2; bad=1; continue; fi
        got="$(sha256sum < "$TOP/$f" | cut -d' ' -f1)"
        if [ "$got" = "$want" ]; then n=$((n + 1)); else echo "  REFUSED $f  sha256 DOES NOT MATCH SHA256SUMS ( ${got:0:12}... vs ${want:0:12}... )" >&2; bad=1; fi
    done < "$sums"
    extra="$(comm -13 <(cut -c67- "$sums" | LC_ALL=C sort) <(cd "$TOP" && find . -type f | sed 's|^\./||' | grep -vx 'SHA256SUMS' | LC_ALL=C sort))"
    if [ -n "$extra" ]; then echo "$extra" | sed 's/^/  NOT LISTED /' | head -n 20 >&2; bad=1; fi
    [ "$bad" -eq 0 ] || die "the download does not match SHA256SUMS, nothing was copied ( run it again, right after a push GitHub can serve an old copy for a moment, SHA256SUMS is made by tools/make-sha256sums.bat. RIGCONTROL_SKIP_VERIFY=1 skips the check )"
    echo "  all $n files of the download match SHA256SUMS"
}

if [ "$FAST" -eq 0 ]; then
    ghfetch "$ZIP_URL" "$TMP/rc.zip" || die "download failed: $ZIP_URL"
    unzip -q -o "$TMP/rc.zip" -d "$TMP/rc" || die "could not unpack the download"
    TOP="$(find "$TMP/rc" -mindepth 1 -maxdepth 1 -type d | head -n1)"
    SRV="$TOP/rigcontrol_dashboard_server_pi"
    verify_tree
fi
[ -d "$SRV" ] && [ -d "$TOP/static" ] || die "the download does not contain the server files"

CFG_JSONS="coins.json miners.json mappings.json oc_args.json oc_reset.json profitability.json"
replace_jsons() {   # --jsons: the files named are put back to the repo version ( written over the existing file, so a container that has it mounted sees it ). the old one is kept in json-backups/
    [ -n "$JSON_LIST" ] || return 0
    local j src dst
    mkdir -p "$DIR/json-backups"
    for j in $JSON_LIST; do
        src="$TOP/static/config/$j"; dst="$DIR/rigcontrol-ws/static/config/$j"
        if [ ! -f "$src" ]; then echo "  --jsons: $j is not in the download, left as it is" >&2; continue; fi
        if [ -f "$dst" ]; then cp -p "$dst" "$DIR/json-backups/$j.bak-$STAMP"; fi
        cp "$src" "$dst" && echo "  $j replaced with the repo version ( old one: json-backups/$j.bak-$STAMP )" || echo "  --jsons: could not replace $j" >&2
    done
    if [ -n "$RUN_USER" ]; then chown -R "$RUN_USER:$RUN_USER" "$DIR/json-backups" 2>/dev/null || true; fi
}
copy_code() {   # program, web page files, themes, compose file, scripts and guides. never your settings, certificates or databases
    mkdir -p "$DIR/rigcontrol-ws" "$DIR/rigcontrol-ws/mirror"   # mirror = the worker update / miner download cache of the server ( kept over updates )
    if [ "$MODE" = "update" ] && [ "$MERGE_ALL" -eq 0 ] && [ -f "$DIR/docker-compose.yml" ]; then
        for cj in $CFG_JSONS; do
            grep -q "$cj" "$DIR/docker-compose.yml" || die "static/config/$cj needs a new volume line in docker-compose.yml. nothing was changed, run the update once with --update --all"
        done
    fi
    TPL="$DIR/rigcontrol-ws/static/config/templates.json"; TPL_KEEP=""
    if [ "$MODE" = "update" ] && [ -f "$TPL" ]; then TPL_KEEP="$TMP/templates.keep.json"; cp -p "$TPL" "$TPL_KEEP"; fi   # templates.json is yours, only --all merges new options into it
    local cj
    for cj in $CFG_JSONS; do   # coins.json, miners.json, mappings.json, oc_args.json, oc_reset.json and profitability.json are yours too, only --all adds new entries / keys
        if [ "$MODE" = "update" ] && [ -f "$DIR/rigcontrol-ws/static/config/$cj" ]; then cp -p "$DIR/rigcontrol-ws/static/config/$cj" "$TMP/$cj.keep"; fi
    done
    if [ "$MODE" = "update" ] && [ "$MERGE_ALL" -eq 0 ]; then    # plain --update: only the web files and the server program
        cp -r "$TOP/static" "$DIR/rigcontrol-ws/"
        [ -n "$TPL_KEEP" ] && cp -p "$TPL_KEEP" "$TPL"
        for cj in $CFG_JSONS; do [ -f "$TMP/$cj.keep" ] && cp -p "$TMP/$cj.keep" "$DIR/rigcontrol-ws/static/config/$cj"; done
        replace_jsons
        [ "$DO_THEMES" -eq 1 ] && cp -r "$TOP/themes" "$DIR/rigcontrol-ws/"
        cp "$SRV/rigcontrol-ws/rigcontrol_dashboard_server.py" "$DIR/rigcontrol-ws/"
        return
    fi
    cp -r "$TOP/static" "$DIR/rigcontrol-ws/"
    [ -n "$TPL_KEEP" ] && cp -p "$TPL_KEEP" "$TPL"
    for cj in $CFG_JSONS; do [ -f "$TMP/$cj.keep" ] && cp -p "$TMP/$cj.keep" "$DIR/rigcontrol-ws/static/config/$cj"; done
    replace_jsons
    if [ "$MODE" = "new" ] || [ "$DO_THEMES" -eq 1 ]; then cp -r "$TOP/themes" "$DIR/rigcontrol-ws/"; fi
    local f b
    for f in "$SRV"/rigcontrol-ws/* "$SRV"/rigcontrol-ws/.[!.]*; do
        [ -e "$f" ] || continue
        b="$(basename "$f")"
        case "$b" in rigcontrol_config.json|accessKeys.csv|accessKeys.csv.example|*.db) continue ;; esac
        cp -r "$f" "$DIR/rigcontrol-ws/"
    done
    if [ "$MERGE_ALL" -eq 0 ]; then
        if [ -f "$DIR/docker-compose.yml" ] && ! cmp -s "$SRV/docker-compose.yml" "$DIR/docker-compose.yml"; then
            cp -p "$DIR/docker-compose.yml" "$DIR/docker-compose.yml.bak-$STAMP"
            echo "  docker-compose.yml replaced (old one kept as docker-compose.yml.bak-$STAMP)"
        fi
        cp "$SRV/docker-compose.yml" "$DIR/docker-compose.yml"
    fi
    cp -r "$SRV/scripts" "$SRV/guides" "$DIR/"
    for f in install.sh manual-setup.md step-by-step.md README.md .env.example; do [ -f "$SRV/$f" ] && cp "$SRV/$f" "$DIR/$f"; done
}

if [ "$MODE" = "update" ] && [ "$DO_THEMES" -eq 1 ] && [ "$MERGE_ALL" -eq 0 ] && [ "$DO_CADDY" -eq 0 ] && [ "$DO_MOS" -eq 0 ] && [ -z "$JSON_LIST" ]; then
    step "copying the themes (only the files are copied, nothing is rebuilt or restarted)"
    mkdir -p "$DIR/rigcontrol-ws"
    cp -r "$TOP/themes" "$DIR/rigcontrol-ws/" || die "could not copy the themes"
    if [ -n "$RUN_USER" ]; then chown -R "$RUN_USER:$RUN_USER" "$DIR/rigcontrol-ws/themes"; fi
    echo; echo "== updated =="
    echo "the themes were copied to $DIR/rigcontrol-ws/themes, the server was not restarted (it reads the themes folder when the list is opened)"
    echo "your own themes were not removed, a theme with the same name was replaced"
    exit 0
fi

# the dashboard's "Backup to zip" button: the server container writes backup-request/request, this systemd path unit ( a small permanent
# watcher, installed once, it only reacts to that file ) starts scripts/backup-to-zip.sh as root for one run each time
install_backup_watcher() {
    mkdir -p "$DIR/backup-request"
    if [ -n "$RUN_USER" ]; then chown "$RUN_USER:$RUN_USER" "$DIR/backup-request"; fi
    chmod +x "$DIR/scripts/backup-to-zip.sh" 2>/dev/null || true
    if ! command -v systemctl >/dev/null 2>&1; then echo "  systemd was not found, the dashboard's Backup to zip button is not set up ( run scripts/backup-to-zip.sh by hand )"; return 0; fi
    cat > /etc/systemd/system/rigcontrol-backup.service <<UNIT
[Unit]
Description=RigControl server backup to zip

[Service]
Type=oneshot
ExecStart=/bin/bash $DIR/scripts/backup-to-zip.sh
UNIT
    cat > /etc/systemd/system/rigcontrol-backup.path <<UNIT
[Unit]
Description=RigControl server backup request ( dashboard Backup to zip button )

[Path]
PathExists=$DIR/backup-request/request
Unit=rigcontrol-backup.service

[Install]
WantedBy=multi-user.target
UNIT
    systemctl daemon-reload && systemctl enable --now rigcontrol-backup.path >/dev/null 2>&1 \
        && echo "  Backup to zip button set up ( rigcontrol-backup.path, zips go to the home folder of ${RUN_USER:-root} )" \
        || echo "  could not enable rigcontrol-backup.path, the Backup to zip button will not work ( scripts/backup-to-zip.sh still can be run by hand )"
}

mkdir -p "$DIR"
if [ "$MODE" = "new" ] || [ "$MERGE_ALL" -eq 1 ]; then
    cp -rn "$SRV/." "$DIR/" 2>/dev/null     # first install and --all: everything. existing files are not overwritten
fi
copy_code
if [ "$MODE" = "new" ] || [ "$MERGE_ALL" -eq 1 ]; then install_backup_watcher; fi
[ -f "$DIR/rigcontrol-ws/accessKeys.csv" ] || cp "$DIR/rigcontrol-ws/accessKeys.csv.example" "$DIR/rigcontrol-ws/accessKeys.csv" 2>/dev/null
if [ -n "$RUN_USER" ]; then
    find "$DIR" \( -path "$DIR/mosquitto/config" -o -path "$DIR/mosquitto/data" -o -path "$DIR/mosquitto/log" -o -path "$DIR/caddy/data" -o -path "$DIR/caddy/config" \) -prune -o -exec chown "$RUN_USER:$RUN_USER" {} +
fi
echo "  files in $DIR"

# ---------- .env helpers ----------
set_env() {   # set_env KEY VALUE   ($ is written as $$ for docker compose)
    KEY="$1" VAL="$2" python3 - "$ENVFILE" <<'PY'
import os, re, sys
p = sys.argv[1]; k = os.environ["KEY"]; v = os.environ["VAL"].replace("$", "$$")
lines = open(p).read().split("\n"); done = False
for i, l in enumerate(lines):
    if re.match(r"^" + re.escape(k) + r"=", l):
        lines[i] = k + "=" + v; done = True; break
if not done:
    lines.append(k + "=" + v)
open(p, "w").write("\n".join(lines))
PY
}

# ================= update =================
if [ "$MODE" = "update" ]; then
    MERGE="$SRV/scripts/merge_settings.py"
    JSON_OLD="$DIR/rigcontrol-ws/rigcontrol_config.json"; JSON_NEW="$SRV/rigcontrol-ws/rigcontrol_config.json"
    if [ "$MERGE_ALL" -eq 1 ]; then
        [ -f "$MERGE" ] || die "the download has no scripts/merge_settings.py"
        step "adding settings the new version needs to .env"
        cp -p "$ENVFILE" "$ENVFILE.bak-$STAMP"
        ADDED="$(python3 "$MERGE" env "$ENVFILE" "$DIR/.env.example")" || die "could not update $ENVFILE"
        if [ -n "$ADDED" ]; then echo "  added: $ADDED (backup: .env.bak-$STAMP)"; else echo "  nothing to add"; rm -f "$ENVFILE.bak-$STAMP"; fi
        step "merging docker-compose.yml (your values and options are kept)"
        if [ -f "$DIR/docker-compose.yml" ]; then
            cp -p "$DIR/docker-compose.yml" "$DIR/docker-compose.yml.bak-$STAMP"
            ADDED="$(python3 "$MERGE" compose "$DIR/docker-compose.yml" "$SRV/docker-compose.yml")" || die "could not merge docker-compose.yml"
            if [ -n "$ADDED" ]; then echo "  added: $ADDED (backup: docker-compose.yml.bak-$STAMP)"; else echo "  nothing to add"; rm -f "$DIR/docker-compose.yml.bak-$STAMP"; fi
        else
            cp "$SRV/docker-compose.yml" "$DIR/docker-compose.yml"; echo "  no docker-compose.yml found, the new one was copied"
        fi
        step "merging static/config/templates.json (your values are kept)"
        TPL_NEW="$TOP/static/config/templates.json"
        if [ -n "$TPL_KEEP" ] && [ -f "$TPL_NEW" ]; then
            cp -p "$TPL" "$TPL.bak-$STAMP"
            ADDED="$(python3 "$MERGE" json "$TPL" "$TPL_NEW")" || die "could not merge templates.json"
            if [ "$ADDED" = "__REPLACED__" ]; then echo "  the old file was empty or not valid json, the new default was written (backup: templates.json.bak-$STAMP)"
            elif [ -n "$ADDED" ]; then echo "  added: $ADDED (backup: templates.json.bak-$STAMP)"
            else echo "  nothing to add"; rm -f "$TPL.bak-$STAMP"; fi
            [ -n "$RUN_USER" ] && chown "$RUN_USER:$RUN_USER" "$TPL"
        else
            echo "  no templates.json found, the new one was copied"
        fi
        for cj in $CFG_JSONS; do
            step "merging static/config/$cj (your values are kept)"
            CJ="$DIR/rigcontrol-ws/static/config/$cj"; CJ_NEW="$TOP/static/config/$cj"
            if [ -f "$TMP/$cj.keep" ] && [ -f "$CJ_NEW" ]; then
                cp -p "$CJ" "$CJ.bak-$STAMP"
                ADDED="$(python3 "$MERGE" json "$CJ" "$CJ_NEW")" || die "could not merge $cj"
                if [ "$ADDED" = "__REPLACED__" ]; then echo "  the old file was empty or not valid json, the new default was written (backup: $cj.bak-$STAMP)"
                elif [ -n "$ADDED" ]; then echo "  added: $ADDED (backup: $cj.bak-$STAMP)"
                else echo "  nothing to add"; rm -f "$CJ.bak-$STAMP"; fi
                [ -n "$RUN_USER" ] && chown "$RUN_USER:$RUN_USER" "$CJ"
            else
                echo "  no $cj found, the new one was copied"
            fi
        done
        step "merging rigcontrol_config.json (your values are kept)"
        [ -f "$JSON_NEW" ] || die "the download has no rigcontrol_config.json"
        [ -f "$JSON_OLD" ] && cp -p "$JSON_OLD" "$JSON_OLD.bak-$STAMP"
        ADDED="$(python3 "$MERGE" json "$JSON_OLD" "$JSON_NEW")" || die "could not merge rigcontrol_config.json"
        [ -n "$RUN_USER" ] && chown "$RUN_USER:$RUN_USER" "$JSON_OLD"
        if [ "$ADDED" = "__REPLACED__" ]; then echo "  the old file was empty or not valid json, the new default was written (backup: rigcontrol_config.json.bak-$STAMP)"
        elif [ -n "$ADDED" ]; then echo "  added: $ADDED (backup: rigcontrol_config.json.bak-$STAMP)"
        else echo "  nothing to add"; rm -f "$JSON_OLD.bak-$STAMP"; fi
    fi
    RECREATE=()
    if [ "$DO_CADDY" -eq 1 ]; then
        step "replacing caddy/Caddyfile (your allowed networks are kept)"
        CF_OLD="$DIR/caddy/Caddyfile"; CF_NEW="$SRV/caddy/Caddyfile"
        [ -f "$CF_NEW" ] || die "the download has no caddy/Caddyfile"
        if [ -f "$CF_OLD" ]; then
            cp -p "$CF_OLD" "$CF_OLD.bak-$STAMP"
            python3 - "$CF_OLD" "$CF_NEW" <<'PY' || die "could not write the new Caddyfile"
import re, sys
old_p, new_p = sys.argv[1], sys.argv[2]
old = open(old_p).read(); new = open(new_p).read()
m = re.search(r"@lan_only \{(.*?)\n\s*\}", old, re.S)
nets = re.findall(r"^\s*remote_ip\s+(\S+)\s*$", m.group(1), re.M) if m else []
if nets:
    def fix(mm):
        return "@lan_only {\n" + "".join("        remote_ip " + n + "\n" for n in nets) + "    }"
    new, n = re.subn(r"@lan_only \{.*?\n\s*\}", fix, new, count=1, flags=re.S)
open(old_p, "w").write(new)
print("  allowed networks kept: " + (", ".join(nets) if nets else "none found, the new file's defaults were used"))
PY
            echo "  backup: caddy/Caddyfile.bak-$STAMP (check it for any other changes of your own)"
        else
            mkdir -p "$DIR/caddy"; cp "$CF_NEW" "$CF_OLD"; echo "  no Caddyfile found, the new one was copied"
        fi
        RECREATE+=(caddy)
    fi
    if [ "$DO_MOS" -eq 1 ]; then
        step "replacing mosquitto/config/mosquitto.conf (your require_certificate setting is kept)"
        MC_OLD="$DIR/mosquitto/config/mosquitto.conf"; MC_NEW="$SRV/mosquitto/config/mosquitto.conf"
        [ -f "$MC_NEW" ] || die "the download has no mosquitto/config/mosquitto.conf"
        if [ -f "$MC_OLD" ]; then
            cp -p "$MC_OLD" "$MC_OLD.bak-$STAMP"
            python3 - "$MC_OLD" "$MC_NEW" <<'PY' || die "could not write the new mosquitto.conf"
import re, sys
old_p, new_p = sys.argv[1], sys.argv[2]
old = open(old_p).read(); new = open(new_p).read()
m = re.search(r"^require_certificate\s+(true|false)\s*$", old, re.M)
msg = "the new file's default"
if m:
    val = m.group(1)
    new, n = re.subn(r"^#?\s*require_certificate\s+(true|false)\s*$", "require_certificate " + val, new, count=1, flags=re.M)
    msg = "require_certificate " + val + (" kept" if n else " (the new file has no such line, set it yourself)")
open(old_p, "w").write(new)
print("  " + msg)
PY
            echo "  backup: mosquitto/config/mosquitto.conf.bak-$STAMP (check it for any other changes of your own, for example an enabled listener 1883)"
        else
            mkdir -p "$DIR/mosquitto/config"; cp "$MC_NEW" "$MC_OLD"; echo "  no mosquitto.conf found, the new one was copied"
        fi
        RECREATE+=(mosquitto)
    fi
    step "rebuilding and restarting"
    docker stop rigcontrol-ws >/dev/null 2>&1 || true
    docker rm rigcontrol-ws >/dev/null 2>&1 || true
    if [ "$MERGE_ALL" -eq 1 ]; then
        ( cd "$DIR" && docker compose build rigcontrol-ws && docker compose up -d mosquitto rigcontrol-ws caddy ) || die "docker compose failed, see the output above"
    else
        ( cd "$DIR" && docker compose build rigcontrol-ws && docker compose up -d rigcontrol-ws ) || die "docker compose failed, see the output above"
    fi
    if [ ${#RECREATE[@]} -gt 0 ]; then
        ( cd "$DIR" && docker compose up -d --force-recreate "${RECREATE[@]}" ) || die "docker compose failed for ${RECREATE[*]}, see the output above"
    fi
    sleep 8
    ( cd "$DIR" && docker ps --format '{{.Names}}  {{.Status}}' )
    docker logs rigcontrol-ws 2>&1 | grep -E "Mode=|TLS enabled" | tail -n 2
    echo; echo "== updated =="
    [ -n "$JSON_LIST" ] && echo "replaced with the repo version: $JSON_LIST ( old copies in $DIR/json-backups )"
    if [ "$MERGE_ALL" -eq 1 ]; then
        echo ".env, docker-compose.yml, templates.json, coins.json, miners.json, mappings.json, oc_args.json, oc_reset.json, profitability.json and rigcontrol_config.json only got the new options added, your values were kept (backups: *.bak-$STAMP)"
        echo "certificates, passwords and databases were not touched${RECREATE[*]:+ (recreated: ${RECREATE[*]})}"
        [ "$DO_CADDY" -eq 0 ] && echo "Caddyfile was not touched (--caddy replaces it)"
        [ "$DO_MOS" -eq 0 ] && echo "mosquitto.conf was not touched (--mos replaces it)"
    else
        THEMES_MSG=""; [ "$DO_THEMES" -eq 1 ] && THEMES_MSG=" and the themes"
        echo "web files${THEMES_MSG} and the server program were updated, rigcontrol-ws was restarted${RECREATE[*]:+, and recreated: ${RECREATE[*]}}"
        echo ".env, docker-compose.yml, templates.json, coins.json, miners.json, mappings.json, oc_args.json, oc_reset.json, profitability.json, rigcontrol_config.json, Dockerfile and scripts were not touched (use --update --all to merge them)"
    fi
    exit 0
fi

# ================= new install =================
step "3/7 broker password"
mkdir -p "$DIR/mosquitto/config"
docker run --rm -v "$DIR/mosquitto/config:/mosquitto/config" eclipse-mosquitto:2 mosquitto_passwd -b -c /mosquitto/config/passwd admin "$MQTT_PASS" >/dev/null 2>&1 \
    || die "could not create the broker password file"
chown 1883:1883 "$DIR/mosquitto/config/passwd" 2>/dev/null || echo "  note: chown 1883:1883 failed on mosquitto/config/passwd, run it manually"
chmod 600 "$DIR/mosquitto/config/passwd"
echo "  user admin created"

step "4/7 server certificate"
CERTS="$DIR/mosquitto/config/certs"
if [ -f "$CERTS/ca.key" ] && [ -f "$CERTS/server.crt" ]; then
    echo "  certificates already exist, keeping them"
    if ! openssl x509 -in "$CERTS/server.crt" -noout -ext subjectAltName 2>/dev/null | grep -q "IP Address:$IP"; then
        echo "  WARNING: the existing server certificate is not made for $IP, the workers will not trust it. to start over see guides/certs-reset.md" >&2
    fi
else
    ( cd "$DIR" && bash scripts/mosquitto-server-cert.sh >/dev/null 2>&1 && bash mosquitto-server-cert.sh "$IP" ) || die "could not create the server certificate"
    rm -f "$DIR/mosquitto-server-cert.sh"
fi

step "5/7 settings (.env)"
[ -f "$ENVFILE" ] && cp -p "$ENVFILE" "$ENVFILE.bak-$STAMP" && echo "  old .env kept as .env.bak-$STAMP"
cp "$DIR/.env.example" "$ENVFILE"
HASH="$(docker run --rm caddy:2 caddy hash-password --plaintext "$WEB_PASS" 2>/dev/null | tail -n1)"
[[ "$HASH" == \$2* ]] || die "could not make the login password hash (docker run caddy:2 caddy hash-password)"
set_env TZ "$TZ_WANT"
set_env MQTT_HOST "$IP"
set_env MQTT_PASS "$MQTT_PASS"
set_env CADDY_AUTH_HASH "$HASH"
set_env RIGCONTROL_PROXY_SECRET "$(openssl rand -hex 32)"
if [ -n "$GMAIL_USER" ]; then
    set_env GMAIL_USERNAME "$GMAIL_USER"
    set_env GMAIL_PASSWORD "$GMAIL_PASS"
    set_env EMAIL_RECIPIENTS "$EMAIL_TO"
fi
[ -n "$VIEW_ONLY" ] && set_env VIEW_ONLY_MODE "$VIEW_ONLY"
chmod 600 "$ENVFILE"
[ -n "$RUN_USER" ] && chown "$RUN_USER:$RUN_USER" "$ENVFILE"
echo "  .env written"
IFS=',' read -r -a LAN_LIST <<< "$LAN_CIDR"
for c in "${LAN_LIST[@]}"; do
    if ! grep -q "remote_ip $c\$" "$DIR/caddy/Caddyfile"; then
        sed -i "0,/@lan_only {/ s|@lan_only {|@lan_only {\n        remote_ip $c|" "$DIR/caddy/Caddyfile"
        echo "  local network $c allowed in caddy/Caddyfile"
    fi
done

step "6/7 database files"
cd "$DIR/rigcontrol-ws" || die "missing $DIR/rigcontrol-ws"
touch rigcontrol_config.json rigcontrol_saved_commands.db rigcontrol_flightsheets.db rigcontrol_wallets.db rigcontrol_overclocks.db rigcontrol_watchdog_profiles.db rigcontrol_status_log.db rigcontrol_cmd_history.db
[ -n "$RUN_USER" ] && chown "$RUN_USER:$RUN_USER" ./*.db rigcontrol_config.json
echo "  created"

step "7/7 starting the server"
cd "$DIR" || die "missing $DIR"
docker compose up -d --build mosquitto rigcontrol-ws caddy || die "docker compose failed, see the output above"
sleep 8
docker ps --format '{{.Names}}  {{.Status}}'
echo "-- mosquitto:";    docker logs --tail 20 mosquitto 2>&1 | grep -E "listen socket on port 8883" | tail -n 1
echo "-- rigcontrol-ws:"; docker logs rigcontrol-ws 2>&1 | grep -E "Mode=|Connecting to" | tail -n 2

echo
echo "== server installed =="
echo "dashboard:  https://$IP:8081/dashboard/   (no login on the local network, the browser warns until the CA is installed: guides/browser-certificate.md)"
echo "next:       install the agent on every worker, with server $IP, user admin and the MQTT password you set"
echo "            https://github.com/greenfirn/RigControl-public/blob/main/rigcontrol_agent/README.md"
