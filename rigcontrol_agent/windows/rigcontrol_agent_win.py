import json
import re
import socket
import sqlite3
import subprocess
import time
import os
import psutil
import platform
import threading
from datetime import datetime, timezone
import paho.mqtt.client as mqtt
import sys
sys.path.insert(0, os.path.dirname(__file__))
try:
    import rigcontrol_telemetry as telemetry
    TELEMETRY_AVAILABLE = True
except ImportError as e:
    print(f"Warning: Telemetry module not available: {e}")
    TELEMETRY_AVAILABLE = False
# GLOBAL SETTINGS
BROKER_HOST = "127.0.0.1"
BROKER_PORT = 8883
BROKER_USER = None
BROKER_PASS = None
CMD_SCRIPT = os.path.join(os.path.dirname(__file__), "rigcontrol_cmd.bat")
CONFIG_PATH = None
STATS_DB_ENABLED = True
STATS_DB_MAX_HISTORY_DAYS = 7
STATS_DB_INTERVAL_SECONDS = 30
MIN_TELEMETRY_PULL_INTERVAL_SECONDS = 5
# LOGGING
import collections
_LOG_BUFFER = collections.deque(maxlen=3000)
def log(msg):
    timestamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    msg = __import__("re").sub(r'("sig"\s*:\s*")[^"]*"', r'\1***"', str(msg))
    line = f"[RigControl] {timestamp} {msg}"
    _LOG_BUFFER.append(line)
    print(line, flush=True)
def _fmt_hashrate_hs(hs):
    """H/s -> a short auto-scaled string (kH/s, MH/s, GH/s, TH/s) for the log line - mirrors the
    dashboard's fmtRateHs() scaling, just without the DOM/formatting concerns that function has."""
    try:
        hs = float(hs or 0)
    except (TypeError, ValueError):
        return "0 H/s"
    if hs <= 0:
        return "0 H/s"
    for unit, div in (("TH/s", 1e12), ("GH/s", 1e9), ("MH/s", 1e6), ("kH/s", 1e3)):
        if hs >= div:
            return f"{hs / div:.2f} {unit}"
    return f"{hs:.0f} H/s"
def log_miner_summary(payload):
    """Logs one line per detected+active miner - name, hashrate, and accepted/rejected shares -
    right after a telemetry push, so "is the miner actually being detected/read correctly" is
    answerable from the Windows console/service log alone, without needing to inspect the MQTT
    payload or open the dashboard. Pulled straight from the same miner_<name> entries (built by
    _build_miner_result() in rigcontrol_telemetry.py) the dashboard itself reads, so this can
    never show something different than what actually got sent."""
    detected = payload.get("detected_miners") or []
    if not detected:
        log("[Telemetry] No miner process detected")
        return
    for name in detected:
        miner = payload.get(f"miner_{name}")
        if not isinstance(miner, dict):
            continue
        if miner.get("status") != "ok":
            log(f"[Telemetry] {name}: {miner.get('status', 'unknown')} - {miner.get('error', '')}".rstrip(" -"))
            continue
        display_name = miner.get("miner") or name
        hashrate_str = _fmt_hashrate_hs(miner.get("total_hashrate_hs"))
        accepted = miner.get("total_accepted_shares") or 0
        rejected = miner.get("total_rejected_shares") or 0
        log(f"[Telemetry] {display_name} detected - hashrate {hashrate_str}, shares {accepted} accepted / {rejected} rejected")
# CONFIG - load
def load_broker_config():
    """Load configuration from rigcontrol_agent.conf"""
    global CONFIG_PATH
    config_path = os.path.join(os.path.dirname(__file__), "rigcontrol_agent.conf")
    if not os.path.isfile(config_path):
        config_path = "C:\\rigcontrol\\rigcontrol_agent.conf"
    CONFIG_PATH = config_path
    cfg = {}
    if not os.path.isfile(config_path):
        log(f"Config file not found: {config_path}")
        return cfg
    try:
        with open(config_path, "r") as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                if "=" in line:
                    k, v = line.split("=", 1)
                    cfg[k.strip().upper()] = v.strip()
    except Exception as e:
        log(f"Config load error: {e}")
    return cfg
# CONFIG - LOCAL MQTT OR AWS
cfg = load_broker_config()
# Export every KEY=VALUE parsed from rigcontrol_agent.conf into this process's environment,
# mirroring what happens on Linux when rigcontrol_agent.sh does `source`/`export` on
# rigcontrol-agent.conf before launching the telemetry heredoc. Without this, rigcontrol_telemetry.py's
# os.environ.get("KERYX_MINER_API_HOST", ...) calls (and KERYX_MINER_SUPR_API_HOST/PORT,
# KERYX_BIN_PATH, CUSTOM_MINER_PROCESS_NAME, etc.) would never see values placed in the conf file -
# only variables set some other way directly in the Windows environment. This makes conf-file entries
# the source of truth (same as Linux), overriding any same-named var that happened to already be set
# in the OS environment. Safe to do unconditionally: telemetry.py only reads env vars lazily at
# collect-time (inside collect_keryx_stats() etc.), not at import time, so it doesn't matter that
# `import rigcontrol_telemetry as telemetry` above happens before this line runs.
for _k, _v in cfg.items():
    os.environ[_k] = _v
try:
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "miner-control"))
    import rigcontrol_miner_control_win as miner_control
    MINER_CONTROL_AVAILABLE = True
    miner_control.set_logger(log)
    miner_control.set_console(cfg.get("MINER_CONSOLE", "1") != "0", cfg.get("MINER_MINIMIZED", "1") != "0")
    miner_control.set_latest(str(cfg.get("MINER_LATEST_VERSIONS", "1")).strip().lower() not in ("0", "false", "no", "off", "none"), cfg.get("GITHUB_TOKEN", ""))
except ImportError as _e:
    print(f"Warning: miner control module not available: {_e}")
    MINER_CONTROL_AVAILABLE = False
FAN_CONTROL_AVAILABLE = False
if MINER_CONTROL_AVAILABLE:
    try:
        sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "fan"))
        import rigcontrol_fan_control_win as fan_control
        FAN_CONTROL_AVAILABLE = True
    except ImportError as _e:
        print(f"Warning: fan control module not available: {_e}")
SCHEDULER_AVAILABLE = False
if MINER_CONTROL_AVAILABLE:
    try:
        import rigcontrol_scheduler_win as scheduler_control
        SCHEDULER_AVAILABLE = True
    except ImportError as _e:
        print(f"Warning: scheduler module not available: {_e}")
USE_AWS = "AWS_MQTT_HOST" in cfg
MQTT_TLS = True
MQTT_CA_FILE = ""
MQTT_CLIENT_CERT = ""
MQTT_CLIENT_KEY = ""
MQTT_TLS_INSECURE = False
if USE_AWS:
    BROKER_HOST = cfg["AWS_MQTT_HOST"]
    BROKER_PORT = int(cfg.get("AWS_MQTT_PORT", 8883))
    AWS_CERT = cfg.get("AWS_MQTT_CERT", "")
    AWS_KEY = cfg.get("AWS_MQTT_KEY", "")
    AWS_CA = cfg.get("AWS_MQTT_CA", "")
    log("[Config] MQTT Mode = AWS IoT Core")
    log(f"[Config] Endpoint = {BROKER_HOST}:{BROKER_PORT}")
else:
    BROKER_HOST = cfg.get("BROKER_HOST", BROKER_HOST)
    BROKER_PORT = int(cfg.get("BROKER_PORT", BROKER_PORT))
    BROKER_USER = cfg.get("BROKER_USER")
    BROKER_PASS = cfg.get("BROKER_PASS")
    log("[Config] MQTT Mode = LOCAL")
    log(f"[Config] Broker = {BROKER_HOST}:{BROKER_PORT}")
    MQTT_TLS = cfg.get("MQTT_TLS", "1").strip().lower() in ("1", "true", "yes", "on")
    MQTT_CA_FILE = cfg.get("MQTT_CA_FILE", "").strip()
    if not MQTT_CA_FILE and os.path.isfile(r"C:\rigcontrol\ca.crt"):
        MQTT_CA_FILE = r"C:\rigcontrol\ca.crt"
    MQTT_CLIENT_CERT = cfg.get("MQTT_CLIENT_CERT", "").strip()
    MQTT_CLIENT_KEY = cfg.get("MQTT_CLIENT_KEY", "").strip()
    MQTT_TLS_INSECURE = cfg.get("MQTT_TLS_INSECURE", "0").strip().lower() in ("1", "true", "yes", "on")
    if MQTT_TLS:
        log(f"[Config] MQTT TLS = ON (ca={MQTT_CA_FILE or 'system'}, verify={'off' if MQTT_TLS_INSECURE else 'on'})")
# CONFIG - LOCAL STATS DB
STATS_DB_ENABLED = cfg.get("STATS_DB_ENABLED", "true").strip().lower() not in ("false", "0", "no", "off")
try:
    STATS_DB_MAX_HISTORY_DAYS = int(cfg.get("STATS_DB_MAX_HISTORY_DAYS", STATS_DB_MAX_HISTORY_DAYS))
except (TypeError, ValueError):
    STATS_DB_MAX_HISTORY_DAYS = 7
try:
    STATS_DB_INTERVAL_SECONDS = int(cfg.get("STATS_DB_INTERVAL_SECONDS", STATS_DB_INTERVAL_SECONDS))
    if STATS_DB_INTERVAL_SECONDS < 5:
        STATS_DB_INTERVAL_SECONDS = 5
except (TypeError, ValueError):
    STATS_DB_INTERVAL_SECONDS = 30
try:
    MIN_TELEMETRY_PULL_INTERVAL_SECONDS = int(cfg.get("MIN_TELEMETRY_PULL_INTERVAL_SECONDS", MIN_TELEMETRY_PULL_INTERVAL_SECONDS))
    if MIN_TELEMETRY_PULL_INTERVAL_SECONDS < 0:
        MIN_TELEMETRY_PULL_INTERVAL_SECONDS = 0
except (TypeError, ValueError):
    MIN_TELEMETRY_PULL_INTERVAL_SECONDS = 5
STATS_DB_PATH = os.path.join(os.path.dirname(CONFIG_PATH), "rigcontrol_stats.db")
log(f"[Config] Local stats DB enabled = {STATS_DB_ENABLED}")
log(f"[Config] Local stats DB max history days = {STATS_DB_MAX_HISTORY_DAYS}")
log(f"[Config] Local stats DB periodic save interval = {STATS_DB_INTERVAL_SECONDS}s")
log(f"[Config] Local stats DB path = {STATS_DB_PATH}")
log(f"[Config] Minimum telemetry pull interval = {MIN_TELEMETRY_PULL_INTERVAL_SECONDS}s")
# TOPICS
TOPIC_PREFIX = "rigcontrol"
RIG_NAME = socket.gethostname().lower()
STATUS_TOPIC = f"{TOPIC_PREFIX}/{RIG_NAME}/status"
CMD_TOPIC_DIRECT = f"{TOPIC_PREFIX}/{RIG_NAME}/cmd"
CMD_TOPIC_ALL = f"{TOPIC_PREFIX}/all/cmd"
CHECK_TOPIC_DIRECT = f"{TOPIC_PREFIX}/{RIG_NAME}/check"
CHECK_TOPIC_ALL = f"{TOPIC_PREFIX}/all/check"
RESP_TOPIC = f"{TOPIC_PREFIX}/{RIG_NAME}/cmd_response"
ACK_TOPIC = f"{TOPIC_PREFIX}/{RIG_NAME}/cmd_ack"
SERVER_TOPIC_DIRECT = f"{TOPIC_PREFIX}/{RIG_NAME}/server"
STATS_REQUEST_TOPIC_DIRECT = f"{TOPIC_PREFIX}/{RIG_NAME}/stats_request"
STATS_RESPONSE_TOPIC = f"{TOPIC_PREFIX}/{RIG_NAME}/stats_response"
mqtt_client = None
_stats_db_last_cleanup = 0.0
_stats_db_last_save = 0.0
def _stats_db_connect():
    conn = sqlite3.connect(STATS_DB_PATH)
    conn.execute('''
        CREATE TABLE IF NOT EXISTS rig_telemetry (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            timestamp DATETIME DEFAULT CURRENT_TIMESTAMP,
            telemetry_data TEXT NOT NULL
        )
    ''')
    conn.execute('CREATE INDEX IF NOT EXISTS idx_telemetry_timestamp ON rig_telemetry(timestamp DESC)')
    return conn
def _stats_db_cleanup(conn, days_to_keep):
    cursor = conn.cursor()
    cursor.execute(
        "DELETE FROM rig_telemetry WHERE timestamp < datetime('now', ?)",
        (f'-{days_to_keep} days',)
    )
    deleted = cursor.rowcount
    conn.commit()
    if deleted:
        log(f"[StatsDB] Cleanup: removed {deleted} entries older than {days_to_keep} days")
def save_stats_locally(payload):
    """Writes one telemetry snapshot to the local SQLite history and prunes rows past the retention window at most once per day, using its own short-lived connection on a worker thread."""
    global _stats_db_last_cleanup, _stats_db_last_save
    try:
        conn = _stats_db_connect()
        try:
            conn.execute(
                "INSERT INTO rig_telemetry (telemetry_data) VALUES (?)",
                (json.dumps(payload),)
            )
            conn.commit()
            now = time.time()
            _stats_db_last_save = now
            if now - _stats_db_last_cleanup > 86400:
                _stats_db_cleanup(conn, STATS_DB_MAX_HISTORY_DAYS)
                _stats_db_last_cleanup = now
        finally:
            conn.close()
    except Exception as e:
        log(f"[StatsDB] Error saving local telemetry: {e}")
def _iso_to_sqlite_utc(iso_str):
    """Converts an ISO 8601 timestamp to the UTC "YYYY-MM-DD HH:MM:SS" format SQLite writes into rig_telemetry.timestamp."""
    s = iso_str.strip()
    if s.endswith("Z"):
        s = s[:-1] + "+00:00"
    dt = datetime.fromisoformat(s)
    if dt.tzinfo is not None:
        dt = dt.astimezone(timezone.utc).replace(tzinfo=None)
    return dt.strftime("%Y-%m-%d %H:%M:%S")
def query_stats_history(days, limit=None, start_date=None):
    """Reads back locally-stored telemetry oldest first, either the last N days or a fixed window starting at start_date if given."""
    conn = _stats_db_connect()
    try:
        cursor = conn.cursor()
        start_sql = None
        if start_date:
            try:
                start_sql = _iso_to_sqlite_utc(start_date)
            except (ValueError, TypeError) as e:
                log(f"[StatsDB] Ignoring unparseable start_date {start_date!r}: {e}")
        if start_sql:
            query = (
                "SELECT timestamp, telemetry_data FROM rig_telemetry "
                "WHERE timestamp >= ? AND timestamp < datetime(?, ?) "
                "ORDER BY timestamp ASC"
            )
            cursor.execute(query, (start_sql, start_sql, f'+{days} days'))
        else:
            query = (
                "SELECT timestamp, telemetry_data FROM rig_telemetry "
                "WHERE timestamp >= datetime('now', ?) ORDER BY timestamp ASC"
            )
            cursor.execute(query, (f'-{days} days',))
        rows = cursor.fetchall()
    finally:
        conn.close()
    if limit is not None and len(rows) > limit > 0:
        n = len(rows)
        if limit == 1:
            rows = [rows[0]]
        else:
            rows = [rows[round(i * (n - 1) / (limit - 1))] for i in range(limit)]
    entries = []
    for ts, data in rows:
        try:
            entries.append({"timestamp": ts, "data": json.loads(data)})
        except Exception:
            continue
    return entries
def _conf_set_line(lines, key, value):
    """Finds KEY= in a list of conf lines and updates it in place, appending a new line if the key isn't present."""
    prefix = f"{key}="
    for i, line in enumerate(lines):
        if line.strip().upper().startswith(prefix.upper()):
            lines[i] = f"{key}={value}\n"
            return lines
    lines.append(f"{key}={value}\n")
    return lines
def set_stats_config(enabled=None, max_history_days=None, interval_seconds=None):
    """Live-updates stats DB settings and persists the new values back into rigcontrol_agent.conf in a single write."""
    global STATS_DB_ENABLED, STATS_DB_MAX_HISTORY_DAYS, STATS_DB_INTERVAL_SECONDS
    changed_keys = {}
    if enabled is not None:
        STATS_DB_ENABLED = bool(enabled)
        log(f"[StatsDB] Local stats DB {'enabled' if STATS_DB_ENABLED else 'disabled'} via MQTT")
        changed_keys["STATS_DB_ENABLED"] = "true" if STATS_DB_ENABLED else "false"
    if max_history_days is not None:
        try:
            days = int(max_history_days)
            if days < 1:
                raise ValueError("must be >= 1")
            STATS_DB_MAX_HISTORY_DAYS = days
            log(f"[StatsDB] Max history days set to {STATS_DB_MAX_HISTORY_DAYS} via MQTT")
            changed_keys["STATS_DB_MAX_HISTORY_DAYS"] = str(STATS_DB_MAX_HISTORY_DAYS)
        except (TypeError, ValueError):
            log(f"[StatsDB] Ignoring invalid max_history_days value: {max_history_days!r}")
    if interval_seconds is not None:
        try:
            secs = int(interval_seconds)
            if secs < 5:
                raise ValueError("must be >= 5")
            STATS_DB_INTERVAL_SECONDS = secs
            log(f"[StatsDB] Periodic save interval set to {STATS_DB_INTERVAL_SECONDS}s via MQTT")
            changed_keys["STATS_DB_INTERVAL_SECONDS"] = str(STATS_DB_INTERVAL_SECONDS)
        except (TypeError, ValueError):
            log(f"[StatsDB] Ignoring invalid interval_seconds value: {interval_seconds!r}")
    if not changed_keys:
        return
    try:
        if os.path.isfile(CONFIG_PATH):
            with open(CONFIG_PATH, "r") as f:
                lines = f.readlines()
            for key, value in changed_keys.items():
                lines = _conf_set_line(lines, key, value)
            with open(CONFIG_PATH, "w") as f:
                f.writelines(lines)
    except Exception as e:
        log(f"[StatsDB] Error persisting stats config to conf: {e}")
# SYSTEM STATS COLLECTION (Fallback if telemetry not available)
def collect_basic_stats():
    stats = {
        "rig": RIG_NAME,
        "timestamp": int(time.time()),
        "platform": platform.system(),
        "platform_version": platform.version(),
        "cpu_usage": psutil.cpu_percent(),
        "memory": {
            "total_mb": psutil.virtual_memory().total // (1024 * 1024),
            "used_mb": psutil.virtual_memory().used // (1024 * 1024),
            "percent": psutil.virtual_memory().percent
        }
    }
    try:
        import pythoncom
        pythoncom.CoInitialize()
        try:
            import wmi
            w = wmi.WMI()
            gpus = []
            for gpu in w.Win32_VideoController():
                gpus.append({
                    "name": gpu.Name,
                    "driver": gpu.DriverVersion if hasattr(gpu, 'DriverVersion') else "Unknown",
                    "memory_mb": gpu.AdapterRAM // (1024 * 1024) if gpu.AdapterRAM else 0
                })
            if gpus:
                stats["gpus"] = gpus
        finally:
            pythoncom.CoUninitialize()
    except ImportError:
        pass
    except Exception as e:
        log(f"WMI GPU collection failed: {e}")
    return stats
def collect_full_stats():
    """Collect stats using unified telemetry or fallback"""
    if TELEMETRY_AVAILABLE:
        try:
            return telemetry.collect_full_stats()
        except Exception as e:
            log(f"Telemetry error: {e}, using fallback")
    stats = collect_basic_stats()
    stats["telemetry_status"] = "fallback"
    return stats
# MQTT PUBLISH FUNCTIONS
_last_telemetry_pull_ts = 0.0
_telemetry_pull_lock = threading.Lock()
def publish_status(reason="request"):
    global _last_telemetry_pull_ts
    if not _telemetry_pull_lock.acquire(blocking=False):
        log(f"[Telemetry] Pull already in progress - skipping ({reason})")
        return
    try:
        now = time.time()
        elapsed = now - _last_telemetry_pull_ts
        if elapsed < MIN_TELEMETRY_PULL_INTERVAL_SECONDS:
            log(f"[Telemetry] Skipped ({reason}) - {elapsed:.1f}s since last pull, minimum is {MIN_TELEMETRY_PULL_INTERVAL_SECONDS}s")
            return
        _last_telemetry_pull_ts = now
        try:
            payload = collect_full_stats()
            payload["event"] = reason
            payload["agent_version"] = "2.0-windows-sync"
            payload["stats_db_enabled"] = STATS_DB_ENABLED
            payload["stats_db_max_history_days"] = STATS_DB_MAX_HISTORY_DAYS
            payload["stats_db_interval_seconds"] = STATS_DB_INTERVAL_SECONDS
            if STATS_DB_ENABLED:
                threading.Thread(target=save_stats_locally, args=(payload,)).start()
            write_tray_status(payload)
            result = mqtt_client.publish(STATUS_TOPIC, json.dumps(payload))
            if result.rc == mqtt.MQTT_ERR_SUCCESS:
                log(f"Telemetry sent ({reason})")
                log_miner_summary(payload)
            else:
                log(f"Failed to publish status: MQTT error {result.rc}")
        except Exception as e:
            log(f"Error publishing status: {e}")
    finally:
        _telemetry_pull_lock.release()
def write_tray_status(payload):
    """A small summary of the last telemetry ( hashrates, GPU stats, slot states ) for the tray app's mouse over window, tray-status.json in the agent folder"""
    try:
        miners = []
        for name in payload.get("detected_miners") or []:
            m = payload.get(f"miner_{name}")
            if not isinstance(m, dict) or m.get("status") != "ok":
                continue
            algos = [{"algo": a.get("algorithm"), "hs": a.get("hashrate_hs"), "type": a.get("mining_type")} for a in (m.get("algorithms") or []) if isinstance(a, dict)]
            gh = {}
            for g in (m.get("gpus") or []):
                if isinstance(g, dict) and isinstance(g.get("hashrate_hs"), (int, float)):
                    gh[str(g.get("index"))] = g.get("hashrate_hs")
            miners.append({"miner": m.get("miner") or name, "total_hs": m.get("total_hashrate_hs"), "uptime_s": m.get("uptime_s"), "algos": algos, "gpu_hs": gh})
        gpus = []
        for g in payload.get("gpus") or []:
            if isinstance(g, dict):
                gpus.append({k: g.get(k) for k in ("index", "name", "temp", "util", "power_watts", "fan_percent", "sm_clock", "mem_clock")})
        data = {"ts": int(time.time()), "rig": RIG_NAME, "cpu_usage": payload.get("cpu_usage"), "cpu_temp": payload.get("cpu_temp"), "miners": miners, "gpus": gpus}
        path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "tray-status.json")
        with open(path + ".tmp", "w", encoding="utf-8") as f:
            json.dump(data, f)
        os.replace(path + ".tmp", path)
    except Exception as e:
        log(f"Tray status not written: {e}")
def publish_check(announce=False):
    try:
        _up = int(max(0, time.time() - psutil.boot_time()))
    except Exception:
        _up = None
    payload = {
        "rig": RIG_NAME,
        "type": "check",
        "timestamp": int(time.time()),
        "state": "online",
        "agent_version": "2.0-windows-sync"
    }
    if _up is not None:
        payload["uptime"] = _up
    if announce and MINER_CONTROL_AVAILABLE:
        try:
            payload["flightsheets"] = miner_control.active_flightsheets()
            payload["overclocking"] = miner_control.active_overclocking()
        except Exception as e:
            log(f"Connect announce: could not read the applied flightsheet / overclock ids: {e}")
    try:
        result = mqtt_client.publish(STATUS_TOPIC, json.dumps(payload))
        if result.rc == mqtt.MQTT_ERR_SUCCESS:
            log("Check response sent")
        else:
            log(f"Failed to publish check: MQTT error {result.rc}")
    except Exception as e:
        log(f"Error publishing check: {e}")
# COMMAND HANDLER (Same as Ubuntu version - pass command via STDIN)
LAST_CMD_ID_PATH = os.path.join(os.path.dirname(CONFIG_PATH), "last_cmd_id.txt")
def _load_last_cmd_id():
    try:
        with open(LAST_CMD_ID_PATH) as f:
            return f.read().strip() or None
    except OSError:
        return None
def _save_last_cmd_id(value):
    try:
        with open(LAST_CMD_ID_PATH, "w") as f:
            f.write(value)
    except OSError as e:
        log(f"Could not save the last command id: {e}")
_last_cmd_id = _load_last_cmd_id()
def _cmd_id_parts(cmd_id):
    parts = str(cmd_id).split("-")
    if len(parts) == 3 and parts[1].isdigit() and parts[2].isdigit():
        return (int(parts[1]), int(parts[2]))
    return None
def check_signature(data, msg_id, body, last_id, reset_hint, expect_rig=None, quiet=False, out=None):
    """Returns (ok, reason). With COMMAND_SIGN_PUBKEY set a signed message must verify; unsigned ones are refused only when COMMAND_SIGN_REQUIRE is on"""
    settings = load_broker_config()
    pub = (settings.get("COMMAND_SIGN_PUBKEY") or "").strip()
    require = (settings.get("COMMAND_SIGN_REQUIRE") or "0").strip().lower() in ("1", "true", "yes", "on")
    sig = data.get("sig")
    if not sig:
        if require:
            return False, "unsigned message, COMMAND_SIGN_REQUIRE is on"
        if pub and not quiet:
            log(f"Unsigned message accepted: {msg_id} (COMMAND_SIGN_REQUIRE is off)")
        return True, ""
    if not pub:
        if require:
            return False, "COMMAND_SIGN_REQUIRE is on but COMMAND_SIGN_PUBKEY is not set in rigcontrol_agent.conf"
        return True, ""
    try:
        import base64
        from cryptography.exceptions import InvalidSignature
        from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
    except ImportError:
        if require:
            return False, "the python package cryptography is not installed on this worker (pip install cryptography)"
        log("Signature not checked: the python package cryptography is not installed (pip install cryptography)")
        return True, ""
    rig = data.get("rig")
    expected = expect_rig or RIG_NAME
    if rig != expected:
        return False, f"signed for {rig!r}, not for this worker" if not expect_rig else f"signed for {rig!r}, expected {expected!r}"
    try:
        Ed25519PublicKey.from_public_bytes(base64.b64decode(pub)).verify(base64.b64decode(sig), f"{rig}\n{msg_id}\n{body}".encode())
    except (InvalidSignature, ValueError):
        return False, "bad signature"
    new_parts, last_parts = _cmd_id_parts(msg_id), _cmd_id_parts(last_id)
    if msg_id != last_id and new_parts and last_parts and new_parts <= last_parts:
        return False, f"older than the last one ({last_id}), a replay or the server clock went back{reset_hint}"
    if not quiet:
        log(f"Signature OK: {msg_id} is signed by the dashboard server for {rig}")
    if out is not None:
        out["verified"] = True
    return True, ""
def check_command_signature(data, cmd_id, command):
    return check_signature(data, cmd_id, command, _last_cmd_id, f" (delete {LAST_CMD_ID_PATH} to reset)")
_stream_last = {}
_stream_reject_logged = {}
def verify_stream(data, stream, msg_id, body, via_all=False, quiet=False):
    """Checks a signed message of one kind (refresh, check, stats_request), each kind has its own last id so an old one cannot be replayed. A broadcast on an all topic is signed for the rig all"""
    if not isinstance(data, dict):
        return False, "not a JSON object"
    if data.get("sig") and msg_id == _stream_last.get(stream):
        return False, "repeat of the last message, a replay"
    out = {}
    ok, reason = check_signature(data, msg_id, body, _stream_last.get(stream), " (restart the agent to reset)", expect_rig="all" if via_all else None, quiet=quiet, out=out)
    if ok and out.get("verified"):
        _stream_last[stream] = msg_id
    return ok, reason
def log_stream_reject(stream, msg_id, reason):
    now = time.time()
    if now - _stream_reject_logged.get(stream, 0) < 60:
        return
    _stream_reject_logged[stream] = now
    log(f"{stream} message REJECTED ({msg_id}): {reason}")
def _check_body(data):
    return "check\n" + json.dumps({"want_docker": bool(data.get("want_docker", False))}, sort_keys=True, separators=(",", ":"))
def _stats_request_body(data):
    return "stats_request\n" + json.dumps({"id": data.get("id"), "days": data.get("days"), "limit": data.get("limit"), "start_date": data.get("start_date")}, sort_keys=True, separators=(",", ":"))
_last_server_msg_id = None
def _server_msg_body(mtype, settings):
    return f"{mtype}\n" + json.dumps(settings, sort_keys=True, separators=(",", ":"))
def handle_server_msg(raw):
    """Signed messages from the server on the server topic, one topic for everything that is not a command"""
    global _last_server_msg_id
    log(f"Server message received RAW: {raw}")
    try:
        data = json.loads(raw)
    except Exception:
        log("Invalid JSON received on server topic")
        return
    sid, mtype, settings = data.get("id"), data.get("type"), data.get("settings")
    if not sid or not mtype or not isinstance(settings, dict):
        log("Server message ignored: needs id, type and settings")
        return
    ok, reason = check_signature(data, sid, _server_msg_body(mtype, settings), _last_server_msg_id, " (restart the agent to reset)")
    if not ok:
        log(f"Server message REJECTED ({sid}, {mtype}): {reason}")
        return
    if sid == _last_server_msg_id:
        log(f"Server message ignored: repeat of {sid}")
        return
    _last_server_msg_id = sid
    if mtype == "stats_control":
        handle_stats_control(json.dumps(settings))
    else:
        log(f"Server message ignored: unknown type {mtype!r}")
def all_topic_cmd_allowed(raw):
    """The all topic is only for the refresh message, a command on it is never run"""
    try:
        data = json.loads(raw)
    except Exception:
        return False
    return isinstance(data, dict) and str(data.get("command", "")).strip().lower() == "refresh"
AGENT_DIR = os.path.dirname(os.path.abspath(__file__))
_NA = "not available on Windows ( {} )"
def _tail_file(path, n):
    if not os.path.isfile(path):
        return None
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        return "\n".join(f.read().splitlines()[-n:])
def _cat_file(path):
    if not os.path.isfile(path):
        return 1, f"{path}: no such file"
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        return 0, f.read().rstrip("\n")
def _powershell(script, timeout=20):
    p = subprocess.run(["powershell", "-NoProfile", "-NonInteractive", "-Command", script], capture_output=True, text=True, timeout=timeout)
    return p.returncode, (p.stdout or "").rstrip(), (p.stderr or "").strip()
UPDATE_TASK_NAME = "RigControlAgentUpdate"
def update_task_cleanup():
    """Removes the one-off scheduled task of an earlier dashboard update ( at agent start )"""
    try:
        _powershell(f"Unregister-ScheduledTask -TaskName '{UPDATE_TASK_NAME}' -Confirm:$false -ErrorAction SilentlyContinue", timeout=30)
    except Exception:
        pass
def start_agent_update(base=None):
    """The toolbar's Update Agent > Windows sends windows.agent.update: the agent runs its own update.bat ( no pause at the end,
    output in update.log ). update.bat stops the agent and starts it again, so it must not be a child of the agent ( NSSM ends the
    children of the service when it stops ): it runs as a one-off scheduled task ( SYSTEM, no trigger, started at once ), the task is
    removed at the next agent start. If the task can not be made, update.bat is started with start in a process of its own"""
    bat = os.path.join(AGENT_DIR, "update.bat")
    log_file = os.path.join(AGENT_DIR, "update.log")
    if not os.path.exists(bat):
        return 1, "update.bat was not found in the agent folder"
    q = lambda t: t.replace("'", "''")
    getter = os.path.join(AGENT_DIR, "get-update.bat")
    runner = os.path.join(AGENT_DIR, "update-run.bat")
    lines = ["@echo off", f'cd /d "{AGENT_DIR}"', "echo == update started %date% %time% =="]
    if base:
        # the dashboard server keeps a verified copy of the repo ( Settings > Server > Worker updates ): download from it, with its CA
        # ( the server certificate is signed by the RigControl CA, no revocation check for it )
        ca = MQTT_CA_FILE or r"C:\rigcontrol\ca.crt"
        if not os.path.isfile(ca):
            return 1, f"mirror update: {ca} is missing on this worker ( copy the server ca.crt there ), nothing was done"
        # Windows curl.exe uses schannel ( the Windows certificate store ) and ignores CURL_CA_BUNDLE: the CA is passed with --cacert
        lines += [f'set "RIGCONTROL_RAW_BASE={base}"', f'set "CURL_CA_BUNDLE={ca}"', f'set "RIGCONTROL_CURL_OPTS=--ssl-no-revoke --cacert "{ca}""',
                  f"echo == downloading from the dashboard server mirror =="]
    if os.path.exists(getter):
        lines += ['call "get-update.bat" --nopause', "echo == get-update.bat finished, errorlevel %errorlevel% =="]
    lines += ['call "update.bat" --nopause', "echo == update.bat finished, errorlevel %errorlevel% %date% %time% =="]
    try:
        with open(runner, "w", encoding="ascii", errors="replace", newline="") as f:
            f.write("\r\n".join(lines) + "\r\n")
    except Exception as e:
        return 1, f"could not write update-run.bat: {e}"
    chain = f'"{runner}" < nul > "{log_file}" 2>&1'
    args = f'/c "{chain}"'
    short_chain = "update-run.bat < nul > update.log 2>&1"
    ps = (f"$a = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument '{q(args)}' -WorkingDirectory '{q(AGENT_DIR)}'; "
          "$p = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest; "
          "$s = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 1); "
          f"Register-ScheduledTask -TaskName '{UPDATE_TASK_NAME}' -Action $a -Principal $p -Settings $s -Force | Out-Null; "
          f"Start-ScheduledTask -TaskName '{UPDATE_TASK_NAME}'")
    how = "a one-off scheduled task"
    try:
        rc, out, err = _powershell(ps, timeout=60)
        if rc != 0:
            raise RuntimeError(err or out or f"powershell exit {rc}")
    except Exception as e:
        log(f"[Update] the scheduled task could not be made ( {e} ), starting update.bat with start instead")
        how = "start"
        try:
            subprocess.Popen(f'cmd.exe /c start "RigControl Agent Update" /min /d "{AGENT_DIR}" cmd.exe /c "{short_chain}"',
                             creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0x08000000) | getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0x200),
                             close_fds=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except Exception as e2:
            return 1, f"could not start update.bat: {e2}"
    log(f"[Update] update.bat started from the dashboard ( {how} ), the agent restarts when it is done")
    return 0, f"agent update started ( {how} ): {'get-update.bat then ' if os.path.exists(getter) else ''}update.bat is running on this worker, the agent stops and starts again when it is done ( its output is in update.log in the agent folder )"
AGENT_CHECK_FILES = ("rigcontrol_agent_win.py", "rigcontrol_telemetry.py", "requirements.txt", "rigcontrol_cmd.bat", "run.bat", "get-client-cert.bat",
                     "command-signing-set.ps1", "update_merge.py", "install-service.bat", "remove-service.bat", "kill-service.bat", "kill-miners-fans.bat",
                     "start-service.bat", "stop-service.bat", "restart-service.bat", "build-tray.bat", "update-tray.bat", "update-files.bat", "tray-version.txt",
                     "rigcontrol_tray.py", "rigcontrol_tray.ico", "get-update.bat", "update.bat", "miner-control/rigcontrol_miner_control_win.py", "miner-control/rigcontrol_scheduler_win.py",
                     "fan/rigcontrol_fan_control_win.py", "fan/rigcontrol_fan_curve_win.py")
def check_agent_files(base=None):
    """windows.agent.check: compares the agent files in this folder with the repo SHA256SUMS ( from GitHub, or from the dashboard server mirror when it sends its
    address ). rigcontrol_agent.conf and the start-*.bat launchers are yours and are not compared. ( returncode, text ): 0 = every file matches"""
    import hashlib, ssl, urllib.request
    raw = base or "https://raw.githubusercontent.com/greenfirn/RigControl-public/main"
    ctx = None
    if base:
        ca = MQTT_CA_FILE or r"C:\rigcontrol\ca.crt"
        if not os.path.isfile(ca):
            return 1, f"mirror check: {ca} is missing on this worker ( copy the server ca.crt there ), nothing was done"
        ctx = ssl.create_default_context(cafile=ca)
    try:
        req = urllib.request.Request(raw + "/SHA256SUMS", headers={"User-Agent": "RigControl-agent-check"})
        with urllib.request.urlopen(req, timeout=30, context=ctx) as r:
            text = r.read(5_000_000).decode("utf-8", "replace")
    except Exception as e:
        return 1, f"could not download SHA256SUMS from {'the dashboard server' if base else 'GitHub'} ( {e} )"
    sums = {}
    for line in text.splitlines():
        m = re.match(r"^([0-9a-fA-F]{64})\s+\*?(\S.*)$", line.strip())
        if m:
            sums[m.group(2).strip()] = m.group(1).lower()
    if not sums:
        return 1, "SHA256SUMS has no files"
    targets = [("rigcontrol_agent/windows/" + f, os.path.join(AGENT_DIR, *f.split("/"))) for f in AGENT_CHECK_FILES]
    targets.append(("py-nvtool/py-nvtool.py", os.path.join(AGENT_DIR, "py-nvtool.py")))
    targets.append(("tools/rigtune/rigtune.py", os.path.join(AGENT_DIR, "rigtune.py")))
    same, bad = 0, []
    for rel, local in targets:
        if rel not in sums:
            bad.append(f"NOT IN SHA256SUMS {rel}")
            continue
        if not os.path.isfile(local):
            bad.append(f"MISSING   {rel}")
            continue
        with open(local, "rb") as f:
            data = f.read()
        if hashlib.sha256(data).hexdigest() == sums[rel] or hashlib.sha256(data.replace(b"\r\n", b"\n")).hexdigest() == sums[rel]:
            same += 1
        else:
            bad.append(f"DIFFERENT {rel}")
    out = [f"agent folder: {AGENT_DIR}", f"compared with: {'the dashboard server mirror' if base else 'GitHub'}", f"files that match the repo: {same} of {len(targets)}"]
    if bad:
        out.append(f"RESULT: {len(bad)} file(s) do not match, run Update Agent > Windows")
        out += bad
    else:
        out.append("RESULT: the Windows agent is up to date ( every file matches the repo SHA256SUMS )")
    out.append("( rigcontrol_agent.conf and your start-*.bat launchers are yours and are not compared )")
    return (1 if bad else 0), "\n".join(out)
WIN_TOOL_FILES = {"rigtune": [("tools/rigtune/rigtune.py", "rigtune.py")], "py-nvtool": [("py-nvtool/py-nvtool.py", "py-nvtool.py")],
                  "fan": [("rigcontrol_agent/windows/fan/rigcontrol_fan_curve_win.py", "fan/rigcontrol_fan_curve_win.py"), ("rigcontrol_agent/windows/fan/rigcontrol_fan_control_win.py", "fan/rigcontrol_fan_control_win.py")]}
def update_win_tool(tool, base=None):
    """windows.tools.update rigtune | py-nvtool | fan: downloads that tool ( fan = the fan curve files of the fan folder ) into the agent folder ( GitHub, or the dashboard server mirror when it sends its
    address ), checks every file against SHA256SUMS first and replaces the old files only when all match. Nothing is restarted, except a running fan curve ( fan ),
    which is restarted so it runs the new daemon. ( returncode, text )"""
    import hashlib, ssl, urllib.request
    files = WIN_TOOL_FILES[tool]
    raw = base or "https://raw.githubusercontent.com/greenfirn/RigControl-public/main"
    ctx = None
    if base:
        ca = MQTT_CA_FILE or r"C:\rigcontrol\ca.crt"
        if not os.path.isfile(ca):
            return 1, f"mirror update: {ca} is missing on this worker ( copy the server ca.crt there ), nothing was done"
        ctx = ssl.create_default_context(cafile=ca)
    def get(url, limit):
        req = urllib.request.Request(url, headers={"User-Agent": "RigControl-agent-tool-update"})
        with urllib.request.urlopen(req, timeout=60, context=ctx) as r:
            return r.read(limit)
    try:
        sums = get(raw + "/SHA256SUMS", 5_000_000).decode("utf-8", "replace")
    except Exception as e:
        return 1, f"could not download SHA256SUMS from {'the dashboard server' if base else 'GitHub'} ( {e} ), nothing was changed"
    fetched = []
    for rel, name in files:
        try:
            data = get(raw + "/" + rel, 5_000_000)
        except Exception as e:
            return 1, f"could not download {rel} from {'the dashboard server' if base else 'GitHub'} ( {e} ), nothing was changed"
        want = ""
        for line in sums.splitlines():
            m = re.match(r"^([0-9a-fA-F]{64})\s+\*?(\S.*)$", line.strip())
            if m and m.group(2).strip() == rel:
                want = m.group(1).lower()
        if not want:
            return 1, f"{rel} is not in SHA256SUMS, nothing was changed"
        if hashlib.sha256(data).hexdigest() != want and hashlib.sha256(data.replace(b"\r\n", b"\n")).hexdigest() != want:
            return 1, f"{rel} does not match SHA256SUMS ( right after a push GitHub can serve an old copy for a moment ), nothing was changed"
        fetched.append((name, data))
    for name, data in fetched:
        dest = os.path.join(AGENT_DIR, *name.split("/"))
        tmp = dest + ".new"
        try:
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            with open(tmp, "wb") as f:
                f.write(data)
            os.replace(tmp, dest)
        except Exception as e:
            return 1, f"could not write {dest}: {e}"
        log(f"[Update] {name} updated from {'the dashboard server mirror' if base else 'GitHub'}")
    text = f"{', '.join(n for n, _ in fetched)} updated in {AGENT_DIR} ( SHA256 matches )"
    if tool == "fan" and FAN_CONTROL_AVAILABLE:
        try:
            if fan_control.running():
                text += ", the running fan curve: " + str(fan_control.restart())
            else:
                text += ", the fan curve is not running"
        except Exception as e:
            text += f", the fan curve could not be restarted ( {e} )"
        text += ". The fan control module itself ( rigcontrol_fan_control_win.py ) is used after the next agent restart"
    else:
        text += ", nothing was restarted"
    return 0, text
def translate_linux_command(command):
    """The dashboard asks for logs / config with Ubuntu commands ( tail, journalctl, cat /etc/rigcontrol/..., df, ps ). Answer them from the
    Windows equivalents. None = not one of these, run it as usual. Otherwise ( returncode, output )"""
    c = command.strip()
    if "\n" in c:
        lines = [l.strip() for l in c.splitlines() if l.strip()]
        if len(lines) < 2 or len(lines) > 20 or any(re.match(r"^(?:sudo\s+)?windows\.agent\.update(?:\s+\S+)?$", l, re.I) for l in lines):
            return None
        results = []
        for l in lines:
            r = translate_linux_command(l)
            if r is None:
                return None
            results.append((l, r))
        return max(r[0] for _, r in results), "\n".join(f"$ {l}\n{r[1]}" for l, r in results)
    c = re.sub(r"^sudo\s+", "", c)
    if c.lower() == "windows.agent.update":
        return start_agent_update()
    m = re.match(r"^windows\.agent\.update\s+(https://[A-Za-z0-9.:_/-]+)$", c, re.I)
    if m:
        return start_agent_update(m.group(1))
    m = re.match(r"^windows\.miners\.update(?:\s+restart=([01]))?(?:\s+miners=([A-Za-z0-9._,+-]*))?$", c, re.I)
    if m:
        if not MINER_CONTROL_AVAILABLE:
            return 1, "miner-control is not installed on this worker"
        return miner_control.update_miners(socket.gethostname(), m.group(1) == "1", [x for x in (m.group(2) or "").split(",") if x])
    m = re.match(r"^windows\.tools\.update\s+(rigtune|py-nvtool|fan)(?:\s+(https://[A-Za-z0-9.:_/-]+))?$", c, re.I)
    if m:
        return update_win_tool(m.group(1).lower(), m.group(2))
    m = re.match(r"^windows\.agent\.check(?:\s+(https://[A-Za-z0-9.:_/-]+))?$", c, re.I)
    if m:
        return check_agent_files(m.group(1))
    m = re.match(r"^tail -n (\d+) /run/rigcontrol/(cpu|gpu|aux)_miner\.log$", c)
    if m:
        n, slot = int(m.group(1)), m.group(2)
        out = _tail_file(os.path.join(AGENT_DIR, "logs", f"miner-{slot}.log"), n)
        if out is None and MINER_CONTROL_AVAILABLE:
            out = miner_control.console_tail(slot, n)
        if out is None:
            return 0, f"no output: the {slot} miner is not running ( or its console could not be read ). With MINER_CONSOLE=0 its output is written to logs\\miner-{slot}.log"
        return 0, out
    m = re.match(r"^journalctl -u (.+?) -n (\d+) --no-pager$", c)
    if m:
        unit, n = m.group(1).strip("\"'"), int(m.group(2))
        low = unit.lower()
        if "rigcontrol-agent" in low:
            return 0, "\n".join(list(_LOG_BUFFER)[-n:])
        if "rigcontrol_scheduler" in low:
            lines = [l for l in _LOG_BUFFER if "[Scheduler]" in l]
            return 0, "\n".join(lines[-n:]) or "no scheduler lines yet ( the scheduler logs when it starts and when it applies or ends a schedule )"
        mm = re.search(r"miner-control_(cpu|gpu|aux)", low)
        if mm:
            tag = mm.group(1) + ":"
            lines = [l for l in _LOG_BUFFER if "[MinerControl]" in l and (tag in l or not re.search(r"\[MinerControl\] (cpu|gpu|aux):", l))]
            return 0, "\n".join(lines[-n:]) or "no miner control lines yet"
        return 0, _NA.format(unit)
    m = re.match(r"^(tail|head)\s+-n\s*(\d+)\s+[\"']?(.+?)[\"']?$", c, re.I)
    if m and (not m.group(3).startswith("/") or re.match(r"^[A-Za-z]:", m.group(3))):
        path = m.group(3).replace("/", "\\")
        if not os.path.isabs(path):
            path = os.path.join(AGENT_DIR, path)
        if not os.path.isfile(path):
            return 1, f"{path}: no such file"
        n = max(1, min(5000, int(m.group(2))))
        opt = "-Tail" if m.group(1).lower() == "tail" else "-TotalCount"
        rc, out, err = _powershell(f"Get-Content -LiteralPath '{path.replace(chr(39), chr(39) * 2)}' {opt} {n} -Encoding UTF8", timeout=30)
        return rc, out or err
    m = re.match(r"^(?:cat|type)\s+[\"']?(.+?)[\"']?$", c, re.I)
    if m and not m.group(1).startswith("/") or (m and re.match(r"^[A-Za-z]:", m.group(1))):
        path = m.group(1).replace("/", "\\")
        if not os.path.isabs(path):
            path = os.path.join(AGENT_DIR, path)
        if not os.path.isfile(path):
            return 1, f"{path}: no such file"
        size = os.path.getsize(path)
        with open(path, "rb") as f:
            if size > 200_000:
                f.seek(size - 200_000)
            text = f.read().decode("utf-8", errors="replace").rstrip("\n")
        return 0, (f"[{path}: showing the last 200000 of {size} bytes]\n" if size > 200_000 else "") + text
    if c.lower() in ("windows.agent.update.log", "windows.agent.update-log"):
        return _cat_file(os.path.join(AGENT_DIR, "update.log"))
    m = re.match(r"^cat /etc/rigcontrol/rig-(cpu|gpu|aux)\.json$", c)
    if m:
        return _cat_file(miner_control.rig_file(m.group(1)) if MINER_CONTROL_AVAILABLE else os.path.join(AGENT_DIR, f"rig-{m.group(1)}.json"))
    if c == "cat /etc/rigcontrol/rigcontrol-agent.conf":
        return _cat_file(os.path.join(AGENT_DIR, "rigcontrol_agent.conf"))
    if c == "cat /usr/local/bin/gpu_apply_ocs.sh":
        return _cat_file(miner_control.OC_SCRIPT if MINER_CONTROL_AVAILABLE else os.path.join(AGENT_DIR, "gpu_apply_ocs.sh"))
    m = re.match(r"^cat /etc/(rigcontrol/[\w.-]+|systemd/system/[\w@.-]+|usr/local/bin/[\w.-]+)$", c) or re.match(r"^cat (/usr/local/bin/[\w.-]+)$", c)
    if m:
        return 0, _NA.format(m.group(0)[4:])
    if c == "df -h":
        rc, out, err = _powershell("Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Used -ne $null } | ForEach-Object { '{0,-6} {1,10:N1} GB {2,10:N1} GB free' -f ($_.Name + ':'), (($_.Used + $_.Free)/1GB), ($_.Free/1GB) }")
        return rc, out or err
    m = re.match(r"^ps -eo .* --sort=-pcpu \| head -n (\d+)$", c)
    if m:
        n = int(m.group(1))
        rc, out, err = _powershell(f"Get-Process | Sort-Object CPU -Descending | Select-Object -First {max(1, n - 1)} Id, ProcessName, @{{n='CPU_s';e={{[int]$_.CPU}}}}, @{{n='WS_MB';e={{[int]($_.WorkingSet64/1MB)}}}} | Format-Table -AutoSize | Out-String -Width 200")
        return rc, out or err
    return None
_boot_gate = threading.Event()
_resend_seen = threading.Event()
def _clamp_int(key, default, hi):
    try:
        return max(0, min(hi, int(float(cfg.get(key, str(default))))))
    except Exception:
        return default
MQTT_READY_WAIT_SECONDS = _clamp_int("MQTT_READY_WAIT_SECONDS", 30, 90)
MQTT_CONNECT_WAIT_SECONDS = _clamp_int("MQTT_CONNECT_WAIT_SECONDS", 300, 600)
def _boot_gate_after_connect():
    """Like the Ubuntu agent: after the first MQTT connect, wait for a re-sent ( missed ) command before the miners start"""
    if _boot_gate.is_set():
        return
    if MQTT_READY_WAIT_SECONDS > 0 and _resend_seen.wait(MQTT_READY_WAIT_SECONDS):
        log("Re-sent command finished - starting miner services")
    else:
        log(f"No re-sent command within {MQTT_READY_WAIT_SECONDS}s - starting miner services")
    _boot_gate.set()
def _boot_gate_giveup():
    if not _boot_gate.wait(MQTT_CONNECT_WAIT_SECONDS):
        log(f"No MQTT connection and re-send wait finished within {MQTT_CONNECT_WAIT_SECONDS}s - starting miner services anyway")
        _boot_gate.set()
def _autostart_after_gate():
    _boot_gate.wait()
    miner_control.autostart(socket.gethostname())
def handle_command(raw, via_all=False):
    try:
        return _handle_command(raw, via_all)
    finally:
        _resend_seen.set()
def _handle_command(raw, via_all=False):
    """Handle incoming MQTT commands (same format as Ubuntu version)"""
    global _last_cmd_id
    log(f"Command received RAW: {raw}")
    try:
        data = json.loads(raw)
    except Exception:
        log("Invalid JSON received")
        return
    cmd_id = data.get("id")
    if not cmd_id:
        log("Command ignored: missing id")
        return
    command = data.get("command", "")
    if not command:
        log("Command missing 'command' field")
        return
    if command.strip().lower() == "refresh":
        ok, reason = verify_stream(data, "refresh", cmd_id, command, via_all, quiet=True)
        if not ok:
            log_stream_reject("refresh", cmd_id, reason)
            return
        threading.Thread(target=publish_status, args=("refresh-request",)).start()
        return
    sig_ok, sig_reason = check_command_signature(data, cmd_id, command)
    if not sig_ok:
        log(f"Command REJECTED ({cmd_id}): {sig_reason}")
        mqtt_client.publish(ACK_TOPIC, json.dumps({"id": cmd_id, "rig": RIG_NAME, "timestamp": int(time.time()), "stage": "rejected"}))
        rejected = {"id": cmd_id, "rig": RIG_NAME, "timestamp": int(time.time()), "returncode": 126, "stdout": "", "stderr": f"command rejected: {sig_reason}"}
        mqtt_client.publish(RESP_TOPIC, json.dumps(rejected))
        return
    if cmd_id == _last_cmd_id:
        log(f"Command ignored: repeat of the last command id ({cmd_id})")
        mqtt_client.publish(ACK_TOPIC, json.dumps({"id": cmd_id, "rig": RIG_NAME, "timestamp": int(time.time()), "stage": "duplicate"}))
        log(f"Command ack sent ({cmd_id})")
        return
    _last_cmd_id = cmd_id
    _save_last_cmd_id(cmd_id)
    mqtt_client.publish(ACK_TOPIC, json.dumps({"id": cmd_id, "rig": RIG_NAME, "timestamp": int(time.time()), "stage": "received"}))
    log(f"Command ack sent ({cmd_id})")
    if MINER_CONTROL_AVAILABLE:
        mc_result = None
        try:
            first_line = (command.strip().splitlines() or [""])[0].strip().lower()
            if miner_control.handles_flightsheet(command):
                mc_result = miner_control.apply_flightsheet_command(command, socket.gethostname())
            elif miner_control.handles_service_calls(command):
                mc_result = miner_control.apply_service_calls(command, socket.gethostname())
            elif miner_control.handles_oc_script(command):
                mc_result = miner_control.save_oc_script(command)
            elif miner_control.handles_reset_script(command):
                mc_result = miner_control.save_reset_script(command)
            else:
                if FAN_CONTROL_AVAILABLE:
                    mc_result = fan_control.handle(command)
                if mc_result is None and SCHEDULER_AVAILABLE and scheduler_control.handles(command):
                    mc_result = scheduler_control.handle(command)
                am = re.match(r"^(cpu|gpu|aux)\.api$", first_line) if mc_result is None else None
                if am:
                    mc_result = miner_control.api_call(am.group(1))
                mm = re.match(r"^(cpu|gpu|aux)\.(start|stop|restart)$", first_line) if mc_result is None else None
                if mm:
                    r = miner_control.control(mm.group(1), mm.group(2), socket.gethostname())
                    if r is not None:
                        mc_result = (0, f"{mm.group(1)}: {r}")
                    else:
                        mc_result = (1, f"{mm.group(1)}: no flightsheet has been applied to this slot yet")
        except Exception as e:
            log(f"Miner control error: {e}")
            mc_result = (1, str(e))
        if mc_result is not None:
            mqtt_client.publish(RESP_TOPIC, json.dumps({
                "id": cmd_id, "rig": RIG_NAME, "timestamp": int(time.time()),
                "returncode": mc_result[0], "stdout": mc_result[1], "stderr": "" if mc_result[0] == 0 else mc_result[1],
            }))
            log(f"Command handled by miner control ({cmd_id})")
            threading.Thread(target=publish_status, args=("cmd-run",)).start()
            return
    try:
        tr = translate_linux_command(command)
    except Exception as e:
        tr = (1, f"translating the command failed: {e}")
    if tr is not None:
        mqtt_client.publish(RESP_TOPIC, json.dumps({
            "id": cmd_id, "rig": RIG_NAME, "timestamp": int(time.time()),
            "returncode": tr[0], "stdout": tr[1], "stderr": "" if tr[0] == 0 else tr[1],
        }))
        log(f"Command answered with the Windows equivalent ({cmd_id})")
        return
    if os.path.exists(CMD_SCRIPT):
        try:
            proc = subprocess.run(
                [CMD_SCRIPT],
                input=command,
                capture_output=True,
                text=True,
                shell=True
            )
            response = {
                "id": cmd_id,
                "rig": RIG_NAME,
                "timestamp": int(time.time()),
                "returncode": proc.returncode,
                "stdout": proc.stdout.strip(),
                "stderr": proc.stderr.strip(),
            }
            mqtt_client.publish(RESP_TOPIC, json.dumps(response))
            log(f"Command executed ({cmd_id})")
            threading.Thread(target=publish_status, args=("cmd-run",)).start()
        except Exception as e:
            log(f"Command execution error: {e}")
            response = {
                "id": cmd_id,
                "rig": RIG_NAME,
                "timestamp": int(time.time()),
                "returncode": -1,
                "stdout": "",
                "stderr": str(e)
            }
            mqtt_client.publish(RESP_TOPIC, json.dumps(response))
    else:
        log(f"Command script not found: {CMD_SCRIPT}")
        response = {
            "id": cmd_id,
            "rig": RIG_NAME,
            "timestamp": int(time.time()),
            "returncode": -1,
            "stdout": "",
            "stderr": f"Command script not found: {CMD_SCRIPT}"
        }
        mqtt_client.publish(RESP_TOPIC, json.dumps(response))
# STATS CONTROL HANDLER
def handle_stats_control(raw):
    """Handles incoming MQTT stats_control messages: enables/disables and/or live-tweaks local stats DB settings, persisting to conf."""
    log(f"Stats control message received: {raw}")
    try:
        data = json.loads(raw)
    except Exception:
        log("Invalid JSON in the stats_control settings")
        return
    if not any(k in data for k in ("enabled", "max_history_days", "interval_seconds")):
        log("stats_control message missing 'enabled', 'max_history_days', and 'interval_seconds' - ignoring")
        return
    set_stats_config(
        data.get("enabled"),
        data.get("max_history_days"),
        data.get("interval_seconds"),
    )
    publish_status("stats-control")
# STATS HISTORY REQUEST HANDLER
def mqtt_publish_resilient(topic, payload_str, context):
    """Synchronous MQTT publish with one retry on failure; success only reflects local queuing, not broker acknowledgment."""
    try:
        result = mqtt_client.publish(topic, payload_str)
        if result.rc == mqtt.MQTT_ERR_SUCCESS:
            return True
        log(f"[MQTT] Publish failed for {context} (topic={topic}): rc={result.rc} - retrying in 4s")
    except Exception as e:
        log(f"[MQTT] Publish raised for {context} (topic={topic}): {e} - retrying in 4s")
    time.sleep(4)
    try:
        result = mqtt_client.publish(topic, payload_str)
        if result.rc == mqtt.MQTT_ERR_SUCCESS:
            log(f"[MQTT] Retry succeeded for {context}")
            return True
        log(f"[MQTT] Retry failed for {context}: rc={result.rc} - giving up, response lost")
        return False
    except Exception as e2:
        log(f"[MQTT] Retry raised for {context}: {e2} - giving up, response lost")
        return False
def handle_stats_request(raw):
    """Handles incoming MQTT stats_request messages by reading back locally stored telemetry history and replying on the stats_response topic."""
    log(f"Stats history request received: {raw}")
    try:
        data = json.loads(raw)
    except Exception:
        log("Invalid JSON received on stats_request topic")
        return
    sid = data.get("sid") or data.get("id")
    ok, reason = verify_stream(data, "stats_request", sid, _stats_request_body(data))
    if not ok:
        log(f"Stats request REJECTED ({sid}): {reason}")
        return
    req_id = data.get("id", "unknown")
    try:
        days = float(data.get("days"))
        if not (0 < days < 3650):
            raise ValueError("must be > 0")
        if days == int(days):
            days = int(days)
    except (TypeError, ValueError):
        log(f"stats_request missing/invalid 'days' value: {data.get('days')!r}")
        mqtt_publish_resilient(STATS_RESPONSE_TOPIC, json.dumps({
            "id": req_id,
            "rig": RIG_NAME,
            "error": "missing or invalid 'days' (must be a positive number)",
        }), f"stats error response ({req_id})")
        return
    limit = data.get("limit")
    try:
        limit = int(limit) if limit is not None else None
        if limit is not None and limit < 1:
            limit = None
    except (TypeError, ValueError):
        limit = None
    start_date = data.get("start_date")
    entries = query_stats_history(days, limit, start_date)
    CHUNK_MAX_BYTES = 150_000
    CHUNK_ENVELOPE_BYTES = 512
    chunks = []
    current = []
    current_bytes = CHUNK_ENVELOPE_BYTES
    for entry in entries:
        entry_bytes = len(json.dumps(entry).encode("utf-8")) + 1
        if current and current_bytes + entry_bytes > CHUNK_MAX_BYTES:
            chunks.append(current)
            current = []
            current_bytes = CHUNK_ENVELOPE_BYTES
        current.append(entry)
        current_bytes += entry_bytes
    chunks.append(current)
    total_entries = len(entries)
    chunk_count = len(chunks)
    total_bytes = 0
    log(f"[StatsDB] Sending stats response for {req_id} as {chunk_count} chunk(s): {total_entries} entries")
    for idx, chunk in enumerate(chunks):
        resp = {
            "id": req_id,
            "rig": RIG_NAME,
            "timestamp": int(time.time()),
            "days": days,
            "limit": limit,
            "start_date": start_date,
            "count": total_entries,
            "chunk_index": idx,
            "chunk_count": chunk_count,
            "entries": chunk,
        }
        resp_str = json.dumps(resp)
        total_bytes += len(resp_str.encode("utf-8"))
        mqtt_publish_resilient(STATS_RESPONSE_TOPIC, resp_str, f"stats response ({req_id}) chunk {idx + 1}/{chunk_count}")
        if idx < chunk_count - 1:
            time.sleep(0.02)
    if start_date:
        log(f"Stats history sent: {total_entries} entries covering {days} day(s) from {start_date} ({req_id}) in {chunk_count} chunk(s), {total_bytes} bytes total")
    else:
        log(f"Stats history sent: {total_entries} entries covering last {days} day(s) ({req_id}) in {chunk_count} chunk(s), {total_bytes} bytes total")
# STATS DB PERIODIC SAVE LOOP
def stats_db_periodic_loop():
    """Background thread loop that tops up the local stats DB on its own cadence (STATS_DB_INTERVAL_SECONDS) independent of refresh/cmd-triggered publishes, skipping a cycle if a more recent row already exists."""
    CHECK_EVERY = 5
    while True:
        time.sleep(CHECK_EVERY)
        if not STATS_DB_ENABLED:
            continue
        elapsed = time.time() - _stats_db_last_save
        if elapsed < STATS_DB_INTERVAL_SECONDS:
            continue
        try:
            payload = collect_full_stats()
            payload["event"] = "stats-db-periodic"
            payload["stats_db_enabled"] = STATS_DB_ENABLED
            payload["stats_db_max_history_days"] = STATS_DB_MAX_HISTORY_DAYS
            payload["stats_db_interval_seconds"] = STATS_DB_INTERVAL_SECONDS
            save_stats_locally(payload)
            log(f"[StatsDB] Periodic save ({STATS_DB_INTERVAL_SECONDS}s interval)")
        except Exception as e:
            log(f"[StatsDB] Periodic collection error: {e}")
# MQTT CALLBACKS
def on_connect(client, userdata, flags, reason_code, properties):
    if reason_code == 0:
        log("MQTT connected successfully")
        if not _boot_gate.is_set():
            threading.Thread(target=_boot_gate_after_connect, daemon=True).start()
        threading.Thread(target=publish_check, kwargs={"announce": True}, daemon=True).start()
        client.subscribe(CMD_TOPIC_ALL)
        client.subscribe(CMD_TOPIC_DIRECT)
        client.subscribe(CHECK_TOPIC_ALL)
        client.subscribe(CHECK_TOPIC_DIRECT)
        client.subscribe(SERVER_TOPIC_DIRECT)
        client.subscribe(STATS_REQUEST_TOPIC_DIRECT)
        log(f"Subscribed to: {CMD_TOPIC_ALL}")
        log(f"Subscribed to: {CMD_TOPIC_DIRECT}")
        log(f"Subscribed to: {CHECK_TOPIC_ALL}")
        log(f"Subscribed to: {CHECK_TOPIC_DIRECT}")
        log(f"Subscribed to: {SERVER_TOPIC_DIRECT}")
        log(f"Subscribed to: {STATS_REQUEST_TOPIC_DIRECT}")
    else:
        log(f"Connection failed: {reason_code}")
        if reason_code in (134, 135):
            log("Authentication failed - check username/password")
def on_message(client, userdata, msg):
    topic = msg.topic
    payload = msg.payload.decode(errors="ignore")
    log(f"Message received on {topic}")
    if topic.endswith("/check"):
        try:
            check_data = json.loads(payload) if payload else {}
        except Exception:
            check_data = {}
        if not isinstance(check_data, dict):
            check_data = {}
        ok, reason = verify_stream(check_data, "check", check_data.get("id"), _check_body(check_data), topic == CHECK_TOPIC_ALL, quiet=True)
        if not ok:
            log_stream_reject("check", check_data.get("id"), reason)
            return
        threading.Thread(target=publish_check).start()
        return
    if topic.endswith("/server"):
        threading.Thread(target=handle_server_msg, args=(payload,)).start()
        return
    if topic.endswith("/stats_request"):
        threading.Thread(target=handle_stats_request, args=(payload,)).start()
        return
    if topic.endswith("/cmd"):
        if topic == CMD_TOPIC_ALL and not all_topic_cmd_allowed(payload):
            log("Command on the all topic ignored: only refresh is accepted there")
            return
        threading.Thread(target=handle_command, args=(payload, topic == CMD_TOPIC_ALL)).start()
        return
    log(f"Ignoring message on unexpected topic: {topic}")
def on_disconnect(client, userdata, disconnect_flags, reason_code, properties):
    if reason_code != 0:
        log(f"Unexpected MQTT disconnection ({reason_code}), reconnecting...")
    else:
        log("MQTT disconnected gracefully")
# MAIN
STOP_REQUEST_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "stop.request")
def stop_request_watch():
    """update.bat creates stop.request to stop the agent cleanly: under NSSM the Ctrl+C of net stop does not reach the agent, so the
    service stop always ran into its timeout. The miners keep running ( the next agent run adopts them ). kill-service.bat writes
    "miners" into it: the miners are stopped gracefully first ( Ctrl+C, GPU reset ), they are started again when the agent starts"""
    try:
        os.remove(STOP_REQUEST_FILE)
    except OSError:
        pass
    while True:
        time.sleep(1)
        if os.path.exists(STOP_REQUEST_FILE):
            try:
                with open(STOP_REQUEST_FILE, "r", encoding="utf-8", errors="replace") as f:
                    what = f.read().strip().lower()
            except OSError:
                what = ""
            try:
                os.remove(STOP_REQUEST_FILE)
            except OSError:
                pass
            if what.startswith("miners") and MINER_CONTROL_AVAILABLE:
                log("Stop requested ( stop.request: miners ), stopping the miners gracefully, then the agent exits")
                try:
                    done = miner_control.shutdown_all()
                    log(f"Miners stopped: {', '.join(done) or 'none were running'}")
                except Exception as e:
                    log(f"Stopping the miners failed: {e}")
            else:
                log("Stop requested ( stop.request ), the agent exits now, the miners keep running")
            try:
                mqtt_client.disconnect()
            except Exception:
                pass
            time.sleep(0.5)
            os._exit(0)
TRAY_DIR = os.path.dirname(os.path.abspath(__file__))
def tray_run_request(line):
    """One request of the tray app ( rigcontrol_tray.py ): "cpu|gpu|aux|all" + "." + "stop|restart|start". Like the dashboard's slot commands"""
    slot, _, action = line.strip().lower().partition(".")
    if not MINER_CONTROL_AVAILABLE or action not in ("stop", "restart", "start"):
        log(f"Tray request ignored: {line.strip()}")
        return
    host = socket.gethostname()
    slots = list(getattr(miner_control, "SLOTS", ("cpu", "gpu", "aux"))) if slot == "all" else [slot]
    def one(sl):
        try:
            r = miner_control.control(sl, action, host)
            log(f"Tray request {sl}.{action}: {r if r is not None else 'no flightsheet from this agent for the slot'}")
        except Exception as e:
            log(f"Tray request {sl}.{action} failed: {e}")
    ts = [threading.Thread(target=one, args=(sl,), daemon=True) for sl in slots]
    for t in ts:
        t.start()
    for t in ts:
        t.join(90)
def tray_request_watch():
    """The tray app writes tray-*.request files ( one line each ) into the agent folder, they are run in order and removed"""
    import glob
    for f in glob.glob(os.path.join(TRAY_DIR, "tray-*.request")):
        try:
            os.remove(f)
        except OSError:
            pass
    while True:
        time.sleep(1)
        for f in sorted(glob.glob(os.path.join(TRAY_DIR, "tray-*.request"))):
            try:
                with open(f, "r", encoding="utf-8", errors="replace") as fh:
                    line = fh.readline()
                os.remove(f)
            except OSError:
                continue
            if line.strip():
                threading.Thread(target=tray_run_request, args=(line,), daemon=True).start()
def tray_console_feed():
    """While the tray app has a miner console window open it touches tray-watch-<slot>.flag every 2 s: the console text of that
    miner ( the service runs in session 0, its miner windows can not show on the desktop ) is then written to tray-console-<slot>.txt"""
    while True:
        time.sleep(2)
        try:
            sf = os.path.join(TRAY_DIR, "tray-watch-stats.flag")
            if os.path.exists(sf) and time.time() - os.path.getmtime(sf) < 8:
                publish_status("tray")   # the status popup is open: a fresh pull ( at most every MIN_TELEMETRY_PULL_INTERVAL_SECONDS ), it also writes tray-status.json
        except Exception as e:
            log(f"Tray stats pull: {e}")
        if not MINER_CONTROL_AVAILABLE:
            continue
        for sl in ("cpu", "gpu", "aux"):
            try:
                flag = os.path.join(TRAY_DIR, f"tray-watch-{sl}.flag")
                if not os.path.exists(flag) or time.time() - os.path.getmtime(flag) > 8:
                    continue
                txt = miner_control.console_tail(sl, 60)
                out = os.path.join(TRAY_DIR, f"tray-console-{sl}.txt")
                with open(out + ".tmp", "w", encoding="utf-8") as f:
                    f.write(txt if txt is not None else "( miner not running or its console can not be read )")
                os.replace(out + ".tmp", out)
            except Exception as e:
                log(f"Tray console feed {sl}: {e}")
def main():
    """Main synchronous entry point"""
    global mqtt_client
    log(f"RigControl Sync Agent starting on {RIG_NAME}")
    log(f"Python {sys.version}")
    log(f"Platform: {platform.platform()}")
    try:
        import paho.mqtt.client as mqtt
        log("paho-mqtt library available")
    except ImportError:
        log("ERROR: paho-mqtt not installed. Run: pip install paho-mqtt")
        return
    if not TELEMETRY_AVAILABLE:
        log("WARNING: Telemetry module not available, using basic stats")
    client_id = f"rigcontrol_{RIG_NAME}_{int(time.time())}"
    mqtt_client = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id=client_id, clean_session=True)
    mqtt_client.on_connect = on_connect
    mqtt_client.on_message = on_message
    mqtt_client.on_disconnect = on_disconnect
    if BROKER_USER:
        mqtt_client.username_pw_set(BROKER_USER, BROKER_PASS)
    if USE_AWS and AWS_CERT and AWS_KEY and AWS_CA:
        try:
            import ssl
            mqtt_client.tls_set(
                ca_certs=AWS_CA,
                certfile=AWS_CERT,
                keyfile=AWS_KEY,
                tls_version=ssl.PROTOCOL_TLSv1_2
            )
            log("TLS configured for AWS IoT")
        except Exception as e:
            log(f"TLS configuration failed: {e}")
    elif MQTT_TLS:
        try:
            import ssl
            mqtt_client.tls_set(
                ca_certs=MQTT_CA_FILE or None,
                certfile=MQTT_CLIENT_CERT or None,
                keyfile=MQTT_CLIENT_KEY or None,
                cert_reqs=ssl.CERT_NONE if MQTT_TLS_INSECURE else ssl.CERT_REQUIRED,
            )
            if MQTT_TLS_INSECURE:
                mqtt_client.tls_insecure_set(True)
            log("TLS configured for MQTT broker")
        except Exception as e:
            log(f"TLS configuration failed: {e}")
    threading.Thread(target=stats_db_periodic_loop, daemon=True).start()
    threading.Thread(target=stop_request_watch, daemon=True).start()
    threading.Thread(target=tray_request_watch, daemon=True).start()
    threading.Thread(target=tray_console_feed, daemon=True).start()
    threading.Thread(target=update_task_cleanup, daemon=True).start()
    if MINER_CONTROL_AVAILABLE:
        threading.Thread(target=_autostart_after_gate, daemon=True).start()
        threading.Thread(target=_boot_gate_giveup, daemon=True).start()
    if FAN_CONTROL_AVAILABLE:
        threading.Thread(target=fan_control.autostart, daemon=True).start()
    if SCHEDULER_AVAILABLE:
        threading.Thread(target=scheduler_control.autostart, daemon=True).start()
    while True:
        try:
            log(f"Connecting to MQTT broker at {BROKER_HOST}:{BROKER_PORT}")
            mqtt_client.connect(BROKER_HOST, BROKER_PORT, 60)
            mqtt_client.loop_forever()
        except KeyboardInterrupt:
            log("Shutdown requested by user")
            try:
                mqtt_client.disconnect()
            except Exception:
                pass
            log("The agent exits now, the miners keep running")
            time.sleep(0.3)
            os._exit(0)
        except ConnectionRefusedError:
            log("Connection refused - broker may be down")
            time.sleep(5)
        except Exception as e:
            log(f"MQTT connection error: {e}")
            log("Reconnecting in 5 seconds...")
            time.sleep(5)
if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("\nAgent stopped by user")
        os._exit(0)
    except Exception as e:
        log(f"Fatal error: {e}")
        sys.exit(1)
