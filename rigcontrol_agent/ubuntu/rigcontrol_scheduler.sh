#!/bin/bash
# RigControl Scheduler - writes the scheduler program and the systemd service on a worker, does NOT enable or start it
#   sudo bash rigcontrol_scheduler.sh            write the files ( the agent install / update runs this )
#   sudo bash rigcontrol_scheduler.sh --remove   stop, disable and remove the service
# The schedule itself is edited in the dashboard ( Scheduler tab ) and saved to /etc/rigcontrol/rigcontrol-scheduler.json,
# the Scheduler tab's "Save and start scheduler" enables and starts the service ( an already running service is restarted here to load the new program )
set -euo pipefail
if [ "$(id -u)" -ne 0 ]; then echo "run as root: sudo bash $0" >&2; exit 1; fi
if [ "${1:-}" = "--remove" ]; then
    systemctl disable --now rigcontrol_scheduler.service 2>/dev/null || true
    rm -f /etc/systemd/system/rigcontrol_scheduler.service /usr/local/bin/rigcontrol_scheduler.py
    systemctl daemon-reload
    echo "scheduler service removed ( /etc/rigcontrol/rigcontrol-scheduler.json and /var/lib/rigcontrol/scheduler-state.json were kept )"
    exit 0
fi
mkdir -p /etc/rigcontrol /var/lib/rigcontrol
tee /usr/local/bin/rigcontrol_scheduler.py > /dev/null <<'EOF'
#!/usr/bin/env python3
"""
RigControl scheduler: applies a flightsheet to a slot ( cpu / gpu / aux ) between a start and a stop time on chosen days
and puts the previous flightsheet back at the stop time.
Reads /etc/rigcontrol/rigcontrol-scheduler.json ( written by the dashboard's Scheduler tab ) and
/etc/rigcontrol/rigcontrol-agent.conf ( CPU_SERVICE_NAME / GPU_SERVICE_NAME / AUX_SERVICE_NAME ).
Uses the worker's local time. State ( what is applied, the flightsheet to restore ) is kept in /var/lib/rigcontrol/scheduler-state.json.
--pause  stops the miners the scheduler has applied ( the current profile ) and keeps the scheduler from touching the slots until --resume
--resume starts them again when their schedule is still in its time window ( an ended one is handled by the normal check )
The pause is kept in /var/lib/rigcontrol/scheduler-control.json.
"""
import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import time
from datetime import datetime

DAYS = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
SLOTS = ("cpu", "gpu", "aux")
AGENT_CONF = "/etc/rigcontrol/rigcontrol-agent.conf"
CONTROL_PATH = "/var/lib/rigcontrol/scheduler-control.json"


def log(msg):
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


def read_agent_conf_value(key):
    try:
        with open(AGENT_CONF, encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if line.startswith(key + "="):
                    return line.split("=", 1)[1].strip().strip("\"'")
    except OSError:
        pass
    return ""


def service_name(slot):
    return read_agent_conf_value(f"{slot.upper()}_SERVICE_NAME") or f"miner-control_{slot}.service"


def slot_path(slot):
    return f"/etc/rigcontrol/rig-{slot}.json"


def read_text(path):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except OSError:
        return None


def write_text(path, text):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)


def load_json(path, default):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


_conf_cache = {}


def load_conf(path):
    try:
        st = os.stat(path)
    except OSError:
        _conf_cache.pop(path, None)
        return {}
    key = (st.st_mtime_ns, st.st_size)
    hit = _conf_cache.get(path)
    if hit and hit[0] == key:
        return hit[1]
    conf = load_json(path, {})
    if hit:
        log(f"schedule file changed, reloaded ( {len(conf.get('schedules', []))} rows )")
    _conf_cache[path] = (key, conf)
    return conf


def restart(slot):
    svc = service_name(slot)
    r = subprocess.run(["systemctl", "restart", svc], capture_output=True, text=True)
    log(f"{slot}: restart {svc} rc={r.returncode}" + (f" {r.stderr.strip()}" if r.returncode else ""))


def service_active(slot):
    return subprocess.run(["systemctl", "is-active", "--quiet", service_name(slot)]).returncode == 0


def stop_service(slot):
    svc = service_name(slot)
    r = subprocess.run(["systemctl", "stop", svc], capture_output=True, text=True)
    log(f"{slot}: stop {svc} rc={r.returncode}" + (f" {r.stderr.strip()}" if r.returncode else ""))


def sched_hash(sched):
    return hashlib.sha256(json.dumps(sched.get("json"), sort_keys=True).encode()).hexdigest()[:16]


def apply_tick(conf_path, state_path, now=None, do_restart=restart, do_stop=stop_service, active=service_active):
    now = now or datetime.now()
    conf = load_conf(conf_path)
    state = load_json(state_path, {})
    if not conf.get("enabled", False):
        return state
    if load_json(CONTROL_PATH, {}).get("paused"):
        return state   # paused from the dashboard ( SC Stop ): the slots are left alone until --resume
    schedules = [s for s in conf.get("schedules", []) if isinstance(s, dict) and s.get("slot") in SLOTS]
    changed = False
    for slot in SLOTS:
        want = desired_for_slot(schedules, slot, now.weekday(), now.hour * 60 + now.minute)
        cur = state.get(slot) or {}
        if want is not None:
            h = sched_hash(want)
            if cur.get("id") == want.get("id") and cur.get("hash") == h:
                continue
            body = want.get("json")
            if not isinstance(body, dict):
                log(f"{slot}: schedule {want.get('id')} has no flightsheet json, skipped")
                continue
            first = not cur.get("id")
            previous = cur.get("previous") if not first else read_text(slot_path(slot))
            was_active = cur.get("was_active") if not first else active(slot)
            if first:
                try:
                    same = json.loads(previous or "") == body
                except ValueError:
                    same = False
                if same and was_active:
                    state[slot] = {"id": want.get("id"), "hash": h, "previous": None, "was_active": False, "adopted": True}
                    log(f"{slot}: {body.get('flightsheetID', want.get('flightsheet_id'))} is already running, left as it is until the schedule ends ( schedule {want.get('id')} )")
                    changed = True
                    continue
            write_text(slot_path(slot), json.dumps(body, indent=2) + "\n")
            state[slot] = {"id": want.get("id"), "hash": h, "previous": previous, "was_active": bool(was_active)}
            log(f"{slot}: applying {body.get('flightsheetID', want.get('flightsheet_id'))} ( schedule {want.get('id')} )")
            do_restart(slot)
            changed = True
        elif cur.get("id"):
            previous = cur.get("previous")
            was_active = cur.get("was_active", True)
            if previous is not None:
                write_text(slot_path(slot), previous)
                log(f"{slot}: schedule ended, previous flightsheet restored")
            else:
                log(f"{slot}: schedule ended, there was no previous flightsheet to restore")
            if was_active and previous is not None:
                do_restart(slot)
            else:
                log(f"{slot}: it was not running before the schedule, stopping it")
                do_stop(slot)
            state[slot] = {}
            changed = True
    if changed:
        os.makedirs(os.path.dirname(state_path), exist_ok=True)
        write_text(state_path, json.dumps(state, indent=2))
    return state


def pause(conf_path, state_path, now=None, do_stop=stop_service):
    """Stops the miners the scheduler started and whose schedule is in its time window now ( a miner that was already running with that flightsheet
    when the window began is not the scheduler's, it is left running ) and keeps the scheduler from touching the slots"""
    now = now or datetime.now()
    state = load_json(state_path, {})
    conf = load_conf(conf_path)
    schedules = [s for s in conf.get("schedules", []) if isinstance(s, dict) and s.get("slot") in SLOTS]
    stopped = []
    for slot in SLOTS:
        cur = state.get(slot) or {}
        want = desired_for_slot(schedules, slot, now.weekday(), now.hour * 60 + now.minute)
        if cur.get("id") and not cur.get("adopted") and want is not None and want.get("id") == cur.get("id"):
            stopped.append(slot)
    for slot in stopped:
        do_stop(slot)
    os.makedirs(os.path.dirname(CONTROL_PATH), exist_ok=True)
    write_text(CONTROL_PATH, json.dumps({"paused": True, "stopped": stopped}, indent=2))
    log("paused" + ( f", stopped: {', '.join(stopped)}" if stopped else ", no miner started by a schedule in its time window, nothing to stop" ))
    return stopped


def resume(conf_path, state_path, now=None, do_restart=restart):
    """Ends the pause and starts the stopped slots again when their schedule is still in its time window"""
    now = now or datetime.now()
    ctl = load_json(CONTROL_PATH, {})
    stopped = [x for x in ctl.get("stopped", []) if x in SLOTS]
    os.makedirs(os.path.dirname(CONTROL_PATH), exist_ok=True)
    write_text(CONTROL_PATH, json.dumps({"paused": False, "stopped": []}, indent=2))
    conf = load_conf(conf_path)
    state = load_json(state_path, {})
    schedules = [s for s in conf.get("schedules", []) if isinstance(s, dict) and s.get("slot") in SLOTS]
    started = []
    for slot in stopped:
        want = desired_for_slot(schedules, slot, now.weekday(), now.hour * 60 + now.minute)
        if want is not None and (state.get(slot) or {}).get("id") == want.get("id"):
            do_restart(slot)
            started.append(slot)
        else:
            log(f"{slot}: its schedule is not in its time window now, not started ( the normal check handles it )")
    log("resumed" + ( f", started: {', '.join(started)}" if started else "" ))
    return started


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--conf", default="/etc/rigcontrol/rigcontrol-scheduler.json")
    ap.add_argument("--state", default="/var/lib/rigcontrol/scheduler-state.json")
    ap.add_argument("--interval", type=int, default=10)
    ap.add_argument("--once", action="store_true")
    ap.add_argument("--pause", action="store_true")
    ap.add_argument("--resume", action="store_true")
    args = ap.parse_args()
    if args.pause:
        pause(args.conf, args.state)
        return 0
    if args.resume:
        resume(args.conf, args.state)
        return 0
    log(f"started, conf={args.conf}")
    while True:
        try:
            apply_tick(args.conf, args.state)
        except Exception as e:
            log(f"error: {e}")
        if args.once:
            return 0
        time.sleep(args.interval)


if __name__ == "__main__":
    sys.exit(main())
EOF
chmod 755 /usr/local/bin/rigcontrol_scheduler.py
tee /etc/systemd/system/rigcontrol_scheduler.service > /dev/null <<'EOF'
[Unit]
Description=RigControl Scheduler
After=miner-control_gpu.service miner-control_cpu.service rigcontrol-agent.service
[Service]
Type=simple
User=root
ExecStart=/usr/bin/python3 /usr/local/bin/rigcontrol_scheduler.py --conf /etc/rigcontrol/rigcontrol-scheduler.json
Restart=always
RestartSec=10
StandardOutput=journal
StandardError=journal
[Install]
WantedBy=multi-user.target
EOF
[ -f /etc/rigcontrol/rigcontrol-scheduler.json ] || printf '{\n  "enabled": false,\n  "schedules": []\n}\n' > /etc/rigcontrol/rigcontrol-scheduler.json
systemctl daemon-reload
if systemctl is-active --quiet rigcontrol_scheduler.service; then systemctl restart rigcontrol_scheduler.service; echo "scheduler service updated and restarted"; else echo "scheduler service installed, not enabled and not started ( Scheduler tab > Save and start scheduler )"; fi
