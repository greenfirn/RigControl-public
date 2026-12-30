sudo tee /usr/local/bin/rigcontrol_watchdog.py > /dev/null <<'EOF'
#!/usr/bin/env python3
"""
Reads /etc/rigcontrol/rigcontrol-watchdog.conf (per-algo thresholds/actions) and
/etc/rigcontrol/rigcontrol-agent.conf (MQTT login, CPU_SERVICE_NAME/GPU_SERVICE_NAME/AUX_SERVICE_NAME).
"""
import argparse
import base64
import json
import os
import re
import socket
import subprocess
import sys
import tempfile
import threading
import time
from datetime import datetime, timezone
sys.path.insert(0, "/usr/local/bin")
import rigcontrol_telemetry as telemetry
RIG_NAME = socket.gethostname()
TOPIC_PREFIX = "rigcontrol"
WATCHDOG_ALERT_TOPIC = f"{TOPIC_PREFIX}/{RIG_NAME}/watchdog_alert"
WATCHDOG_LOG_TOPIC = f"{TOPIC_PREFIX}/{RIG_NAME}/watchdog_log"
_ANSI_ESCAPE_RE = re.compile(r'\x1B(?:\[[0-9;]*[a-zA-Z]|\][^\x07]*\x07|[@-Z\\-_])')
def _normalize_ws(text):
    return re.sub(r'\s+', " ", (text or "")).strip()
def strip_ansi(text):
    return _normalize_ws(_ANSI_ESCAPE_RE.sub("", text or ""))
def log(msg):
    ts = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S")
    print(f"[Watchdog] {ts} UTC {msg}", flush=True)
DEFAULT_ACTIONS = {
    "ACTION_RESTART_CPU": True,
    "ACTION_RESTART_GPU": True,
    "ACTION_REBOOT_RIG": False,
    "ACTION_EMAIL_NOTIFY": False,
    "ACTION_SMS_NOTIFY": False,
    "ACTION_RESTART_FAN": False,
    "ACTION_RESTART_AUX": False,
    "ACTION_RESTART_DOCKER": False,
    "ACTION_CUSTOM_SCRIPT": False,
}
DEFAULT_ALGO_SETTINGS = {
    "min_hashrate_hs": 1.0,
    "min_watts_total": 20.0,
    "max_watts_total": 0.0,  # 0 disables the check
    "grace_checks": 3,
    "cooldown_seconds": 600,
    "severity": "warn",  # shown in the Status Log title and used for the dashboard's alert colour
    "stop_after_fails": 5,  # this algo's own action count reaching this stops the WHOLE watchdog
                            # service (not just this algo) - protects against endlessly restarting
                            # things on a persistently unhealthy algo. 0 disables self-stopping.
    "check_interval_seconds": 60,
    "actions": dict(DEFAULT_ACTIONS),
    "custom_script": "",
}
MOCK_TRIGGERS = False  # MOCK_TRIGGERS "1" in the conf: every check, grace, cooldown and counter runs, actions are only logged
DEFAULT_GLOBAL_SETTINGS = {
    "mock_triggers": False,
    "mining_watchdog_enabled": True,  # False skips hashrate/watts monitoring entirely
    "mining_interval_seconds": 30,  # how often the mining watchdog re-checks health
    "no_stats_checks": 10,  # a block that was reporting and has no stats for this many checks in a row counts as a fail, 0 = off
    "miner_resume_delay_seconds": 30,  # wait after a miner service ( re )start before checking it
    "log_watcher_enabled": False,
    "log_watcher_interval_seconds": 10,  # how often the log watcher re-scans its log(s)
    "log_watcher_stale_seconds": 300,  # warn when a watched log file was not written to for this long ( 0 = off )
    "log_watcher_slots": [],  # e.g. ["cpu", "gpu", "aux"]
    "log_watcher_terms": [],  # parsed from LOG_WATCHER_TERMS; each entry is a dict (contains/not_contains/severity/actions/custom_script/slot)
    "log_watcher_custom_script": "",  # legacy shared-script fallback (pre-per-term profiles)
    "system_watchdog_enabled": False,
    "system_interval_seconds": 10,  # how often the system monitor re-checks gpu / cpu / internet
    "system_rules": [],  # parsed from SYSTEM_RULES, each entry is a dict ( type / limits / hosts / actions / grace / cooldown / stop_after / custom_script )
}
LOG_WATCHER_SEVERITIES = ("good", "warn", "important", "critical")
LOG_WATCHER_SLOT_LOG_PATHS = {
    "cpu": "/run/rigcontrol/cpu_miner.log",
    "gpu": "/run/rigcontrol/gpu_miner.log",
    "aux": "/run/rigcontrol/aux_miner.log",
}
# Same action keys as the mining watchdog's DEFAULT_ACTIONS - ACTION_CUSTOM_SCRIPT runs
# the term's own custom_script.
LOG_WATCHER_TERM_ACTION_KEYS = (
    "ACTION_RESTART_CPU", "ACTION_RESTART_GPU", "ACTION_RESTART_FAN", "ACTION_RESTART_AUX",
    "ACTION_EMAIL_NOTIFY", "ACTION_SMS_NOTIFY", "ACTION_REBOOT_RIG", "ACTION_CUSTOM_SCRIPT",
)
def _b64_decode_utf8(b64_text):
    try:
        return base64.b64decode(b64_text).decode("utf-8")
    except Exception:
        return ""
_TERM_SCRIPT_RE = re.compile(r'LOG_WATCHER_TERM_SCRIPT_BEGIN (\d+)\n([\s\S]*?)\nLOG_WATCHER_TERM_SCRIPT_END')
def _parse_log_watcher_term_scripts(text):
    """Parses LOG_WATCHER_TERM_SCRIPT_BEGIN <index>/END blocks. Returns {index: script_text}."""
    scripts = {}
    for m in _TERM_SCRIPT_RE.finditer(text):
        try:
            scripts[int(m.group(1))] = m.group(2)
        except ValueError:
            continue
    return scripts
def _parse_log_watcher_terms(raw_value, legacy_script="", term_scripts=None):
    """Parses LOG_WATCHER_TERMS - ';'-separated rows. Current format (8 fields) is
    '<contains-csv>|<not-contains-csv>|<severity>|<actions-csv>|<slot>|<grace-checks>|<cooldown-seconds>|<stop-after-fails>' plus an optional 9th field <scope> ( both, regular, container or container=name~image, empty = both ) and a 10th <enabled> ( 1 or 0, empty = 1 ).
    Older saved rows may have exactly 7 fields (pre-stop-after-fails, defaults to 0/disabled),
    exactly 6 (oldest format, with an inline base64 script in slot 5 instead of grace/cooldown),
    or 5-and-under (pre-grace/cooldown, no embedded script) - those are read with
    grace_checks=1/cooldown_seconds=0/stop_after_fails=0, i.e. today's "act every time it
    matches, never self-stop" behavior, so existing configs keep working unchanged until edited
    and re-saved. Each term's script comes from term_scripts (keyed by row position), falling
    back to the old inline base64 field, then legacy_script (oldest shared-script format)."""
    term_scripts = term_scripts or {}
    terms = []
    for idx, row in enumerate(raw_value.split(";")):
        row = row.strip()
        if not row:
            continue
        raw_parts = row.split("|")
        legacy_script_b64 = ""
        grace_raw, cooldown_raw, stop_after_raw = "", "", ""
        scope_raw = raw_parts[8] if len(raw_parts) >= 9 else ""
        enabled_raw = raw_parts[9].strip() if len(raw_parts) >= 10 else ""
        if len(raw_parts) >= 8:
            contains_raw, not_contains_raw, severity, actions_raw, slot_raw, grace_raw, cooldown_raw, stop_after_raw = raw_parts[:8]
        elif len(raw_parts) == 7:
            contains_raw, not_contains_raw, severity, actions_raw, slot_raw, grace_raw, cooldown_raw = raw_parts[:7]
        elif len(raw_parts) == 6:
            contains_raw, not_contains_raw, severity, actions_raw, legacy_script_b64, slot_raw = raw_parts[:6]
        else:
            parts = list(raw_parts)
            while len(parts) < 5:
                parts.append("")
            contains_raw, not_contains_raw, severity, actions_raw, slot_raw = parts[:5]
        contains = [_normalize_ws(c) for c in contains_raw.split(",") if c.strip()]
        not_contains = [_normalize_ws(c) for c in not_contains_raw.split(",") if c.strip()]
        if not contains:
            continue
        severity = severity.strip().lower()
        if severity not in LOG_WATCHER_SEVERITIES:
            severity = "warn"
        action_keys = {a.strip().upper() for a in actions_raw.split(",") if a.strip()}
        actions = {key: (key in action_keys) for key in LOG_WATCHER_TERM_ACTION_KEYS}
        if idx in term_scripts:
            custom_script = term_scripts[idx]
        elif legacy_script_b64.strip():
            custom_script = _b64_decode_utf8(legacy_script_b64)
        else:
            custom_script = legacy_script
        slot = slot_raw.strip().lower()
        if slot not in LOG_WATCHER_SLOT_LOG_PATHS:
            slot = "all"
        try:
            grace_checks = max(1, int(grace_raw))
        except (TypeError, ValueError):
            grace_checks = 1
        try:
            cooldown_seconds = max(0, int(cooldown_raw))
        except (TypeError, ValueError):
            cooldown_seconds = 0
        try:
            stop_after_fails = max(0, int(stop_after_raw))
        except (TypeError, ValueError):
            stop_after_fails = 0
        terms.append({
            "contains": contains,
            "not_contains": not_contains,
            "severity": severity,
            "actions": actions,
            "custom_script": custom_script,
            "slot": slot,
            "grace_checks": grace_checks,
            "cooldown_seconds": cooldown_seconds,
            "stop_after_fails": stop_after_fails,
            "enabled": enabled_raw != "0",
            "scope": parse_scope(scope_raw, "both")[0],
            "container": parse_scope(scope_raw, "both")[1],
        })
    return terms
def _log_watcher_term_matches(line_lower, term):
    for c in term["contains"]:
        if c.lower() not in line_lower:
            return False
    for nc in term["not_contains"]:
        if nc.lower() in line_lower:
            return False
    return True
_BLOCK_HEADER_RE = re.compile(r'^\[(.+?)\]\s*$', re.MULTILINE)
_KV_RE = re.compile(r'^([A-Z_]+)\s+"([^"]*)"\s*$', re.MULTILINE)
_SCRIPT_RE = re.compile(r'CUSTOM_SCRIPT_BEGIN\n([\s\S]*?)\nCUSTOM_SCRIPT_END')
def _parse_block(body):
    kv = {m.group(1): m.group(2) for m in _KV_RE.finditer(body)}
    script_match = _SCRIPT_RE.search(body)
    custom_script = script_match.group(1) if script_match else ""
    def num(key, default, cast=float):
        try:
            return cast(kv[key])
        except (KeyError, ValueError, TypeError):
            return default
    actions = dict(DEFAULT_ACTIONS)
    for key in DEFAULT_ACTIONS:
        if key in kv:
            actions[key] = kv[key] == "1"
    return {
        "min_hashrate_hs": num("MIN_HASHRATE_HS", DEFAULT_ALGO_SETTINGS["min_hashrate_hs"]),
        "min_watts_total": num("MIN_WATTS_TOTAL", DEFAULT_ALGO_SETTINGS["min_watts_total"]),
        "max_watts_total": num("MAX_WATTS_TOTAL", DEFAULT_ALGO_SETTINGS["max_watts_total"]),
        "grace_checks": max(1, int(num("GRACE_CHECKS", DEFAULT_ALGO_SETTINGS["grace_checks"], int))),
        "cooldown_seconds": max(0, int(num("COOLDOWN_SECONDS", DEFAULT_ALGO_SETTINGS["cooldown_seconds"], int))),
        "stop_after_fails": max(0, int(num("STOP_AFTER_FAILS", DEFAULT_ALGO_SETTINGS["stop_after_fails"], int))),
        "severity": kv.get("SEVERITY", "warn").strip().lower() if kv.get("SEVERITY", "warn").strip().lower() in LOG_WATCHER_SEVERITIES else "warn",
        "check_interval_seconds": max(5, int(num("CHECK_INTERVAL_SECONDS", DEFAULT_ALGO_SETTINGS["check_interval_seconds"], int))),
        "scope_raw": kv.get("SCOPE", ""),
        "enabled": kv.get("ENABLED", "1").strip() != "0",
        "actions": actions,
        "custom_script": custom_script,
    }
def load_watchdog_conf(path):
    try:
        with open(path, "r") as f:
            text = f.read()
    except Exception as e:
        log(f"[conf] Error reading {path}: {e}")
        text = ""
    thresholds = {}
    matches = list(_BLOCK_HEADER_RE.finditer(text))
    for i, m in enumerate(matches):
        algo = m.group(1).strip()
        if not algo:
            continue
        body_start = m.end()
        body_end = matches[i + 1].start() if i + 1 < len(matches) else len(text)
        block = _parse_block(text[body_start:body_end])
        block["scope"], block["container"] = parse_scope(block.pop("scope_raw", ""), "regular")
        head_kw = split_conf_key(algo)[1]
        if head_kw:
            block["scope"], block["container"] = "container", head_kw
        thresholds[algo.lower()] = block
    return thresholds
def settings_for(conf, algo_name):
    key = (algo_name or "").strip().lower()
    return conf.get(key) or conf.get("default")
def load_global_watchdog_settings(path):
    global MOCK_TRIGGERS
    settings = dict(DEFAULT_GLOBAL_SETTINGS)
    try:
        with open(path, "r") as f:
            text = f.read()
    except Exception as e:
        log(f"[conf] Error reading {path} for global settings: {e}")
        return settings
    m = re.search(r'^MOCK_TRIGGERS\s+"(\d)"\s*$', text, re.MULTILINE)
    settings["mock_triggers"] = bool(m and m.group(1) == "1")
    if settings["mock_triggers"] != MOCK_TRIGGERS:
        log("[MOCK] Mock Triggers is " + ("ON - actions are only logged, nothing is restarted, stopped, run or sent" if settings["mock_triggers"] else "off - actions are real again"))
    MOCK_TRIGGERS = settings["mock_triggers"]
    m = re.search(r'^MINING_WATCHDOG_ENABLED\s+"(\d)"\s*$', text, re.MULTILINE)
    if m:
        settings["mining_watchdog_enabled"] = m.group(1) == "1"
    m = re.search(r'^MINING_INTERVAL_SECONDS\s+"(\d+)"\s*$', text, re.MULTILINE)
    if m:
        try:
            settings["mining_interval_seconds"] = max(5, int(m.group(1)))
        except ValueError:
            pass
    m = re.search(r'^NO_STATS_CHECKS\s+"(\d+)"\s*$', text, re.MULTILINE)
    if m:
        settings["no_stats_checks"] = int(m.group(1))
    m = re.search(r'^MINER_RESUME_DELAY_SECONDS\s+"(\d+)"\s*$', text, re.MULTILINE)
    if m:
        settings["miner_resume_delay_seconds"] = int(m.group(1))
    m = re.search(r'^LOG_WATCHER_ENABLED\s+"(\d)"\s*$', text, re.MULTILINE)
    if m:
        settings["log_watcher_enabled"] = m.group(1) == "1"
    m = re.search(r'^LOG_WATCHER_INTERVAL_SECONDS\s+"(\d+)"\s*$', text, re.MULTILINE)
    if m:
        try:
            settings["log_watcher_interval_seconds"] = max(5, int(m.group(1)))
        except ValueError:
            pass
    m = re.search(r'^LOG_WATCHER_STALE_SECONDS\s+"(\d+)"\s*$', text, re.MULTILINE)
    if m:
        settings["log_watcher_stale_seconds"] = int(m.group(1))
    m = re.search(r'^LOG_WATCHER_SLOTS\s+"([^"]*)"\s*$', text, re.MULTILINE)
    if m:
        settings["log_watcher_slots"] = [
            s.strip() for s in m.group(1).split(",") if s.strip() in LOG_WATCHER_SLOT_LOG_PATHS
        ]
    m = re.search(r'LOG_WATCHER_SCRIPT_BEGIN\n([\s\S]*?)\nLOG_WATCHER_SCRIPT_END', text)
    legacy_script = m.group(1) if m else ""
    if m:
        settings["log_watcher_custom_script"] = legacy_script
    term_scripts = _parse_log_watcher_term_scripts(text)
    m = re.search(r'^LOG_WATCHER_TERMS\s+"([^"]*)"\s*$', text, re.MULTILINE)
    if m:
        settings["log_watcher_terms"] = _parse_log_watcher_terms(
            m.group(1), legacy_script=legacy_script, term_scripts=term_scripts
        )
    m = re.search(r'^SYSTEM_WATCHDOG_ENABLED\s+"(\d)"\s*$', text, re.MULTILINE)
    if m:
        settings["system_watchdog_enabled"] = m.group(1) == "1"
    m = re.search(r'^SYSTEM_INTERVAL_SECONDS\s+"(\d+)"\s*$', text, re.MULTILINE)
    if m:
        try:
            settings["system_interval_seconds"] = max(5, int(m.group(1)))
        except ValueError:
            pass
    m = re.search(r'^SYSTEM_RULES\s+"([^"]*)"\s*$', text, re.MULTILINE)
    if m:
        settings["system_rules"] = _parse_system_rules(m.group(1), _parse_system_rule_scripts(text))
    return settings
def stop_watchdog_service():
    if MOCK_TRIGGERS:
        log("[MOCK] would stop rigcontrol_watchdog.service ( stop after fails reached ) - not stopping it")
        return
    try:
        subprocess.run(
            ["sudo", "systemctl", "stop", "rigcontrol_watchdog.service"],
            capture_output=True, timeout=10,
        )
    except Exception as e:
        log(f"[GLOBAL] Error stopping rigcontrol_watchdog.service: {e}")
AGENT_CONF_PATH = "/etc/rigcontrol/rigcontrol-agent.conf"
def _load_kv_conf(path):
    cfg = {}
    if not os.path.isfile(path):
        return cfg
    try:
        with open(path, "r") as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                if "=" in line:
                    k, v = line.split("=", 1)
                    v = v.strip()
                    if len(v) >= 2 and v[0] == v[-1] and v[0] in ('"', "'"):
                        v = v[1:-1]
                    cfg[k.strip().upper()] = v
    except Exception as e:
        log(f"[conf] Error reading {path}: {e}")
    return cfg
def load_mqtt_login():
    cfg = _load_kv_conf(AGENT_CONF_PATH)
    if not cfg:
        return None
    if "AWS_MQTT_HOST" in cfg:
        return None
    host = cfg.get("BROKER_HOST")
    if not host:
        return None
    try:
        port = int(cfg.get("BROKER_PORT", 8883))
    except (TypeError, ValueError):
        port = 8883
    return host, port, cfg.get("BROKER_USER"), cfg.get("BROKER_PASS")
def _mqtt_tls_conf():
    cfg = _load_kv_conf(AGENT_CONF_PATH)
    on = cfg.get("MQTT_TLS", "1").strip().lower() in ("1", "true", "yes", "on")
    if not on:
        return None
    return {
        "ca": cfg.get("MQTT_CA_FILE", "").strip() or None,
        "cert": cfg.get("MQTT_CLIENT_CERT", "").strip() or None,
        "key": cfg.get("MQTT_CLIENT_KEY", "").strip() or None,
        "insecure": cfg.get("MQTT_TLS_INSECURE", "0").strip().lower() in ("1", "true", "yes", "on"),
    }
def load_agent_service_names():
    cfg = _load_kv_conf(AGENT_CONF_PATH)
    return {
        "cpu_service": cfg.get("CPU_SERVICE_NAME", "").strip() or CPU_SERVICE_DEFAULT,
        "gpu_service": cfg.get("GPU_SERVICE_NAME", "").strip() or GPU_SERVICE_DEFAULT,
        "aux_service": cfg.get("AUX_SERVICE_NAME", "").strip() or AUX_SERVICE_DEFAULT,
    }
def publish_alert(rig, algo, reasons, actions, source="mining_watchdog"):
    if MOCK_TRIGGERS:
        reasons = "[MOCK - nothing was done] " + str(reasons)
    payload_text = json.dumps({
        "rig": rig,
        "algo": algo,
        "reasons": reasons,
        "actions": actions,
        "source": source,
        "timestamp": datetime.now(timezone.utc).isoformat().replace("+00:00", "Z"),
    })
    _publish_once(WATCHDOG_ALERT_TOPIC, payload_text, 1, True)
def _publish_once(topic, payload_text, qos, warn):
    login = load_mqtt_login()
    if not login:
        if warn:
            log("[mqtt] No local broker configured in rigcontrol-agent.conf (or AWS IoT mode) - "
                "skipping watchdog_alert publish; ACTION_EMAIL_NOTIFY/ACTION_SMS_NOTIFY (if set) will not be delivered")
        return
    host, port, user, password = login
    try:
        import paho.mqtt.client as mqtt
    except ImportError:
        if warn:
            log("[mqtt] paho-mqtt not installed - skipping alert publish (pip3 install paho-mqtt). "
                "ACTION_EMAIL_NOTIFY/ACTION_SMS_NOTIFY (if set) will not be delivered without it")
        return
    try:
        client = mqtt.Client(callback_api_version=mqtt.CallbackAPIVersion.VERSION2)
        if user:
            client.username_pw_set(user, password)
        tls = _mqtt_tls_conf()
        if tls:
            import ssl
            client.tls_set(ca_certs=tls["ca"], certfile=tls["cert"], keyfile=tls["key"],
                           cert_reqs=ssl.CERT_NONE if tls["insecure"] else ssl.CERT_REQUIRED)
            if tls["insecure"]:
                client.tls_insecure_set(True)
        client.connect(host, port, keepalive=10)
        client.loop_start()
        client.publish(topic, payload_text, qos=qos)
        time.sleep(0.5)
        client.loop_stop()
        client.disconnect()
    except Exception as e:
        if warn:
            log(f"[mqtt] Error publishing alert: {e}")
def send_fail_line(text):
    """Sends a failing-check line to the dashboard's Action output ( own thread, never held up by the broker )"""
    payload = json.dumps({"rig": RIG_NAME, "text": text[:400]})
    threading.Thread(target=_publish_once, args=(WATCHDOG_LOG_TOPIC, payload, 0, False), daemon=True).start()
_log_watcher_offsets = {}
# Per-term action-taken counts, keyed by the term's position in LOG_WATCHER_TERMS. In-memory
# only (by design - resets to 0 on every watchdog service restart, not persisted across them);
# mirrored out to LOG_WATCHER_COUNTS_PATH so the dashboard's Configs "Reload from Worker" flow
# can read it back like any other file. Keying by index means reordering/adding/removing terms
# while the service is running can misattribute a count to the wrong row until the next restart
# - acceptable since these are just informational, not something actions are gated on.
_log_watcher_term_state = {}
LOG_WATCHER_COUNTS_PATH = "/run/rigcontrol/log_watcher_term_counts.json"
def _write_log_watcher_counts():
    counts = {str(idx): st["count"] for idx, st in _log_watcher_term_state.items()}
    try:
        os.makedirs(os.path.dirname(LOG_WATCHER_COUNTS_PATH), exist_ok=True)
        fd, tmp_path = tempfile.mkstemp(dir=os.path.dirname(LOG_WATCHER_COUNTS_PATH))
        with os.fdopen(fd, "w") as f:
            json.dump(counts, f)
        os.replace(tmp_path, LOG_WATCHER_COUNTS_PATH)
    except Exception as e:
        log(f"[log-watcher] Error writing term counts to {LOG_WATCHER_COUNTS_PATH}: {e}")
def trigger_log_watcher_term_actions(label, actions, line, restarted_this_cycle, agent_service_names,
                                      custom_script_text=""):
    """Fires a term's restart/notify/reboot/script actions; always publishes to the Status Log."""
    cpu_service = agent_service_names.get("cpu_service", CPU_SERVICE_DEFAULT)
    gpu_service = agent_service_names.get("gpu_service", GPU_SERVICE_DEFAULT)
    aux_service = agent_service_names.get("aux_service", AUX_SERVICE_DEFAULT)
    if actions.get("ACTION_RESTART_CPU") and cpu_service not in restarted_this_cycle:
        restart_service(cpu_service)
        restarted_this_cycle.add(cpu_service)
    if actions.get("ACTION_RESTART_GPU") and gpu_service not in restarted_this_cycle:
        restart_service(gpu_service)
        restarted_this_cycle.add(gpu_service)
    if actions.get("ACTION_RESTART_AUX") and aux_service not in restarted_this_cycle:
        restart_service(aux_service)
        restarted_this_cycle.add(aux_service)
    if actions.get("ACTION_RESTART_FAN") and FAN_SERVICE not in restarted_this_cycle:
        restart_service(FAN_SERVICE)
        restarted_this_cycle.add(FAN_SERVICE)
    if actions.get("ACTION_CUSTOM_SCRIPT"):
        run_custom_script(label, custom_script_text)
    publish_alert(RIG_NAME, label, line, [k for k, v in actions.items() if v], source="log_watcher")
    if actions.get("ACTION_REBOOT_RIG"):
        reboot_rig()
_stale_log_warned = {}
def check_stale_logs(slots, stale_seconds, agent_service_names):
    """Warns once ( log line + Action output line, no actions ) when a watched log has not been written to for
    stale_seconds while the slot's miner service is active, and again after it was written to in between"""
    if stale_seconds <= 0:
        _stale_log_warned.clear()
        return
    for slot in slots:
        path = LOG_WATCHER_SLOT_LOG_PATHS.get(slot)
        if not path or not os.path.isfile(path):
            continue
        try:
            age = time.time() - os.path.getmtime(path)
        except OSError:
            continue
        warned = _stale_log_warned.get(path, False)
        if age > stale_seconds and service_is_active(agent_service_names.get(f"{slot}_service", "")):
            if not warned:
                _stale_log_warned[path] = True
                log(f"[log-watcher] {slot}: {path} not written to for {int(age)}s ( limit {stale_seconds}s ) - warning only")
                send_fail_line(f"[watchdog] {slot} log not written to for {int(age)}s ( limit {stale_seconds}s )")
        elif warned and age <= stale_seconds:
            _stale_log_warned[path] = False
            log(f"[log-watcher] {slot}: {path} is being written to again")
        elif warned:
            _stale_log_warned[path] = False
def run_log_watcher_cycle(global_settings):
    """Tails each configured slot log; each term (its own contains/not-contains, slot filter,
    grace/cooldown, and script) fires its own actions and publishes to the Status Log once it's
    matched grace_checks consecutive cycles in a row and cooldown_seconds has elapsed since it
    last acted - same grace/cooldown shape as the mining watchdog's per-algo checks, just keyed
    by term position instead of algo name. A term with grace_checks=1/cooldown_seconds=0 (the
    default for rows saved before this existed) still acts on every single match, unchanged.
    Returns None if a term's own stop_after_fails limit was hit and the watchdog service was
    stopped (mirroring run_one_cycle()'s return-None-to-stop convention); otherwise returns
    normally (return value not otherwise meaningful to the caller)."""
    if not global_settings.get("log_watcher_enabled"):
        return True
    slots = global_settings.get("log_watcher_slots") or []
    terms = global_settings.get("log_watcher_terms") or []
    if not slots:
        return True
    agent_service_names = load_agent_service_names()
    check_stale_logs(slots, global_settings.get("log_watcher_stale_seconds", 300), agent_service_names)
    if not terms:
        return True
    restarted_this_cycle = set()
    # First pass: just figure out which terms matched *something* this cycle (and remember one
    # matching line/slot per term for the log message) - actual grace/cooldown gating and action
    # firing happens in the second pass below, once per term regardless of how many lines/slots
    # matched it this cycle.
    matched_this_cycle = {}
    container_names = scope_container_names(t.get("scope", "both") for t in terms)
    active_terms = {i for i, t in enumerate(terms) if t.get("enabled", True) and scope_active(t.get("scope", "both"), t.get("container", ""), container_names)}
    for slot in slots:
        path = LOG_WATCHER_SLOT_LOG_PATHS.get(slot)
        if not path or not os.path.isfile(path):
            continue
        if path not in _log_watcher_offsets:
            # First time watching this log - start from current end, skip backfill.
            try:
                start_offset = os.path.getsize(path)
            except OSError:
                start_offset = 0
            _log_watcher_offsets[path] = {"offset": start_offset}
        state = _log_watcher_offsets[path]
        new_text = telemetry._read_new_log_bytes(path, state)
        if not new_text:
            continue
        for line in new_text.splitlines():
            line = strip_ansi(line).strip()
            if not line:
                continue
            line_lower = line.lower()
            for idx, term in enumerate(terms):
                if idx not in active_terms:
                    continue
                term_slot = term.get("slot", "all")
                if term_slot != "all" and term_slot != slot:
                    continue
                if _log_watcher_term_matches(line_lower, term):
                    matched_this_cycle[idx] = (line, slot)
                    break
    if not matched_this_cycle and not _log_watcher_term_state:
        return True
    now = time.time()
    counts_changed = False
    for idx, term in enumerate(terms):
        st = _log_watcher_term_state.setdefault(idx, {"consecutive": 0, "last_action_ts": 0.0, "count": 0})
        if idx not in matched_this_cycle:
            st["consecutive"] = 0
            continue
        st["consecutive"] += 1
        grace_checks = term.get("grace_checks", 1)
        if st["consecutive"] < grace_checks:
            continue
        cooldown_seconds = term.get("cooldown_seconds", 0)
        since_last = now - st["last_action_ts"] if st["last_action_ts"] else cooldown_seconds + 1
        if since_last < cooldown_seconds:
            continue
        line, slot = matched_this_cycle[idx]
        label_text = ", ".join(term["contains"])
        severity_label = term["severity"].upper()
        log(f"[log-watcher] {slot}: [{severity_label}] matched \"{label_text}\" "
            f"({st['consecutive']}/{grace_checks} checks) - {line}")
        trigger_log_watcher_term_actions(
            f"[{severity_label}] {label_text} ({slot})", term["actions"], line,
            restarted_this_cycle, agent_service_names, term.get("custom_script", ""),
        )
        st["last_action_ts"] = now
        st["consecutive"] = 0
        st["count"] += 1
        counts_changed = True
        stop_after = term.get("stop_after_fails", 0)
        if stop_after > 0 and st["count"] >= stop_after:
            log(f"[log-watcher] '{label_text}' ({slot}) term: {st['count']} action(s)/notification(s) "
                f"fired for this term - reached its configured limit of {stop_after}. Stopping the "
                f"watchdog service itself rather than continuing to act on what looks like a "
                f"persistently unhealthy rig - a human needs to look at this and restart the "
                f"service manually once resolved.")
            _write_log_watcher_counts()
            stop_watchdog_service()
            return None
    if counts_changed:
        _write_log_watcher_counts()
    return True
SYSTEM_RULE_TYPES = ("gpu_crash", "gpu_temp", "cpu_temp", "internet")
SYSTEM_ACTION_KEYS = LOG_WATCHER_TERM_ACTION_KEYS + ("ACTION_STOP_MINING", "ACTION_SHUTDOWN")
SYSTEM_COUNTS_PATH = "/run/rigcontrol/system_watchdog_counts.json"
SYSTEM_DEFAULT_HOSTS = "1.1.1.1:53,8.8.8.8:53"
_SYSTEM_SCRIPT_RE = re.compile(r'SYSTEM_RULE_SCRIPT_BEGIN (\d+)\n([\s\S]*?)\nSYSTEM_RULE_SCRIPT_END')
_system_rule_state = {}
_system_gpu_max_count = [0]
def _parse_system_rule_scripts(text):
    scripts = {}
    for m in _SYSTEM_SCRIPT_RE.finditer(text):
        try:
            scripts[int(m.group(1))] = m.group(2)
        except ValueError:
            continue
    return scripts
def _parse_system_rules(raw_value, scripts=None):
    """SYSTEM_RULES - ';'-separated rows of
    '<type>|<temp-limit-C>|<power-limit-W>|<hosts-csv>|<actions-csv>|<grace-checks>|<cooldown-seconds>|<stop-after-fails>|<severity>|<scope>|<enabled>' ( enabled: 1 or 0, empty = 1; scope: both, regular, container or container=keyword, empty = both ).
    type is gpu_crash, gpu_temp, cpu_temp or internet, a limit of 0 is off, hosts only matter for internet.
    Each rule's custom script comes from SYSTEM_RULE_SCRIPT_BEGIN <index> / END blocks ( the index is the row position )."""
    scripts = scripts or {}
    rules = []
    for idx, row in enumerate(raw_value.split(";")):
        row = row.strip()
        if not row:
            continue
        parts = [p.strip() for p in row.split("|")]
        while len(parts) < 11:
            parts.append("")
        rtype, temp_raw, power_raw, hosts_raw, actions_raw, grace_raw, cooldown_raw, stop_raw, sev_raw, scope_raw, enabled_raw = parts[:11]
        scope, scope_kw = parse_scope(scope_raw, "both")
        rtype = rtype.lower()
        if rtype not in SYSTEM_RULE_TYPES:
            continue
        def num(v, default, cast=float, low=0):
            try:
                return max(low, cast(v))
            except (TypeError, ValueError):
                return default
        action_keys = {a.strip().upper() for a in actions_raw.split(",") if a.strip()}
        rules.append({
            "type": rtype,
            "temp_limit": num(temp_raw, 0.0),
            "power_limit": num(power_raw, 0.0),
            "hosts": [h.strip() for h in (hosts_raw or SYSTEM_DEFAULT_HOSTS).split(",") if h.strip()],
            "actions": {key: (key in action_keys) for key in SYSTEM_ACTION_KEYS},
            "grace_checks": num(grace_raw, 1, int, 1),
            "cooldown_seconds": num(cooldown_raw, 0, int, 0),
            "stop_after_fails": num(stop_raw, 0, int, 0),
            "severity": sev_raw.lower() if sev_raw.lower() in LOG_WATCHER_SEVERITIES else "warn",
            "scope": scope,
            "container": scope_kw,
            "enabled": enabled_raw != "0",
            "custom_script": scripts.get(idx, ""),
        })
    return rules
def _run_cmd(cmd, timeout=15):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return r.returncode, r.stdout or "", r.stderr or ""
    except FileNotFoundError:
        return None, "", "not found"
    except Exception as e:
        return -1, "", str(e)
def system_check_gpu_crash():
    rc, out, err = _run_cmd(["nvidia-smi", "--query-gpu=index,temperature.gpu", "--format=csv,noheader,nounits"])
    if rc is None:
        return False, ""
    text = (out + "\n" + err).lower()
    if rc != 0:
        first = (err or out).strip().splitlines()[:1]
        return True, "nvidia-smi failed" + (f" ( {first[0][:120]} )" if first else "")
    for bad in ("unable to determine the device handle", "fallen off the bus", "gpu is lost", "err!"):
        if bad in text:
            return True, f"nvidia-smi reports '{bad}'"
    count = len([ln for ln in out.splitlines() if ln.strip()])
    if count < _system_gpu_max_count[0]:
        return True, f"{count} of {_system_gpu_max_count[0]} GPUs found"
    _system_gpu_max_count[0] = max(_system_gpu_max_count[0], count)
    return False, ""
def system_check_gpu_limits(temp_limit, power_limit):
    rc, out, err = _run_cmd(["nvidia-smi", "--query-gpu=index,temperature.gpu,power.draw", "--format=csv,noheader,nounits"])
    if rc != 0:
        return False, ""
    problems = []
    for line in out.splitlines():
        cols = [c.strip() for c in line.split(",")]
        if len(cols) < 3:
            continue
        try:
            idx = cols[0]
            if temp_limit > 0 and float(cols[1]) > temp_limit:
                problems.append(f"GPU {idx} {cols[1]}C over {temp_limit:g}C")
            if power_limit > 0 and float(cols[2]) > power_limit:
                problems.append(f"GPU {idx} {cols[2]}W over {power_limit:g}W")
        except ValueError:
            continue
    return bool(problems), ", ".join(problems)
def cpu_temperature(hwmon_root="/sys/class/hwmon", thermal_root="/sys/class/thermal"):
    """CPU package temperature in C ( the hottest of the cpu sensors ), None when there is no sensor"""
    best = None
    try:
        for d in sorted(os.listdir(hwmon_root)):
            base = os.path.join(hwmon_root, d)
            try:
                with open(os.path.join(base, "name")) as f:
                    name = f.read().strip()
            except OSError:
                continue
            if name not in ("k10temp", "coretemp", "zenpower", "cpu_thermal", "cpu-thermal"):
                continue
            for fn in os.listdir(base):
                if fn.startswith("temp") and fn.endswith("_input"):
                    try:
                        with open(os.path.join(base, fn)) as f:
                            val = int(f.read().strip()) / 1000.0
                    except (OSError, ValueError):
                        continue
                    best = val if best is None else max(best, val)
    except OSError:
        pass
    if best is None:
        try:
            for d in sorted(os.listdir(thermal_root)):
                try:
                    with open(os.path.join(thermal_root, d, "type")) as f:
                        ztype = f.read().strip()
                    if ztype not in ("x86_pkg_temp", "cpu-thermal", "cpu_thermal"):
                        continue
                    with open(os.path.join(thermal_root, d, "temp")) as f:
                        val = int(f.read().strip()) / 1000.0
                    best = val if best is None else max(best, val)
                except (OSError, ValueError):
                    continue
        except OSError:
            pass
    return best
def system_check_cpu_temp(temp_limit):
    if temp_limit <= 0:
        return False, ""
    t = cpu_temperature()
    if t is not None and t > temp_limit:
        return True, f"CPU {t:.0f}C over {temp_limit:g}C"
    return False, ""
def _host_reachable(host):
    port = 53
    if ":" in host:
        host, _, p = host.rpartition(":")
        try:
            port = int(p)
        except ValueError:
            return False
    try:
        with socket.create_connection((host, port), timeout=3):
            return True
    except OSError:
        return False
def system_check_internet(hosts):
    if not hosts:
        return False, ""
    for h in hosts:
        if _host_reachable(h):
            return False, ""
    return True, "no answer from " + ", ".join(hosts)
def system_evaluate(rule):
    t = rule["type"]
    if t == "gpu_crash":
        return system_check_gpu_crash()
    if t == "gpu_temp":
        return system_check_gpu_limits(rule["temp_limit"], rule["power_limit"])
    if t == "cpu_temp":
        return system_check_cpu_temp(rule["temp_limit"])
    if t == "internet":
        return system_check_internet(rule["hosts"])
    return False, ""
def _write_system_counts():
    counts = {str(idx): st["count"] for idx, st in _system_rule_state.items()}
    try:
        os.makedirs(os.path.dirname(SYSTEM_COUNTS_PATH), exist_ok=True)
        fd, tmp_path = tempfile.mkstemp(dir=os.path.dirname(SYSTEM_COUNTS_PATH))
        with os.fdopen(fd, "w") as f:
            json.dump(counts, f)
        os.replace(tmp_path, SYSTEM_COUNTS_PATH)
    except Exception as e:
        log(f"[system] Error writing rule counts to {SYSTEM_COUNTS_PATH}: {e}")
def trigger_system_rule_actions(label, actions, detail, restarted_this_cycle, agent_service_names, custom_script_text=""):
    """Fires a system rule's actions ( the log watcher ones plus stop mining / shutdown ), always publishes to the Status Log"""
    trigger_log_watcher_term_actions_no_alert(label, actions, restarted_this_cycle, agent_service_names, custom_script_text)
    if actions.get("ACTION_STOP_MINING"):
        for key, default in (("cpu_service", CPU_SERVICE_DEFAULT), ("gpu_service", GPU_SERVICE_DEFAULT), ("aux_service", AUX_SERVICE_DEFAULT)):
            svc = agent_service_names.get(key, default)
            if MOCK_TRIGGERS:
                log(f"[MOCK] would stop {svc} ( ACTION_STOP_MINING ) - not stopping it")
                continue
            log(f"[system] ACTION_STOP_MINING - stopping {svc}")
            _run_cmd(["systemctl", "stop", svc], timeout=30)
    publish_alert(RIG_NAME, label, detail, [k for k, v in actions.items() if v], source="system_watchdog")
    if actions.get("ACTION_REBOOT_RIG"):
        reboot_rig()
    elif actions.get("ACTION_SHUTDOWN"):
        if MOCK_TRIGGERS:
            log("[MOCK] would power the rig off ( ACTION_SHUTDOWN ) - not shutting down")
            return
        log("[system] ACTION_SHUTDOWN - powering off now ...")
        _run_cmd(["systemctl", "poweroff"], timeout=10)
def trigger_log_watcher_term_actions_no_alert(label, actions, restarted_this_cycle, agent_service_names, custom_script_text=""):
    cpu_service = agent_service_names.get("cpu_service", CPU_SERVICE_DEFAULT)
    gpu_service = agent_service_names.get("gpu_service", GPU_SERVICE_DEFAULT)
    aux_service = agent_service_names.get("aux_service", AUX_SERVICE_DEFAULT)
    for flag, svc in (("ACTION_RESTART_CPU", cpu_service), ("ACTION_RESTART_GPU", gpu_service),
                      ("ACTION_RESTART_AUX", aux_service), ("ACTION_RESTART_FAN", FAN_SERVICE)):
        if actions.get(flag) and svc not in restarted_this_cycle:
            restart_service(svc)
            restarted_this_cycle.add(svc)
    if actions.get("ACTION_CUSTOM_SCRIPT"):
        run_custom_script(label, custom_script_text)
def run_system_cycle(global_settings):
    """One system monitor pass: each rule is checked, must fail grace_checks cycles in a row, and acts at most once per
    cooldown_seconds. Returns None when a rule's stop_after_fails limit stopped the watchdog service, otherwise True."""
    if not global_settings.get("system_watchdog_enabled"):
        return True
    rules = global_settings.get("system_rules") or []
    if not rules:
        return True
    agent_service_names = load_agent_service_names()
    restarted_this_cycle = set()
    now = time.time()
    counts_changed = False
    container_names = scope_container_names(r.get("scope", "both") for r in rules)
    for idx, rule in enumerate(rules):
        if not rule.get("enabled", True) or not scope_active(rule.get("scope", "both"), rule.get("container", ""), container_names):
            continue
        st = _system_rule_state.setdefault(idx, {"consecutive": 0, "last_action_ts": 0.0, "count": 0})
        try:
            bad, detail = system_evaluate(rule)
        except Exception as e:
            log(f"[system] Error checking rule {idx} ( {rule['type']} ): {e}")
            bad, detail = False, ""
        if not bad:
            st["consecutive"] = 0
            continue
        st["consecutive"] += 1
        if st["consecutive"] < rule["grace_checks"]:
            continue
        since_last = now - st["last_action_ts"] if st["last_action_ts"] else rule["cooldown_seconds"] + 1
        if since_last < rule["cooldown_seconds"]:
            continue
        label = f"[{rule.get('severity', 'warn').upper()}] system {rule['type']}"
        log(f"[system] {rule['type']}: {detail} ( {st['consecutive']}/{rule['grace_checks']} checks )")
        trigger_system_rule_actions(label, rule["actions"], detail, restarted_this_cycle, agent_service_names, rule.get("custom_script", ""))
        st["last_action_ts"] = now
        st["consecutive"] = 0
        st["count"] += 1
        counts_changed = True
        stop_after = rule["stop_after_fails"]
        if stop_after > 0 and st["count"] >= stop_after:
            log(f"[system] {rule['type']} rule: {st['count']} action(s) fired, reached its limit of {stop_after}. Stopping the watchdog service itself, a human needs to look at this and restart the service once resolved.")
            _write_system_counts()
            stop_watchdog_service()
            return None
    if counts_changed:
        _write_system_counts()
    return True
def algo_combined_hashrate(entry):
    cpu = entry.get("cpu_hashrate_hs")
    gpu = entry.get("gpu_hashrate_hs")
    if cpu is not None or gpu is not None:
        total = 0.0
        for val in (cpu, gpu):
            try:
                total += float(val) if val is not None else 0.0
            except (TypeError, ValueError):
                pass
        return total
    try:
        return float(entry.get("hashrate_hs") or 0)
    except (TypeError, ValueError):
        return 0.0
def collect_snapshot():
    stats = telemetry.collect_full_stats()
    total_gpu_watts = 0.0
    for gpu in stats.get("gpus", []) or []:
        try:
            total_gpu_watts += float(gpu.get("power_watts") or 0)
        except (TypeError, ValueError):
            pass
    pairs = []
    for key, val in stats.items():
        if not key.startswith("miner_") or not isinstance(val, dict):
            continue
        if val.get("status") != "ok":
            continue
        ids = {_norm_miner(key[len("miner_"):]), _norm_miner(val.get("miner"))} - {""}
        for entry in val.get("algorithms", []) or []:
            name = (entry.get("algorithm") or "unknown").strip().lower()
            pairs.append((ids, name, algo_combined_hashrate(entry)))
    return total_gpu_watts, pairs
def _norm_miner(name):
    return re.sub(r"[^a-z0-9]", "", str(name or "").lower())
def split_conf_key(key):
    """A config block header is [algo], [miner:algo], [docker=keyword:algo] or [docker=keyword:miner:algo]:
    returns (normalized miner or "", lower case container name keyword or "", algo)"""
    head, sep, rest = key.partition(":")
    head, rest = head.strip(), rest.strip()
    if not (sep and head and rest):
        return "", "", key
    if head.lower().startswith("docker="):
        kw = head[len("docker="):].strip().lower()
        if not kw:
            return "", "", key
        miner, sep2, algo = rest.partition(":")
        if sep2 and miner.strip() and algo.strip():
            return _norm_miner(miner), kw, algo.strip()
        return "", kw, rest
    return _norm_miner(head), "", rest
def parse_scope(raw, default):
    """Where a row is checked: 'both', 'regular' ( no docker container is running ), 'container' ( any running container ) or
    'container=name~image' ( a running container with the name keyword in its name and the image keyword in its image, either part can be left out ). Returns ( scope, lower case keyword )"""
    v = str(raw or "").strip().lower()
    if v in ("both", "regular", "container"):
        return v, ""
    if v.startswith("container="):
        kw = v[len("container="):].strip()
        return "container", kw
    return default, ""
def container_matches(keyword, name, image):
    """A container qualifies when its name has the name keyword and its image has the image keyword, the keyword is
    'name~image', a blank part or * matches anything"""
    n, _, i = str(keyword or "").partition("~")
    n, i = n.strip().lower(), i.strip().lower()
    n = "" if n == "*" else n
    i = "" if i == "*" else i
    return (not n or n in str(name).lower()) and (not i or i in str(image).lower())
def scope_active(scope, keyword, containers):
    """Both rows are always checked, Container rows while a container with the name and image keywords runs, Regular rows while no container runs.
    containers is a list of ( name, image )"""
    if scope == "both":
        return True
    if scope == "container":
        return any(container_matches(keyword, n, i) for n, i in containers)
    return not containers
def scope_container_names(scopes):
    """Running containers as ( name, image ), only asked for when a row is not set to Both"""
    return docker_containers() if any(sc != "both" for sc in scopes) else []
def docker_containers():
    """( name, image ) of the running docker containers ( empty when there are none or docker is not available )"""
    try:
        result = subprocess.run(["docker", "ps", "--format", "{{.Names}}\t{{.Image}}"], capture_output=True, text=True, timeout=5)
    except Exception:
        return []
    if result.returncode != 0:
        return []
    out = []
    for line in result.stdout.split("\n"):
        if line.strip():
            name, _, image = line.partition("\t")
            out.append((name.strip(), image.strip()))
    return out
def docker_container_names():
    return [n for n, _ in docker_containers()]
def monitored_items(conf, pairs, container_names=()):
    """A running miner + algo uses the most specific active row: [docker=keyword:miner:algo] or [docker=keyword:algo] ( Container rows,
    while their container runs ), then [miner:algo], then the plain [algo] row ( a longer miner name such as wildrig-ng matches the wildrig
    stats ). Rows are active as their scope says ( Both always, Container while a matching container runs, Regular while no container
    runs ). Hashrates of an algo with no row of its own are added up under the plain [algo] key; with a container running and no
    active row for it they are ignored"""
    active = []
    for ckey, settings in conf.items():
        m, kw, a = split_conf_key(ckey)
        if (m or kw) and settings.get("enabled", True) and scope_active(settings.get("scope", "regular"), settings.get("container", ""), container_names):
            active.append((ckey, m, bool(kw or settings.get("scope") == "container"), a.lower()))
    active.sort(key=lambda r: (not r[2], not r[1]))
    items = {}
    for ids, algo, hr in pairs:
        key = None
        for ckey, m, is_container, a in active:
            if a == algo and (not m or any(m == i or m.startswith(i) for i in ids)):
                key = ckey
                break
        if key is None:
            if container_names and not scope_active((conf.get(algo) or {}).get("scope", "regular"), (conf.get(algo) or {}).get("container", ""), container_names):
                continue
            key = algo
        items[key] = items.get(key, 0.0) + hr
    return items
CPU_SERVICE_DEFAULT = "miner-control_cpu.service"
GPU_SERVICE_DEFAULT = "miner-control_gpu.service"
AUX_SERVICE_DEFAULT = "miner-control_aux.service"
FAN_SERVICE = "fan-curve.service"
def service_start_stamp(service_name):
    """When the service last became active ( changes when it is restarted ), '' when unknown"""
    try:
        result = subprocess.run(["systemctl", "show", "-p", "ActiveEnterTimestampMonotonic", service_name],
                                capture_output=True, text=True, timeout=5)
        return result.stdout.strip()
    except Exception:
        return ""
def service_is_active(service_name):
    try:
        result = subprocess.run(
            ["systemctl", "is-active", service_name],
            capture_output=True, text=True, timeout=5
        )
        return result.stdout.strip() == "active"
    except Exception as e:
        log(f"[systemd] Error checking {service_name}: {e}")
        return False
def restart_service(service_name):
    if MOCK_TRIGGERS:
        log(f"[MOCK] would restart {service_name} - not restarting it")
        return
    log(f"[systemd] Restarting {service_name} ...")
    try:
        result = subprocess.run(
            ["systemctl", "restart", service_name],
            capture_output=True, text=True, timeout=30
        )
        if result.returncode == 0:
            log(f"[systemd] {service_name} restarted successfully")
        else:
            log(f"[systemd] Restart of {service_name} exited {result.returncode}: {result.stderr.strip()}")
    except Exception as e:
        log(f"[systemd] Error restarting {service_name}: {e}")
def reboot_rig():
    if MOCK_TRIGGERS:
        log("[MOCK] would reboot the rig - not rebooting")
        return
    log("[system] ACTION_REBOOT_RIG - rebooting now ...")
    try:
        subprocess.run(["systemctl", "reboot"], timeout=10)
    except Exception as e:
        log(f"[system] Error triggering reboot: {e}")
def run_custom_script(algo, script_text):
    if MOCK_TRIGGERS:
        log(f"[MOCK] would run the custom script for '{algo}' ( {len(script_text.strip().splitlines())} lines ) - not running it")
        return
    if not script_text.strip():
        log(f"[custom-script] ACTION_CUSTOM_SCRIPT enabled for '{algo}' but the script body is empty - skipping")
        return
    try:
        with tempfile.NamedTemporaryFile("w", suffix=".sh", delete=False) as f:
            if not script_text.startswith("#!"):
                f.write("#!/bin/bash\n")
            f.write(script_text)
            script_path = f.name
        os.chmod(script_path, 0o700)
        log(f"[custom-script] Running custom script for '{algo}' ({script_path}) ...")
        result = subprocess.run(["/bin/bash", script_path], capture_output=True, text=True, timeout=120)
        if result.stdout.strip():
            log(f"[custom-script] stdout: {result.stdout.strip()}")
        if result.stderr.strip():
            log(f"[custom-script] stderr: {result.stderr.strip()}")
        log(f"[custom-script] Exited {result.returncode}")
    except Exception as e:
        log(f"[custom-script] Error running custom script for '{algo}': {e}")
    finally:
        try:
            os.unlink(script_path)
        except Exception:
            pass
def docker_status():
    try:
        result = subprocess.run(["docker", "ps", "-q"], capture_output=True, text=True, timeout=5)
    except FileNotFoundError:
        return "unavailable"
    except Exception as e:
        log(f"[docker] Error checking Docker: {e}")
        return "unavailable"
    if result.returncode != 0:
        return "unavailable"
    return "containers_running" if result.stdout.strip() else "no_containers"
def format_hashrate(hs):
    value = float(hs or 0)
    for unit in ("H/s", "kH/s", "MH/s", "GH/s", "TH/s", "PH/s"):
        if abs(value) < 1000 or unit == "PH/s":
            return f"{value:.0f} {unit}" if unit == "H/s" else f"{value:.2f} {unit}"
        value /= 1000.0
def _limit_text(value, unit, label="min"):
    if not value or value <= 0:
        return f"{label} off"
    return f"{label} {format_hashrate(value)}" if unit == "H/s" else f"{label} {value:.0f}W"
def evaluate_algo(algo, hashrate, total_gpu_watts, settings):
    reasons = []
    if settings["min_hashrate_hs"] > 0 and hashrate < settings["min_hashrate_hs"]:
        reasons.append(f"hashrate {hashrate:.0f} H/s < min {settings['min_hashrate_hs']:.0f} H/s")
    if settings["min_watts_total"] > 0 and total_gpu_watts < settings["min_watts_total"]:
        reasons.append(f"GPU watts {total_gpu_watts:.1f}W < min {settings['min_watts_total']:.1f}W")
    if settings["max_watts_total"] > 0 and total_gpu_watts > settings["max_watts_total"]:
        reasons.append(f"GPU watts {total_gpu_watts:.1f}W > max {settings['max_watts_total']:.1f}W")
    return reasons
# Per-algorithm action-taken counts, keyed by algo name (stable, unlike the log-watcher terms'
# index keying - algos already have a natural unique key). In-memory only, resets to 0 on every
# watchdog service restart, mirrored out to MINING_ALGO_COUNTS_PATH for the dashboard's
# "Refresh Counts" button to read back - same idea as LOG_WATCHER_COUNTS_PATH above.
_mining_algo_counts = {}
MINING_ALGO_COUNTS_PATH = "/run/rigcontrol/mining_watchdog_algo_counts.json"
def _write_mining_algo_counts():
    try:
        os.makedirs(os.path.dirname(MINING_ALGO_COUNTS_PATH), exist_ok=True)
        fd, tmp_path = tempfile.mkstemp(dir=os.path.dirname(MINING_ALGO_COUNTS_PATH))
        with os.fdopen(fd, "w") as f:
            json.dump(_mining_algo_counts, f)
        os.replace(tmp_path, MINING_ALGO_COUNTS_PATH)
    except Exception as e:
        log(f"[mining] Error writing algo counts to {MINING_ALGO_COUNTS_PATH}: {e}")
def miner_container_allowed(name):
    """MINER_CONTAINER_RESTRICT ( rigcontrol-agent.conf, default on ): only a container named in MINER_CONTAINER_CONTAINS / MINER_CONTAINER_STARTS_WITH counts as a mining container, both lists empty = none. 0 = every container"""
    cfg = _load_kv_conf(AGENT_CONF_PATH)
    if str(cfg.get("MINER_CONTAINER_RESTRICT", "")).strip().lower() in ("0", "false", "no", "off"):
        return True
    words = lambda key: [w.lower() for w in re.split(r"[,\s]+", str(cfg.get(key, ""))) if w]
    contains, starts = words("MINER_CONTAINER_CONTAINS"), words("MINER_CONTAINER_STARTS_WITH")
    n = (name or "").lower()
    return any(w in n for w in contains) or any(n.startswith(w) for w in starts)
def restart_docker_containers(algo, keyword=""):
    """ACTION_RESTART_DOCKER: restarts the running docker container(s) whose name has the keyword of a [docker=keyword:...] row"""
    kw = (keyword or split_conf_key(algo)[1] or "").lower()
    if MOCK_TRIGGERS:
        log(f"[MOCK] would restart the docker container(s) for '{algo}' - not restarting them")
        return []
    if not kw.replace("~", "").replace("*", "").strip():
        log(f"[docker-restart] '{algo}' has no container name or image keyword - nothing to restart")
        return []
    names = [n for n, i in docker_containers() if container_matches(kw, n, i)]
    skipped = [n for n in names if not miner_container_allowed(n)]
    if skipped:
        log(f"[docker-restart] not restarted, not in MINER_CONTAINER_CONTAINS / MINER_CONTAINER_STARTS_WITH ( MINER_CONTAINER_RESTRICT is on ): {', '.join(skipped)}")
        names = [n for n in names if n not in skipped]
    if not names:
        log(f"[docker-restart] no running container matches '{kw}' ( name~image ) - nothing to restart")
        return []
    done = []
    for name in names:
        try:
            log(f"[docker-restart] docker restart {name} ...")
            result = subprocess.run(["docker", "restart", name], capture_output=True, text=True, timeout=180)
            if result.returncode == 0:
                log(f"[docker-restart] {name} restarted")
                done.append(name)
            else:
                log(f"[docker-restart] {name} failed: {(result.stderr or result.stdout).strip()[:200]}")
        except Exception as e:
            log(f"[docker-restart] {name} error: {e}")
    return done
def trigger_actions(algo, settings, reasons, restarted_this_cycle, service_names=None):
    if service_names is None:
        service_names = {}
    cpu_service = service_names.get("cpu_service", CPU_SERVICE_DEFAULT)
    gpu_service = service_names.get("gpu_service", GPU_SERVICE_DEFAULT)
    aux_service = service_names.get("aux_service", AUX_SERVICE_DEFAULT)
    actions = settings["actions"]
    summary = "; ".join(reasons)
    log(f"[ALERT] '{algo}' unhealthy for {settings['grace_checks']} consecutive checks - {summary}")
    if actions["ACTION_RESTART_CPU"] and cpu_service not in restarted_this_cycle:
        restart_service(cpu_service)
        restarted_this_cycle.add(cpu_service)
    if actions["ACTION_RESTART_GPU"] and gpu_service not in restarted_this_cycle:
        restart_service(gpu_service)
        restarted_this_cycle.add(gpu_service)
    if actions["ACTION_RESTART_AUX"] and aux_service not in restarted_this_cycle:
        restart_service(aux_service)
        restarted_this_cycle.add(aux_service)
    if actions["ACTION_RESTART_FAN"] and FAN_SERVICE not in restarted_this_cycle:
        restart_service(FAN_SERVICE)
        restarted_this_cycle.add(FAN_SERVICE)
    if actions["ACTION_RESTART_DOCKER"]:
        restart_docker_containers(algo, settings.get('container', ''))
    if actions["ACTION_CUSTOM_SCRIPT"]:
        run_custom_script(algo, settings["custom_script"])
    publish_alert(RIG_NAME, f"[{settings.get('severity', 'warn').upper()}] {algo} unhealthy", summary, [k for k, v in actions.items() if v], source="mining_watchdog")
    if actions["ACTION_REBOOT_RIG"]:
        reboot_rig()
def _format_actions(actions):
    enabled = [k[len("ACTION_"):] for k, v in actions.items() if v]
    return ", ".join(enabled) if enabled else "none"
def format_conf_summary(conf):
    if not conf:
        return "  (empty - nothing configured, nothing is being monitored or enforced)"
    lines = []
    for algo in sorted(conf.keys()):
        s = conf[algo]
        min_hr = f"{s['min_hashrate_hs']:.0f} H/s" if s["min_hashrate_hs"] > 0 else "off"
        min_w = f"{s['min_watts_total']:.1f}W" if s["min_watts_total"] > 0 else "off"
        max_w = f"{s['max_watts_total']:.1f}W" if s["max_watts_total"] > 0 else "off"
        stop_after = s['stop_after_fails'] if s['stop_after_fails'] > 0 else "off"
        lines.append(
            ("  (disabled)" if not s.get("enabled", True) else "") +
            f"  [{algo}] min_hashrate={min_hr} min_watts={min_w} max_watts={max_w} "
            f"grace={s['grace_checks']} cooldown={s['cooldown_seconds']}s stop_after={stop_after} "
            f"interval={s['check_interval_seconds']}s actions=[{_format_actions(s['actions'])}]"
        )
    return "\n".join(lines)
WD_STATE_PATH = "/run/rigcontrol/watchdog_state.json"
_wd_state_last = {}
def _set_wd_state(mode, note="", interval=None):
    """Tells the agent ( and so the dashboard ) what the mining check is doing: monitoring, docker, settling, paused, idle, no_match, disabled"""
    try:
        if interval is not None:
            _wd_state_last["interval"] = interval
        payload = {"mode": mode, "note": note, "ts": int(time.time()), "interval": _wd_state_last.get("interval", 30)}
        tmp = WD_STATE_PATH + ".tmp"
        with open(tmp, "w") as f:
            json.dump(payload, f)
        os.replace(tmp, WD_STATE_PATH)
    except Exception:
        pass
def run_one_cycle(conf_path, consecutive_fails, last_action_ts, last_conf_state=None,
                   global_settings=None):
    """Runs one mining health-check cycle - independent cadence from run_log_watcher_cycle()."""
    if last_conf_state is None:
        last_conf_state = {}
    if not last_conf_state.pop("ns_reached", False):
        last_conf_state.pop("ns_seen", None)
        last_conf_state.pop("ns_missed", None)
    conf = load_watchdog_conf(conf_path)
    if global_settings is None:
        global_settings = load_global_watchdog_settings(conf_path)
    agent_service_names = load_agent_service_names()
    sleep_seconds = global_settings.get("mining_interval_seconds", 30)
    _wd_state_last["interval"] = sleep_seconds
    if not global_settings.get("mining_watchdog_enabled", True):
        _set_wd_state("disabled")
        if consecutive_fails:
            log("[skip] Mining Watchdog is disabled (MINING_WATCHDOG_ENABLED \"0\") - resetting fail counters")
            consecutive_fails.clear()
        return sleep_seconds
    conf_summary = format_conf_summary(conf)
    if last_conf_state.get("summary") != conf_summary:
        log(f"[config] Currently monitored algorithm(s) from {conf_path}:\n{conf_summary}")
        last_conf_state["summary"] = conf_summary
    container_names = docker_containers()
    docker_mode = bool(container_names)
    shown_names = ", ".join(f"{n} ({i})" for n, i in container_names)
    if docker_mode and not any(scope_active(c["scope"], c["container"], container_names) for c in conf.values() if c["scope"] != "regular" and c.get("enabled", True)):
        log(f"[docker] running: {shown_names} - no Container or Both row matches them ( name and image ), nothing is checked")
        _set_wd_state("no_match", ", ".join(n for n, _ in container_names))
        return sleep_seconds
    cpu_service = agent_service_names["cpu_service"]
    gpu_service = agent_service_names["gpu_service"]
    aux_service = agent_service_names["aux_service"]
    stamps = {n: service_start_stamp(n) for n in (cpu_service, gpu_service, aux_service)}
    prev_stamps = last_conf_state.get("svc_stamps")
    last_conf_state["svc_stamps"] = stamps
    if not docker_mode and not service_is_active(cpu_service) and not service_is_active(gpu_service) and not service_is_active(aux_service):
        if consecutive_fails:
            log(f"[skip] Neither {cpu_service}, {gpu_service}, nor {aux_service} is active - resetting fail counters")
        consecutive_fails.clear()
        _set_wd_state("idle", "no miner service active")
        return sleep_seconds
    if docker_mode:
        last_conf_state.pop("miner_resume_at", None)
    else:
        miner_delay = global_settings.get("miner_resume_delay_seconds", 30)
        if prev_stamps is not None and prev_stamps != stamps and miner_delay > 0:
            last_conf_state["miner_resume_at"] = time.time() + miner_delay
            log(f"[paused] a miner service was started or restarted - waiting {miner_delay}s for the miner to settle")
        if time.time() < last_conf_state.get("miner_resume_at", 0):
            consecutive_fails.clear()
            _set_wd_state("settling", "a miner service was started or restarted")
            return sleep_seconds
        if last_conf_state.pop("miner_resume_at", None):
            log("[check] miner settled - monitoring resumed")
    total_gpu_watts, pairs = collect_snapshot()
    docker_note = shown_names if docker_mode else ""
    if last_conf_state.get("docker_mode") != docker_note:
        log(f"[docker] container(s) running: {docker_note} - the Container and Both rows are checked" if docker_mode
            else "[docker] no container running - the Regular and Both rows are checked")
        last_conf_state["docker_mode"] = docker_note
    _set_wd_state("docker" if docker_mode else "monitoring", ", ".join(n for n, _ in container_names) if docker_mode else "")
    log("[reading] GPU " + f"{total_gpu_watts:.1f}W | " + (" | ".join(
        f"{'/'.join(sorted(ids)) or '?'} {algo} {format_hashrate(hr)}" for ids, algo, hr in pairs
    ) if pairs else "no miner stats from the agent"))
    algo_totals = monitored_items(conf, pairs, container_names)
    last_conf_state["ns_reached"] = True
    ns_limit = global_settings.get("no_stats_checks", 10)
    no_stats = {}
    if ns_limit > 0:
        seen = last_conf_state.setdefault("ns_seen", {}).setdefault("docker" if docker_mode else "native", set())
        missed = last_conf_state.setdefault("ns_missed", {})
        for key in algo_totals:
            seen.add(key)
            missed[key] = 0
        for key in seen:
            if key not in algo_totals:
                missed[key] = missed.get(key, 0) + 1
                if missed[key] >= ns_limit:
                    no_stats[key] = missed[key]
                else:
                    log(f"[reading] {key}: no stats from the miner ({missed[key]}/{ns_limit} checks)")
    algo_totals = dict(algo_totals)
    algo_totals.update({k: None for k in no_stats})
    if not algo_totals:
        algo_totals = {"(none detected)": 0.0}
    restarted_this_cycle = set()
    healthy_algos = set()
    for algo, hashrate in algo_totals.items():
        settings = settings_for(conf, algo)
        if settings is None:
            if consecutive_fails.pop(algo, None):
                log(f"[check] '{algo}' no longer has a config block - clearing its fail counter, not monitoring it")
            continue
        if not settings.get("enabled", True) or not scope_active(settings.get("scope", "regular"), settings.get("container", ""), container_names):
            continue
        if hashrate is None:
            reasons = [f"no miner stats for {no_stats[algo]} checks in a row"]
            log(f"[reading] {algo}: no stats for {no_stats[algo]} checks - FAIL")
        else:
            reasons = evaluate_algo(algo, hashrate, total_gpu_watts, settings)
        if hashrate is not None:
            log(f"[reading] {algo}: {format_hashrate(hashrate)} ({_limit_text(settings['min_hashrate_hs'], 'H/s')}), "
            f"GPU {total_gpu_watts:.1f}W ({_limit_text(settings['min_watts_total'], 'W', 'min')}, "
            f"{_limit_text(settings['max_watts_total'], 'W', 'max')}) - {'FAIL' if reasons else 'ok'}")
        if not reasons:
            healthy_algos.add(algo)
            continue
        consecutive_fails[algo] = consecutive_fails.get(algo, 0) + 1
        log(f"[check] '{algo}' FAIL ({consecutive_fails[algo]}/{settings['grace_checks']}): {'; '.join(reasons)}")
        if consecutive_fails[algo] < settings["grace_checks"]:
            send_fail_line(f"[watchdog] {algo} FAIL ({consecutive_fails[algo]}/{settings['grace_checks']}): {'; '.join(reasons)}")
        if consecutive_fails[algo] < settings["grace_checks"]:
            continue
        since_last = time.time() - last_action_ts.get(algo, 0.0)
        if since_last < settings["cooldown_seconds"]:
            log(f"[check] '{algo}' grace threshold hit but still in cooldown "
                f"({since_last:.0f}s / {settings['cooldown_seconds']}s) - not acting again yet")
            continue
        trigger_actions(algo, settings, reasons, restarted_this_cycle, agent_service_names)
        last_action_ts[algo] = time.time()
        consecutive_fails[algo] = 0
        _mining_algo_counts[algo] = _mining_algo_counts.get(algo, 0) + 1
        _write_mining_algo_counts()
        stop_after = settings.get("stop_after_fails", 0)
        if stop_after > 0 and _mining_algo_counts[algo] >= stop_after:
            log(f"['{algo}'] {_mining_algo_counts[algo]} action(s)/notification(s) fired for this "
                f"algorithm - reached its configured limit of {stop_after}. Stopping the watchdog "
                f"service itself rather than continuing to restart things on what looks like a "
                f"persistently unhealthy rig - a human needs to look at this and restart the "
                f"service manually once resolved.")
            stop_watchdog_service()
            return None
    for algo in healthy_algos:
        if consecutive_fails.pop(algo, None):
            log(f"[check] '{algo}' OK - healthy again, resetting fail counter")
    if healthy_algos:
        ok_summary = ", ".join(f"{a}: {algo_totals[a]:.0f} H/s" for a in sorted(healthy_algos))
        log(f"[check] OK - {ok_summary}, GPU watts: {total_gpu_watts:.1f}W")
    return sleep_seconds
MAIN_TICK_SECONDS = 5  # housekeeping tick - each subsystem still only actually runs on its own interval
_SCRIPT_BEGIN_RE = re.compile(r'^[A-Z_]*SCRIPT_BEGIN\b')
_SCRIPT_END_RE = re.compile(r'^[A-Z_]*SCRIPT_END\b')
_KEY_LINE_RE = re.compile(r'^([A-Z_]+)\s+"')
def _merge_defaults():
    def num(v):
        return "%g" % v
    g = DEFAULT_GLOBAL_SETTINGS
    a = DEFAULT_ALGO_SETTINGS
    global_keys = [
        ("MINING_WATCHDOG_ENABLED", "1" if g["mining_watchdog_enabled"] else "0"),
        ("MINING_INTERVAL_SECONDS", num(g["mining_interval_seconds"])),
        ("NO_STATS_CHECKS", num(g["no_stats_checks"])),
        ("MINER_RESUME_DELAY_SECONDS", num(g["miner_resume_delay_seconds"])),
        ("LOG_WATCHER_ENABLED", "1" if g["log_watcher_enabled"] else "0"),
        ("LOG_WATCHER_INTERVAL_SECONDS", num(g["log_watcher_interval_seconds"])),
        ("LOG_WATCHER_STALE_SECONDS", num(g["log_watcher_stale_seconds"])),
        ("MOCK_TRIGGERS", "0"),
        ("LOG_WATCHER_SLOTS", ""),
        ("LOG_WATCHER_TERMS", ""),
        ("SYSTEM_WATCHDOG_ENABLED", "1" if g["system_watchdog_enabled"] else "0"),
        ("SYSTEM_INTERVAL_SECONDS", num(g["system_interval_seconds"])),
        ("SYSTEM_RULES", ""),
    ]
    block_keys = [
        ("MIN_HASHRATE_HS", num(a["min_hashrate_hs"])),
        ("MIN_WATTS_TOTAL", num(a["min_watts_total"])),
        ("MAX_WATTS_TOTAL", num(a["max_watts_total"])),
        ("GRACE_CHECKS", num(a["grace_checks"])),
        ("COOLDOWN_SECONDS", num(a["cooldown_seconds"])),
        ("STOP_AFTER_FAILS", num(a["stop_after_fails"])),
        ("SEVERITY", a["severity"]),
    ] + [(k, "1" if v else "0") for k, v in DEFAULT_ACTIONS.items()]
    return global_keys, block_keys
def merge_conf_text(text):
    """Adds the options a config does not have yet ( with their built-in defaults, so nothing changes in how it
    behaves ) and leaves every existing line as it is. Returns (new text, list of what was added)"""
    global_keys, block_keys = _merge_defaults()
    lines = text.split("\n")
    in_script = False
    sections = []  # [name, start, end, last key line, custom script line, keys]
    cur = ["", 0, None, None, None, set()]
    for i, line in enumerate(lines):
        if in_script:
            if _SCRIPT_END_RE.match(line):
                in_script = False
            continue
        if _SCRIPT_BEGIN_RE.match(line):
            if cur[4] is None and line.startswith("CUSTOM_SCRIPT_BEGIN"):
                cur[4] = i
            in_script = True
            continue
        hm = _BLOCK_HEADER_RE.match(line)
        if hm:
            cur[2] = i
            sections.append(cur)
            cur = [hm.group(1).strip(), i, None, None, None, set()]
            continue
        km = _KEY_LINE_RE.match(line)
        if km:
            cur[3] = i
            cur[5].add(km.group(1))
    cur[2] = len(lines)
    sections.append(cur)
    inserts = []  # (line index to insert before, [lines])
    added = []
    for name, start, end, last_key, script_at, keys in sections:
        wanted = block_keys if name else global_keys
        missing = [(k, v) for k, v in wanted if k not in keys]
        if not missing:
            continue
        if name:
            at = script_at if script_at is not None else end
            while script_at is None and at > start + 1 and not lines[at - 1].strip():
                at -= 1
        else:
            at = last_key + 1 if last_key is not None else end
        inserts.append((at, [f'{k} "{v}"' for k, v in missing]))
        added.extend(f"[{name}] {k}" if name else k for k, _ in missing)
    for at, new in sorted(inserts, key=lambda t: t[0], reverse=True):
        lines[at:at] = new
    return "\n".join(lines), added
def merge_conf_file(path):
    try:
        with open(path, "r") as f:
            text = f.read()
    except Exception as e:
        print(f"[merge] cannot read {path}: {e}")
        return 1
    if not text.strip():
        print(f"[merge] {path} is empty - nothing to merge")
        return 0
    new_text, added = merge_conf_text(text)
    if not added:
        print(f"[merge] {path} already has every option - nothing added")
        return 0
    backup = f"{path}.bak-{datetime.now().strftime('%Y%m%d-%H%M%S')}"
    try:
        with open(backup, "w") as f:
            f.write(text)
        tmp = f"{path}.tmp"
        with open(tmp, "w") as f:
            f.write(new_text)
        os.replace(tmp, path)
    except Exception as e:
        print(f"[merge] could not write {path}: {e}")
        return 1
    print(f"[merge] added {len(added)} missing option(s) to {path} ( old file kept as {backup} ): " + ", ".join(added))
    return 0
def main():
    ap = argparse.ArgumentParser(description="RigControl per-algorithm mining watchdog")
    ap.add_argument("--conf", default="/etc/rigcontrol/rigcontrol-watchdog.conf")
    ap.add_argument("--merge-conf", action="store_true", help="add the options --conf does not have yet ( built-in defaults ), keep every existing line, then exit")
    args = ap.parse_args()
    if args.merge_conf:
        sys.exit(merge_conf_file(args.conf))
    log(f"Starting - conf={args.conf}")
    _log_watcher_term_state.clear()
    _write_log_watcher_counts()  # per-term action counts are in-memory only - zero them out on every start
    _mining_algo_counts.clear()
    _write_mining_algo_counts()  # same for per-algo mining watchdog action counts
    _system_rule_state.clear()
    _write_system_counts()  # and for the system monitor rules
    consecutive_fails = {}
    last_action_ts = {}
    last_conf_state = {}
    next_mining_check_at = 0.0
    next_log_watcher_at = 0.0
    next_system_at = 0.0
    while True:
        now = time.time()
        try:
            global_settings = load_global_watchdog_settings(args.conf)
        except Exception as e:
            log(f"[error] Unexpected error loading global settings: {e}")
            global_settings = dict(DEFAULT_GLOBAL_SETTINGS)
        if now >= next_mining_check_at:
            mining_interval = DEFAULT_ALGO_SETTINGS["check_interval_seconds"]
            try:
                mining_interval = run_one_cycle(
                    args.conf, consecutive_fails, last_action_ts, last_conf_state,
                    global_settings,
                )
            except Exception as e:
                log(f"[error] Unexpected error during mining check: {e}")
            if mining_interval is None:
                log("[GLOBAL] Watchdog loop stopping itself now.")
                break
            next_mining_check_at = time.time() + mining_interval
        if global_settings.get("log_watcher_enabled") and now >= next_log_watcher_at:
            log_watcher_interval = global_settings.get("log_watcher_interval_seconds", 10)
            try:
                if run_log_watcher_cycle(global_settings) is None:
                    log("[GLOBAL] Watchdog loop stopping itself now.")
                    break
            except Exception as e:
                log(f"[log-watcher] Unexpected error: {e}")
            next_log_watcher_at = time.time() + log_watcher_interval
        if global_settings.get("system_watchdog_enabled") and now >= next_system_at:
            system_interval = global_settings.get("system_interval_seconds", 10)
            try:
                if run_system_cycle(global_settings) is None:
                    log("[GLOBAL] Watchdog loop stopping itself now.")
                    break
            except Exception as e:
                log(f"[system] Unexpected error: {e}")
            next_system_at = time.time() + system_interval
        time.sleep(MAIN_TICK_SECONDS)
if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        log("Shutdown requested by user")
EOF
sudo chmod +x /usr/local/bin/rigcontrol_watchdog.py
CLEAN=0
for arg in "$@"; do
    case "$arg" in
        --clean) CLEAN=1 ;;
        *) echo "Unknown option '$arg' - ignored ( options: --clean )" ;;
    esac
done
if [[ "$CLEAN" == "1" ]]; then
    echo "--clean: starting fresh - the old config is overwritten with a new empty one ( no backup ), the program and the service file are written new, the action counts are reset."
    sudo rm -f /etc/rigcontrol/rigcontrol-watchdog.conf
    sudo rm -f /run/rigcontrol/log_watcher_term_counts.json /run/rigcontrol/mining_watchdog_algo_counts.json /run/rigcontrol/system_watchdog_counts.json
fi
CONF_EXISTED=1
if [[ ! -f /etc/rigcontrol/rigcontrol-watchdog.conf ]]; then
    CONF_EXISTED=0
    sudo mkdir -p /etc/rigcontrol
    sudo tee /etc/rigcontrol/rigcontrol-watchdog.conf > /dev/null <<'EOF'
EOF
    echo "Wrote empty /etc/rigcontrol/rigcontrol-watchdog.conf - nothing is monitored yet. Configure real per-algo thresholds from the dashboard's Watchdog Config module (Apply to Selected Rigs), then start the watchdog service."
else
    echo "/etc/rigcontrol/rigcontrol-watchdog.conf already exists - your settings are kept, missing options are added below."
fi
AGENT_VENV="/usr/local/lib/rigcontrol-agent/.venv"
if [ ! -x "$AGENT_VENV/bin/pip" ]; then
    echo "Shared rig venv not found (or incomplete) - creating it at $AGENT_VENV ..."
    sudo mkdir -p "$(dirname "$AGENT_VENV")"
    sudo apt-get install -y python3-venv
    sudo python3 -m venv --clear "$AGENT_VENV"
    if [ ! -x "$AGENT_VENV/bin/pip" ]; then
        echo "ERROR: $AGENT_VENV/bin/pip still doesn't exist after venv creation - see any ensurepip/apt-get error above. Not starting the watchdog under a broken interpreter; fix the venv (apt-get install python3-venv) and re-run this script."
        exit 1
    fi
    sudo "$AGENT_VENV/bin/pip" install --upgrade pip
    sudo "$AGENT_VENV/bin/pip" install aiomqtt typing_extensions paho-mqtt requests
else
    sudo "$AGENT_VENV/bin/pip" install --quiet paho-mqtt || \
        echo "Warning: couldn't confirm paho-mqtt in $AGENT_VENV - ACTION_EMAIL_NOTIFY/ACTION_SMS_NOTIFY won't be able to reach the dashboard server until this is installed."
fi
export AGENT_VENV
if [[ "$CONF_EXISTED" == "1" ]]; then
    sudo "$AGENT_VENV/bin/python3" /usr/local/bin/rigcontrol_watchdog.py --merge-conf --conf /etc/rigcontrol/rigcontrol-watchdog.conf || echo "Warning: could not add the missing options to /etc/rigcontrol/rigcontrol-watchdog.conf - the watchdog still uses its built-in defaults for them."
fi
SERVICE_SCRIPT="${BASH_SOURCE[0]:-}"
if [[ -n "$SERVICE_SCRIPT" && -f "$SERVICE_SCRIPT" ]]; then
    SERVICE_SCRIPT="$(dirname "$SERVICE_SCRIPT")/rigcontrol_watchdog-service.sh"
else
    SERVICE_SCRIPT=""
fi
if [[ -n "$SERVICE_SCRIPT" && -f "$SERVICE_SCRIPT" ]]; then
    bash "$SERVICE_SCRIPT" || exit 1
else
    WD_SVC_URL="${RIGCONTROL_WATCHDOG_RAW_BASE:-https://raw.githubusercontent.com/greenfirn/RigControl-public/main/watchdog}/rigcontrol_watchdog-service.sh"
    WD_SVC_TMP="$(mktemp)"
    WD_SVC_ERR="ERROR: could not run rigcontrol_watchdog-service.sh - the watchdog program is installed, run the service script to create rigcontrol_watchdog.service."
    curl -fsSL "$WD_SVC_URL" -o "$WD_SVC_TMP" && [ -s "$WD_SVC_TMP" ] || { rm -f "$WD_SVC_TMP"; echo "$WD_SVC_ERR"; exit 1; }
    # compared with the line for watchdog/rigcontrol_watchdog-service.sh in SHA256SUMS ( made by tools/make-sha256sums.bat )
    if command -v sha256sum >/dev/null 2>&1 && [ "${RIGCONTROL_SKIP_VERIFY:-0}" != "1" ]; then
        WD_SUMS="$(mktemp)"
        WD_SUMS_URL="${RIGCONTROL_SUMS_URL:-${WD_SVC_URL%/watchdog/rigcontrol_watchdog-service.sh}/SHA256SUMS}"
        WD_WANT=""
        if curl -fsSL "$WD_SUMS_URL" -o "$WD_SUMS" 2>/dev/null; then
            WD_WANT="$(awk '$2=="watchdog/rigcontrol_watchdog-service.sh" {print $1; exit}' "$WD_SUMS")"
        fi
        rm -f "$WD_SUMS"
        if [ -z "$WD_WANT" ]; then
            echo "rigcontrol_watchdog-service.sh: not verified ( not in SHA256SUMS )"
        elif [ "$(sha256sum < "$WD_SVC_TMP" | cut -d' ' -f1)" = "$WD_WANT" ]; then
            echo "rigcontrol_watchdog-service.sh: sha256 ok"
        else
            rm -f "$WD_SVC_TMP"
            echo "rigcontrol_watchdog-service.sh does not match SHA256SUMS, nothing was run ( run it again, RIGCONTROL_SKIP_VERIFY=1 skips the check )"
            echo "$WD_SVC_ERR"; exit 1
        fi
    fi
    bash "$WD_SVC_TMP" || { rm -f "$WD_SVC_TMP"; echo "$WD_SVC_ERR"; exit 1; }
    rm -f "$WD_SVC_TMP"
fi
