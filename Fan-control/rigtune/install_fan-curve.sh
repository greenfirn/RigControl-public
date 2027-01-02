# options: --curve "temp:percent,temp:percent,..."  sets the fan curve, for example
#   curl -fsSL URL | sudo bash -s -- --curve "30:30,40:45,50:65,55:90,65:100"
CURVE=""
while [ $# -gt 0 ]; do
    case "$1" in
        --curve) CURVE="${2:-}"; shift; [ $# -gt 0 ] && shift ;;
        --curve=*) CURVE="${1#*=}"; shift ;;
        -h|--help) echo "usage: sudo bash $0 [--curve \"30:30,40:45,50:65,55:90,65:100\"]"; exit 0 ;;
        *) echo "unknown option: $1 (usage: --curve \"temp:percent,temp:percent,...\")" >&2; exit 1 ;;
    esac
done
if [ -n "$CURVE" ] && ! [[ "$CURVE" =~ ^[0-9]+:[0-9]+(,[0-9]+:[0-9]+)+$ ]]; then
    echo "error: --curve must be at least two temp:percent points like 30:30,65:100 (got '$CURVE')" >&2
    exit 1
fi
# no --curve given: keep the curve of the installed service, if there is one
if [ -z "$CURVE" ] && [ -f /etc/systemd/system/fan-curve.service ]; then
    CURVE="$(sed -n 's/.*--curve "\([^"]*\)".*/\1/p' /etc/systemd/system/fan-curve.service)"
fi
if [ ! -x /usr/local/bin/rigtune ]; then
    echo "WARNING: /usr/local/bin/rigtune is not installed, the fan service needs it ( Update Agent > rigtune, or tools/rigtune/rigtune.py to /usr/local/bin/rigtune ), it will not start without it" >&2
fi
# --- write fan_curve.py --- NVML-based fan curve daemon (no Xorg/Coolbits needed)
sudo tee /usr/local/bin/fan_curve.py > /dev/null << 'EOF'
#!/usr/bin/env python3
"""
fan_curve.py — NVML-based fan curve daemon. Resets fans to automatic control on exit.
NVML access comes from rigtune (/usr/local/bin/rigtune by default).
"""
import argparse
import importlib.machinery
import importlib.util
import os
import signal
import socket
import sys
import time

# rigtune ( https://github.com/greenfirn/RigControl-public, tools/rigtune ), installed as /usr/local/bin/rigtune ( Update Agent > rigtune ):
DEFAULT_RIGTUNE_PATH = "/usr/local/bin/rigtune"

# Set in main() by load_rigtune()
nv = None

class RigtuneNvml:
    """The few NVML calls the daemon makes, on top of rigtune's driver layer ( a GPU handle is rigtune's Gpu object )."""
    NVML_TEMPERATURE_GPU = 0

    def __init__(self, module):
        self.rt = module
        self.NVMLError = module.DriverError
        self.driver = None
        self.gpus = {}

    def nvmlInit(self):
        self.driver = self.rt.Driver()
        self.driver.call("Init_v2")
        self.gpus = {gpu.index: gpu for gpu in self.driver.gpus()}

    def nvmlShutdown(self):
        driver, self.driver, self.gpus = self.driver, None, {}
        if driver is not None:
            driver.call("Shutdown")

    def nvmlDeviceGetCount(self):
        return self.driver.fetch("DeviceGetCount_v2")

    def nvmlDeviceGetHandleByIndex(self, index):
        if index not in self.gpus:
            raise self.NVMLError("DeviceGetHandleByIndex", 0, f"GPU {index} did not open")
        return self.gpus[index]

    def nvmlDeviceGetName(self, handle):
        return handle.name

    def nvmlDeviceGetTemperature(self, handle, sensor):
        return handle.temperature()

    def nvmlDeviceGetNumFans(self, handle):
        return handle.fan_count()

    def nvmlDeviceSetFanSpeed_v2(self, handle, fan, percent):
        handle.fan_fixed(fan, int(percent))

    def nvmlDeviceSetDefaultFanSpeed_v2(self, handle, fan):
        handle.fan_auto(fan)

def load_rigtune(path):
    """Load rigtune.py as a library ( it has a __main__ guard, importing it runs nothing ). The file can be named rigtune or rigtune.py."""
    loader = importlib.machinery.SourceFileLoader("rigtune", path)
    spec = importlib.util.spec_from_loader("rigtune", loader)
    module = importlib.util.module_from_spec(spec)
    sys.modules["rigtune"] = module
    loader.exec_module(module)
    missing = [name for name in ("Driver", "DriverError") if not hasattr(module, name)]
    if missing:
        raise ImportError(f"{path} is missing: {', '.join(missing)}")
    return RigtuneNvml(module)
# Default temp(C) -> fan(%) curve. Edit to taste, or override with --curve.
DEFAULT_CURVE = [
    (30, 30),
    (45, 35),
    (55, 45),
    (65, 55),
    (75, 75),
    (83, 100),
]
_shutdown_requested = False
def _handle_signal(signum, frame):
    global _shutdown_requested
    _shutdown_requested = True
def sd_notify(message):
    """Send a message to systemd via NOTIFY_SOCKET; no-op if not running under systemd."""
    addr = os.environ.get("NOTIFY_SOCKET")
    if not addr:
        return
    if addr[0] == "@":
        addr = "\0" + addr[1:]
    try:
        sock = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM | socket.SOCK_CLOEXEC)
        try:
            sock.connect(addr)
            sock.sendall(message.encode())
        finally:
            sock.close()
    except OSError:
        # Don't let a notify-socket hiccup take down fan control.
        pass
def parse_curve(spec):
    """Parse 'temp:pct,temp:pct,...' into a sorted list of (temp, pct) tuples."""
    points = []
    for pair in spec.split(","):
        temp_s, pct_s = pair.split(":")
        points.append((float(temp_s), float(pct_s)))
    points.sort(key=lambda p: p[0])
    if len(points) < 2:
        raise ValueError("Curve needs at least two points")
    return points
def temp_to_pct(temp, curve):
    """Linear interpolation between curve points. Clamps below/above the ends."""
    if temp <= curve[0][0]:
        return curve[0][1]
    if temp >= curve[-1][0]:
        return curve[-1][1]
    for (t0, p0), (t1, p1) in zip(curve, curve[1:]):
        if t0 <= temp <= t1:
            if t1 == t0:
                return p1
            frac = (temp - t0) / (t1 - t0)
            return p0 + frac * (p1 - p0)
    return curve[-1][1]
def get_gpu_indices(index_arg):
    if index_arg is not None and index_arg >= 0:
        return [index_arg]
    count = nv.nvmlDeviceGetCount()
    return list(range(count))
def reset_to_auto(handles):
    for idx, handle in handles.items():
        try:
            num_fans = nv.nvmlDeviceGetNumFans(handle)
            for fan in range(num_fans):
                nv.nvmlDeviceSetDefaultFanSpeed_v2(handle, fan)
            print(f"[FAN] GPU {idx}: reset {num_fans} fan(s) to AUTO")
        except nv.NVMLError as error:
            print(f"[FAN] GPU {idx}: WARN could not reset to auto ({error})")
def passthrough_gpus(base="/sys/bus/pci/devices"):
    """GPU-passthrough check (same rule as the RigControl agent): PCI addresses of every NVIDIA
    GPU bound to vfio-pci. Those GPUs belong to a VM (OctaSpace VM mode / KVM passthrough):
    the host cannot see them through NVML and the renter controls their fans."""
    try:
        entries = os.listdir(base)
    except OSError:
        return []
    bound = []
    for e in sorted(entries):
        d = os.path.join(base, e)
        try:
            with open(os.path.join(d, "class")) as f:
                if not f.read().strip().startswith("0x03"):
                    continue
            with open(os.path.join(d, "vendor")) as f:
                if f.read().strip() != "0x10de":
                    continue
            link = os.path.join(d, "driver")
            drv = os.path.basename(os.path.realpath(link)) if os.path.exists(link) else ""
        except OSError:
            continue
        if drv == "vfio-pci":
            bound.append(e)
    return bound
def start_nvml(index_arg, ignored=()):
    """nvmlInit + handles for the GPUs to control. Raises on failure, NVML is shut down again."""
    nv.nvmlInit()
    try:
        indices = get_gpu_indices(index_arg)
        if not indices:
            raise RuntimeError("no GPUs found")
        handles = {}
        for idx in indices:
            if idx in ignored:
                print(f"[FAN] GPU {idx}: ignored after too many failures, not controlled")
                continue
            handles[idx] = nv.nvmlDeviceGetHandleByIndex(idx)
            print(f"[FAN] Controlling GPU {idx}: {nv.nvmlDeviceGetName(handles[idx])}")
        return handles
    except Exception:
        try:
            nv.nvmlShutdown()
        except Exception:
            pass
        raise
def release_nvml():
    """Shut NVML down so nothing on the host keeps the GPUs open. Nothing is written to the GPUs:
    they are being handed to a VM (reset by the hand-over itself), a reset here would only fail or hang."""
    try:
        nv.nvmlShutdown()
    except Exception as error:
        print(f"[FAN] WARN nvmlShutdown failed ({error})")
def interruptible_sleep(seconds):
    # Sleep in small chunks so SIGTERM/SIGINT is handled promptly
    slept = 0.0
    while slept < seconds and not _shutdown_requested:
        time.sleep(min(0.5, seconds - slept))
        slept += 0.5
BACKOFF_STEPS = [2, 5, 15, 30, 60]
REINIT_MIN_INTERVAL = 300.0   # at most one NVML restart per GPU-read failure streak every 5 minutes
class FailureTracker:
    """Per-key (GPU read / GPU fan write / NVML start) failure back-off, so a GPU that keeps failing is
    retried less and less often instead of every tick, and the log is not flooded."""
    LOG_EVERY = 60.0
    def __init__(self, max_backoff):
        self.max_backoff = max_backoff
        self.fails = {}
        self.next_try = {}
        self.last_log = {}
        self.streak = {}   # consecutive failures per key, kept over NVML restarts (reset only by a success)
    def ready(self, key):
        return time.monotonic() >= self.next_try.get(key, 0.0)
    def failure(self, key, message):
        """Record a failure, log it (first one, then about once a minute), return the wait before the next try."""
        n = self.fails.get(key, 0) + 1
        self.fails[key] = n
        self.streak[key] = self.streak.get(key, 0) + 1
        delay = min(self.max_backoff, BACKOFF_STEPS[min(n - 1, len(BACKOFF_STEPS) - 1)])
        now = time.monotonic()
        self.next_try[key] = now + delay
        label = "NVML" if key[0] == "nvml" else f"GPU {key[1]}"
        if n == 1:
            print(f"[FAN] {label}: WARN {message}, retrying in {delay:g}s")
            self.last_log[key] = now
        elif now - self.last_log.get(key, 0.0) >= self.LOG_EVERY:
            print(f"[FAN] {label}: WARN {message}, still failing ({n} in a row), retrying every {delay:g}s")
            self.last_log[key] = now
        return delay
    def success(self, key):
        n = self.fails.pop(key, 0)
        self.streak.pop(key, None)
        self.next_try.pop(key, None)
        self.last_log.pop(key, None)
        if n:
            label = "NVML" if key[0] == "nvml" else f"GPU {key[1]}"
            print(f"[FAN] {label}: OK again after {n} failure(s)")
    def max_streak(self, kind):
        return max([n for k, n in self.fails.items() if k[0] == kind] or [0])
    def streak_of(self, key):
        return self.streak.get(key, 0)
    def forget(self, idx):
        for d in (self.fails, self.streak, self.next_try, self.last_log):
            for k in [k for k in d if k[1] == idx]:
                d.pop(k, None)
    def reset(self, full=False):
        self.fails.clear()
        self.next_try.clear()
        self.last_log.clear()
        if full:
            self.streak.clear()
def watchdog_sleep(seconds, step):
    """Wait up to `seconds` but keep pinging the systemd watchdog every `step` seconds."""
    end = time.monotonic() + seconds
    while not _shutdown_requested and time.monotonic() < end:
        sd_notify("WATCHDOG=1")
        interruptible_sleep(min(step, max(0.0, end - time.monotonic())))
def main():
    parser = argparse.ArgumentParser(description="NVML fan curve daemon")
    parser.add_argument("--index", type=int, default=-1,
                         help="GPU index to control (-1 = all GPUs, default)")
    parser.add_argument("--interval", type=float, default=2.0,
                         help="Poll interval in seconds (default: 2)")
    parser.add_argument("--hysteresis", type=float, default=5.0,
                         help="Minimum %% change before re-issuing a fan-speed "
                              "write (default: 5)")
    parser.add_argument("--curve", type=str, default=None,
                         help="Custom curve as 'temp:pct,temp:pct,...' "
                              "e.g. '30:30,50:40,65:55,75:75,83:100'")
    parser.add_argument("--cooldown-delta", type=float, default=10.0,
                         help="Temp drop (C) below the recent peak that triggers "
                              "a hold before lowering the fan (default: 10, "
                              "0 disables holding)")
    parser.add_argument("--cooldown-seconds", type=float, default=15.0,
                         help="How long a drop must hold before the fan is "
                              "actually lowered (default: 15)")
    parser.add_argument("--resume-delay", type=float, default=10.0,
                         help="Seconds the GPUs must stay out of passthrough before fan "
                              "control resumes, in case they go straight back (default: 10)")
    parser.add_argument("--max-backoff", type=float, default=60.0,
                         help="Longest wait in seconds between retries of a failing GPU "
                              "read / fan write / NVML start; waits grow 2, 5, 15, 30, 60s "
                              "(default: 60)")
    parser.add_argument("--reinit-after", type=int, default=5,
                         help="Restart NVML after this many failed temperature reads in a "
                              "row on a GPU, to drop stale handles (default: 5, 0 disables)")
    parser.add_argument("--ignore-after", type=int, default=10,
                         help="After this many failures in a row (temperature read or fan "
                              "write) on a GPU: reset its fans to AUTO and stop controlling "
                              "it until the service is restarted (default: 10, 0 disables)")
    parser.add_argument("--rigtune", type=str,
                         default=os.environ.get("RIGTUNE_PATH", DEFAULT_RIGTUNE_PATH),
                         help="Path to rigtune "
                              f"(default: {DEFAULT_RIGTUNE_PATH}, or $RIGTUNE_PATH)")
    args = parser.parse_args()
    curve = parse_curve(args.curve) if args.curve else DEFAULT_CURVE
    global nv
    try:
        nv = load_rigtune(args.rigtune)
    except (OSError, SyntaxError, ImportError) as error:
        print(f"[FAN] FATAL: could not load rigtune from {args.rigtune}: {error}")
        sys.exit(1)
    print(f"[FAN] Using rigtune: {args.rigtune}")
    signal.signal(signal.SIGINT, _handle_signal)
    signal.signal(signal.SIGTERM, _handle_signal)
    handles = {}
    last_pct = {}
    peak_temp = {}
    hold_since = {}
    nvml_up = False
    ready_sent = False
    paused = False
    clear_since = None
    tracker = FailureTracker(args.max_backoff)
    last_reinit = None
    ignored = set()
    try:
        while not _shutdown_requested:
            # --- GPU passthrough safety: GPUs bound to vfio-pci belong to a VM ---
            # fan control is paused and NVML released (the host must not touch or hold
            # those GPUs, the renter controls their fans), and resumes when they come back.
            pt = passthrough_gpus()
            if pt:
                if nvml_up:
                    print(f"[FAN] GPU passthrough detected ({', '.join(pt)} bound to vfio-pci): "
                          f"fan control paused, NVML released (no reset is attempted)")
                    release_nvml()
                    handles.clear()
                    last_pct.clear()
                    peak_temp.clear()
                    hold_since.clear()
                    tracker.reset(full=True)
                    ignored.clear()
                    nvml_up = False
                elif not paused:
                    print(f"[FAN] GPU passthrough detected ({', '.join(pt)} bound to vfio-pci): "
                          f"fan control paused")
                if clear_since is not None:
                    print("[FAN] GPU passthrough is back, resume wait cancelled")
                clear_since = None
                paused = True
                if not ready_sent:
                    sd_notify("READY=1\nSTATUS=GPU passthrough (VM), fan control paused")
                    ready_sent = True
                sd_notify("WATCHDOG=1\nSTATUS=GPU passthrough (VM), fan control paused")
                interruptible_sleep(args.interval)
                continue
            if paused:
                # passthrough ended: wait --resume-delay seconds without it coming back before touching the GPUs
                if clear_since is None:
                    clear_since = time.monotonic()
                    print(f"[FAN] GPU passthrough ended, waiting {args.resume_delay:.0f}s before resuming "
                          f"(in case it comes back)")
                if time.monotonic() - clear_since < args.resume_delay:
                    sd_notify("WATCHDOG=1\nSTATUS=GPU passthrough ended, waiting to resume")
                    interruptible_sleep(min(args.interval, 1.0))
                    continue
            if not nvml_up:
                try:
                    handles = start_nvml(args.index, ignored)
                except Exception as error:
                    if not ready_sent and not paused:
                        print(f"[FAN] FATAL: could not start NVML fan control: {error}")
                        sys.exit(1)
                    delay = tracker.failure(("nvml", 0), f"could not restart NVML fan control ({error})")
                    watchdog_sleep(max(args.interval, delay), args.interval)
                    continue
                tracker.success(("nvml", 0))
                nvml_up = True
                if paused:
                    print("[FAN] GPU passthrough ended, fan control resumed")
                    paused = False
                    clear_since = None
                else:
                    print(f"[FAN] Curve: {curve}")
                    print(f"[FAN] Interval={args.interval}s Hysteresis={args.hysteresis}%")
                if not ready_sent:
                    sd_notify("READY=1\nSTATUS=Controlling {} GPU(s)".format(len(handles)))
                    ready_sent = True
                else:
                    sd_notify("STATUS=Controlling {} GPU(s)".format(len(handles)))
            to_ignore = []
            for idx, handle in handles.items():
                if not tracker.ready(("temp", idx)):
                    continue
                try:
                    temp = nv.nvmlDeviceGetTemperature(handle, nv.NVML_TEMPERATURE_GPU)
                except nv.NVMLError as error:
                    tracker.failure(("temp", idx), f"temp read failed ({error})")
                    if args.ignore_after > 0 and tracker.streak_of(("temp", idx)) >= args.ignore_after:
                        to_ignore.append((idx, "temperature reads"))
                    continue
                tracker.success(("temp", idx))
                target_pct = round(temp_to_pct(temp, curve))
                prev_pct = last_pct.get(idx)
                # --- cooldown hold: debounce downward moves against temp spikes ---
                peak = peak_temp.get(idx, temp)
                if temp >= peak:
                    peak_temp[idx] = temp
                    hold_since[idx] = None
                elif args.cooldown_delta > 0:
                    drop = peak - temp
                    if drop >= args.cooldown_delta:
                        if hold_since.get(idx) is None:
                            hold_since[idx] = time.monotonic()
                            print(f"[FAN] GPU {idx}: {temp}C is {drop:.0f}C below "
                                  f"peak {peak:.0f}C, holding fan for "
                                  f"{args.cooldown_seconds:.0f}s before lowering")
                        held_for = time.monotonic() - hold_since[idx]
                        if held_for < args.cooldown_seconds:
                            target_pct = prev_pct if prev_pct is not None else target_pct
                        else:
                            peak_temp[idx] = temp
                            hold_since[idx] = None
                    else:
                        hold_since[idx] = None
                # --- end cooldown hold ---
                if (prev_pct is None or abs(target_pct - prev_pct) >= args.hysteresis) and tracker.ready(("fan", idx)):
                    try:
                        num_fans = nv.nvmlDeviceGetNumFans(handle)
                        for fan in range(num_fans):
                            nv.nvmlDeviceSetFanSpeed_v2(handle, fan, target_pct)
                        print(f"[FAN] GPU {idx}: {temp}C -> {target_pct}% "
                              f"({num_fans} fan(s))")
                        last_pct[idx] = target_pct
                        tracker.success(("fan", idx))
                    except nv.NVMLError as error:
                        tracker.failure(("fan", idx), f"fan-set failed ({error})")
                        if args.ignore_after > 0 and tracker.streak_of(("fan", idx)) >= args.ignore_after:
                            to_ignore.append((idx, "fan writes"))
            for idx, why in to_ignore:
                if idx not in handles:
                    continue
                print(f"[FAN] GPU {idx}: {args.ignore_after} {why} failed in a row, resetting its fans to AUTO "
                      f"and ignoring this GPU (restart the service to control it again)")
                try:
                    reset_to_auto({idx: handles[idx]})
                except Exception as error:
                    print(f"[FAN] GPU {idx}: WARN could not reset to auto ({error})")
                handles.pop(idx, None)
                last_pct.pop(idx, None)
                peak_temp.pop(idx, None)
                hold_since.pop(idx, None)
                tracker.forget(idx)
                ignored.add(idx)
                if not handles:
                    print("[FAN] all GPUs are ignored, fan control is idle")
            if (args.reinit_after > 0 and tracker.max_streak("temp") >= args.reinit_after
                    and (last_reinit is None or time.monotonic() - last_reinit >= REINIT_MIN_INTERVAL)):
                print(f"[FAN] GPU temperature reads failed {args.reinit_after} times in a row, restarting NVML")
                last_reinit = time.monotonic()
                release_nvml()
                handles.clear()
                last_pct.clear()
                peak_temp.clear()
                hold_since.clear()
                tracker.reset()
                nvml_up = False
            sd_notify("WATCHDOG=1")
            interruptible_sleep(args.interval)
        print("[FAN] Shutdown requested, resetting fans to AUTO...")
        sd_notify("STOPPING=1")
    finally:
        if nvml_up:
            reset_to_auto(handles)
            nv.nvmlShutdown()
        print("[FAN] Clean exit.")
if __name__ == "__main__":
    main()

EOF
sudo chmod +x /usr/local/bin/fan_curve.py
# --- write fan-curve.service ---
sudo tee /etc/systemd/system/fan-curve.service > /dev/null << 'EOF'
[Unit]
Description=NVIDIA Fan Curve Controller (NVML, no Xorg/Coolbits required)
After=multi-user.target nvidia-persistenced.service
Wants=nvidia-persistenced.service
StartLimitIntervalSec=0
[Service]
Type=notify
NotifyAccess=main
User=root
Environment=PYTHONUNBUFFERED=1
# seconds to wait for startup (READY=1) before systemd kills and restarts the unit
TimeoutStartSec=30
# seconds between required watchdog pings; should stay above --interval + worst-case cooldown
WatchdogSec=15
# send SIGTERM on watchdog timeout so fan_curve.py resets fans to AUTO before exiting
WatchdogSignal=SIGTERM
ExecStartPre=/bin/bash -c 'sleep 3'
# per-rig curve — edit this line for each machine, then:
#   sudo systemctl daemon-reload && sudo systemctl restart fan-curve.service
ExecStart=/usr/bin/python3 /usr/local/bin/fan_curve.py \
    --interval 2 --hysteresis 5 \
    --cooldown-delta 10 --cooldown-seconds 15 \
    --resume-delay 10 --max-backoff 60 --reinit-after 5 --ignore-after 10 \
    --curve "30:30,40:45,50:65,55:90,65:100"
Restart=always
RestartSec=5
[Install]
WantedBy=multi-user.target
EOF
# put the chosen curve into the unit (the built-in default stays if there is none)
if [ -n "$CURVE" ]; then
    sudo sed -i "s|--curve \"[^\"]*\"|--curve \"$CURVE\"|" /etc/systemd/system/fan-curve.service
fi
sudo systemctl daemon-reload
sudo systemctl enable fan-curve.service
# restart, not start: on a re-run the service is already running and must pick up the new daemon and unit
sudo systemctl restart fan-curve.service
# should show "Status: Controlling N GPU(s)" once ready
sleep 2
sudo systemctl status fan-curve.service --no-pager -n 5
journalctl -u fan-curve.service -n 20 --no-pager
# follow the log live: journalctl -u fan-curve.service -f
