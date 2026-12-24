"""RigControl Notifier: a taskbar icon app for any Windows PC. It stays connected to the dashboard like an open browser
tab and opens a popup that stays until it is clicked for: a worker going offline / back online, Action Output messages,
watchdog events ( the Status Log ) and new miner versions. Its refresh menu sets the dashboard's refresh interval only
while the app runs, the original value is put back when the app is closed."""
import base64
import collections
import ctypes
import json
import os
import queue
import re
import ssl
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from ctypes import wintypes

APP_NAME = "RigControl Notifier"
RUN_KEY = r"Software\Microsoft\Windows\CurrentVersion\Run"
INTERVALS = [5, 10, 15, 20, 25, 30, 60, 120]
ALERT_KINDS = [("offline", "Worker offline / online"), ("noreply", "Worker did not reply to a refresh ( early warning )"), ("notice", "Action output messages"), ("watchdog", "Watchdog events"), ("miner", "Miner version updates")]
ALERT_DEFAULT_OFF = {"noreply"}
COLORS = {"bad": "#7a1f1f", "good": "#1f6a3a", "warn": "#7a5f12", "info": "#1f4a7a"}
DIR = os.path.dirname(sys.executable) if getattr(sys, "frozen", False) else os.path.dirname(os.path.abspath(__file__))
ICO_PATH = os.path.join(getattr(sys, "_MEIPASS", DIR), "rigcontrol_notifier.ico")
CFG_DIR = os.path.join(os.environ.get("APPDATA") or os.path.expanduser("~"), "RigControlNotifier")
CFG_PATH = os.path.join(CFG_DIR, "config.json")


# ---------- the password is kept with Windows DPAPI ( only this Windows user can read it ) ----------
class _Blob(ctypes.Structure):
    _fields_ = [("cbData", wintypes.DWORD), ("pbData", ctypes.POINTER(ctypes.c_char))]


def _dpapi(data, protect):
    buf = ctypes.create_string_buffer(data, len(data))
    inp = _Blob(len(data), ctypes.cast(buf, ctypes.POINTER(ctypes.c_char)))
    out = _Blob()
    fn = ctypes.windll.crypt32.CryptProtectData if protect else ctypes.windll.crypt32.CryptUnprotectData
    if not fn(ctypes.byref(inp), None, None, None, None, 0, ctypes.byref(out)):
        raise OSError("DPAPI failed")
    try:
        return ctypes.string_at(out.pbData, out.cbData)
    finally:
        ctypes.windll.kernel32.LocalFree(out.pbData)


def protect_text(text):
    if not text:
        return ""
    try:
        return "dpapi:" + base64.b64encode(_dpapi(text.encode("utf-8"), True)).decode("ascii")
    except Exception:
        return ""


def unprotect_text(text):
    if not text or not text.startswith("dpapi:"):
        return ""
    try:
        return _dpapi(base64.b64decode(text[6:]), False).decode("utf-8")
    except Exception:
        return ""


# ---------- settings ----------
DEFAULT_CFG = {"url": "", "user": "", "password": "", "ignore_cert": False, "open_with_login": True, "start_asleep": True, "mute": False,
               "alerts": {k: k not in ALERT_DEFAULT_OFF for k, _ in ALERT_KINDS}, "seen_miner": [], "hidden_cols": ["Load 1m / 5m / 15m", "Memory", "VRAM"]}


def load_cfg():
    cfg = json.loads(json.dumps(DEFAULT_CFG))
    try:
        with open(CFG_PATH, "r", encoding="utf-8") as f:
            saved = json.load(f)
        for k, v in saved.items():
            if k == "alerts" and isinstance(v, dict):
                cfg["alerts"].update({a: bool(b) for a, b in v.items() if a in cfg["alerts"]})
            elif k in cfg:
                cfg[k] = v
    except Exception:
        pass
    return cfg


def save_cfg(cfg):
    try:
        os.makedirs(CFG_DIR, exist_ok=True)
        tmp = CFG_PATH + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(cfg, f, indent=2)
        os.replace(tmp, CFG_PATH)
    except Exception:
        pass


# ---------- what the status window shows of a worker: the dashboard's Overview columns, same fields and formats ----------
MINER_NAMES = {"miner_bzminer": "BzMiner", "miner_xmrig": "XMRig", "miner_rabid_miner_cpu": "rabid-miner-cpu", "miner_rigel": "Rigel",
               "miner_lolminer": "lolMiner", "miner_srbminer": "SRBMiner", "miner_wildrig": "WildRig", "miner_wildrig_ng": "WildRig-NG",
               "miner_onezerominer": "OneZeroMiner", "miner_gminer": "GMiner", "miner_teamredminer": "TeamRedMiner", "miner_trex": "T-Rex",
               "miner_peakminer": "PeakMiner"}
COLUMNS = ["Name", "CPU", "CPU usage", "Load 1m / 5m / 15m", "Memory", "Uptime", "Core / Mem", "Usage", "Power / limit", "Fan", "VRAM",
           "Core clock", "Offset", "Mem clock", "CPU | GPU | AUX", "D", "Efficiency", "Miner"]


def fmt_hs(v, khz_label="kH/s"):
    for mult, unit in ((1e15, "PH/s"), (1e12, "TH/s"), (1e9, "GH/s"), (1e6, "MH/s"), (1e3, khz_label)):
        if v >= mult:
            return f"{v / mult:.2f} {unit}"
    return f"{v:.0f} H/s"


def _num(v):
    return float(v) if isinstance(v, (int, float)) and not isinstance(v, bool) and v == v else None


def _gv(v):
    """a value the dashboard treats as missing: -1"""
    return None if v is None or v == -1 or v == "-1" else v


def _first(*vals):
    for v in vals:
        v = _gv(v)
        if v is not None:
            return v
    return None


def fmt_share_count(n):
    if not isinstance(n, (int, float)):
        return str(n)
    if abs(n) < 1e6:
        return str(int(n))
    for mult, suf in ((1e12, "T"), (1e9, "B"), (1e6, "M")):
        if abs(n) >= mult:
            return f"{n / mult:.2f}{suf}"
    return str(n)


def fmt_uptime_sys(sec):
    if not sec:
        return "--"
    if sec < 60:
        return "0m"
    d, h, m = int(sec // 86400), int(sec % 86400 // 3600), int(sec % 3600 // 60)
    if d:
        return f"{d}d {h}h" if h else f"{d}d"
    if h:
        return f"{h}h {m}m" if m else f"{h}h"
    return f"{m}m"


def fmt_uptime_short(sec):
    if not sec or sec <= 0:
        return "--"
    sec = int(sec)
    d, h, m = sec // 86400, sec % 86400 // 3600, sec % 3600 // 60
    return f"{d}d {h}h" if d else f"{h}h {m}m" if h else f"{m}m"


def is_cpu_key(k):
    return k in ("miner_xmrig", "miner_rabid_miner_cpu")


def miner_name(key, miner):
    if key in MINER_NAMES:
        return MINER_NAMES[key]
    if isinstance(miner.get("miner"), str) and miner["miner"].strip():
        return miner["miner"]
    return key.replace("miner_", "")


def all_algos(data):
    out = []
    for key, miner in data.items():
        if key.startswith("miner_") and isinstance(miner, dict) and miner.get("status") == "ok" and miner.get("algorithms"):
            for a in miner["algorithms"]:
                if isinstance(a, dict):
                    out.append(dict(a, minerKey=key, minerName=miner_name(key, miner), minerUptime=miner.get("uptime_s") or 0, minerVersion=miner.get("miner_version")))
    return out


def algo_hs(a):
    hs = _num(a.get("hashrate_hs")) or 0.0
    if hs > 0:
        return hs
    return (_num(a.get("cpu_hashrate_hs")) or 0.0) + (_num(a.get("gpu_hashrate_hs")) or 0.0)


def shares_of(algos, kind):
    acc = rej = 0
    for a in algos:
        k = a["minerKey"]
        if kind == "cpu":
            if not (is_cpu_key(k) or (k in ("miner_srbminer", "miner_bzminer") and a.get("mining_type") == "CPU")):
                continue
        elif kind == "gpu":
            if is_cpu_key(k) or (k in ("miner_srbminer", "miner_bzminer") and a.get("mining_type") != "GPU") or (k.startswith("miner_custom_log_") and k != "miner_custom_log_gpu"):
                continue
        elif k != "miner_custom_log_aux":
            continue
        acc += a.get("accepted_shares") or 0
        rej += a.get("rejected_shares") or 0
    return acc, rej


def gpu_power(g):
    for key in ("power_watts", "power_usage", "power", "Power"):
        if g.get(key) is not None:
            v = _num(g.get(key))
            return v if v is not None and v > 0 else 0.0
    pc = g.get("power_consumption")
    if isinstance(pc, dict):
        v = _num(pc.get("watt"))
        return v if v is not None and v > 0 else 0.0
    return 0.0


def gpu_aggregate(data, algos):
    gpus = [g for g in (data.get("gpus") or []) if isinstance(g, dict)]
    # power: the system GPU value, else what the miner reports for that GPU index; miner-only GPUs are added
    miner_power = {}
    for key, miner in data.items():
        if key.startswith("miner_") and isinstance(miner, dict) and miner.get("status") == "ok" and miner.get("algorithms"):
            for i, g in enumerate(miner.get("gpus") or []):
                if isinstance(g, dict):
                    idx = g.get("index", g.get("id", g.get("gpu_id", i)))
                    p = gpu_power(g)
                    if p > 0:
                        miner_power[idx] = miner_power.get(idx, 0.0) + p
    total, used = 0.0, set()
    for i, g in enumerate(gpus):
        idx = g.get("index", i)
        used.add(idx)
        sp = gpu_power(g)
        total += sp if sp > 0 else miner_power.get(idx, 0.0)
    total += sum(v for k, v in miner_power.items() if k not in used)
    if not gpus:
        return {"power": total, "limit": 0.0}
    def mx(vals):
        nums = [float(v) for v in vals if isinstance(v, (int, float)) and not isinstance(v, bool)]
        return max(nums) if nums else None
    offs = []
    for g in gpus:
        v = _num(g.get("coreoffset"))
        if v is not None and v not in offs:
            offs.append(v)
    vram, best = "--", None
    for g in gpus:
        if g.get("vram_used") is not None and g.get("vram_total") is not None and g.get("vram_used") != -1 and g.get("vram_total") != -1:
            used_gb = g["vram_used"] / 1024
            if best is None or used_gb > best:
                best, vram = used_gb, f"{used_gb:.1f} / {g['vram_total'] / 1024:.1f}"
    return {"power": total, "limit": sum(g["power_limit"] for g in gpus if isinstance(g.get("power_limit"), (int, float)) and g["power_limit"] > 0),
            "temp": mx([_first(g.get("temp"), g.get("temperature")) for g in gpus]),
            "mem_temp": mx([_first(g.get("mem_temp"), g.get("memory_temperature")) for g in gpus]),
            "util": mx([_first(g.get("util"), g.get("utilization")) for g in gpus]),
            "fan": mx([_first(g.get("fan_percent"), g.get("fan_speed")) for g in gpus]),
            "core": mx([_first(g.get("sm_clock"), g.get("core_clock")) for g in gpus]),
            "mem": mx([_first(g.get("mem_clock"), g.get("memory_clock")) for g in gpus]),
            "offset": "/".join((f"+{int(v)}" if v > 0 else str(int(v))) for v in offs) if offs else "--", "vram": vram}


def fmt_efficiency(per_w, name):
    if not per_w > 0:
        return "--"
    rate = fmt_hs(per_w).strip() if per_w >= 1 else f"{per_w:.2f} H/s"
    return f"{rate}/W {name or ''}".strip()


def miner_text(algos):
    """The Miner column: one rate per miner ( CPU miners first ), like the dashboard"""
    by = {}
    for a in algos:
        e = by.setdefault((a["minerName"], a.get("minerVersion")), {"name": a["minerName"], "hs": 0.0, "cpu": []})
        e["hs"] += algo_hs(a)
        e["cpu"].append(a.get("mining_type") == "CPU")
    items = sorted(by.values(), key=lambda e: 0 if e["cpu"] and any(e["cpu"]) else 1)
    parts = []
    for e in items:
        if e["hs"] > 0:
            parts.append(f"{e['hs'] / 1e3:.1f} kH/s XMRig" if e["name"] == "XMRig" else f"{fmt_hs(e['hs'])} {e['name']}")
    return " | ".join(parts)


def share_tag(acc, rej):
    rate = rej / (acc + rej) if (acc + rej) else 0
    return "good" if rate == 0 else "warn" if rate < 0.05 else "bad"


def overview_cells(name, info, online):
    """One worker as the dashboard Overview columns: {column: [( text, tag ), ...]}"""
    data = info.get("data") if isinstance(info, dict) and isinstance(info.get("data"), dict) else {}
    algos = all_algos(data)
    agg = gpu_aggregate(data, algos)
    dash = [("--", "dim")]

    def txt(t, tag=""):
        return [(t, tag)]

    def temp(v):
        return f"{v:.0f}\u00b0C" if isinstance(v, (int, float)) else "--"
    cpu_t = _num(data.get("cpu_temp"))
    use = data.get("cpu_usage")
    load = data.get("load") if isinstance(data.get("load"), dict) else {}
    mem = data.get("memory") if isinstance(data.get("memory"), dict) else {}
    memory = f"{mem['used_mb'] / 1024:.1f} / {mem['total_mb'] / 1024:.1f} GB" if mem.get("total_mb") and mem.get("used_mb") is not None else "--"
    power = agg["power"]
    power_txt = (f"{power:.0f} / {agg['limit']:.0f} W" if agg["limit"] > 0 else f"{power:.0f} W") if power > 0 else "--"

    def val(v, suffix):
        return "--" if v is None else f"{v:.0f}{suffix}"
    svc_cells = []
    for kind, key, label in (("cpu", "cpu_service", "CPU"), ("gpu", "gpu_service", "GPU"), ("aux", "aux_service", "AUX")):
        acc, rej = shares_of(algos, kind)
        if acc > 0 or rej > 0:
            svc_cells.append((f"{fmt_share_count(acc)}/{fmt_share_count(rej)}", share_tag(acc, rej)))
        else:
            sv = data.get(key) if isinstance(data.get(key), dict) else {}
            svc_cells.append((label, ("warn" if sv.get("mc_mode") == "waiting" else "good") if sv.get("state") == "active" else "bad"))
    cells = []
    for i, c in enumerate(svc_cells):
        if i:
            cells.append(("|", "dim"))
        cells.append(c)
    docker = [c for c in (data.get("docker") or []) if isinstance(c, dict)]
    miner_str = miner_text(algos)
    no_stats = bool(docker) and not miner_str and not data.get("exclude_from_totals")
    first_up = fmt_uptime_short(docker[0].get("uptime_seconds")) if docker else "--"
    more = lambda n: f" +{n - 1}" if n > 1 else ""
    images = list(dict.fromkeys(c.get("image") for c in docker if c.get("image")))
    gpu_algos = [a for a in algos if not (is_cpu_key(a["minerKey"]) or a.get("mining_type") == "CPU" or (a["minerKey"].startswith("miner_custom_log_") and a["minerKey"] != "miner_custom_log_gpu"))]
    names = list(dict.fromkeys(str(a.get("algorithm") or "--") for a in gpu_algos if str(a.get("algorithm") or "--") != "--"))
    single_hs = sum((_num(a.get("gpu_hashrate_hs")) or 0.0) or (_num(a.get("hashrate_hs")) or 0.0) for a in gpu_algos)
    eff = fmt_efficiency(single_hs / power, names[0]) if len(names) == 1 and single_hs > 0 and power > 0 else "--"
    if no_stats:
        eff = (docker[0].get("name") or "") + (f" ({first_up})" if first_up != "--" else "") + more(len(docker))
        miner_str = (images[0] if images else "") + more(len(images))
    return {"Name": txt(name, "" if online else "bad"),
            "CPU": txt(temp(cpu_t)), "CPU usage": txt("--" if use in (None, "--", "") else f"{use}%"),
            "Load 1m / 5m / 15m": txt(" / ".join(str(load.get(k, "--")) for k in ("1m", "5m", "15m"))),
            "Memory": txt(memory), "Uptime": txt(fmt_uptime_sys(data.get("system_uptime_seconds"))),
            "Core / Mem": txt(f"{temp(agg.get('temp'))} / {temp(agg.get('mem_temp'))}"),
            "Usage": txt(val(agg.get("util"), "%")), "Power / limit": txt(power_txt), "Fan": txt(val(agg.get("fan"), "%")),
            "VRAM": txt(agg.get("vram", "--") + (" GB" if agg.get("vram", "--") != "--" else "")),
            "Core clock": txt(val(agg.get("core"), " MHz")), "Offset": txt(str(agg.get("offset", "--"))), "Mem clock": txt(val(agg.get("mem"), " MHz")),
            "CPU | GPU | AUX": cells, "D": txt(str(len(docker))), "Efficiency": txt(eff), "Miner": txt(miner_str, "good" if miner_str else "")}


# ---------- the dashboard connection and the alert logic ( no GUI in here ) ----------
class Core:
    def __init__(self, cfg, emit):
        self.cfg = cfg
        self.emit = emit                # emit(kind, level, title, body): the GUI shows the popup
        self.lock = threading.RLock()
        self.rigs = {}                  # name -> {"online": bool, "updated": ts}
        self.container_images = {}      # ( worker, container name ) -> image, for the restart lists
        self.rig_info = {}              # name -> the worker's last snapshot entry ( telemetry )
        self.data_ts = {}               # name -> when this app last saw new telemetry of it
        self.snap_ts = 0.0              # when the last snapshot came
        self.view_rev = 0               # +1 on every change the status window shows ( snapshot, miner updates, alerts ): it redraws when this changes
        self.rig_known = False          # first snapshot of this connection seen
        self.conn_ts = 0.0              # when the first snapshot of this connection came
        self.noreply = {}               # worker -> True once alerted / False while waiting: it did not answer the refresh
        self.miner = []                 # [{"name","latest","workers":[...]}]
        self.recent = []                # last alerts: (time, level, title)
        self.connected = False
        self.state_text = "Not connected"
        self.base_interval = None       # the dashboard's own refresh interval, put back at exit
        self.sleeping = False           # Sleep: no connection to the dashboard, so it counts no open dashboard from this app
        self.sleep_interval = None      # the interval this app had set, put back when it wakes
        self.full_refresh = None        # the server setting: full refresh ( True ) or only the offline ping ( False ) with no dashboard open
        self.applied = None             # interval set by this app, None = the dashboard's own
        self.can_write = True
        self.seen_notice = set()
        self.stop = False
        self.ws = None
        self.log = collections.deque(maxlen=800)    # ( number, time, text ): what the app received and what it did with it
        self.log_n = 0
        self._snap_last = ""
        self._snap_ts = 0.0
        self._keys_seen = set()
        self.generation = 0

    # --- http ---
    def _ctx(self):
        if self.cfg.get("ignore_cert"):
            c = ssl.create_default_context()
            c.check_hostname = False
            c.verify_mode = ssl.CERT_NONE
            return c
        return None

    def _auth_header(self):
        user = self.cfg.get("user") or ""
        pw = unprotect_text(self.cfg.get("password") or "")
        if not user and not pw:
            return None
        return "Basic " + base64.b64encode(f"{user}:{pw}".encode("utf-8")).decode("ascii")

    def base_url(self):
        return (self.cfg.get("url") or "").strip().rstrip("/")

    def browser_url(self):
        """the address for 'Open dashboard in browser': with the user and password in the link when that setting is on ( the default ),
        so the browser does not ask for the login. Chrome / Edge strip it from the address bar and keep the login for the site"""
        url = self.base_url() + "/"
        user = self.cfg.get("user") or ""
        pw = unprotect_text(self.cfg.get("password") or "")
        if not self.cfg.get("open_with_login", True) or not (user or pw) or not self.base_url():
            return url
        u = urllib.parse.urlsplit(url)
        host = u.netloc.rsplit("@", 1)[-1]
        return urllib.parse.urlunsplit((u.scheme, f"{urllib.parse.quote(user, safe='')}:{urllib.parse.quote(pw, safe='')}@{host}", u.path, u.query, u.fragment))

    def http(self, path, payload=None, timeout=10):
        req = urllib.request.Request(self.base_url() + path, method="POST" if payload is not None else "GET")
        h = self._auth_header()
        if h:
            req.add_header("Authorization", h)
        data = None
        if payload is not None:
            data = json.dumps(payload).encode("utf-8")
            req.add_header("Content-Type", "application/json")
        with urllib.request.urlopen(req, data=data, timeout=timeout, context=self._ctx()) as r:
            return json.loads(r.read().decode("utf-8") or "{}")

    def ws_url(self):
        u = urllib.parse.urlparse(self.base_url())
        scheme = "wss" if u.scheme == "https" else "ws"
        return f"{scheme}://{u.netloc}{u.path.rstrip('/')}/ws"

    # --- refresh interval ( this app only, the dashboard's own value is restored at exit ) ---
    def set_interval(self, seconds):
        """seconds: a number, or None for the dashboard's own value. Returns an error text or ''"""
        if seconds is None:
            target = self.base_interval
            if target is None:
                self.applied = None
                return ""
        else:
            target = seconds
        try:
            self.http("/api/set-interval", {"interval_seconds": float(target)})
        except urllib.error.HTTPError as e:
            if e.code in (401, 403):
                self.can_write = False
                return "The dashboard does not allow changes from this connection ( view only ). Use the LAN address of the dashboard."
            return f"The dashboard answered {e.code}"
        except Exception as e:
            return f"Could not reach the dashboard: {e}"
        self.applied = None if seconds is None else float(seconds)
        return ""

    def set_sleep(self, on):
        """Sleep: restore the dashboard refresh, close the connection, stay off until woken. Returns an error text or ''"""
        if on == self.sleeping:
            return ""
        if on:
            self.sleep_interval = self.applied
            self.sleeping = True
            self.restore_interval()
            self.note("sleeping: connection to the dashboard closed")
            try:
                if self.ws:
                    self.ws.close()
            except Exception:
                pass
            self.rig_known = False
            self.connected = False
            self.state_text = "Sleeping ( not connected to the dashboard )"
            return ""
        self.sleeping = False
        self.note("awake: connecting to the dashboard again")
        self.reconnect()
        return ""

    def set_full_refresh(self, enabled):
        """the server setting for no dashboard open: full refresh, or only the offline ping. Returns an error text or ''"""
        try:
            self.http("/api/set-full-refresh", {"enabled": bool(enabled)})
        except urllib.error.HTTPError as e:
            if e.code in (401, 403):
                return "The dashboard does not allow changes from this connection ( view only ). Use the LAN address of the dashboard."
            return f"The dashboard answered {e.code}"
        except Exception as e:
            return f"Could not reach the dashboard: {e}"
        self.full_refresh = bool(enabled)
        self.note(f"server setting changed: no dashboard open uses {'full refresh' if enabled else 'only the offline ping'}")
        return ""

    def restore_interval(self):
        if self.applied is not None and self.base_interval is not None:
            try:
                self.http("/api/set-interval", {"interval_seconds": float(self.base_interval)}, timeout=5)
            except Exception:
                pass
            self.applied = None

    # --- log ---
    def note(self, text):
        with self.lock:
            self.log_n += 1
            self.log.append((self.log_n, time.time(), text))

    # --- alerts ---
    def alert(self, kind, level, title, body, action=None):
        with self.lock:
            self.recent.append((time.time(), level, title))
            del self.recent[:-30]
            self.view_rev += 1
        if self.cfg.get("mute"):
            self.note(f"ALERT muted ( all alerts muted ): {title}")
            return
        if not self.cfg.get("alerts", {}).get(kind, True):
            self.note(f"ALERT off ( {kind} is switched off ): {title}")
            return
        self.note(f"ALERT popup: {title}")
        self.emit(kind, level, title, body, action)

    def handle(self, msg):
        """One message from the dashboard's websocket"""
        if not isinstance(msg, dict):
            return
        handled = {"ts", "fail", "timestamp"}      # extras that travel with the messages below
        if "rigs" in msg and isinstance(msg["rigs"], dict):
            handled.add("rigs")
            self._snapshot_note(msg["rigs"])
            self._rigs(msg["rigs"])
        if msg.get("action_notice"):
            handled.add("action_notice")
            self.note(f"action_notice{' ( failed )' if msg.get('fail') else ''}: {str(msg.get('action_notice'))[:200]}")
            self._notice(msg)
        if "miner_updates" in msg:
            handled.add("miner_updates")
            ups = (msg.get("miner_updates") or {}).get("updates") if isinstance(msg.get("miner_updates"), dict) else None
            self.note(f"miner_updates: {len(ups or [])} miner{'s' if len(ups or []) != 1 else ''} behind" + (": " + ", ".join(f"{u.get('name')} {u.get('latest')}" for u in ups if isinstance(u, dict)) if ups else ""))
            self._miner(msg.get("miner_updates"))
        if isinstance(msg.get("status_log_event"), dict):
            handled.add("status_log_event")
            ev = msg["status_log_event"]
            self.note(f"status_log_event: {str(ev.get('title') or '')[:200]}" + ( "   ( command reply, not an alert )" if "[HISTORY]" in str(ev.get("title") or "") else ""))
            self._status_event(ev)
        if msg.get("interval_changed"):
            handled.add("interval_changed")
            self.note(f"interval_changed: {msg.get('old_interval')} -> {msg.get('new_interval')} s")
            try:
                new = float(msg.get("new_interval"))
            except Exception:
                return
            if self.applied is None or abs(new - self.applied) > 0.01:
                self.base_interval = new     # somebody else changed it: that is now the dashboard's own value
                self.applied = None

        for k in msg:
            if k not in handled and k not in self._keys_seen:
                self._keys_seen.add(k)
                self.note(f"{k}: received, not used by this app ( shown once )")

    def _snapshot_note(self, rigs):
        """The worker snapshot comes every few seconds: it is logged when it changes and once a minute"""
        n = len(rigs)
        off = [k for k, v in rigs.items() if isinstance(v, dict) and (not v.get("online", True) or (isinstance(v.get("data"), dict) and v["data"].get("offline")))]
        nod = [k for k, v in rigs.items() if isinstance(v, dict) and isinstance(v.get("data"), dict) and v["data"].get("no_data") and k not in off]
        text = f"rigs snapshot: {n} workers, {len(off)} offline" + (f" ( {', '.join(sorted(off))} )" if off else "") + f", {len(nod)} without fresh data" + (f" ( {', '.join(sorted(nod))} )" if nod else "")
        now = time.time()
        if text != self._snap_last or now - self._snap_ts > 60:
            self._snap_last, self._snap_ts = text, now
            self.note(text)

    def _rigs(self, rigs):
        first = not self.rig_known
        went_off, came_on, replied = [], [], []
        with self.lock:
            now_ts = time.time()
            self.snap_ts = now_ts
            self.view_rev += 1
            if first:
                self.conn_ts = now_ts
                self.noreply = {}
            for name, info in rigs.items():
                if not isinstance(info, dict):
                    continue
                data = info.get("data") if isinstance(info.get("data"), dict) else {}
                online = bool(info.get("online", True)) and not data.get("offline")
                old_info = self.rig_info.get(name)
                if not data.get("no_data") and not data.get("offline") and (old_info is None or old_info.get("updated") != info.get("updated") or name not in self.data_ts):
                    self.data_ts[name] = now_ts
                if not data.get("no_data") and not data.get("offline"):
                    self.rig_info[name] = info
                elif name in self.rig_info:
                    self.rig_info[name] = dict(self.rig_info[name], online=online)
                if online and data.get("no_data"):
                    self.noreply.setdefault(name, False)
                elif name in self.noreply:
                    if self.noreply.pop(name) and online:
                        replied.append(name)
                old = self.rigs.get(name)
                self.rigs[name] = {"online": online, "updated": info.get("updated") or 0}
                if old is None:
                    if not online:
                        went_off.append(name)
                elif old["online"] and not online:
                    went_off.append(name)
                elif not old["online"] and online:
                    came_on.append(name)
            self.rig_known = True
        if first and went_off:
            self.alert("offline", "bad", f"{len(went_off)} worker{'s' if len(went_off) != 1 else ''} offline", ", ".join(sorted(went_off)))
        else:
            for n in went_off:
                self.alert("offline", "bad", f"{n} is offline", "No telemetry from this worker for longer than the offline threshold.")
        for n in came_on:
            self.alert("offline", "good", f"{n} is back online", "The worker is reporting again.")
        for n in replied:
            self.alert("noreply", "good", f"{n} replied again", "The worker answered a refresh.")
        self.check_noreply()

    def overview(self):
        """Rows for the status window: offline workers first, then by name"""
        with self.lock:
            rows = [(name, st["online"], overview_cells(name, self.rig_info.get(name) or {}, st["online"])) for name, st in self.rigs.items()]
        rows.sort(key=lambda r: (r[1], r[0].lower()))
        return rows

    def restart_targets(self, kinds, only_behind=True, include_waiting=False):
        """{worker: [kind, ...]}: the workers whose CPU / GPU miner service is active and has a miner running ( miner-control not waiting ).
        only_behind: only the workers listed in the miner updates"""
        with self.lock:
            behind = {str(w.get("rig")) for u in self.miner for w in (u.get("workers") or []) if isinstance(w, dict)}
            out = {}
            for name, st in self.rigs.items():
                if not st["online"] or (only_behind and name not in behind):
                    continue
                data = (self.rig_info.get(name) or {}).get("data")
                if not isinstance(data, dict):
                    continue
                for kind in kinds:
                    sv = data.get(f"{kind}_service")
                    if isinstance(sv, dict) and sv.get("state") == "active" and (include_waiting or sv.get("mc_mode") != "waiting"):
                        out.setdefault(name, []).append(kind)
        return out

    def container_label(self, rig, names):
        """name ( image ) for each container, for the lists shown to the user"""
        return ", ".join(f"{n} ( {self.container_images[(rig, n)]} )" if self.container_images.get((rig, n)) else n for n in names)

    def container_targets(self, only_behind=True, kinds=("cpu", "gpu")):
        """EXPERIMENTAL. {worker: [container names]}: Linux workers that mine from a container: online, miner stats reported, no native CPU / GPU miner
        service running ( not active, or miner-control waiting ) and containers listed. A worker without miner stats is a rental, left alone"""
        ok_name = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_.-]*$")
        with self.lock:
            behind = {str(w.get("rig")) for u in self.miner for w in (u.get("workers") or []) if isinstance(w, dict)}
            out = {}
            for name, st in self.rigs.items():
                if not st["online"] or (only_behind and name not in behind):
                    continue
                data = (self.rig_info.get(name) or {}).get("data")
                if not isinstance(data, dict) or str(data.get("platform") or "").lower() == "windows":
                    continue
                native = any(isinstance(data.get(f"{k}_service"), dict) and data[f"{k}_service"].get("state") == "active" and data[f"{k}_service"].get("mc_mode") != "waiting" for k in ("cpu", "gpu", "aux"))
                if native or not all_algos(data):
                    continue
                names = []
                for c in (data.get("docker") or []):
                    if not isinstance(c, dict) or not ok_name.match(str(c.get("name") or "")):
                        continue
                    # same rule as the dashboard: xmrig / rabid-miner-cpu in image or name = CPU container, every other = GPU
                    kind = "cpu" if re.search(r"xmrig|rabid-miner-cpu", f"{c.get('image') or ''} {c.get('name') or ''}", re.I) else "gpu"
                    if kind in kinds:
                        names.append(str(c.get("name")))
                        self.container_images[(name, str(c.get("name")))] = str(c.get("image") or "")
                if names:
                    out[name] = names
        return out

    def send_containers(self, targets):
        """EXPERIMENTAL: sudo docker restart <names> on each worker. Returns ( sent, error text )"""
        sent = 0
        for rig, names in sorted(targets.items()):
            try:
                self.http("/command", {"rigs": [rig], "command": "sudo docker restart " + " ".join(names)})
            except urllib.error.HTTPError as e:
                if e.code in (401, 403):
                    return sent, "The dashboard does not allow commands from this connection ( view only ). Use the LAN address of the dashboard."
                return sent, f"The dashboard answered {e.code}"
            except Exception as e:
                return sent, f"Could not reach the dashboard: {e}"
            sent += len(names)
            self.note(f"command docker restart sent to {rig}: {', '.join(names)}")
        return sent, ""

    def online_workers(self):
        with self.lock:
            return sorted(n for n, st in self.rigs.items() if st["online"])

    def send_power(self, rigs, command):
        """command: 'reboot now' / 'shutdown now', the same text the dashboard buttons send. Returns ( sent, error text )"""
        try:
            self.http("/command", {"rigs": sorted(rigs), "command": command})
        except urllib.error.HTTPError as e:
            if e.code in (401, 403):
                return 0, "The dashboard does not allow commands from this connection ( view only ). Use the LAN address of the dashboard."
            return 0, f"The dashboard answered {e.code}"
        except Exception as e:
            return 0, f"Could not reach the dashboard: {e}"
        self.note(f"command {command} sent to: {', '.join(sorted(rigs))}")
        return len(rigs), ""

    def service_waiting(self, name, kind):
        """True when the service is active but miner-control waits ( for a container )"""
        with self.lock:
            sv = ((self.rig_info.get(name) or {}).get("data") or {}).get(f"{kind}_service")
        return isinstance(sv, dict) and sv.get("mc_mode") == "waiting"

    def miner_detail(self, name):
        """the Miner column text of one worker, like the dashboard Overview"""
        with self.lock:
            info = self.rig_info.get(name) or {}
        try:
            cells = overview_cells(name, info, True).get("Miner") or []
            return cells[0][0] if cells and cells[0][0] != "--" else ""
        except Exception:
            return ""

    def send_restart(self, targets, action="restart"):
        """targets from restart_targets(): sends cpu.restart / gpu.restart ( or .stop ) like the dashboard buttons. Returns ( sent, error text )"""
        by_kind = {}
        for rig, kinds in targets.items():
            for k in kinds:
                by_kind.setdefault(k, []).append(rig)
        sent = 0
        for kind, rigs in sorted(by_kind.items()):
            try:
                self.http("/command", {"rigs": sorted(rigs), "command": f"{kind}.{action}"})
            except urllib.error.HTTPError as e:
                if e.code in (401, 403):
                    return sent, "The dashboard does not allow commands from this connection ( view only ). Use the LAN address of the dashboard."
                return sent, f"The dashboard answered {e.code}"
            except Exception as e:
                return sent, f"Could not reach the dashboard: {e}"
            sent += len(rigs)
            self.note(f"command {kind}.{action} sent to: {', '.join(sorted(rigs))}")
        return sent, ""

    def check_noreply(self):
        """A worker the server has no fresh data of ( it missed a refresh ) is reported once, before it counts as offline.
        The first refresh interval after connecting is not counted: the workers have not had time to answer yet."""
        if not self.rig_known or not self.noreply:
            return
        iv = self.applied if self.applied is not None else (self.base_interval or 10)
        if time.time() < self.conn_ts + float(iv) + 3:
            return
        with self.lock:
            late = sorted(n for n, done in self.noreply.items() if not done)
            for n in late:
                self.noreply[n] = True
        for n in late:
            self.alert("noreply", "warn", f"{n} did not reply to the refresh", "No fresh data from this worker, it is not offline yet.")

    def _notice(self, msg):
        key = (msg.get("ts"), msg.get("action_notice"))
        if key in self.seen_notice:
            self.note("   ignored: already seen")
            return
        self.seen_notice.add(key)
        if not self.rig_known:
            self.note("   ignored: history the server resends on connect")
            return                      # the notices the server resends when a dashboard connects are history
        fail = bool(msg.get("fail"))
        self.alert("notice", "bad" if fail else "info", "Action output", str(msg.get("action_notice")))

    def _status_event(self, ev):
        title = str(ev.get("title") or "")
        if "[HISTORY]" in title or not self.rig_known:
            return
        level = "bad" if "[CRITICAL]" in title else "warn"
        self.alert("watchdog", level, f"Watchdog: {ev.get('rig') or 'worker'}", title)

    def _miner(self, payload):
        ups = []
        if isinstance(payload, dict):
            ups = [u for u in (payload.get("updates") or []) if isinstance(u, dict)]
        with self.lock:
            self.view_rev += 1
            self.miner = ups
            seen = set(self.cfg.get("seen_miner") or [])
            fresh = []
            for u in ups:
                key = f"{u.get('name')}={u.get('latest')}"
                if key not in seen:
                    seen.add(key)
                    fresh.append(u)
            self.cfg["seen_miner"] = sorted(seen)[-200:]
        if fresh:
            save_cfg(self.cfg)
            for u in fresh:
                workers = ", ".join(str(w.get("rig")) for w in (u.get("workers") or []) if isinstance(w, dict))
                self.alert("miner", "warn", f"Miner update: {u.get('name')} {u.get('latest')}", f"Workers behind: {workers or 'none listed'}", action="restart")

    # --- websocket loop ---
    def start(self):
        self.generation += 1
        gen = self.generation
        threading.Thread(target=self._run, args=(gen,), daemon=True).start()

    def reconnect(self):
        self.generation += 1
        try:
            if self.ws:
                self.ws.close()
        except Exception:
            pass
        self.start()

    def shutdown(self):
        self.stop = True
        self.generation += 1
        self.restore_interval()
        try:
            if self.ws:
                self.ws.close()
        except Exception:
            pass

    def _run(self, gen):
        try:
            import websocket        # websocket-client
        except Exception:
            self.state_text = "Missing package: websocket-client"
            return
        wait = 5
        while not self.stop and gen == self.generation:
            if self.sleeping:
                self.state_text = "Sleeping ( not connected to the dashboard )"
                time.sleep(1)
                continue
            if not self.base_url():
                self.state_text = "Set the dashboard address in Settings"
                time.sleep(2)
                continue
            try:
                self.state_text = "Connecting..."
                cfgj = self.http("/api/config")
                if self.base_interval is None or self.applied is None:
                    try:
                        self.base_interval = float(cfgj.get("broadcast_interval"))
                    except Exception:
                        pass
                self.can_write = not cfgj.get("view_only", False)
                if isinstance(cfgj.get("full_refresh"), bool):
                    self.full_refresh = cfgj["full_refresh"]
                hdr = []
                h = self._auth_header()
                if h:
                    hdr.append("Authorization: " + h)
                opts = {"cert_reqs": ssl.CERT_NONE, "check_hostname": False} if self.cfg.get("ignore_cert") else {}
                self.rig_known = False
                self.seen_notice = set()

                def on_open(ws):
                    self.connected = True
                    self.state_text = "Connected"
                    self.note(f"connected to {self.ws_url()}")
                    if self.sleep_interval is not None:
                        iv_back, self.sleep_interval = self.sleep_interval, None
                        threading.Thread(target=lambda: self.set_interval(iv_back), daemon=True).start()
                    wait_reset()

                def on_message(ws, text):
                    try:
                        self.handle(json.loads(text))
                    except Exception:
                        pass

                def wait_reset():
                    nonlocal wait
                    wait = 5
                self.ws = websocket.WebSocketApp(self.ws_url(), header=hdr, on_open=on_open, on_message=on_message)
                self.ws.run_forever(sslopt=opts, ping_interval=30, ping_timeout=10)
            except urllib.error.HTTPError as e:
                self.state_text = "Login refused ( check the user and password )" if e.code == 401 else f"Dashboard answered {e.code}"
            except Exception as e:
                self.state_text = f"Not connected: {str(e)[:80]}"
            self.note("connection closed" if self.connected else f"not connected: {self.state_text}")
            self.connected = False
            if self.stop or gen != self.generation:
                break
            if self.rig_known or self.connected:
                self.state_text = "Connection lost, trying again"
            for _ in range(int(wait * 2)):
                if self.stop or gen != self.generation:
                    break
                time.sleep(0.5)
            wait = min(60, wait * 2)


# ---------- Windows: startup entry, single copy ----------
def startup_base():
    if getattr(sys, "frozen", False):
        return f'"{sys.executable}"'
    pyw = sys.executable.replace("python.exe", "pythonw.exe")
    return f'"{pyw}" "{os.path.abspath(__file__)}"'


def startup_command():
    """what Windows runs at sign in: the app with --startup, so it knows Windows started it ( "Start with sleep on" applies only then )"""
    return startup_base() + " --startup"


def startup_entry():
    try:
        import winreg
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, RUN_KEY) as k:
            return str(winreg.QueryValueEx(k, APP_NAME)[0])
    except Exception:
        return ""


def startup_enabled():
    try:
        import winreg
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, RUN_KEY) as k:
            winreg.QueryValueEx(k, APP_NAME)
        return True
    except Exception:
        return False


def set_startup(on):
    import winreg
    with winreg.OpenKey(winreg.HKEY_CURRENT_USER, RUN_KEY, 0, winreg.KEY_SET_VALUE) as k:
        if on:
            winreg.SetValueEx(k, APP_NAME, 0, winreg.REG_SZ, startup_command())
        else:
            try:
                winreg.DeleteValue(k, APP_NAME)
            except FileNotFoundError:
                pass


_mutex = None


def already_running():
    global _mutex
    try:
        _mutex = ctypes.windll.kernel32.CreateMutexW(None, False, "Local\\RigControlNotifierApp")
        return ctypes.windll.kernel32.GetLastError() == 183
    except Exception:
        return False


def work_area():
    r = wintypes.RECT()
    try:
        ctypes.windll.user32.SystemParametersInfoW(0x30, 0, ctypes.byref(r), 0)    # SPI_GETWORKAREA
        return r.left, r.top, r.right, r.bottom
    except Exception:
        return 0, 0, 1920, 1040


# ---------- the GUI ----------
def run_app():
    import tkinter as tk
    import webbrowser
    import pystray
    from PIL import Image, ImageDraw

    if already_running():
        return
    cfg = load_cfg()
    ui = queue.Queue()
    root = tk.Tk()
    root.withdraw()
    icon_seen = {"x": None, "y": None}
    status_win = {"w": None}

    def beep():
        try:
            import winsound
            winsound.MessageBeep(winsound.MB_ICONEXCLAMATION)
        except Exception:
            pass

    def icon_rect():
        """screen rect of the tray icon ( left, top, right, bottom ) or None ( pystray's window handle and icon id )"""
        try:
            class GUID(ctypes.Structure):
                _fields_ = [("a", ctypes.c_ulong), ("b", ctypes.c_ushort), ("c", ctypes.c_ushort), ("d", ctypes.c_ubyte * 8)]

            class NID(ctypes.Structure):
                _fields_ = [("cbSize", wintypes.DWORD), ("hWnd", wintypes.HWND), ("uID", wintypes.UINT), ("guidItem", GUID)]
            nid = NID(ctypes.sizeof(NID), icon._hwnd, id(icon), GUID())
            r = wintypes.RECT()
            if ctypes.windll.shell32.Shell_NotifyIconGetRect(ctypes.byref(nid), ctypes.byref(r)) != 0:
                return None
            return r.left, r.top, r.right, r.bottom
        except Exception:
            return None

    def hook_mouse(ic):
        """the cursor moving over the icon sends the tray window WM_MOUSEMOVE ( 0x200 ): pystray ignores it, this notes where the icon is"""
        try:
            from pystray._util import win32 as pw
            orig = ic._message_handlers[pw.WM_NOTIFY]

            def handler(wparam, lparam):
                if lparam in (0x200, 0x201, 0x205):
                    pt = wintypes.POINT()
                    ctypes.windll.user32.GetCursorPos(ctypes.byref(pt))
                    icon_seen["x"], icon_seen["y"] = pt.x, pt.y
                return orig(wparam, lparam)
            ic._message_handlers[pw.WM_NOTIFY] = handler
        except Exception:
            pass

    def anchor_x():
        rc = icon_rect()
        if rc:
            return (rc[0] + rc[2]) // 2
        return icon_seen["x"]

    def place_above_icon(win, w, h):
        """a window of w x h just above the tray icon ( 45 px over the work area bottom, clear of the hover title ), clamped to the screen"""
        l, t, r, b = work_area()
        cx = anchor_x()
        x = r - w - 12 if cx is None else max(l + 4, min(cx - w // 2, r - w - 4))
        win.geometry(f"{w}x{h}+{x}+{max(t, b - 45 - h)}")

    def center_window(win):
        win.update_idletasks()
        l, t, r, b = work_area()
        w, h = win.winfo_reqwidth(), win.winfo_reqheight()
        win.geometry(f"+{l + (r - l - w) // 2}+{t + (b - t - h) // 2}")

    combo = {"w": None, "items": []}
    COMBO_SHOWN = 6

    def layout_popups():
        """the one alert window sits just above the tray icon, higher than the icon's hover title ( 45 px ), growing upwards"""
        w = combo["w"]
        if not w:
            return
        l, t, r, b = work_area()
        w.update_idletasks()
        h, wd = w.winfo_reqheight(), w.winfo_reqwidth()
        cx = anchor_x()
        x = r - wd - 12 if cx is None else max(l + 4, min(cx - wd // 2, r - wd - 4))
        w.geometry(f"{wd}x{h}+{x}+{max(t, b - 45 - h)}")

    def close_combo():
        w = combo["w"]
        combo["w"] = None
        combo["items"].clear()
        if w:
            w.destroy()

    def draw_combo():
        """all the open alerts in one window: the newest at the bottom, a click on an alert closes it, a click on the top line closes all"""
        items = combo["items"]
        if not items:
            close_combo()
            return
        w = combo["w"]
        if not w:
            w = tk.Toplevel(root)
            w.overrideredirect(True)
            w.attributes("-topmost", True)
            w.configure(bg="#222222", highlightthickness=2, highlightbackground="#dddddd")
            combo["w"] = w
        for c in w.winfo_children():
            c.destroy()
        shown = items[-COMBO_SHOWN:]
        if len(items) > 1:
            older = len(items) - len(shown)
            top = tk.Label(w, text=f"{len(items)} alerts" + (f"   ( {older} older not shown )" if older else "") + "   ( click here to close all, click an alert to close it )", bg="#222222", fg="#dddddd", font=("Segoe UI", 8), anchor="w")
            top.pack(fill="x", padx=8, pady=(4, 2))
            top.bind("<Button-1>", lambda e: close_combo())
        for it in shown:
            bg = COLORS.get(it["level"], COLORS["info"])
            f = tk.Frame(w, bg=bg)
            f.pack(fill="x", padx=2, pady=1)
            tk.Label(f, text=it["title"], bg=bg, fg="white", font=("Segoe UI", 11, "bold"), anchor="w", justify="left", wraplength=360).pack(fill="x", padx=12, pady=(8, 2))
            tk.Label(f, text=it["body"], bg=bg, fg="white", font=("Segoe UI", 9), anchor="w", justify="left", wraplength=360).pack(fill="x", padx=12)
            tk.Label(f, text=it["time"] + "   ( click to close )", bg=bg, fg="#dddddd", font=("Segoe UI", 8), anchor="w").pack(fill="x", padx=12, pady=(4, 6))

            def close(_e=None, it=it):
                if it in items:
                    items.remove(it)
                draw_combo()
            f.bind("<Button-1>", close)
            for c in f.winfo_children():
                c.bind("<Button-1>", close)
            if it["action"] == "restart":
                def restart_click(it=it):
                    close()
                    open_restart()
                tk.Button(f, text="Restart miners / update miner versions...", command=restart_click, bg="#222222", fg="white", relief="flat", padx=8).pack(anchor="w", padx=12, pady=(0, 8))
        layout_popups()

    def show_popup(kind, level, title, body, action=None):
        combo["items"].append({"kind": kind, "level": level, "title": title, "body": body, "action": action, "time": time.strftime("%H:%M:%S")})
        draw_combo()
        beep()

    core = Core(cfg, lambda *a: ui.put(lambda: show_popup(*a)))

    # --- status window: the overview list ( redrawn when a snapshot, miner update or alert came ), the counters every second ---
    def open_status():
        if status_win["w"] and status_win["w"].winfo_exists():
            status_win["w"].lift()
            return
        w = tk.Toplevel(root)
        w.title(APP_NAME)
        w.attributes("-topmost", True)
        place_above_icon(w, 760, 520)
        topbar = tk.Frame(w)
        topbar.pack(fill="x")
        def dismiss_all():
            close_combo()
            with core.lock:
                core.recent.clear()
            if status_win.get("redraw"):
                status_win["redraw"]()
        dismiss = tk.Button(topbar, text="Dismiss alerts", command=dismiss_all, relief="groove", padx=8)
        dismiss.pack(side="right", padx=6, pady=4)
        head = tk.Label(topbar, font=("Segoe UI", 9, "bold"), anchor="w", justify="left", padx=8, pady=4)
        head.pack(side="left", fill="x", expand=True)
        xsb = tk.Scrollbar(w, orient="horizontal")
        xsb.pack(side="bottom", fill="x")
        frame = tk.Frame(w)
        frame.pack(fill="both", expand=True)
        txt = tk.Text(frame, font=("Consolas", 9), wrap="none", bg="#14181f", fg="#d8dee9", relief="flat")
        sb = tk.Scrollbar(frame, command=txt.yview)
        xsb.configure(command=txt.xview)
        txt.configure(yscrollcommand=sb.set, xscrollcommand=xsb.set)
        sb.pack(side="right", fill="y")
        txt.pack(side="left", fill="both", expand=True)
        for tag, col in (("bad", "#ff7b7b"), ("good", "#6fe09a"), ("warn", "#f0c85a"), ("head", "#8fb8ff"), ("dim", "#8a93a3")):
            txt.tag_configure(tag, foreground=col)
        status_win["w"] = w
        seen_rev = {"v": -1}

        def age_text(sec):
            if sec is None:
                return "--"
            return f"{int(sec)}s" if sec < 120 else f"{int(sec // 60)}m"

        def redraw(room_override=None):
            pos = txt.yview()[0]
            xpos = txt.xview()[0]
            txt.configure(state="normal")
            txt.delete("1.0", "end")
            rows = core.overview()
            off = sum(1 for _, online, _ in rows if not online)
            with core.lock:
                miner = list(core.miner)
                recent = list(core.recent)
            txt.insert("end", f"Workers: {len(rows) - off} online, {off} offline   ( the columns of the dashboard Overview, red name = offline )\n", "head")
            # the columns picked in the Columns menu, every one as wide as its longest text
            hidden = set(cfg.get("hidden_cols") or [])
            cols = [c for c in COLUMNS if c == "Name" or c not in hidden]
            widths = {c: len(c) for c in cols}
            for _, _, cells in rows:
                for c in cols:
                    widths[c] = max(widths[c], sum(len(t) for t, _ in cells.get(c, [])))
            txt.insert("end", "  ".join(f"{c:<{widths[c]}}" for c in cols).rstrip() + "\n", "dim")
            for _, online, cells in rows:
                for ci, c in enumerate(cols):
                    used = 0
                    for t, tag in cells.get(c, []):
                        txt.insert("end", t, tag)
                        used += len(t)
                    if ci < len(cols) - 1:
                        txt.insert("end", " " * (widths[c] - used + 2))
                txt.insert("end", "\n")
            txt.insert("end", "\nMiner updates\n", "head")
            if not miner:
                txt.insert("end", "  none\n", "dim")
            for u in miner:
                txt.insert("end", f"  {u.get('name')} {u.get('latest')}  ( {len(u.get('workers') or [])} workers behind )\n", "warn")
            txt.insert("end", "\nLatest alerts\n", "head")
            if not recent:
                txt.insert("end", "  none yet\n", "dim")
            for ts, lvl, title in reversed(recent[-10:]):
                txt.insert("end", f"  {time.strftime('%H:%M:%S', time.localtime(ts))}  {title}\n", {"bad": "bad", "good": "good", "warn": "warn"}.get(lvl, "dim"))
            txt.configure(state="disabled")
            txt.yview_moveto(pos)
            txt.xview_moveto(xpos)

        def fit_to_content():
            """first open: as wide and high as the list needs, if that fits on the screen ( else the screen is the limit )"""
            import tkinter.font as tkfont
            redraw(room_override=400)
            f = tkfont.Font(font=txt.cget("font"))
            lines = txt.get("1.0", "end").rstrip("\n").split("\n")
            need_w = max(len(x) for x in lines) * f.measure("0") + 48
            need_h = len(lines) * f.metrics("linespace") + head.winfo_reqheight() + 24
            l, t, r, b = work_area()
            width = max(560, min(need_w, r - l - 16))
            height = max(260, min(need_h, b - t - 80))
            place_above_icon(w, width, height)
            w.update_idletasks()

        def counters():
            if not w.winfo_exists():
                return
            now = time.time()
            iv = core.applied if core.applied is not None else core.base_interval
            age = (now - core.snap_ts) if core.snap_ts else None
            head.config(text=f"{core.state_text}   |   {core.base_url() or 'no dashboard address'}\n"
                             f"data updated {age_text(age)} ago   |   dashboard refresh {int(iv) if iv else '?'} s" + ( " ( set by this app )" if core.applied is not None else ""),
                        fg="#2b8a3e" if core.connected else "#b36b00")
            if core.view_rev != seen_rev["v"]:      # a snapshot, miner update or alert came: redraw ( checked every second, so at most once a second )
                seen_rev["v"] = core.view_rev
                redraw()
            w.after(1000, counters)
        counters()
        status_win["redraw"] = redraw
        fit_to_content()

    # --- restart the active miners after a miner update ---
    restart_win = {"w": None}

    def open_restart():
        if restart_win["w"] and restart_win["w"].winfo_exists():
            restart_win["w"].lift()
            return
        import tkinter.messagebox as mb
        w = tk.Toplevel(root)
        w.title(APP_NAME + " - restart miners")
        w.attributes("-topmost", True)
        restart_win["w"] = w
        ups = list(core.miner)
        head = "Miner updates: " + (", ".join(f"{u.get('name')} {u.get('latest')}" for u in ups) if ups else "none, you can still restart the active miners of every worker")
        tk.Label(w, text=head, anchor="w", justify="left", font=("Segoe UI", 9, "bold")).pack(fill="x", padx=10, pady=(10, 4))
        tk.Label(w, text="A restarted miner service installs the latest miner version when it starts ( the default setting of the workers ).", anchor="w", justify="left", fg="#555555").pack(fill="x", padx=10)
        v_cpu, v_gpu, v_behind, v_cont = tk.BooleanVar(value=True), tk.BooleanVar(value=True), tk.BooleanVar(value=bool(ups)), tk.BooleanVar(value=False)
        box = tk.Frame(w)
        box.pack(fill="x", padx=10, pady=6)
        lst = tk.Label(w, text="", anchor="w", justify="left", font=("Consolas", 9))
        status = tk.Label(w, text="", anchor="w", justify="left", fg="#aa3333")

        size_seen = {"wh": None}

        def targets():
            kinds = [k for k, v in (("cpu", v_cpu), ("gpu", v_gpu)) if v.get()]
            return core.restart_targets(kinds, v_behind.get()) if kinds else {}

        def cont_targets():
            kinds = tuple(k for k, v in (("cpu", v_cpu), ("gpu", v_gpu)) if v.get())
            return core.container_targets(v_behind.get(), kinds) if v_cont.get() and kinds else {}

        def refresh(*_):
            if not w.winfo_exists():
                return
            t, ct = targets(), cont_targets()
            n = sum(len(v) for v in t.values())
            text = ""
            if t:
                text += f"{n} miner service{'s' if n != 1 else ''} on {len(t)} worker{'s' if len(t) != 1 else ''}:\n" + "\n".join(f"  {r}: {', '.join(k.upper() for k in sorted(v))}" for r, v in sorted(t.items()))
            if ct:
                text += ("\n" if text else "") + f"EXPERIMENTAL, docker restart of {sum(len(v) for v in ct.values())} container{'s' if sum(len(v) for v in ct.values()) != 1 else ''} on {len(ct)} worker{'s' if len(ct) != 1 else ''}:\n" + "\n".join(f"  {r}: {core.container_label(r, v)}" for r, v in sorted(ct.items()))
            if not text:
                text = "Nothing to restart ( offline workers and services waiting for a container are left out )."
            lst.config(text=text)
            w.update_idletasks()
            if size_seen["wh"] != (w.winfo_reqwidth(), w.winfo_reqheight()):
                size_seen["wh"] = (w.winfo_reqwidth(), w.winfo_reqheight())
                center_window(w)
            go.config(state="normal" if (t or ct) else "disabled")
            w.after(3000, refresh)

        def run():
            t, ct = targets(), cont_targets()
            if not t and not ct:
                return
            n = sum(len(v) for v in t.values())
            msg = ""
            if t:
                msg += f"Restart {n} miner service{'s' if n != 1 else ''} on {len(t)} worker{'s' if len(t) != 1 else ''}?\n" + "\n".join(f"{r}: {', '.join(k.upper() for k in sorted(v))}" for r, v in sorted(t.items())) + "\n\n"
            if ct:
                msg += "EXPERIMENTAL: restart these docker containers ( sudo docker restart ) ?\nThey are taken for miner containers because the worker reports miner stats and no native miner service runs. Check the names.\n" + "\n".join(f"{r}: {core.container_label(r, v)}" for r, v in sorted(ct.items()))
            if not mb.askyesno(APP_NAME, msg, parent=w):
                return
            go.config(state="disabled")
            status.config(text="Sending...", fg="#555555")

            def work():
                sent, err = core.send_restart(t) if t else (0, "")
                csent = 0
                if not err and ct:
                    csent, err = core.send_containers(ct)
                sent += csent
                def done():
                    if not w.winfo_exists():
                        return
                    if err:
                        status.config(text=err, fg="#aa3333")
                    else:
                        status.config(text=f"Restart sent to {sent} miner service{'s' if sent != 1 else ''}. The result is in the dashboard Action Output.", fg="#2b8a3e")
                    go.config(state="normal")
                ui.put(done)
            threading.Thread(target=work, daemon=True).start()
        tk.Checkbutton(box, text="CPU miners", variable=v_cpu, command=refresh).pack(side="left")
        tk.Checkbutton(box, text="GPU miners", variable=v_gpu, command=refresh).pack(side="left", padx=10)
        tk.Checkbutton(box, text="only workers behind on a miner update", variable=v_behind, command=refresh).pack(side="left")
        box2 = tk.Frame(w)
        box2.pack(fill="x", padx=10)
        tk.Checkbutton(box2, text="Container miners ( experimental: docker restart of the containers of workers that mine from a container )", variable=v_cont, command=refresh, fg="#b36b00").pack(side="left")
        lst.pack(fill="x", padx=10)
        go = tk.Button(w, text="Restart these miners", command=run)
        go.pack(anchor="w", padx=10, pady=8)
        status.pack(fill="x", padx=10, pady=(0, 10))
        refresh()
        center_window(w)

    # --- stop miners: the running CPU / GPU / AUX services, with their miner details ---
    stop_win = {"w": None}

    def open_stop():
        if stop_win["w"] and stop_win["w"].winfo_exists():
            stop_win["w"].lift()
            return
        import tkinter.messagebox as mb
        w = tk.Toplevel(root)
        w.title(APP_NAME + " - stop miners")
        w.attributes("-topmost", True)
        stop_win["w"] = w
        size_seen = {"wh": None}
        tk.Label(w, text="Stops the running miner services ( cpu.stop / gpu.stop / aux.stop ), like the dashboard Stop buttons. Container miners are not stopped.", anchor="w", justify="left", fg="#555555").pack(fill="x", padx=10, pady=(10, 4))
        v_cpu, v_gpu, v_aux, v_wait = tk.BooleanVar(value=True), tk.BooleanVar(value=True), tk.BooleanVar(value=False), tk.BooleanVar(value=False)
        box = tk.Frame(w)
        box.pack(fill="x", padx=10, pady=6)
        lst = tk.Label(w, text="", anchor="w", justify="left", font=("Consolas", 9))
        status = tk.Label(w, text="", anchor="w", justify="left", fg="#aa3333")

        def targets():
            kinds = [k for k, v in (("cpu", v_cpu), ("gpu", v_gpu), ("aux", v_aux)) if v.get()]
            return core.restart_targets(kinds, False, v_wait.get()) if kinds else {}

        def lines(t):
            rows = [(r, "+".join(k.upper() + (" ( waiting )" if core.service_waiting(r, k) else "") for k in sorted(v)), core.miner_detail(r) or "--") for r, v in sorted(t.items())]
            w1 = max([len(r[0]) for r in rows] + [6])
            w2 = max([len(r[1]) for r in rows] + [7])
            return [f"{'Worker':<{w1}}  {'Service':<{w2}}  Miner"] + [f"{a:<{w1}}  {b:<{w2}}  {c}" for a, b, c in rows]

        def refresh(*_):
            if not w.winfo_exists():
                return
            t = targets()
            n = sum(len(v) for v in t.values())
            text = f"{n} running miner service{'s' if n != 1 else ''} on {len(t)} worker{'s' if len(t) != 1 else ''}:\n" + "\n".join(lines(t)) if t else "No running miner services for the ticked types ( offline workers are left out, tick include services waiting for the ones waiting for a container )."
            lst.config(text=text)
            w.update_idletasks()
            if size_seen["wh"] != (w.winfo_reqwidth(), w.winfo_reqheight()):
                size_seen["wh"] = (w.winfo_reqwidth(), w.winfo_reqheight())
                center_window(w)
            go.config(state="normal" if t else "disabled")
            w.after(3000, refresh)

        def run():
            t = targets()
            if not t:
                return
            n = sum(len(v) for v in t.values())
            if not mb.askyesno(APP_NAME, f"Stop {n} miner service{'s' if n != 1 else ''} on {len(t)} worker{'s' if len(t) != 1 else ''}?\n" + "\n".join(f"{r}: {', '.join(k.upper() for k in sorted(v))}" for r, v in sorted(t.items())), parent=w):
                return
            go.config(state="disabled")
            status.config(text="Sending...", fg="#555555")

            def work():
                sent, err = core.send_restart(t, "stop")

                def done():
                    if not w.winfo_exists():
                        return
                    if err:
                        status.config(text=err, fg="#aa3333")
                    else:
                        status.config(text=f"Stop sent to {sent} miner service{'s' if sent != 1 else ''}. The result is in the dashboard Action Output.", fg="#2b8a3e")
                    go.config(state="normal")
                ui.put(done)
            threading.Thread(target=work, daemon=True).start()
        tk.Checkbutton(box, text="CPU miners", variable=v_cpu, command=refresh).pack(side="left")
        tk.Checkbutton(box, text="GPU miners", variable=v_gpu, command=refresh).pack(side="left", padx=10)
        tk.Checkbutton(box, text="AUX service", variable=v_aux, command=refresh).pack(side="left")
        tk.Checkbutton(box, text="include services waiting for a container", variable=v_wait, command=refresh).pack(side="left", padx=10)
        lst.pack(fill="x", padx=10)
        go = tk.Button(w, text="Stop these miners", command=run)
        go.pack(anchor="w", padx=10, pady=8)
        status.pack(fill="x", padx=10, pady=(0, 10))
        refresh()
        center_window(w)

    # --- reboot / shut down workers ---
    power_win = {"w": None}

    def open_power():
        if power_win["w"] and power_win["w"].winfo_exists():
            power_win["w"].lift()
            return
        import tkinter.messagebox as mb
        w = tk.Toplevel(root)
        w.title(APP_NAME + " - reboot / shut down workers")
        w.attributes("-topmost", True)
        power_win["w"] = w
        tk.Label(w, text="Select the online workers ( Ctrl / Shift click for several ). Reboot stops mining until the workers are back, Shut down needs them turned on by hand.", anchor="w", justify="left", fg="#555555").pack(fill="x", padx=10, pady=(10, 4))
        fr = tk.Frame(w)
        fr.pack(fill="both", padx=10)
        lb = tk.Listbox(fr, selectmode="extended", exportselection=False, font=("Consolas", 10), height=12, width=34)
        sb = tk.Scrollbar(fr, command=lb.yview)
        lb.config(yscrollcommand=sb.set)
        lb.pack(side="left", fill="both", expand=True)
        sb.pack(side="right", fill="y")
        names = []
        status = tk.Label(w, text="", anchor="w", justify="left", fg="#aa3333")

        def refresh():
            if not w.winfo_exists():
                return
            now = core.online_workers()
            if now != names:
                keep = {names[i] for i in lb.curselection() if i < len(names)}
                names[:] = now
                lb.delete(0, "end")
                for i, n in enumerate(names):
                    lb.insert("end", n)
                    if n in keep:
                        lb.selection_set(i)
            w.after(3000, refresh)

        def chosen():
            return [names[i] for i in lb.curselection() if i < len(names)]

        def go(word, command):
            sel = chosen()
            if not sel:
                status.config(text="No worker selected.", fg="#aa3333")
                return
            if not mb.askyesno(APP_NAME, f"{word} {len(sel)} worker{'s' if len(sel) != 1 else ''}?\n" + "\n".join(sel[:15]) + (f"\n+{len(sel) - 15} more" if len(sel) > 15 else ""), parent=w, icon="warning"):
                return
            status.config(text="Sending...", fg="#555555")

            def work():
                sent, err = core.send_power(sel, command)

                def done():
                    if not w.winfo_exists():
                        return
                    status.config(text=err or f"{word} sent to {sent} worker{'s' if sent != 1 else ''}. The result is in the dashboard Action Output.", fg="#aa3333" if err else "#2b8a3e")
                ui.put(done)
            threading.Thread(target=work, daemon=True).start()
        bt = tk.Frame(w)
        bt.pack(fill="x", padx=10, pady=8)
        tk.Button(bt, text="Select all", command=lambda: lb.selection_set(0, "end")).pack(side="left")
        tk.Button(bt, text="Reboot selected", command=lambda: go("Reboot", "reboot now")).pack(side="left", padx=8)
        tk.Button(bt, text="Shut down selected", command=lambda: go("Shut down", "shutdown now")).pack(side="left")
        status.pack(fill="x", padx=10, pady=(0, 10))
        refresh()
        center_window(w)

    # --- log window: every message the app receives and what it did with it ---
    log_win = {"w": None}

    def open_log():
        if log_win["w"] and log_win["w"].winfo_exists():
            log_win["w"].lift()
            return
        w = tk.Toplevel(root)
        w.title(APP_NAME + " log")
        w.attributes("-topmost", True)
        place_above_icon(w, 680, 400)
        bar = tk.Frame(w)
        bar.pack(fill="x")
        frame = tk.Frame(w)
        frame.pack(fill="both", expand=True)
        txt = tk.Text(frame, font=("Consolas", 9), wrap="word", bg="#14181f", fg="#d8dee9", relief="flat")
        sb = tk.Scrollbar(frame, command=txt.yview)
        txt.configure(yscrollcommand=sb.set, state="disabled")
        sb.pack(side="right", fill="y")
        txt.pack(side="left", fill="both", expand=True)
        for tag, col in (("alert", "#f0c85a"), ("dim", "#8a93a3"), ("bad", "#ff7b7b")):
            txt.tag_configure(tag, foreground=col)
        last = {"n": 0}
        paused = tk.BooleanVar(value=False)

        def clear():
            with core.lock:
                core.log.clear()
            txt.configure(state="normal")
            txt.delete("1.0", "end")
            txt.configure(state="disabled")

        def copy_all():
            w.clipboard_clear()
            w.clipboard_append(txt.get("1.0", "end"))
        tk.Button(bar, text="Clear", command=clear).pack(side="left", padx=4, pady=3)
        tk.Button(bar, text="Copy", command=copy_all).pack(side="left", padx=4)
        tk.Checkbutton(bar, text="Pause", variable=paused).pack(side="left", padx=4)
        tk.Label(bar, text="what the dashboard sends and what the app did with it ( newest at the bottom )", fg="#777777").pack(side="left", padx=8)
        log_win["w"] = w

        def refresh():
            if not w.winfo_exists():
                return
            if not paused.get():
                with core.lock:
                    new = [e for e in core.log if e[0] > last["n"]]
                if new:
                    at_end = txt.yview()[1] >= 0.98
                    txt.configure(state="normal")
                    for n, ts, text in new:
                        tag = "alert" if text.startswith("ALERT popup") else "dim" if text.startswith(("ALERT muted", "ALERT off", "   ignored", "rigs snapshot")) else "bad" if text.startswith(("not connected", "connection closed")) else ""
                        txt.insert("end", time.strftime("%H:%M:%S", time.localtime(ts)) + "  " + text + "\n", tag)
                        last["n"] = n
                    txt.configure(state="disabled")
                    if at_end:
                        txt.see("end")
            w.after(1000, refresh)
        refresh()

    # --- settings window ---
    def open_settings():
        w = tk.Toplevel(root)
        w.title(APP_NAME + " settings")
        w.attributes("-topmost", True)
        w.resizable(False, False)
        rows = [("Dashboard address", "url", ""), ("User ( optional )", "user", ""), ("Password ( optional )", "password", "*")]
        vars_ = {}
        for i, (label, key, show) in enumerate(rows):
            tk.Label(w, text=label, anchor="w").grid(row=i, column=0, sticky="w", padx=8, pady=4)
            v = tk.StringVar(value=unprotect_text(cfg.get("password", "")) if key == "password" else cfg.get(key, ""))
            tk.Entry(w, textvariable=v, width=46, show=show).grid(row=i, column=1, padx=8, pady=4)
            vars_[key] = v
        ign = tk.BooleanVar(value=bool(cfg.get("ignore_cert")))
        tk.Checkbutton(w, text="Ignore certificate errors ( self-signed address )", variable=ign).grid(row=3, column=1, sticky="w", padx=8)
        owl = tk.BooleanVar(value=bool(cfg.get("open_with_login", True)))
        tk.Checkbutton(w, text="Open dashboard in browser with the login in the link ( no login prompt )", variable=owl).grid(row=4, column=1, sticky="w", padx=8)
        tk.Label(w, text="Use the same address as in the browser, for example https://host/dashboard/", fg="#666666", anchor="w").grid(row=5, column=0, columnspan=2, sticky="w", padx=8, pady=(6, 0))
        msg = tk.Label(w, text="", fg="#aa3333", anchor="w")
        msg.grid(row=6, column=0, columnspan=2, sticky="w", padx=8)

        def save():
            url = vars_["url"].get().strip()
            if url and not url.lower().startswith(("http://", "https://")):
                msg.config(text="The address must start with http:// or https://")
                return
            cfg["url"] = url
            cfg["user"] = vars_["user"].get().strip()
            cfg["password"] = protect_text(vars_["password"].get())
            cfg["ignore_cert"] = bool(ign.get())
            cfg["open_with_login"] = bool(owl.get())
            save_cfg(cfg)
            core.restore_interval()
            core.base_interval = None
            core.reconnect()
            w.destroy()
        tk.Button(w, text="Save", width=10, command=save).grid(row=7, column=1, sticky="e", padx=8, pady=8)
        center_window(w)

    # --- tray menu ---
    def on_ui(fn):
        return lambda icon, item: ui.put(fn)

    # --- tray icon click: one click = status window, double click = the dashboard in the browser ---
    # Windows sends the left click twice for a double click: the first click opens the status window, the second one opens the browser.
    # The status window is then closed after DOUBLE_CLICK_CLOSE_DELAY ( only after a double click, otherwise it stays until you close it ).
    DOUBLE_CLICK_CLOSE_DELAY = 1.5
    click_state = {"t": 0.0}

    def double_click_seconds():
        try:
            return ctypes.windll.user32.GetDoubleClickTime() / 1000.0
        except Exception:
            return 0.5

    def close_status():
        w = status_win["w"]
        if w and w.winfo_exists():
            w.destroy()

    def on_tray_click(icon, item):
        now = time.time()
        if click_state["t"] and now - click_state["t"] <= double_click_seconds():
            click_state["t"] = 0.0
            open_browser(icon, item)
            tm = threading.Timer(DOUBLE_CLICK_CLOSE_DELAY, lambda: ui.put(close_status))
            tm.daemon = True
            tm.start()
        else:
            click_state["t"] = now
            ui.put(open_status)

    def toggle_alert(kind):
        def f(icon, item):
            cfg["alerts"][kind] = not cfg["alerts"].get(kind, True)
            save_cfg(cfg)
        return f

    def choose_interval(sec):
        def f(icon, item):
            def work():
                err = core.set_interval(sec)
                if err:
                    ui.put(lambda: show_popup("notice", "bad", "Refresh not changed", err))
            threading.Thread(target=work, daemon=True).start()
        return f

    def interval_checked(sec):
        return lambda item: (core.applied is None) if sec is None else (core.applied is not None and abs(core.applied - sec) < 0.01)

    def toggle_col(col):
        def f(icon, item):
            hidden = set(cfg.get("hidden_cols") or [])
            hidden.symmetric_difference_update({col})
            cfg["hidden_cols"] = sorted(hidden)
            save_cfg(cfg)
            ui.put(redraw_status)
        return f

    def show_all_cols(icon, item):
        cfg["hidden_cols"] = []
        save_cfg(cfg)
        ui.put(redraw_status)

    def redraw_status():
        w = status_win["w"]
        if w and w.winfo_exists() and status_win.get("redraw"):
            status_win["redraw"]()

    def toggle_mute(icon, item):
        cfg["mute"] = not cfg.get("mute")
        save_cfg(cfg)

    def toggle_sleep(icon, item):
        core.set_sleep(not core.sleeping)

    def toggle_full_refresh(icon, item):
        want = not (core.full_refresh is not False)

        def work():
            err = core.set_full_refresh(want)
            if err:
                ui.put(lambda: show_popup("notice", "bad", "Server setting not changed", err))
        threading.Thread(target=work, daemon=True).start()

    def toggle_start_asleep(icon, item):
        cfg["start_asleep"] = not cfg.get("start_asleep", True)
        save_cfg(cfg)

    def toggle_startup(icon, item):
        try:
            set_startup(not startup_enabled())
        except Exception as e:
            ui.put(lambda: show_popup("notice", "bad", "Startup entry failed", str(e)))

    def open_browser(icon, item):
        if core.base_url():
            webbrowser.open(core.browser_url())

    def do_exit(icon, item):
        def work():
            core.shutdown()
            icon.stop()
            ui.put(root.quit)
        threading.Thread(target=work, daemon=True).start()

    def build_menu():
        iv = [pystray.MenuItem(lambda i: f"Dashboard setting ( {int(core.base_interval)} s )" if core.base_interval else "Dashboard setting", choose_interval(None), checked=interval_checked(None), radio=True)]
        iv += [pystray.MenuItem(f"{s} s", choose_interval(s), checked=interval_checked(s), radio=True) for s in INTERVALS]
        cols = [pystray.MenuItem(c, toggle_col(c), checked=(lambda item, c=c: c not in (cfg.get("hidden_cols") or []))) for c in COLUMNS if c != "Name"]
        cols.append(pystray.Menu.SEPARATOR)
        cols.append(pystray.MenuItem("Show all columns", show_all_cols))
        alerts = [pystray.MenuItem(label, toggle_alert(k), checked=(lambda item, k=k: cfg["alerts"].get(k, True))) for k, label in ALERT_KINDS if k != "noreply"]
        def bold_text(t):
            # a tray menu item can only be bold as its single default item ( Status, the left click ), so this one uses bold letters
            return "".join(chr(0x1D5D4 + ord(c) - 65) if "A" <= c <= "Z" else chr(0x1D5EE + ord(c) - 97) if "a" <= c <= "z" else c for c in t)

        sep = pystray.Menu.SEPARATOR
        return pystray.Menu(
            pystray.MenuItem("Status", on_tray_click, default=True),
            pystray.MenuItem("Log window", on_ui(open_log)),
            pystray.MenuItem("Columns ( status window )", pystray.Menu(*cols)),
            sep,
            pystray.MenuItem("Restart miners / update miner versions...", on_ui(open_restart)),
            pystray.MenuItem("Stop miners...", on_ui(open_stop)),
            sep,
            pystray.MenuItem("Reboot / shut down workers...", on_ui(open_power)),
            sep,
            pystray.MenuItem("Refresh ( this app only )", pystray.Menu(*iv)),
            pystray.MenuItem("Alerts", pystray.Menu(*alerts)),
            pystray.MenuItem("Early warning: worker did not reply to a refresh", toggle_alert("noreply"), checked=lambda item: cfg["alerts"].get("noreply", False)),
            pystray.MenuItem("Mute all alerts", toggle_mute, checked=lambda item: bool(cfg.get("mute"))),
            sep,
            pystray.MenuItem("Settings...", on_ui(open_settings)),
            pystray.MenuItem("Start with Windows", toggle_startup, checked=lambda item: startup_enabled()),
            pystray.MenuItem("      Start with sleep on ( asleep when Windows starts the app )", toggle_start_asleep, checked=lambda item: bool(cfg.get("start_asleep", True)), enabled=lambda item: startup_enabled()),
            sep,
            pystray.MenuItem("Sleep ( close the connection to the dashboard )", toggle_sleep, checked=lambda item: core.sleeping),
            pystray.MenuItem("Server: full refresh with no dashboard open ( off = only the offline ping )", toggle_full_refresh, checked=lambda item: core.full_refresh is not False, enabled=lambda item: core.full_refresh is not None),
            sep,
            pystray.MenuItem(bold_text("Open dashboard in browser"), open_browser),
            pystray.MenuItem("Exit ( restores the dashboard refresh )", do_exit),
        )

    def make_icon(color):
        try:
            img = Image.open(ICO_PATH)
            try:
                img.size = max(img.ico.sizes(), key=lambda s: s[0])
            except Exception:
                pass
            img = img.convert("RGBA").resize((64, 64))
        except Exception:
            img = Image.new("RGBA", (64, 64), (30, 34, 44, 255))
        ImageDraw.Draw(img).ellipse((38, 38, 62, 62), fill=color, outline=(20, 20, 20, 255), width=3)
        return img

    icon = pystray.Icon("rigcontrol-notifier", make_icon((200, 170, 60, 255)), APP_NAME, build_menu())
    state = {"last": None}

    def tick():
        try:
            while True:
                ui.get_nowait()()
        except queue.Empty:
            pass
        core.check_noreply()
        with core.lock:
            off = sum(1 for v in core.rigs.values() if not v["online"])
        key = (core.connected, off, core.full_refresh, core.sleeping)
        if key != state["last"]:
            state["last"] = key
            try:
                icon.update_menu()      # the tray menu keeps the greyed / ticked state it was built with
            except Exception:
                pass
            icon.icon = make_icon((61, 220, 132, 255) if core.connected and not off else (230, 80, 80, 255) if core.connected else (200, 170, 60, 255))
            icon.title = f"{APP_NAME}: {core.state_text}" + (f", {off} offline" if off else "")
        root.after(300, tick)

    try:
        cur = startup_entry()
        if cur and "--startup" not in cur and cur.strip().lower().startswith(startup_base().lower()):
            set_startup(True)       # an entry from before: add --startup so "Start with sleep on" can tell Windows started the app
    except Exception:
        pass
    if "--startup" in sys.argv and cfg.get("start_asleep", True):
        core.sleeping = True
        core.state_text = "Sleeping ( not connected to the dashboard )"
        core.note("started asleep ( Start with sleep on ), use Sleep in the menu to connect")
    hook_mouse(icon)
    icon.run_detached()
    core.start()
    if not cfg.get("url"):
        root.after(500, open_settings)
    root.after(300, tick)
    try:
        root.mainloop()
    finally:
        core.shutdown()


if __name__ == "__main__":
    run_app()
