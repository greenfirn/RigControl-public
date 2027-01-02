#!/usr/bin/env bash
# RigControl agent master install / update script (ubuntu workers), step 1
#
# new install (test mode, no certificates), replaces the agent config:
#   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh | sudo bash -s -- --server 10.10.0.10 --user admin --pass 'YOUR_MQTT_PASSWORD'
# update an existing install: downloads the new files and applies your current settings (certificates included) to the new config:
#   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh | sudo bash -s -- --update
#
# when an install already exists and neither --new nor --update is given, the script asks which one
#
# --server  dashboard server (MQTT broker) IPv4 address   (new install)
# --user    MQTT user                                      (new install)
# --pass    MQTT password                                  (new install)
# --new     new install, no certificates
# --update  update to the new files, keep your current settings and certificates
# --pi      Raspberry Pi / no GPU worker: same agent, but the limited telemetry (rasp-telemetry.sh) instead of the full one. use it on every install and update of that worker
# -y        skip the confirmation questions
set -uo pipefail

RAW_BASE="${RIGCONTROL_RAW_BASE:-https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/ubuntu}"
WORK_DIR="${RIGCONTROL_WORK_DIR:-/tmp/rigcontrol-agent-install}"
CONF="${RIGCONTROL_CONF:-/etc/rigcontrol/rigcontrol-agent.conf}"
FILES_NEW=(
    rigcontrol-agent-local.sh
    rigcontrol_cmd.sh
    rigcontrol_telemetry.sh
    rigcontrol_agent.sh
    rigcontrol_agent-service.sh
    rigcontrol_scheduler.sh
    rigtune.py
    py-nvtool.py
)
FILES_UPDATE=(
    rigcontrol-agent-local.sh
    rigcontrol_cmd.sh
    rigcontrol_telemetry.sh
    rigcontrol_agent.sh
    rigcontrol_agent-service.sh
    rigcontrol_scheduler.sh
    rigtune.py
    py-nvtool.py
)

PI=0
SERVER=""
USER_NAME=""
PASSWORD=""
ASSUME_YES=0
MODE=""
PER_FILE=0

usage() {
    cat <<USAGE
usage: new install:  sudo bash install.sh --server <dashboard ip> --user <mqtt user> --pass <mqtt password>
       update:       sudo bash install.sh --update

  --server   dashboard server (MQTT broker) IPv4 address, e.g. 10.10.0.10 (new install)
  --user     MQTT user (new install)
  --pass     MQTT password (new install)
  --new      new install without certificates, replaces the agent config
  --update   update to the new files, keeps your current settings and certificates
  --pi       Raspberry Pi / no GPU worker: same agent with the limited telemetry, use it on every install and update of that worker
  -y, --yes  do not ask for confirmation
  -h, --help show this help

an existing install is asked about (new install or update) unless --new / --update is given
USAGE
}

errors=()

while [ $# -gt 0 ]; do
    case "$1" in
        --server) if [ $# -ge 2 ]; then SERVER="$2"; shift 2; else errors+=("--server needs a value"); shift; fi ;;
        --user)   if [ $# -ge 2 ]; then USER_NAME="$2"; shift 2; else errors+=("--user needs a value"); shift; fi ;;
        --pass)   if [ $# -ge 2 ]; then PASSWORD="$2"; shift 2; else errors+=("--pass needs a value"); shift; fi ;;
        --server=*) SERVER="${1#*=}"; shift ;;
        --user=*)   USER_NAME="${1#*=}"; shift ;;
        --pass=*)   PASSWORD="${1#*=}"; shift ;;
        --new)    if [ "$MODE" = "update" ]; then errors+=("--new and --update can't be used together"); fi; MODE="new"; shift ;;
        --update) if [ "$MODE" = "new" ]; then errors+=("--new and --update can't be used together"); fi; MODE="update"; shift ;;
        --pi)     PI=1; shift ;;
        -y|--yes) ASSUME_YES=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) errors+=("unknown option: $1"); shift ;;
    esac
done

valid_ipv4() {
    local ip="$1" o
    [[ "$ip" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || return 1
    local IFS=.
    for o in $ip; do
        [ "$((10#$o))" -le 255 ] || return 1
    done
    return 0
}

fail_usage() {
    echo "error:" >&2
    for e in "${errors[@]}"; do echo "  - $e" >&2; done
    echo >&2
    usage >&2
    exit 1
}

[ ${#errors[@]} -gt 0 ] && fail_usage

if [ "$(id -u)" -ne 0 ] && [ -z "${RIGCONTROL_SKIP_ROOT_CHECK:-}" ]; then
    echo "error: run as root, e.g. ... | sudo bash -s -- --update   (or --server ... --user ... --pass ...)" >&2
    exit 1
fi

if ! command -v curl >/dev/null 2>&1; then
    echo "error: curl is required (sudo apt install -y curl)" >&2
    exit 1
fi

TTY_FD_OPEN=0
open_tty() {
    if [ "$TTY_FD_OPEN" -eq 0 ]; then
        if ! { exec 3< "${RIGCONTROL_TTY:-/dev/tty}"; } 2>/dev/null; then
            echo "error: no terminal to ask questions, re-run with --new or --update and --yes" >&2
            exit 1
        fi
        TTY_FD_OPEN=1
    fi
}
ask() {
    # ask "<question>" -> 0 for yes, 1 for no. --yes skips the question
    [ "$ASSUME_YES" -eq 1 ] && return 0
    open_tty
    local answer
    while true; do
        read -r -p "$1 (y / n) " answer <&3 || answer="n"
        case "$answer" in
            y|Y|yes|YES) return 0 ;;
            n|N|no|NO) return 1 ;;
            *) echo "please answer y or n" ;;
        esac
    done
}

file_desc() {
    case "$1" in
        rigcontrol-agent-local.sh)   echo "config $CONF, your current settings are applied to the new one" ;;
        rigcontrol_cmd.sh)           echo "/usr/local/bin/rigcontrol_cmd.sh" ;;
        rigcontrol_telemetry.sh)     echo "/usr/local/bin/rigcontrol_telemetry.py, your flags are kept" ;;
        rigcontrol_agent.sh)         echo "/usr/local/bin/rigcontrol_agent.py" ;;
        rigcontrol_agent-service.sh) echo "python venv + systemd service, starts / re-starts the agent" ;;
        rigcontrol_scheduler.sh)     echo "/usr/local/bin/rigcontrol_scheduler.py + rigcontrol_scheduler.service, not enabled or started" ;;
        py-nvtool.py)                echo "/usr/sbin/py-nvtool ( py-nvtool/py-nvtool.py, replaced ), fan-curve.service is restarted only if it is active" ;;
        rigtune.py)                  echo "/usr/local/bin/rigtune ( tools/rigtune, overclocking and the fan curve ), fan-curve.service is restarted only if it is active" ;;
    esac
}

has_file() {
    local x
    for x in "${FILES[@]}"; do [ "$x" = "$1" ] && return 0; done
    return 1
}

select_update_files() {
    # update: replace all files, or ask y / n for each file (-y replaces all)
    [ "$ASSUME_YES" -eq 1 ] && return 0
    open_tty
    local choice f selected=()
    while true; do
        read -r -p "update: replace (a) all agent files, or (f) ask for each file ? (a / f) " choice <&3 || choice=""
        case "$choice" in
            a|A|all) return 0 ;;
            f|F|file|each) break ;;
            *) echo "please answer a or f" ;;
        esac
    done
    for f in "${FILES_UPDATE[@]}"; do
        if ask "replace $f ($(file_desc "$f")) ?"; then selected+=("$f"); fi
    done
    if [ ${#selected[@]} -eq 0 ]; then
        echo "no files selected, nothing changed"
        exit 0
    fi
    FILES=("${selected[@]}")
    PER_FILE=1
}

conf_val() { grep -E "^$1=" "$CONF" 2>/dev/null | head -n1 | cut -d= -f2-; }

describe_install() {
    echo "existing install found: $CONF"
    echo "  BROKER_HOST=$(conf_val BROKER_HOST)  BROKER_PORT=$(conf_val BROKER_PORT)  BROKER_USER=$(conf_val BROKER_USER)"
    if [ -n "$(conf_val MQTT_CLIENT_CERT)" ] && [ "$(conf_val MQTT_TLS_INSECURE)" = "0" ]; then
        echo "  certificates: ACTIVE (client certificate, server certificate verified)"
    elif [ -n "$(conf_val MQTT_CLIENT_CERT)" ] || [ "$(conf_val MQTT_TLS_INSECURE)" = "0" ]; then
        echo "  certificates: PARTLY active (MQTT_CLIENT_CERT=$(conf_val MQTT_CLIENT_CERT) MQTT_TLS_INSECURE=$(conf_val MQTT_TLS_INSECURE))"
    else
        echo "  certificates: none (test mode, encrypted, certificate not checked)"
    fi
}

if [ -z "$MODE" ]; then
    if [ ! -f "$CONF" ]; then
        MODE="new"
    elif [ "$ASSUME_YES" -eq 1 ]; then
        errors+=("an install already exists ($CONF), add --new (replace the config, no certificates) or --update (keep config and certificates)")
        fail_usage
    else
        describe_install
        echo
        echo "  1) new install   - writes a new config, test mode WITHOUT certificates (needs --server --user --pass)"
        echo "  2) update        - new files from github, your current settings and certificates are applied to the new config (replace all, or ask for each file)"
        open_tty
        while true; do
            read -r -p "choose 1 or 2 " choice <&3 || choice=""
            case "$choice" in
                1|n|new)    MODE="new"; break ;;
                2|u|update) MODE="update"; break ;;
                *) echo "please answer 1 or 2" ;;
            esac
        done
    fi
fi

if [ "$MODE" = "new" ]; then
    [ -z "$SERVER" ]    && errors+=("--server is missing (dashboard server ip)")
    [ -z "$USER_NAME" ] && errors+=("--user is missing (MQTT user)")
    [ -z "$PASSWORD" ]  && errors+=("--pass is missing (MQTT password)")
    case "$USER_NAME$PASSWORD" in *$'\n'*) errors+=("--user / --pass can't contain a newline") ;; esac
    if [ -n "$SERVER" ] && ! valid_ipv4 "$SERVER"; then
        errors+=("--server '$SERVER' is not a valid IPv4 address (expected e.g. 10.10.0.10)")
    fi
    [ ${#errors[@]} -gt 0 ] && fail_usage
    FILES=("${FILES_NEW[@]}")
    if [ "$PI" -eq 1 ]; then _f=(); for x in "${FILES[@]}"; do [ "$x" != "rigtune.py" ] && [ "$x" != "py-nvtool.py" ] && _f+=("$x"); done; FILES=("${_f[@]}"); fi   # no NVIDIA tool on a Pi
else
    if [ ! -f "$CONF" ]; then
        errors+=("no existing install found ($CONF), use --new with --server --user --pass")
        fail_usage
    fi
    if [ -n "$SERVER$USER_NAME$PASSWORD" ]; then
        echo "note: --server / --user / --pass are ignored for an update, the current settings are kept"
    fi
    FILES=("${FILES_UPDATE[@]}")
    if [ "$PI" -eq 1 ]; then _f=(); for x in "${FILES[@]}"; do [ "$x" != "rigtune.py" ] && [ "$x" != "py-nvtool.py" ] && _f+=("$x"); done; FILES=("${_f[@]}"); fi   # no NVIDIA tool on a Pi
    select_update_files
fi

if [ "$MODE" = "new" ]; then
    echo "== RigControl agent NEW install (test mode, no certificates) =="
    echo "server: $SERVER   user: $USER_NAME"
else
    echo "== RigControl agent UPDATE (new files, current settings and certificates are kept) =="
fi

[ "$PI" -eq 1 ] && echo "== --pi: limited telemetry (rasp-telemetry.sh), everything else is the normal agent =="
SUMS_URL="${RIGCONTROL_SUMS_URL:-${RAW_BASE%/rigcontrol_agent/ubuntu}/SHA256SUMS}"
# verify_github <downloaded file> <path of the file in the repo>: compares its sha256 with the line for that path in SHA256SUMS
# ( downloaded once per run from SUMS_URL ). sets VERIFY_RESULT, returns 1 only when the hash differs.
# SHA256SUMS not available / file not listed / no sha256sum = "not verified" and it goes on. RIGCONTROL_SKIP_VERIFY=1 skips the check
SUMS_TMP=""
verify_github() {
    local f="$1" p="$2" want got
    VERIFY_RESULT=""
    [ "${RIGCONTROL_SKIP_VERIFY:-0}" = "1" ] && { VERIFY_RESULT="verify skipped"; return 0; }
    command -v sha256sum >/dev/null 2>&1 || { VERIFY_RESULT="not verified ( no sha256sum )"; return 0; }
    if [ -z "$SUMS_TMP" ]; then
        SUMS_TMP="$(mktemp)"
        curl -fsSL --retry 2 --connect-timeout 15 -o "$SUMS_TMP" "$SUMS_URL" 2>/dev/null || : > "$SUMS_TMP"
    fi
    [ -s "$SUMS_TMP" ] || { VERIFY_RESULT="not verified ( SHA256SUMS not available )"; return 0; }
    want="$(awk -v p="$p" '$2==p {print $1; exit}' "$SUMS_TMP")"
    [ -n "$want" ] || { VERIFY_RESULT="not verified ( not listed in SHA256SUMS )"; return 0; }
    got="$(sha256sum < "$f" | cut -d' ' -f1)"
    if [ "$got" = "$want" ]; then VERIFY_RESULT="sha256 ok"; return 0; fi
    VERIFY_RESULT="sha256 DOES NOT MATCH SHA256SUMS ( ${got:0:12}... vs ${want:0:12}... )"
    return 1
}
echo "== downloading agent files to $WORK_DIR =="
mkdir -p "$WORK_DIR" || { echo "error: cannot create $WORK_DIR" >&2; exit 1; }
failed=0
for f in "${FILES[@]}"; do
    url="$RAW_BASE/$f"; rpath="rigcontrol_agent/ubuntu/$f"
    if [ "$f" = "py-nvtool.py" ]; then url="${RAW_BASE%/rigcontrol_agent/ubuntu}/py-nvtool/py-nvtool.py"; rpath="py-nvtool/py-nvtool.py"; fi
    if [ "$f" = "rigtune.py" ]; then url="${RAW_BASE%/rigcontrol_agent/ubuntu}/tools/rigtune/rigtune.py"; rpath="tools/rigtune/rigtune.py"; fi
    if [ "$PI" -eq 1 ] && [ "$f" = "rigcontrol_telemetry.sh" ]; then url="${RAW_BASE%/ubuntu}/rasp/rasp-telemetry.sh"; rpath="rigcontrol_agent/rasp/rasp-telemetry.sh"; fi
    if curl -fsSL --retry 3 --connect-timeout 15 -o "$WORK_DIR/$f" "$url" && [ -s "$WORK_DIR/$f" ]; then
        if verify_github "$WORK_DIR/$f" "$rpath"; then
            printf '  ok      %-34s %s bytes  %s\n' "$f" "$(wc -c < "$WORK_DIR/$f")" "$VERIFY_RESULT"
        else
            printf '  REFUSED %-34s %s\n' "$f" "$VERIFY_RESULT" >&2
            rm -f "$WORK_DIR/$f"
            failed=1
        fi
    else
        printf '  FAILED  %s (%s)\n' "$f" "$url" >&2
        rm -f "$WORK_DIR/$f"
        failed=1
    fi
done
if [ "$failed" -ne 0 ]; then
    echo "error: some files could not be downloaded or do not match SHA256SUMS, nothing was installed ( run it again, right after a push GitHub can serve an old copy for a moment, SHA256SUMS is made by tools/make-sha256sums.bat. RIGCONTROL_SKIP_VERIFY=1 skips the check )" >&2
    exit 1
fi
echo "== all ${#FILES[@]} files downloaded to $WORK_DIR =="

BIN_DIR="${RIGCONTROL_BIN_DIR:-/usr/local/bin}"
USER_FLAGS_FILE="$BIN_DIR/rigcontrol_telemetry.py"

user_flags() {
    # user_flags merge  <installed file> <new script>: puts the values of the installed "USER FLAGS" block into the downloaded script
    # user_flags verify <installed file before the update> <installed file after the update>
    python3 - "$1" "$2" "$3" <<'PY'
import re, sys
mode, a, b = sys.argv[1], sys.argv[2], sys.argv[3]
START, END = "# ===== USER FLAGS =====", "# ===== END USER FLAGS ====="
ASSIGN = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$")
def block(lines):
    try:
        i = next(n for n, l in enumerate(lines) if l.strip() == START)
        j = next(n for n in range(i + 1, len(lines)) if lines[n].strip() == END)
    except StopIteration:
        return None
    return i + 1, j
old_lines = open(a).read().split("\n")
ob = block(old_lines)
if ob is None:
    print("  no USER FLAGS block in the installed file, nothing to carry over")
    sys.exit(0)
old = {}
for l in old_lines[ob[0]:ob[1]]:
    m = ASSIGN.match(l)
    if m:
        old[m.group(1)] = l
if mode == "merge":
    new_lines = open(b).read().split("\n")
    nb = block(new_lines)
    if nb is None:
        print("  no USER FLAGS block in the new file, nothing to carry over")
        sys.exit(0)
    kept, fresh, seen = [], [], set()
    for n in range(nb[0], nb[1]):
        m = ASSIGN.match(new_lines[n])
        if not m:
            continue
        k = m.group(1); seen.add(k)
        if k in old:
            if old[k] != new_lines[n]:
                new_lines[n] = old[k]; kept.append(old[k].strip())
        else:
            fresh.append(k)
    gone = [k for k in old if k not in seen]
    open(b, "w").write("\n".join(new_lines))
    print("  your changed values carried over: " + ("; ".join(kept) if kept else "none (all defaults)"))
    print("  new flags (defaults): " + (" ".join(fresh) if fresh else "none"))
    if gone:
        print("  flags no longer in the new file (dropped): " + " ".join(gone))
else:
    new = {}
    nl = open(b).read().split("\n")
    nb = block(nl)
    if nb:
        for l in nl[nb[0]:nb[1]]:
            m = ASSIGN.match(l)
            if m:
                new[m.group(1)] = l
    bad = [k for k in old if k in new and new[k] != old[k]]
    if bad:
        print("WARNING: these flags differ from before the update: " + " ".join(bad))
        sys.exit(1)
    print("verified: your flags in rigcontrol_telemetry.py are unchanged")
PY
}

merge_settings() {
    # merge_settings <old conf> <new rigcontrol-agent-local.sh>: writes the old active settings into the new config template
    python3 - "$1" "$2" <<'PY'
import re, sys
old_path, sh_path = sys.argv[1], sys.argv[2]
KEY = re.compile(r"^([A-Z][A-Z0-9_]*)=(.*)$")
old = {}
for ln in open(old_path).read().split("\n"):
    m = KEY.match(ln.strip())
    if m:
        old[m.group(1)] = m.group(2)
lines = open(sh_path).read().split("\n")
start = next((i for i, l in enumerate(lines) if "<<'EOF'" in l and "rigcontrol-agent.conf" in l), None)
if start is None:
    sys.exit("could not find the config block in rigcontrol-agent-local.sh")
end = next((i for i in range(start + 1, len(lines)) if lines[i] == "EOF"), None)
if end is None:
    sys.exit("could not find the end of the config block in rigcontrol-agent-local.sh")
block = lines[start + 1:end]
template_active = {}
for l in block:
    m = KEY.match(l)
    if m:
        template_active.setdefault(m.group(1), m.group(2))
carried, extras = [], []
for k, v in old.items():
    idx = [i for i, l in enumerate(block) if re.match(r"^#?" + re.escape(k) + "=", l)]
    if not idx:
        extras.append(k)
        continue
    act = [i for i in idx if not block[i].startswith("#")]
    block[(act or idx)[0]] = k + "=" + v
    carried.append(k)
# connection settings stay exactly as before: a connection key the old config did not set keeps the old agent's behaviour
# (the new template's default must not change how the agent connects)
PIN_VALUE = {"BROKER_PORT": "8883", "MQTT_TLS": "1", "MQTT_TLS_INSECURE": "0"}
PIN_OFF = ("MQTT_CA_FILE", "MQTT_CLIENT_CERT", "MQTT_CLIENT_KEY", "BROKER_USER", "BROKER_PASS")
pinned = []
for k, v in PIN_VALUE.items():
    if k in old:
        continue
    idx = [i for i, l in enumerate(block) if re.match(r"^#?" + re.escape(k) + "=", l)]
    act = [i for i in idx if not block[i].startswith("#")]
    if idx:
        if block[(act or idx)[0]] != k + "=" + v:
            block[(act or idx)[0]] = k + "=" + v
            pinned.append(k + "=" + v)
for k in PIN_OFF:
    if k in old:
        continue
    for i, l in enumerate(block):
        if re.match(r"^" + re.escape(k) + "=", l):
            block[i] = "#" + l
            pinned.append(k + " (off)")
if extras:
    at = next((i for i, l in enumerate(block) if l.startswith("# ===== USER FLAG DESCRIPTION")), len(block))
    block[at:at] = ["# --- other, not in the template ---"] + [k + "=" + old[k] for k in extras]
new_keys = [k for k in template_active if k not in old and k not in ("BROKER_PORT", "MQTT_TLS", "MQTT_TLS_INSECURE")]
lines[start + 1:end] = block
open(sh_path, "w").write("\n".join(lines))
secret = ("BROKER_PASS",)
print("  carried over %d current settings%s" % (len(carried), ": " + " ".join(k for k in carried if k not in secret) + (" BROKER_PASS(set)" if "BROKER_PASS" in carried else "") if carried else ""))
print("  new settings in the new config (defaults): " + (" ".join(new_keys) if new_keys else "none"))
print("  kept, not in the new template: " + (" ".join(extras) if extras else "none"))
if pinned:
    print("  connection settings your config did not set, kept as the agent behaved before: " + " ".join(pinned))
PY
}

verify_settings() {
    # verify_settings <old conf backup> <new conf>: every old setting is in the new config with the same value and the agent connects the same way
    python3 - "$1" "$2" <<'PY'
import re, sys
KEY = re.compile(r"^([A-Z][A-Z0-9_]*)=(.*)$")
def load(p):
    d = {}
    for ln in open(p).read().split("\n"):
        m = KEY.match(ln.strip())
        if m:
            d[m.group(1)] = m.group(2)
    return d
def truthy(v):
    return v.strip().strip("\"'").lower() in ("1", "true", "yes", "on")
def conn(d):
    g = lambda k, dflt="": d.get(k, dflt).strip().strip("\"'")
    return {
        "broker": g("BROKER_HOST") + ":" + g("BROKER_PORT", "8883"),
        "user": g("BROKER_USER"), "pass": g("BROKER_PASS"),
        "tls": truthy(d.get("MQTT_TLS", "1")), "insecure": truthy(d.get("MQTT_TLS_INSECURE", "0")),
        "ca": g("MQTT_CA_FILE"), "client_cert": g("MQTT_CLIENT_CERT"), "client_key": g("MQTT_CLIENT_KEY"),
    }
old, new = load(sys.argv[1]), load(sys.argv[2])
bad = [k for k, v in old.items() if new.get(k) != v]
co, cn = conn(old), conn(new)
cbad = [k for k in co if co[k] != cn[k]]
if bad or cbad:
    if bad:
        print("WARNING: these settings differ from the previous config: " + " ".join(bad))
    if cbad:
        print("WARNING: the connection settings changed: " + " ".join(cbad))
    sys.exit(1)
print("verified: all %d current settings are in the new config, connection settings identical (%s, tls %s, certificate check %s, client certificate %s)" % (
    len(old), cn["broker"], "on" if cn["tls"] else "off", "off" if cn["insecure"] else "on", "yes" if cn["client_cert"] else "no"))
PY
}

if [ "$MODE" = "new" ]; then
    echo "== setting server, user and password in rigcontrol-agent-local.sh =="
    LOCAL_SH="$WORK_DIR/rigcontrol-agent-local.sh"
    RC_SERVER="$SERVER" RC_USER="$USER_NAME" RC_PASS="$PASSWORD" awk '
        /^BROKER_HOST=/ { print "BROKER_HOST=" ENVIRON["RC_SERVER"]; h++; next }
        /^BROKER_USER=/ { print "BROKER_USER=" ENVIRON["RC_USER"];   u++; next }
        /^BROKER_PASS=/ { print "BROKER_PASS=" ENVIRON["RC_PASS"];   p++; next }
        { print }
        END { if (h != 1 || u != 1 || p != 1) exit 3 }
    ' "$LOCAL_SH" > "$LOCAL_SH.new"
    if [ $? -ne 0 ]; then
        rm -f "$LOCAL_SH.new"
        echo "error: could not find exactly one BROKER_HOST / BROKER_USER / BROKER_PASS line in rigcontrol-agent-local.sh" >&2
        exit 1
    fi
    mv "$LOCAL_SH.new" "$LOCAL_SH"

    echo
    echo "confirm details:"
    grep -E '^BROKER_(HOST|USER|PASS)=' "$LOCAL_SH" | sed 's/^/  /'
    if [ -f "$CONF" ]; then
        echo
        echo "WARNING: $CONF exists and will be REPLACED (a backup is kept), certificates are turned off (test mode)"
    fi
    echo
    QUESTION="continue will install ?"
else
    LOCAL_SH="$WORK_DIR/rigcontrol-agent-local.sh"
    if has_file rigcontrol-agent-local.sh; then
        echo "== applying the current settings to the new config (rigcontrol-agent-local.sh) =="
        if ! merge_settings "$CONF" "$LOCAL_SH"; then
            echo "error: could not apply the current settings to the new config, nothing was changed" >&2
            exit 1
        fi
    else
        echo "== config not replaced (kept as it is) =="
    fi
    if has_file rigcontrol_telemetry.sh; then
        echo "== applying your flags to the new rigcontrol_telemetry.sh ($USER_FLAGS_FILE) =="
        if [ -f "$USER_FLAGS_FILE" ]; then
            if ! user_flags merge "$USER_FLAGS_FILE" "$WORK_DIR/rigcontrol_telemetry.sh"; then
                echo "error: could not apply your flags to the new rigcontrol_telemetry.sh, nothing was changed" >&2
                exit 1
            fi
            cp -p "$USER_FLAGS_FILE" "$WORK_DIR/telemetry.before.py"
        else
            echo "  $USER_FLAGS_FILE not found, using the defaults"
        fi
    fi
    echo
    echo "confirm details:"
    keep=()
    for f in "${FILES_UPDATE[@]}"; do has_file "$f" || keep+=("$f"); done
    echo "  will replace: ${FILES[*]}"
    echo "  will keep as they are: ${keep[*]:-none}"
    if has_file rigcontrol-agent-local.sh; then
        echo "  new config, your current settings applied:"
        grep -E '^(BROKER_HOST|BROKER_PORT|BROKER_USER|BROKER_PASS|MQTT_TLS|MQTT_TLS_INSECURE|MQTT_CA_FILE|MQTT_CLIENT_CERT|MQTT_CLIENT_KEY)=' "$LOCAL_SH" | sed -e 's/^BROKER_PASS=.*/BROKER_PASS=(set)/' -e 's/^/    /'
        echo "  (the old config is backed up first)"
    fi
    echo
    QUESTION="continue will update ?"
fi

if ! ask "$QUESTION"; then
    echo "cancelled, nothing installed (files are in $WORK_DIR)"
    exit 0
fi

echo "== installing python and ca-certificates (apt update; apt install -y python3 python3-venv ca-certificates) =="
export DEBIAN_FRONTEND=noninteractive
echo "-- apt update"
if ! apt update; then
    echo "error: 'apt update' failed" >&2
    exit 1
fi
echo "-- apt install -y python3 python3-venv ca-certificates"
if ! apt install -y python3 python3-venv ca-certificates; then
    echo "error: 'apt install -y python3 python3-venv ca-certificates' failed" >&2
    exit 1
fi
echo "== python install done =="

echo "== creating /etc/rigcontrol /var/lib/rigcontrol /run/rigcontrol =="
mkdir -p /etc/rigcontrol /var/lib/rigcontrol /run/rigcontrol || { echo "error: could not create the rigcontrol directories" >&2; exit 1; }

run_script() {
    # run_script <n> <total> <file> <what it does>
    echo "== [$1/$2] running $3 ($4) =="
    if ! ( cd "$WORK_DIR" && bash "./$3" ); then
        echo "error: $3 failed, stopping (files are in $WORK_DIR)" >&2
        exit 1
    fi
    echo "   $3 done"
}

# the files below must not restart the agent themselves ( the Pi telemetry file did, the reply to a dashboard update was lost ): the restart is done at the end
has_file rigcontrol_agent-service.sh && export RIGCONTROL_SKIP_AGENT_RESTART=1
BACKUP=""
PRE=()
for f in "${FILES[@]}"; do [ "$f" != "rigcontrol_agent-service.sh" ] && PRE+=("$f"); done
n=0
for f in "${PRE[@]}"; do
    n=$((n+1))
    case "$f" in
        rigcontrol-agent-local.sh)
            if [ -f "$CONF" ]; then
                BACKUP="$CONF.bak-$(date +%Y%m%d-%H%M%S)"
                cp -p "$CONF" "$BACKUP" && echo "== backed up the old config to $BACKUP =="
            fi
            run_script "$n" "${#PRE[@]}" "$f" "writes $CONF"
            if [ "$MODE" = "update" ] && [ -n "$BACKUP" ]; then
                verify_settings "$BACKUP" "$CONF" || echo "  the previous config is in $BACKUP" >&2
            fi
            ;;
        rigcontrol_telemetry.sh)
            run_script "$n" "${#PRE[@]}" "$f" "writes /usr/local/bin/rigcontrol_telemetry.py"
            if [ "$MODE" = "update" ] && [ -f "$WORK_DIR/telemetry.before.py" ]; then
                user_flags verify "$WORK_DIR/telemetry.before.py" "$USER_FLAGS_FILE" || echo "  the previous file is $WORK_DIR/telemetry.before.py" >&2
            fi
            ;;
        rigcontrol_cmd.sh)   run_script "$n" "${#PRE[@]}" "$f" "writes /usr/local/bin/rigcontrol_cmd.sh" ;;
        rigcontrol_agent.sh) run_script "$n" "${#PRE[@]}" "$f" "writes /usr/local/bin/rigcontrol_agent.py" ;;
        rigcontrol_scheduler.sh) run_script "$n" "${#PRE[@]}" "$f" "writes the scheduler service, not enabled or started" ;;
        py-nvtool.py)
            echo "== [$n/${#PRE[@]}] installing py-nvtool.py to /usr/sbin/py-nvtool =="
            if ! { install -m 755 "$WORK_DIR/py-nvtool.py" /usr/sbin/py-nvtool.new && mv -f /usr/sbin/py-nvtool.new /usr/sbin/py-nvtool; }; then
                echo "error: could not install /usr/sbin/py-nvtool, stopping (files are in $WORK_DIR)" >&2
                exit 1
            fi
            # the fan daemon loads py-nvtool only when it starts
            if systemctl is-active --quiet fan-curve.service 2>/dev/null; then systemctl restart fan-curve.service && echo "   fan-curve.service restarted"; fi
            echo "   py-nvtool done"
            ;;
        rigtune.py)
            echo "== [$n/${#PRE[@]}] installing rigtune.py to /usr/local/bin/rigtune =="
            if ! { install -m 755 "$WORK_DIR/rigtune.py" /usr/local/bin/rigtune && chmod 755 /usr/local/bin/rigtune; }; then
                echo "error: could not install /usr/local/bin/rigtune, stopping (files are in $WORK_DIR)" >&2
                exit 1
            fi
            # the fan daemon loads rigtune only when it starts
            if systemctl is-active --quiet fan-curve.service 2>/dev/null; then systemctl restart fan-curve.service && echo "   fan-curve.service restarted"; fi
            echo "   rigtune done ($(/usr/local/bin/rigtune --version 2>&1 | head -n1))"
            ;;
    esac
done

if ! has_file rigcontrol_agent-service.sh; then
    echo
    echo "the agent service was not replaced or re-started, the new files are used after: sudo systemctl restart rigcontrol-agent.service"
    echo "== update complete (selected files replaced, current settings and certificates kept) =="
    exit 0
fi

echo
echo "next: rigcontrol_agent-service.sh (creates the python venv and the systemd service)"
echo "      the agent service will start / re-start the agent"
if [ "$PER_FILE" -ne 1 ]; then
    if ! ask "continue ?"; then
        echo "stopped before the agent service, the files above are installed but the agent was not (re)started"
        echo "to finish later run: sudo bash $WORK_DIR/rigcontrol_agent-service.sh"
        exit 0
    fi
fi
echo "== running rigcontrol_agent-service.sh (venv + systemd service) =="
if ! ( cd "$WORK_DIR" && RIGCONTROL_SKIP_AGENT_RESTART=1 bash ./rigcontrol_agent-service.sh ); then
    echo "error: rigcontrol_agent-service.sh failed (files are in $WORK_DIR)" >&2
    exit 1
fi

if [ ! -t 1 ] && command -v systemd-run >/dev/null 2>&1 && systemctl is-active --quiet rigcontrol-agent.service \
   && systemd-run --quiet --on-active=15 --unit="rigcontrol-agent-restart-$$" systemctl restart rigcontrol-agent.service; then
    echo "== agent restart scheduled in 15 seconds ( run from the dashboard: the reply is sent first, the worker is offline for a few seconds ) =="
else
    echo "== restarting rigcontrol-agent.service =="
    systemctl restart rigcontrol-agent.service
fi

echo "== verifying service status =="
if systemctl is-active --quiet rigcontrol-agent.service; then
    echo "rigcontrol-agent.service is active"
else
    echo "WARNING: rigcontrol-agent.service is NOT active - check 'sudo systemctl status rigcontrol-agent.service'" >&2
    exit 1
fi
if [ "$MODE" = "new" ]; then
    echo "== install complete (test mode, no certificates) =="
else
    echo "== update complete (new files, current settings and certificates kept) =="
fi
