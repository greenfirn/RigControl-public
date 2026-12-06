import os, re, sys

START, END = "# ===== USER FLAGS =====", "# ===== END USER FLAGS ====="
ASSIGN = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$")
KEY = re.compile(r"^([A-Z][A-Z0-9_]*)=(.*)$")


def read(path):
    raw = open(path, newline="").read()
    return raw.split("\n"), ("\r\n" if "\r\n" in raw else "\n")


def write(path, lines, eol):
    open(path, "w", newline="").write(eol.join(l.rstrip("\r") for l in lines))


def block(lines):
    try:
        i = next(n for n, l in enumerate(lines) if l.strip() == START)
        j = next(n for n in range(i + 1, len(lines)) if lines[n].strip() == END)
    except StopIteration:
        return None
    return i + 1, j


def flags(mode, a, b):
    old_lines, _ = read(a)
    old_lines = [l.rstrip("\r") for l in old_lines]
    ob = block(old_lines)
    if ob is None:
        print("  no USER FLAGS block in the installed file, nothing to carry over")
        return 0
    old = {}
    for l in old_lines[ob[0]:ob[1]]:
        m = ASSIGN.match(l)
        if m:
            old[m.group(1)] = l
    new_lines, eol = read(b)
    new_lines = [l.rstrip("\r") for l in new_lines]
    nb = block(new_lines)
    if mode == "merge":
        if nb is None:
            print("  no USER FLAGS block in the new file, nothing to carry over")
            return 0
        kept, fresh, seen = [], [], set()
        for n in range(nb[0], nb[1]):
            m = ASSIGN.match(new_lines[n])
            if not m:
                continue
            k = m.group(1)
            seen.add(k)
            if k in old:
                if old[k] != new_lines[n]:
                    new_lines[n] = old[k]
                    kept.append(old[k].strip())
            else:
                fresh.append(k)
        gone = [k for k in old if k not in seen]
        write(b, new_lines, eol)
        print("  your changed values carried over: " + ("; ".join(kept) if kept else "none (all defaults)"))
        print("  new flags (defaults): " + (" ".join(fresh) if fresh else "none"))
        if gone:
            print("  flags no longer in the new file (dropped): " + " ".join(gone))
        return 0
    new = {}
    if nb:
        for l in new_lines[nb[0]:nb[1]]:
            m = ASSIGN.match(l)
            if m:
                new[m.group(1)] = l
    bad = [k for k in old if k in new and new[k] != old[k]]
    if bad:
        print("WARNING: these flags differ from before the update: " + " ".join(bad))
        return 1
    print("verified: your flags in rigcontrol_telemetry.py are unchanged")
    return 0


def load(path):
    d = {}
    for ln in read(path)[0]:
        m = KEY.match(ln.strip())
        if m:
            d[m.group(1)] = m.group(2).rstrip("\r")
    return d


def settings(old_path, new_path):
    old = load(old_path)
    lines, eol = read(new_path)
    lines = [l.rstrip("\r") for l in lines]
    template_active = {}
    for l in lines:
        m = KEY.match(l)
        if m:
            template_active.setdefault(m.group(1), m.group(2))
    carried, extras = [], []
    for k, v in old.items():
        idx = [i for i, l in enumerate(lines) if re.match(r"^#?" + re.escape(k) + "=", l)]
        if not idx:
            extras.append(k)
            continue
        act = [i for i in idx if not lines[i].startswith("#")]
        lines[(act or idx)[0]] = k + "=" + v
        carried.append(k)
    PIN_VALUE = {"BROKER_PORT": "8883", "MQTT_TLS": "1", "MQTT_TLS_INSECURE": "0"}
    PIN_OFF = ("MQTT_CA_FILE", "MQTT_CLIENT_CERT", "MQTT_CLIENT_KEY", "BROKER_USER", "BROKER_PASS")
    pinned = []
    for k, v in PIN_VALUE.items():
        if k in old:
            continue
        idx = [i for i, l in enumerate(lines) if re.match(r"^#?" + re.escape(k) + "=", l)]
        act = [i for i in idx if not lines[i].startswith("#")]
        if idx and lines[(act or idx)[0]] != k + "=" + v:
            lines[(act or idx)[0]] = k + "=" + v
            pinned.append(k + "=" + v)
    for k in PIN_OFF:
        if k in old:
            continue
        for i, l in enumerate(lines):
            if re.match(r"^" + re.escape(k) + "=", l):
                lines[i] = "#" + l
                pinned.append(k + " (off)")
    if extras:
        while lines and lines[-1] == "":
            lines.pop()
        lines.append("# ===== kept from the previous config (not in the new template) =====")
        for k in extras:
            lines.append(k + "=" + old[k])
        lines.append("")
    new_keys = [k for k in template_active if k not in old and k not in ("BROKER_PORT", "MQTT_TLS", "MQTT_TLS_INSECURE")]
    write(new_path, lines, eol)
    secret = ("BROKER_PASS",)
    print("  carried over %d current settings%s" % (len(carried), ": " + " ".join(k for k in carried if k not in secret) + (" BROKER_PASS(set)" if "BROKER_PASS" in carried else "") if carried else ""))
    print("  new settings in the new config (defaults): " + (" ".join(new_keys) if new_keys else "none"))
    print("  kept, not in the new template: " + (" ".join(extras) if extras else "none"))
    if pinned:
        print("  connection settings your config did not set, kept as the agent behaved before: " + " ".join(pinned))
    return 0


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


def verify_settings(old_path, new_path):
    old, new = load(old_path), load(new_path)
    bad = [k for k, v in old.items() if new.get(k) != v]
    co, cn = conn(old), conn(new)
    cbad = [k for k in co if co[k] != cn[k]]
    if bad or cbad:
        if bad:
            print("WARNING: these settings differ from the previous config: " + " ".join(bad))
        if cbad:
            print("WARNING: the connection settings changed: " + " ".join(cbad))
        return 1
    print("verified: all %d current settings are in the new config, connection settings identical (%s, tls %s, certificate check %s, client certificate %s)" % (
        len(old), cn["broker"], "on" if cn["tls"] else "off", "off" if cn["insecure"] else "on", "yes" if cn["client_cert"] else "no"))
    return 0


def conf_set(path):
    pairs = [(k, os.environ["RC_" + e]) for k, e in (("BROKER_HOST", "SERVER"), ("BROKER_USER", "USER"), ("BROKER_PASS", "PASS")) if os.environ.get("RC_" + e)]
    lines, eol = read(path)
    lines = [l.rstrip("\r") for l in lines]
    for k, v in pairs:
        idx = [i for i, l in enumerate(lines) if re.match(r"^#?" + re.escape(k) + "=", l)]
        if not idx:
            print("error: no %s line in %s" % (k, path))
            return 1
        act = [i for i in idx if not lines[i].startswith("#")]
        lines[(act or idx)[0]] = k + "=" + v
    write(path, lines, eol)
    print("  set in the new config: " + " ".join(k for k, _ in pairs))
    return 0


if __name__ == "__main__":
    cmds = {
        "flags-merge": lambda a, b: flags("merge", a, b),
        "flags-verify": lambda a, b: flags("verify", a, b),
        "settings-merge": settings,
        "settings-verify": verify_settings,
    }
    if len(sys.argv) == 3 and sys.argv[1] == "conf-set":
        try:
            sys.exit(conf_set(sys.argv[2]))
        except Exception as e:
            print("error: %s" % e)
            sys.exit(2)
    if len(sys.argv) != 4 or sys.argv[1] not in cmds:
        sys.exit("usage: update_merge.py conf-set <new conf> ( values from RC_SERVER / RC_USER / RC_PASS ) | flags-merge|flags-verify|settings-merge|settings-verify <installed file> <new file>")
    try:
        sys.exit(cmds[sys.argv[1]](sys.argv[2], sys.argv[3]))
    except Exception as e:
        print("error: %s" % e)
        sys.exit(2)
