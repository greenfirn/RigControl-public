#!/usr/bin/env bash
# rebuilds /etc/rigcontrol/rigcontrol-agent.conf on this worker in a clean order, for an older or messy file: the flags ( active and commented ) first in the same order as the current config template, then flags that are not in the template, and the commented descriptions ( USER FLAG DESCRIPTION ) at the bottom in the template order. values are not changed, no restart needed ( the agent reads the file live )
#   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/rebuild-agent-conf.sh | sudo bash
#   ... | sudo bash -s -- --dry-run      print the rebuilt file, change nothing
# the descriptions are taken from the current template on GitHub ( RIGCONTROL_TEMPLATE_FILE = a local copy of rigcontrol-agent-local.sh instead ), when it can not be fetched the descriptions already in the file are kept
# the old file is kept next to it as rigcontrol-agent.conf.bak-<date>, and the new one is only used when every active setting still has the same value
set -Eeuo pipefail
CONF="${RIGCONTROL_CONF:-/etc/rigcontrol/rigcontrol-agent.conf}"
TEMPLATE_URL="${RIGCONTROL_TEMPLATE_URL:-https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/ubuntu/rigcontrol-agent-local.sh}"
DRY=0
case "${1:-}" in
    --dry-run) DRY=1 ;;
    "") ;;
    *) echo "use no option, or --dry-run"; exit 1 ;;
esac
[ -f "$CONF" ] || { echo "$CONF not found, install the agent first"; exit 1; }
command -v python3 >/dev/null || { echo "python3 is needed"; exit 1; }
NEW="$(mktemp "${CONF}.new.XXXXXX")"
TPL="$(mktemp)"
trap 'rm -f "$NEW" "$TPL"' EXIT
if [ -n "${RIGCONTROL_TEMPLATE_FILE:-}" ]; then
    cp "$RIGCONTROL_TEMPLATE_FILE" "$TPL"
elif ! curl -fsS --max-time 15 "$TEMPLATE_URL" -o "$TPL" 2>/dev/null; then
    echo "could not fetch the current template, keeping the descriptions already in the file"
    : > "$TPL"
elif command -v sha256sum >/dev/null 2>&1 && [ "${RIGCONTROL_SKIP_VERIFY:-0}" != "1" ]; then
    # compared with the line for rigcontrol_agent/ubuntu/rigcontrol-agent-local.sh in SHA256SUMS ( made by tools/make-sha256sums.bat )
    SUMS="$(mktemp)"
    SUMS_URL="${RIGCONTROL_SUMS_URL:-${TEMPLATE_URL%/rigcontrol_agent/ubuntu/rigcontrol-agent-local.sh}/SHA256SUMS}"
    WANT=""
    if curl -fsSL --max-time 15 "$SUMS_URL" -o "$SUMS" 2>/dev/null; then
        WANT="$(awk '$2=="rigcontrol_agent/ubuntu/rigcontrol-agent-local.sh" {print $1; exit}' "$SUMS")"
    fi
    rm -f "$SUMS"
    if [ -z "$WANT" ]; then
        echo "template: not verified ( not in SHA256SUMS )"
    elif [ "$(sha256sum < "$TPL" | cut -d' ' -f1)" = "$WANT" ]; then
        echo "template: sha256 ok"
    else
        echo "the template does not match SHA256SUMS, keeping the descriptions already in the file ( run it again, RIGCONTROL_SKIP_VERIFY=1 skips the check )"
        : > "$TPL"
    fi
fi
python3 - "$CONF" "$NEW" "$TPL" <<'PY'
import re, sys
src, dst, tpl = sys.argv[1], sys.argv[2], sys.argv[3]
KEYLINE = re.compile(r"^(#?)([A-Z][A-Z0-9_]*)=(.*)$")
DESC = re.compile(r"^# ((?:<NAME>_BIN[^:]*)|(?:[A-Z][A-Z0-9_]*)): ?(.*)$")
HEADER = re.compile(r"^# --- .* ---$")
MARKER = re.compile(r"^# =====")
TLS_PREFIXES = ["# --- BASIC TLS", "# --- END BASIC TLS", "# --- ADVANCED TLS", "# --- END ADVANCED TLS", "# --- TEST TLS", "# --- END TEST TLS"]
SERVER = ["BROKER_HOST", "BROKER_PORT", "BROKER_USER", "BROKER_PASS"]
TLS = [("BASIC", ["MQTT_TLS", "MQTT_CA_FILE"]), ("ADVANCED", ["MQTT_CLIENT_CERT", "MQTT_CLIENT_KEY"]), ("TEST", ["MQTT_TLS_INSECURE"])]
SECTIONS = [
    ("boot wait", ["MQTT_READY_WAIT_SECONDS", "MQTT_CONNECT_WAIT_SECONDS"]),
    ("command signing", ["COMMAND_SIGN_PUBKEY", "COMMAND_SIGN_REQUIRE"]),
    ("telemetry", ["MIN_TELEMETRY_PULL_INTERVAL_SECONDS", "TELEMETRY_SHARE_SECONDS", "API_DISCOVERY", "OSN_PRIMARY", "OSN_ALLOW_MISSING_GPU_STATS", "DOCKER_SKIP_GPU_STATS", "DOCKER_STATS", "DOCKER_STATS_SECONDS", "OVERRIDE_LIST", "BLOCK_LIST"]),
    ("local stats history", ["STATS_DB_ENABLED", "STATS_DB_MAX_HISTORY_DAYS", "STATS_DB_INTERVAL_SECONDS"]),
    ("miner downloads", ["GITHUB_TOKEN", "MINER_SHA256_REQUIRE", "MINER_LATEST_VERSIONS"]),
    ("services", ["CPU_SERVICE_NAME", "GPU_SERVICE_NAME", "AUX_SERVICE_NAME", "WATCHDOG_SERVICE_NAME"]),
    ("custom miners", ["CUSTOM_MINER_BIN_GPU", "CUSTOM_MINER_BIN_CPU", "CUSTOM_MINER_BIN_AUX"]),
    ("per-miner api / binary / log", ["KERYX_MINER_API_HOST", "KERYX_MINER_API_PORT", "KERYX_MINER_SUPR_API_HOST", "KERYX_MINER_SUPR_API_PORT"]),
]
PER_MINER = re.compile(r"^[A-Z0-9_]+_(BIN|API_HOST|API_PORT|LOG_PATH|LOG_STYLE)$")

def read_desc(text):
    """description lines of a conf / template text: key -> [lines], in order"""
    d, order, inside, last = {}, [], False, None
    for ln in text.split("\n"):
        s = ln.rstrip()
        if s.startswith("# ===== USER FLAG DESCRIPTION"):
            inside, last = True, None
            continue
        if s.startswith("# ===== END USER FLAG DESCRIPTION"):
            inside, last = False, None
            continue
        if not inside:
            continue
        if HEADER.match(s) or s == "":
            last = None
            continue
        m = DESC.match(s)
        if m:
            last = m.group(1)
            if last not in d:
                order.append(last)
            d[last] = [s]
        elif s.startswith("#") and last:
            d[last].append(s)
    return d, order

text = open(src).read()
lines = text.split("\n")
descs, desc_order = read_desc(text)
tpl_text = open(tpl).read()
tdescs, tdesc_order = read_desc(tpl_text)
from_template = bool(tdescs)
if from_template:
    for k in tdesc_order:
        if k not in descs:
            desc_order.append(k)
        descs[k] = tdescs[k]
    desc_order = tdesc_order + [k for k in desc_order if k not in tdescs]

flags, order, tls_lines, pending, in_desc, dups = {}, [], {}, [], False, 0
seen_flag, header_comments = False, []
for ln in lines:
    s = ln.rstrip()
    if s.startswith("# ===== USER FLAG DESCRIPTION"):
        in_desc = True
        continue
    if s.startswith("# ===== END USER FLAG DESCRIPTION"):
        in_desc = False
        continue
    if in_desc or s == "" or MARKER.match(s):
        continue
    tls = next((p for p in TLS_PREFIXES if s.startswith(p)), None)
    if tls:
        tls_lines[tls] = s
        continue
    if HEADER.match(s):
        continue
    m = KEYLINE.match(s)
    if m:
        c, k, v = m.group(1) == "#", m.group(2), m.group(3)
        if not seen_flag:
            header_comments, pending = pending, []
        if k in flags:
            dups += 1
            oc, ov, ocm = flags[k]
            if c and not oc:
                flags[k] = (oc, ov, ocm + pending)
            else:
                flags[k] = (c, v, ocm + pending)
        else:
            flags[k] = (c, v, pending)
            order.append(k)
        pending = []
        seen_flag = True
        continue
    pending.append(s if s.startswith("#") else "# " + s)
tail_comments = pending

used = set()
out = list(header_comments)
def emit_flag(k):
    c, v, comments = flags[k]
    out.extend(comments)
    out.append(("#" if c else "") + k + "=" + v)
    used.add(k)
out.append("# ===== SERVER SETTINGS (dashboard server MQTT broker) =====")
for k in SERVER:
    if k in flags:
        emit_flag(k)
for name, keys in TLS:
    present = [k for k in keys if k in flags]
    if not present:
        continue
    start = tls_lines.get("# --- %s TLS" % name)
    if not start:
        start = next((v for p, v in tls_lines.items() if p.startswith("# --- %s TLS" % name)), None)
    end = tls_lines.get("# --- END %s TLS" % name)
    if start:
        out.append(start)
    for k in present:
        emit_flag(k)
    if end:
        out.append(end)
out.append("# ===== END SERVER SETTINGS =====")
for name, keys in SECTIONS:
    ks = [k for k in keys if k in flags and k not in used]
    if name.startswith("per-miner"):
        ks += sorted(k for k in order if PER_MINER.match(k) and k not in keys and k not in used)
    if not ks:
        continue
    out.append("# --- %s ---" % name)
    for k in ks:
        emit_flag(k)
others = [k for k in order if k not in used]
if others or tail_comments:
    out.append("# --- other, not in the template ---")
    for k in others:
        emit_flag(k)
    out.extend(tail_comments)

out.append("# ===== USER FLAG DESCRIPTION (rigcontrol-agent.conf, read live) =====")
dused = set()
def emit_desc(keys):
    for k in keys:
        if k in descs and k not in dused:
            out.extend(descs[k])
            dused.add(k)
out.append("# --- connection ---")
emit_desc(SERVER + [k for _, ks in TLS for k in ks])
for name, keys in SECTIONS:
    ks = list(keys)
    if name.startswith("per-miner"):
        ks += [k for k in desc_order if PER_MINER.match(k) and k not in keys]
        ks += [k for k in desc_order if k.startswith("<NAME>")]
    ks = [k for k in ks if k in descs and k not in dused]
    if ks:
        out.append("# --- %s ---" % name)
        emit_desc(ks)
rest = [k for k in desc_order if k not in dused]
if rest:
    out.append("# --- other ---")
    emit_desc(rest)
out.append("# ===== END USER FLAG DESCRIPTION =====")
open(dst, "w").write("\n".join(out) + "\n")

def active(path):
    d = {}
    for l in open(path).read().split("\n"):
        m = re.match(r"^([A-Z][A-Z0-9_]*)=(.*)$", l.strip())
        if m:
            d[m.group(1)] = m.group(2)
    return d
def commented(path):
    return set(m.group(1) for m in (re.match(r"^#([A-Z][A-Z0-9_]*)=", l) for l in open(path).read().split("\n")) if m)
a, b = active(src), active(dst)
if a != b:
    sys.stderr.write("error: these settings would change, nothing was written: " + " ".join(sorted(k for k in set(a) | set(b) if a.get(k) != b.get(k))) + "\n")
    sys.exit(2)
lost = commented(src) - commented(dst) - set(a)
if lost:
    sys.stderr.write("error: a commented setting was lost: " + " ".join(sorted(lost)) + "\n")
    sys.exit(2)
sys.stderr.write("%d active flags, %d commented flags, %d descriptions ( %s )%s\n" % (len(a), len(commented(dst)), len(dused), "from the current template" if from_template else "kept from the file", (", %d repeated line(s) merged" % dups) if dups else ""))
if others:
    sys.stderr.write("not in the template, put under '# --- other, not in the template ---': " + " ".join(others) + "\n")
PY
bash -n "$NEW"
if [ "$DRY" = 1 ]; then cat "$NEW"; exit 0; fi
if cmp -s "$CONF" "$NEW"; then echo "already in this order, nothing changed"; exit 0; fi
BAK="$CONF.bak-$(date +%Y%m%d-%H%M%S)"
cp -p "$CONF" "$BAK"
chmod --reference="$CONF" "$NEW"
chown --reference="$CONF" "$NEW" 2>/dev/null || true
mv "$NEW" "$CONF"
trap 'rm -f "$TPL"' EXIT
echo "rebuilt $CONF ( old file kept as $BAK )"
