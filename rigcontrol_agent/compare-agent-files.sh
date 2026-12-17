#!/usr/bin/env bash
# compare-agent-files.sh - compares the agent files installed on this worker with the ones on GitHub
# nothing is changed, the files are downloaded to a temp folder and removed again, each one is checked against SHA256SUMS first
#   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/compare-agent-files.sh | sudo bash
#   ... | sudo bash -s -- --diff      also show what is different
# the exit code is 0 when everything matches, 1 when something differs, 2 on an error
set -uo pipefail

RAW="${RIGCONTROL_RAW:-https://raw.githubusercontent.com/greenfirn/RigControl-public/main}"
CONF="${RIGCONTROL_CONF:-/etc/rigcontrol/rigcontrol-agent.conf}"
SHOW_DIFF=0
for a in "$@"; do
    case "$a" in
        --diff) SHOW_DIFF=1 ;;
        -h|--help) sed -n 2,7p "$0" 2>/dev/null; exit 0 ;;
        *) echo "unknown option: $a (use --diff)"; exit 2 ;;
    esac
done
command -v python3 >/dev/null 2>&1 || { echo "python3 is needed"; exit 2; }
command -v curl >/dev/null 2>&1 || { echo "curl is needed"; exit 2; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
FILES=(
    "rigcontrol_agent/ubuntu/rigcontrol_agent.sh"
    "rigcontrol_agent/ubuntu/rigcontrol_telemetry.sh"
    "rigcontrol_agent/ubuntu/rigcontrol_cmd.sh"
    "rigcontrol_agent/ubuntu/rigcontrol_agent-service.sh"
    "rigcontrol_agent/ubuntu/rigcontrol-agent-local.sh"
    "rigcontrol_agent/ubuntu/rigcontrol_scheduler.sh"
    "Miner-scripts/Miner-control/service-files/miner-control_cpu-service.sh"
    "Miner-scripts/Miner-control/service-files/miner-control_gpu-service.sh"
    "Miner-scripts/Miner-control/service-files/miner-control_aux-service.sh"
)
echo "downloading the files from GitHub ..."
for f in "${FILES[@]}"; do
    mkdir -p "$TMP/dl/$(dirname "$f")"
    curl -fsSL "$RAW/$f" -o "$TMP/dl/$f" || { echo "download failed: $RAW/$f"; exit 2; }
done

# the downloaded copies are checked against SHA256SUMS ( repo root, made by tools/make-sha256sums.bat ) before they are compared, so the comparison is made
# with the genuine files. a file that differs = stop ( exit 2 ), SHA256SUMS not available / a file not listed = "not verified" and it goes on.
# RIGCONTROL_SKIP_VERIFY=1 skips the check
verify_downloads() {
    local sums="$TMP/SHA256SUMS" f want got ok=0 nolist=0 bad=0
    if [ "${RIGCONTROL_SKIP_VERIFY:-0}" = "1" ]; then echo "downloads: verify skipped"; return 0; fi
    command -v sha256sum >/dev/null 2>&1 || { echo "downloads: not verified ( no sha256sum )"; return 0; }
    curl -fsSL --connect-timeout 15 "${RIGCONTROL_SUMS_URL:-$RAW/SHA256SUMS}" -o "$sums" 2>/dev/null && [ -s "$sums" ] || { echo "downloads: not verified ( SHA256SUMS is not available )"; return 0; }
    for f in "${FILES[@]}"; do
        want="$(awk -v p="$f" '$2 == p {print $1; exit}' "$sums")"
        if [ -z "$want" ]; then nolist=$((nolist + 1)); continue; fi
        got="$(sha256sum < "$TMP/dl/$f" | cut -d' ' -f1)"
        if [ "$got" = "$want" ]; then ok=$((ok + 1)); else echo "REFUSED $f  sha256 DOES NOT MATCH SHA256SUMS ( ${got:0:12}... vs ${want:0:12}... )" >&2; bad=1; fi
    done
    [ "$bad" -eq 0 ] || { echo "a downloaded file does not match SHA256SUMS, nothing was compared ( run it again, right after a push GitHub can serve an old copy for a moment, RIGCONTROL_SKIP_VERIFY=1 skips the check )" >&2; exit 2; }
    echo "downloads: $ok files match SHA256SUMS"
    [ "$nolist" -eq 0 ] || echo "downloads: $nolist files are not listed in SHA256SUMS ( not verified )"
}
verify_downloads
echo

python3 - "$TMP/dl" "$CONF" "$SHOW_DIFF" "${FILES[@]}" <<'PY'
import difflib, hashlib, os, re, sys

dl, conf, show_diff = sys.argv[1], sys.argv[2], sys.argv[3] == "1"
PFX = os.environ.get("RIGCONTROL_ROOT", "")   # only for testing: look for the installed files under this folder
files = sys.argv[4:]
UNITS = ("miner-control_cpu.service", "miner-control_gpu.service", "miner-control_aux.service")

def installed_venv():
    try:
        for line in open(PFX + "/etc/systemd/system/rigcontrol-agent.service"):
            m = re.match(r"\s*ExecStart=(\S+)/bin/python3\s", line)
            if m:
                return m.group(1)
    except Exception:
        pass
    return "/usr/local/lib/rigcontrol-agent/.venv"

def blocks(path):
    text = open(path).read().split("\n")
    out = []
    i = 0
    while i < len(text):
        m = re.match(r"^(?:sudo\s+)?tee\s+(\S+)(?:\s*>\s*/dev/null)?\s*<<\s*(['\"]?)EOF\2\s*$", text[i])
        if m:
            target, quoted = m.group(1), m.group(2) != ""
            body = []
            i += 1
            while i < len(text) and text[i] != "EOF":
                body.append(text[i]); i += 1
            out.append((target, quoted, "\n".join(body) + "\n"))
        i += 1
    return out

def sha(data):
    return hashlib.sha256(data).hexdigest()[:12]

venv = installed_venv()
same = diff = missing = skipped = 0
details = []

def report(state, target, note=""):
    print("  %-9s %s%s" % (state, target, ("  " + note) if note else ""))

for f in files:
    for target, quoted, body in blocks(os.path.join(dl, f)):
        if target.endswith(".new"):
            target = target[:-4]
        if not quoted:
            body = body.replace("${AGENT_VENV}", venv).replace("$AGENT_VENV", venv)
        is_unit = os.path.basename(target) in UNITS
        shown = target
        target = PFX + target
        if shown == conf:
            # your settings: only list the options the new template has that your file lacks
            if not os.path.isfile(target):
                report("MISSING", shown); missing += 1; continue
            mine = open(target).read()
            have = set(re.findall(r"^\s*#?\s*([A-Za-z0-9_]+)\s*=", mine, re.M))
            new = [k for k in re.findall(r"^\s*#?\s*([A-Za-z0-9_]+)\s*=", body, re.M) if k not in have]
            new = list(dict.fromkeys(new))
            if new:
                report("NEW OPTS", shown, "options not in your conf (defaults are used): " + ", ".join(new)); diff += 1
            else:
                report("same", shown, "(your settings, no new options)"); same += 1
            continue
        if not os.path.isfile(target):
            if is_unit:
                report("skipped", shown, "not installed on this worker"); skipped += 1
            else:
                report("MISSING", shown); missing += 1
            continue
        mine = open(target, "rb").read()
        new = body.encode()
        if mine == new:
            report("same", shown); same += 1
        else:
            report("DIFFERENT", shown, "installed %s, GitHub %s" % (sha(mine), sha(new))); diff += 1
            if show_diff:
                d = list(difflib.unified_diff(mine.decode(errors="replace").splitlines(), new.decode(errors="replace").splitlines(),
                                              "installed " + shown, "github " + shown, lineterm="", n=1))
                for line in d[:60]:
                    print("      " + line)
                if len(d) > 60:
                    print("      ... %d more diff lines" % (len(d) - 60))

print()
print("%d same, %d different, %d missing, %d skipped" % (same, diff, missing, skipped))
if diff or missing:
    print("update the agent:")
    print("f=$(mktemp); curl -fsSL \"https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh\" -o \"$f\" && echo \"$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2==\"rigcontrol_agent/install.sh\" {print $1}')  $f\" | sha256sum -c - && sudo bash \"$f\" --update -y; rc=$?; rm -f \"$f\"; (exit $rc)")
    print("the cpu / gpu / aux service files are not part of the agent update, see the README for those")
sys.exit(1 if (diff or missing) else 0)
PY
RC=$?
exit $RC
