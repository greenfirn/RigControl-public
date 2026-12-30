"""RigControl Windows agent: scheduler. The Scheduler tab of the dashboard sends Ubuntu commands ( install the scheduler service, save the schedule,
save and start, remove the service, cat the schedule file ); this module answers them on Windows. The scheduler itself is a thread of the agent
( no Windows service or scheduled task, the agent starts it when it starts when it was installed and started, like the miners and the fan curve ).
It applies a flightsheet to a slot ( cpu / gpu / aux ) between a start and a stop time on chosen days and puts the previous flightsheet back at
the stop time, with the same rules as rigcontrol_scheduler.sh. Files in the miner-control folder: rigcontrol-scheduler.json ( the schedule,
written by the dashboard ), scheduler-state.json ( what is applied, the flightsheet to restore ) and scheduler_service.json ( installed / started ).
Uses the worker's local time."""
import hashlib
import json
import os
import re
import socket
import threading
import time
from datetime import datetime

import rigcontrol_miner_control_win as mc

DAYS = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
SLOTS = ("cpu", "gpu", "aux")
SCHED_DIR = mc.MC_DIR
CONF_FILE = os.path.join(SCHED_DIR, "rigcontrol-scheduler.json")
STATE_FILE = os.path.join(SCHED_DIR, "scheduler-state.json")
SERVICE_FILE = os.path.join(SCHED_DIR, "scheduler_service.json")
CONTROL_FILE = os.path.join(SCHED_DIR, "scheduler-control.json")   # paused from the dashboard ( SC Stop ), the slots the pause stopped
INTERVAL_SECONDS = 10
_lock = threading.Lock()
_thread = None
_stop = threading.Event()


def _log(msg):
    try:
        mc._log(f"[Scheduler] {msg}")
    except Exception:
        print(f"[Scheduler] {datetime.now().strftime('%Y-%m-%d %H:%M:%S')} {msg}", flush=True)


def parse_hhmm(text):
    m = re.fullmatch(r"([01]?\d|2[0-3]):([0-5]\d)", str(text or "").strip())
    return int(m.group(1)) * 60 + int(m.group(2)) if m else None


def is_active(sched, weekday, minute):
    start, stop = parse_hhmm(sched.get("start")), parse_hhmm(sched.get("stop"))
    days = {d for d in sched.get("days", []) if d in DAYS}
    if start is None or stop is None or start == stop or not days:
        return False
    today, yesterday = DAYS[weekday], DAYS[(weekday - 1) % 7]
    if start < stop:
        return today in days and start <= minute < stop
    return (today in days and minute >= start) or (yesterday in days and minute < stop)


def desired_for_slot(schedules, slot, weekday, minute):
    active = [s for s in schedules if s.get("enabled", True) and s.get("slot") == slot and is_active(s, weekday, minute)]
    if not active:
        return None
    return max(active, key=lambda s: parse_hhmm(s.get("start")) or 0)


def _read_text(path):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except OSError:
        return None


def _write_text(path, text):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    os.replace(tmp, path)


def _load_json(path, default):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def service_state():
    d = _load_json(SERVICE_FILE, {})
    return {"installed": bool(d.get("installed")), "started": bool(d.get("started"))}


def _save_service(installed, started):
    _write_text(SERVICE_FILE, json.dumps({"installed": bool(installed), "started": bool(started)}, indent=2) + "\n")


def _restart(slot):
    try:
        r = mc.restart_slot(slot, socket.gethostname())
        _log(f"{slot}: restart: {r}")
    except Exception as e:
        _log(f"{slot}: restart failed: {e}")


def _stop_slot(slot):
    try:
        mc.stop_slot(slot)
        _log(f"{slot}: stopped")
    except Exception as e:
        _log(f"{slot}: stop failed: {e}")


def _sched_hash(sched):
    return hashlib.sha256(json.dumps(sched.get("json"), sort_keys=True).encode()).hexdigest()[:16]


def end_slot(slot, cur, do_restart, do_stop, why="schedule ended"):
    """What happens when a schedule is over ( or stopped from the dashboard ): the previous flightsheet comes back, the slot runs it when it was running before, else it is stopped"""
    previous = cur.get("previous")
    was_active = cur.get("was_active", True)
    if previous is not None:
        _write_text(mc.rig_file(slot), previous)
        _log(f"{slot}: {why}, previous flightsheet restored")
    else:
        _log(f"{slot}: {why}, there was no previous flightsheet to restore")
    if was_active and previous is not None:
        do_restart(slot)
    else:
        _log(f"{slot}: it was not running before the schedule, stopping it")
        do_stop(slot)


def apply_tick(now=None, do_restart=_restart, do_stop=_stop_slot, active=mc.slot_running):
    now = now or datetime.now()
    conf = _load_json(CONF_FILE, {})
    state = _load_json(STATE_FILE, {})
    if not conf.get("enabled", False):
        return state
    if _load_json(CONTROL_FILE, {}).get("paused"):
        return state   # paused from the dashboard ( SC Stop ): the slots are left alone until resume
    schedules = [s for s in conf.get("schedules", []) if isinstance(s, dict) and s.get("slot") in SLOTS]
    changed = False
    for slot in SLOTS:
        want = desired_for_slot(schedules, slot, now.weekday(), now.hour * 60 + now.minute)
        cur = state.get(slot) or {}
        slot_file = mc.rig_file(slot)
        if want is not None:
            h = _sched_hash(want)
            if cur.get("id") == want.get("id") and cur.get("hash") == h:
                continue
            body = want.get("json")
            if not isinstance(body, dict):
                _log(f"{slot}: schedule {want.get('id')} has no flightsheet json, skipped")
                continue
            first = not cur.get("id")
            previous = cur.get("previous") if not first else _read_text(slot_file)
            was_active = cur.get("was_active") if not first else active(slot)
            if first:
                try:
                    same = json.loads(previous or "") == body
                except ValueError:
                    same = False
                if same and was_active:
                    state[slot] = {"id": want.get("id"), "hash": h, "previous": None, "was_active": False, "adopted": True}
                    _log(f"{slot}: {body.get('flightsheetID', want.get('flightsheet_id'))} is already running, left as it is until the schedule ends ( schedule {want.get('id')} )")
                    changed = True
                    continue
            _write_text(slot_file, json.dumps(body, indent=2) + "\n")
            state[slot] = {"id": want.get("id"), "hash": h, "previous": previous, "was_active": bool(was_active)}
            _log(f"{slot}: applying {body.get('flightsheetID', want.get('flightsheet_id'))} ( schedule {want.get('id')} )")
            do_restart(slot)
            changed = True
        elif cur.get("id"):
            end_slot(slot, cur, do_restart, do_stop)
            state[slot] = {}
            changed = True
    if changed:
        _write_text(STATE_FILE, json.dumps(state, indent=2))
    return state


def pause(do_restart=_restart, do_stop=_stop_slot):
    """Stop from the dashboard: every applied schedule is ended like its time window ending ( the previous flightsheet comes back, running when it was running before,
    else stopped ), then the scheduler leaves the slots alone until resume"""
    state = _load_json(STATE_FILE, {})
    ended = []
    for slot in SLOTS:
        cur = state.get(slot) or {}
        if cur.get("id"):
            end_slot(slot, cur, do_restart, do_stop, "stopped from the dashboard")
            state[slot] = {}
            ended.append(slot)
    if ended:
        _write_text(STATE_FILE, json.dumps(state, indent=2))
    _write_text(CONTROL_FILE, json.dumps({"paused": True}, indent=2))
    _log("paused" + ( f", ended: {', '.join(ended)}" if ended else ", no schedule was applied, nothing to end" ))
    return ended


def resume(now=None, do_restart=_restart, do_stop=_stop_slot, active=mc.slot_running):
    """Ends the pause: a schedule that is in its time window now is applied again at once ( like when its window starts ), the others wait for their window"""
    _write_text(CONTROL_FILE, json.dumps({"paused": False}, indent=2))
    before = _load_json(STATE_FILE, {})
    state = apply_tick(now=now, do_restart=do_restart, do_stop=do_stop, active=active)
    started = [slot for slot in SLOTS if (state.get(slot) or {}).get("id") and not (before.get(slot) or {}).get("id")]
    _log("resumed" + ( f", applied: {', '.join(started)}" if started else ", no schedule is in its time window now" ))
    return started


def _loop(stop_event):
    _log("started")
    while not stop_event.is_set():
        try:
            apply_tick()
        except Exception as e:
            _log(f"error: {e}")
        stop_event.wait(INTERVAL_SECONDS)
    _log("stopped")


def running():
    return bool(_thread and _thread.is_alive() and not _stop.is_set())


def start():
    global _thread
    with _lock:
        if running():
            return "already running"
        _stop.clear()
        _thread = threading.Thread(target=_loop, args=(_stop,), daemon=True, name="rigcontrol-scheduler")
        _thread.start()
    return "started"


def stop():
    _stop.set()
    t = _thread
    if t and t.is_alive():
        t.join(15)
    return "stopped"


def status():
    """For the telemetry ( scheduler_service ): state, paused ( SC Stop ) and the schedule applied to each slot now. None when the scheduler is not installed"""
    if not service_state()["installed"]:
        return None
    names = {x.get("id"): x.get("name") or x.get("flightsheet_id") or x.get("id") for x in (_load_json(CONF_FILE, {}).get("schedules") or []) if isinstance(x, dict)}
    state = _load_json(STATE_FILE, {})
    return {"state": "active" if running() else "inactive", "enabled": "enabled" if service_state()["started"] else "disabled", "service": "rigcontrol_scheduler.service", "uptime_seconds": 0,
            "sc_paused": bool(_load_json(CONTROL_FILE, {}).get("paused")),
            "sc_slots": {slot: str(names.get((state.get(slot) or {}).get("id"), (state.get(slot) or {}).get("id"))) for slot in SLOTS if (state.get(slot) or {}).get("id")}}


def autostart():
    """At agent start: the scheduler runs again when it was installed and started ( like the service at boot )"""
    try:
        s = service_state()
        if s["installed"] and s["started"]:
            _log(f"{start()} ( at agent start )")
    except Exception as e:
        _log(f"{e}")


def install():
    s = service_state()
    _save_service(True, s["started"])
    if not os.path.exists(CONF_FILE):
        _write_text(CONF_FILE, '{\n  "enabled": false,\n  "schedules": []\n}\n')
    return "scheduler service installed" + ( " and running" if running() else ", not started ( the Scheduler tab's Save and start scheduler starts it )" )


def remove():
    stop()
    _save_service(False, False)
    return "scheduler service stopped, disabled and removed ( the schedule file and the state file were kept )"


_CONF_TEE_RE = re.compile(r"tee\s+/etc/rigcontrol/rigcontrol-scheduler\.json\s*>\s*/dev/null\s*<<\s*'?(RIGCONTROL_SCHEDULER_CONF_EOF)'?[ \t]*\r?\n(.*?)\r?\n[ \t]*\1[ \t]*(?:\r?\n|$)", re.S)


def handles(command):
    c = command or ""
    return bool(_CONF_TEE_RE.search(c) or "rigcontrol_scheduler.sh" in c or "rigcontrol_scheduler.service" in c or "rigcontrol_scheduler.py" in c
                or re.match(r"^\s*cat\s+/etc/rigcontrol/rigcontrol-scheduler\.json\s*$", c))


def handle(command):
    """( returncode, text ) for the scheduler commands of the dashboard, None when it is not one"""
    c = (command or "").strip()
    m = _CONF_TEE_RE.search(c)
    if m:
        body = m.group(2).replace("\r\n", "\n").strip("\n") + "\n"
        try:
            json.loads(body)
        except ValueError as e:
            return 1, f"the schedule is not valid json: {e}"
        _write_text(CONF_FILE, body)
        out = [f"schedule saved ( {len(json.loads(body).get('schedules', []))} rows )"]
        rest = c[m.end():]
        s = service_state()
        if "enable --now rigcontrol_scheduler.service" in rest:
            if not s["installed"]:
                out.append("scheduler service is not installed on this worker, use Install service first")
            else:
                _save_service(True, True)
                start()
                out.append("scheduler service enabled and running")
        elif running():
            out.append("schedule saved, the running scheduler service picks it up within seconds")
        else:
            out.append("schedule saved, the scheduler service is not running ( use Save and start scheduler )")
        return 0, "\n".join(out)
    if "rigcontrol_scheduler.py --pause" in c:
        ended = pause()
        return 0, "scheduler stopped" + ( f", schedules ended like their window ending: {', '.join(ended)}" if ended else ", no schedule was applied, nothing to end" )
    if re.search(r"systemctl\s+enable\s+rigcontrol_scheduler\.service", c):
        if not service_state()["installed"]:
            return 1, "scheduler service is not installed on this worker, use Install service first"
        _save_service(True, True)
        started_thread = start() if re.search(r"systemctl\s+start\s+rigcontrol_scheduler\.service", c) else ""
        return 0, "scheduler service enabled ( starts with the agent )" + ( f", {started_thread}" if started_thread else "" )
    if re.search(r"systemctl\s+disable\s+rigcontrol_scheduler\.service", c):
        st = service_state()
        _save_service(st["installed"], False)
        if re.search(r"systemctl\s+stop\s+rigcontrol_scheduler\.service", c):
            stop()
            return 0, "scheduler service disabled and stopped ( the schedules it applied stay as they are )"
        return 0, "scheduler service disabled ( does not start with the agent, a running one keeps running )"
    if "rigcontrol_scheduler.py --resume" in c or re.search(r"systemctl\s+start\s+rigcontrol_scheduler\.service", c):
        if not service_state()["installed"]:
            return 1, "scheduler service is not installed on this worker, use Install service first"
        started_thread = start() if not running() else "already running"
        out = [f"scheduler service {started_thread}"] if started_thread != "already running" else []
        if "--resume" in c:
            started = resume()
            out.append("scheduler resumed" + ( f", applied: {', '.join(started)}" if started else ", no schedule is in its time window now" ))
        return 0, "\n".join(out) or "scheduler service is running"
    if re.search(r"systemctl\s+restart\s+rigcontrol_scheduler\.service", c):
        if not service_state()["installed"]:
            return 1, "scheduler service is not installed on this worker, use Install service first"
        stop()
        return 0, "scheduler service restarted ( " + start() + " )"
    if "disable --now rigcontrol_scheduler.service" in c:
        return 0, remove()
    if "rigcontrol_scheduler.sh" in c:
        if "--remove" in c:
            return 0, remove()
        return 0, install()
    if re.match(r"^cat\s+/etc/rigcontrol/rigcontrol-scheduler\.json$", c):
        txt = _read_text(CONF_FILE)
        if txt is None:
            return 1, "/etc/rigcontrol/rigcontrol-scheduler.json: no such file"
        return 0, txt
    m2 = re.match(r"^(?:sudo\s+)?systemctl\s+(?:is-active|status)\s+(?:--quiet\s+)?rigcontrol_scheduler\.service$", c)
    if m2:
        return (0, "active") if running() else (3, "inactive")
    return None
