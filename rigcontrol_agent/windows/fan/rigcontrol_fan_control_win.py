"""RigControl Windows agent: fan curve control. The Fan tab of the dashboard sends Ubuntu commands ( gpu_apply_fans.sh, the
fan-curve.service settings, install / remove ); this module answers them on Windows. The curve itself is the daemon
rigcontrol_fan_curve_win.py, a separate process that this module starts, stops and restarts ( no Windows service or scheduled
task, the agent starts it when it starts, like the miners ). All fan files are in the fan folder of the agent: the daemon, this
module, fan_curve.json ( settings ), gpu_apply_fans.sh ( the Fan tab script ) and fan-curve.log ( the output )."""
import json
import os
import re
import subprocess
import sys
import threading
import time

FAN_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(FAN_DIR), "miner-control"))
import rigcontrol_miner_control_win as mc

ROOT = mc.ROOT
DAEMON = os.path.join(FAN_DIR, "rigcontrol_fan_curve_win.py")
SETTINGS_FILE = os.path.join(FAN_DIR, "fan_curve.json")
FAN_SCRIPT = os.path.join(FAN_DIR, "gpu_apply_fans.sh")
LOG_FILE = os.path.join(FAN_DIR, "fan-curve.log")
SLOT = "fan"
RESTART_DELAY_SECONDS = 5
MAX_LOG_BYTES = 2_000_000

DEFAULTS = {"curve": "30:30,40:45,50:65,55:90,65:100", "interval": "2", "hysteresis": "5", "cooldown_delta": "10",
            "cooldown_seconds": "15", "resume_delay": "10", "max_backoff": "60", "reinit_after": "5", "ignore_after": "10"}
FLAGS = {"interval": "--interval", "hysteresis": "--hysteresis", "cooldown_delta": "--cooldown-delta", "cooldown_seconds": "--cooldown-seconds",
         "resume_delay": "--resume-delay", "max_backoff": "--max-backoff", "reinit_after": "--reinit-after", "ignore_after": "--ignore-after"}

_lock = threading.RLock()
_thread = None
_stop = threading.Event()
_proc = None


def _log(msg):
    mc._log(f"[Fan] {msg}")


def load_settings():
    d = dict(DEFAULTS)
    d["installed"] = False
    try:
        with open(SETTINGS_FILE, "r", encoding="utf-8") as f:
            saved = json.load(f)
        for k, v in saved.items():
            if k in DEFAULTS and str(v).strip():
                d[k] = str(v).strip()
        d["installed"] = bool(saved.get("installed"))
    except Exception:
        pass
    return d


def save_settings(d):
    tmp = SETTINGS_FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, indent=2)
    os.replace(tmp, SETTINGS_FILE)


def build_args(d=None):
    d = d or load_settings()
    nvt = os.path.join(ROOT, "py-nvtool.py")
    cmd = [sys.executable, DAEMON]
    for k, flag in FLAGS.items():
        cmd += [flag, d[k]]
    cmd += ["--curve", d["curve"]]
    if os.path.isfile(nvt):
        cmd += ["--nvtool", nvt]
    return cmd


def unit_text(d=None):
    """What `cat /etc/systemd/system/fan-curve.service` shows on Ubuntu, so the Fan tab can load the settings from the worker"""
    d = d or load_settings()
    flags = " ".join(f"{FLAGS[k]} {d[k]}" for k in FLAGS)
    return ("[Unit]\nDescription=RigControl fan curve ( Windows, started by the agent )\n\n[Service]\n"
            f"ExecStart=python rigcontrol_fan_curve_win.py {flags} --curve \"{d['curve']}\"\n")


def _is_daemon_pid(pid):
    try:
        import psutil
        return "rigcontrol_fan_curve_win.py" in " ".join(psutil.Process(pid).cmdline())
    except Exception:
        return False


def _launch():
    os.makedirs(FAN_DIR, exist_ok=True)
    mode = "ab"
    try:
        if os.path.getsize(LOG_FILE) > MAX_LOG_BYTES:
            mode = "wb"
    except OSError:
        pass
    logf = open(LOG_FILE, mode)
    env = dict(os.environ, PYTHONUNBUFFERED="1", PYTHONIOENCODING="utf-8")
    kw = {"cwd": FAN_DIR, "stdout": logf, "stderr": subprocess.STDOUT, "env": env}
    if sys.platform == "win32":
        kw["creationflags"] = getattr(subprocess, "CREATE_NEW_CONSOLE", 0x10)
        si = subprocess.STARTUPINFO()
        si.dwFlags |= getattr(subprocess, "STARTF_USESHOWWINDOW", 1)
        si.wShowWindow = 0
        kw["startupinfo"] = si
    return subprocess.Popen(build_args(), **kw)


def _supervise(adopt):
    global _proc
    while not _stop.is_set():
        try:
            proc = None
            if adopt:
                adopt = False
                pid = mc._read_pid(SLOT)
                if pid and mc._pid_alive(pid) and _is_daemon_pid(pid):
                    _log(f"the fan curve of the earlier agent run is still running (PID: {pid}), keeping it")
                    proc = mc._AdoptedProc(pid)
            if proc is None:
                old = mc._read_pid(SLOT)
                if old and mc._pid_alive(old) and _is_daemon_pid(old):
                    mc._stop_miner_process(SLOT)
                proc = _launch()
                mc._write_pid(SLOT, proc.pid)
                _log(f"fan curve started (PID: {proc.pid}), log: {LOG_FILE}")
            with _lock:
                _proc = proc
            while proc.poll() is None and not _stop.is_set():
                time.sleep(1)
            if _stop.is_set():
                break
            mc._remove_pid(SLOT)
            _log(f"the fan curve exited with {proc.returncode}, restarting in {RESTART_DELAY_SECONDS}s")
        except Exception as e:
            _log(f"{e}")
        _stop.wait(RESTART_DELAY_SECONDS)
    with _lock:
        _proc = None


def running():
    with _lock:
        return bool(_thread and _thread.is_alive() and not _stop.is_set())


def start(adopt=False):
    global _thread
    with _lock:
        if running():
            return "already running"
        if not os.path.isfile(DAEMON):
            raise ValueError("fan\\rigcontrol_fan_curve_win.py is missing in the agent folder, run update.bat")
        _stop.clear()
        _thread = threading.Thread(target=_supervise, args=(adopt,), daemon=True, name="fan-curve")
        _thread.start()
    return "started"


def stop():
    global _thread
    with _lock:
        proc = _proc
        t = _thread
        _stop.set()
    mc._stop_miner_process(SLOT, proc)
    if t and t.is_alive():
        t.join(10)
    with _lock:
        _thread = None
    return "stopped"


def restart():
    stop()
    time.sleep(1)
    return start()


def autostart():
    """At agent start: the fan curve runs again when it was installed ( like the service at boot )"""
    try:
        if load_settings()["installed"]:
            _log(f"{start(adopt=True)} ( at agent start )")
    except Exception as e:
        _log(f"{e}")


def install(curve=""):
    d = load_settings()
    if curve:
        d["curve"] = curve
    d["installed"] = True
    save_settings(d)
    return f"fan curve installed ( {d['curve']} ), {restart()}"


def remove():
    d = load_settings()
    d["installed"] = False
    save_settings(d)
    stop()
    return "fan curve stopped and removed, the fans go back to automatic control ( gpu_apply_fans.sh is kept )"


_ALGO_RE = re.compile(r"^([A-Za-z0-9_.|*-]+)\)\s*$")


def fan_profiles(text):
    """{algo ( lower case, '*' = the default block ): (mode, value)} from the case block of the dashboard generated gpu_apply_fans.sh"""
    out = {}
    names = None
    vals = {}
    for ln in (text or "").splitlines():
        t = ln.strip()
        if t == "esac":
            break
        if names is None:
            m = _ALGO_RE.match(t)
            if m:
                names, vals = [n.lower() for n in m.group(1).split("|") if n], {}
            continue
        if t.startswith(";;"):
            for n in names:
                out[n] = (vals.get("FAN_MODE", ""), vals.get("FAN_VALUE", ""))
            names = None
            continue
        m = re.match(r'^(FAN_MODE|FAN_VALUE)="?([^"]*)"?\s*$', t)
        if m:
            vals[m.group(1)] = m.group(2).strip()
    return out


def apply_fans(algo=""):
    """gpu_apply_fans.sh [algo]: the algo's setting, else the default. A fixed percent stops the curve and sets the fans with
    py-nvtool, a curve is written to the settings and the curve restarted when it changed ( or started when it is not running )"""
    algo = str(algo or "").strip()
    if algo == "0":
        algo = ""
    if not os.path.isfile(FAN_SCRIPT):
        _log("No fan script ( fan\\gpu_apply_fans.sh ) yet - send the Fan tab setting first, fans not applied")
        return False
    with open(FAN_SCRIPT, "r", encoding="utf-8", errors="replace") as f:
        prof = fan_profiles(f.read())
    mode, value = prof.get(algo.lower(), ("", "")) if algo else ("", "")
    if not mode:
        mode, value = prof.get("*", ("", ""))
        if mode:
            _log(f"No fan setting defined for algo '{algo or 'none'}' - using the default")
    if mode == "percent":
        if running():
            _log("Fan mode is 'percent' - stopping the fan curve so it doesn't override the fan percent...")
            stop()
        nvt = mc._find_tool(["py-nvtool", "py-nvtool.py"], "PY_NVTOOL_PATH", [os.path.join(ROOT, "py-nvtool.py")])
        if not nvt:
            _log("py-nvtool not found - fan percent not applied")
            return False
        _log(f"Setting fans for algo '{algo or 'none'}': {value}%")
        cmd = [nvt] if nvt.lower().endswith(".exe") else [sys.executable, nvt]
        return mc._run_tool(f"py-nvtool --setfan {value}", cmd + ["--setfan", value], nvtool=True, tag="FAN")
    if mode == "curve":
        d = load_settings()
        if not d["installed"]:
            _log("The fan curve was not installed yet ( on Windows that only means the agent runs it ), installing it now")
            d["installed"] = True
            d["curve"] = value
            save_settings(d)
            _log(f"{restart()}")
            return True
        if d["curve"] != value:
            _log(f"Fan curve changed for algo '{algo or 'none'}' - restarting the fan curve...")
            d["curve"] = value
            save_settings(d)
            restart()
        elif not running():
            _log("Fan curve unchanged but it is stopped - starting it...")
            start()
        return True
    _log(f"No fan setting for algo '{algo or 'none'}' - fans left as they are")
    return True


_TEE_RE = re.compile(r"tee\s+/usr/local/bin/gpu_apply_fans\.sh\s*>\s*/dev/null\s*<<\s*'?EOF'?[ \t]*\r?\n(.*?)\r?\n[ \t]*EOF[ \t]*(?:\r?\n|$)", re.S)
_SED_RE = re.compile(r"'s/(--[a-z-]+) \[0-9\.\]\+/\1 ([0-9.]+)/'")
_APPLY_RE = re.compile(r"^\s*(?:sudo\s+)?/usr/local/bin/gpu_apply_fans\.sh(?:[ \t]+(\S+))?[ \t]*$", re.M)
_UNIT_TEE_RE = re.compile(r"tee\s+/etc/systemd/system/fan-curve\.service\s*>\s*/dev/null\s*<<\s*'?[A-Za-z_]+'?[ \t]*\r?\n(.*?)\r?\n[ \t]*[A-Za-z_]+[ \t]*(?:\r?\n|$)", re.S)
_RESTART_LINE_RE = re.compile(r"^\s*(?:sudo\s+)?systemctl\s+restart\s+fan-curve\.service\s*$", re.M)


def _unit_settings(text):
    """{setting: value} from the ExecStart line of a fan-curve.service text ( the flags of FLAGS and --curve )"""
    out = {}
    for line in (text or "").splitlines():
        if line.strip().startswith("ExecStart="):
            for k, flag in FLAGS.items():
                m = re.search(re.escape(flag) + r"\s+([0-9.]+)", line)
                if m:
                    out[k] = m.group(1)
            m = re.search(r'--curve\s+"([^"]*)"', line) or re.search(r"--curve\s+'([^']*)'", line) or re.search(r"--curve\s+(\S+)", line)
            if m:
                out["curve"] = m.group(1)
    return out


def handles(command):
    c = command or ""
    return bool(_TEE_RE.search(c) or "install_fan-curve.sh" in c or "fan-curve.service" in c or "gpu_apply_fans.sh" in c)


def _tail(path, n):
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            return "\n".join(f.read().splitlines()[-n:])
    except OSError:
        return ""


def handle(command):
    """( returncode, text ) for the fan commands of the dashboard, None when it is not one"""
    c = (command or "").strip()
    m = _TEE_RE.search(c)
    if m:
        body = m.group(1).replace("\r\n", "\n").strip("\n") + "\n"
        with open(FAN_SCRIPT, "w", encoding="utf-8", newline="\n") as f:
            f.write(body)
        out = [f"fan settings saved ( {len(fan_profiles(body))} algo patterns )"]
        rest = c[m.end():]
        flags = {v: k for k, v in FLAGS.items()}
        new = {flags[fl]: val for fl, val in _SED_RE.findall(rest) if fl in flags}
        if new:
            d = load_settings()
            changed = any(d.get(k) != v for k, v in new.items())
            d.update(new)
            save_settings(d)
            if changed and d["installed"]:
                restart()
                out.append("fan service settings changed, the fan curve was restarted")
            else:
                out.append("fan service settings unchanged" if not changed else "fan service settings saved ( the fan curve is not installed )")
        am = _APPLY_RE.search(rest)
        if am:
            out.append("applied" if apply_fans(am.group(1) or "") else "apply reported a problem, see the agent log")
        return 0, "\n".join(out)
    um = _UNIT_TEE_RE.search(c)
    if um:
        # the worker panel's Fan curve conf editor: the settings of the written fan-curve.service ( Restart after apply adds the restart line )
        new = _unit_settings(um.group(1))
        d = load_settings()
        changed = [k for k, v in new.items() if d.get(k) != v]
        d.update(new)
        d["installed"] = True
        save_settings(d)
        out = [f"fan service settings saved ( {len(new)} read from ExecStart{', ' + ', '.join(changed) + ' changed' if changed else ', unchanged'} )"]
        if _RESTART_LINE_RE.search(c[um.end():]):
            out.append(restart())
        else:
            out.append("not restarted ( Restart after apply was off ), the new settings are used when the fan curve restarts")
        return 0, "\n".join(out)
    if _RESTART_LINE_RE.search(c):
        if not load_settings()["installed"]:
            return 1, "fan-curve.service is not installed ( the fan curve is not installed )"
        return 0, restart()
    if "install_fan-curve.sh" in c:
        cm = re.search(r'--curve\s+"([^"]*)"', c)
        return 0, install(cm.group(1) if cm else "")
    if "systemctl disable --now fan-curve.service" in c:
        return 0, remove()
    if c == "cat /etc/systemd/system/fan-curve.service":
        if not load_settings()["installed"]:
            return 1, "/etc/systemd/system/fan-curve.service: no such file ( the fan curve is not installed )"
        return 0, unit_text()
    mm = re.match(r"^journalctl -u fan-curve\.service -n (\d+) --no-pager$", c)
    if mm:
        return 0, _tail(LOG_FILE, int(mm.group(1))) or "no fan curve log yet"
    if c == "cat /usr/local/bin/gpu_apply_fans.sh":
        return mc_cat(FAN_SCRIPT)
    return None


def mc_cat(path):
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            return 0, f.read().rstrip("\n")
    except OSError:
        return 1, f"{path}: no such file"
