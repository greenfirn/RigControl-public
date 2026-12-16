[Get started](../README.md#get-started)

-- service status, log -- developed with help from and description by claude.ai

```
7950x-1-3090 systemd[1]: Starting fan-curve.service - NVIDIA Fan Curve Controller (NVML, no Xorg/Coolbits required)...
7950x-1-3090 python3[2701589]: [FAN] Using py-nvtool: /usr/sbin/py-nvtool
7950x-1-3090 python3[2701589]: [FAN] Controlling GPU 0: NVIDIA GeForce RTX 3090
7950x-1-3090 python3[2701589]: [FAN] Curve: [(30.0, 30.0), (45.0, 55.0), (55.0, 65.0), (60.0, 85.0), (65.0, 100.0)]
7950x-1-3090 python3[2701589]: [FAN] Interval=2.0s Hysteresis=2.0%
7950x-1-3090 systemd[1]: Started fan-curve.service - NVIDIA Fan Curve Controller (NVML, no Xorg/Coolbits required).
7950x-1-3090 python3[2701589]: [FAN] GPU 0: 60C -> 85% (2 fan(s))
7950x-1-3090 python3[2701589]: [FAN] GPU 0: 59C -> 81% (2 fan(s))
```

-- credit to https://github.com/Akisoft41/py-nvtool for py-nvtool fan control --

# NVML Fan Curve

A small headless NVIDIA fan curve daemon. It sets fan speed from GPU temperature through NVML (`libnvidia-ml.so`, the same library `nvidia-smi` uses): no X server, no `nvidia-settings`, no Coolbits, and it works the same when the GPU is idle or under full load. The usual `nvidia-settings` method needs a fake Xorg on a headless worker, and repeated NV-CONTROL calls under heavy load can upset the GPU's GSP firmware (Xid 109/119/154 errors).

> **GPU passthrough:** fans can not be controlled while a GPU is passed through to a VM (for example an [OctaSpace VM rental](https://docs.octa.space/vm-mode-gpu-passthrough)). The GPU belongs to the VM then, the host can not see it through NVML and the renter controls its fans. The daemon notices GPUs bound to `vfio-pci`, pauses and releases NVML so the host stops holding the GPUs, and resumes by itself 10 seconds after they come back to the host (the wait restarts if they go straight back to the VM). **Not tested yet:** this detection has not been tried on a real OctaSpace VM rental. It does not try to reset the fans or anything else once a GPU is passed through, the hand-over resets the GPU by itself and a reset from the host would only fail or hang.

## Install

```bash
# 1. py-nvtool ( the RigControl copy of upstream v0.2.0, see below ), the daemon loads it as a library
sudo curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/py-nvtool/py-nvtool.py -o /usr/sbin/py-nvtool && sudo chmod +x /usr/sbin/py-nvtool

# check it works
sudo py-nvtool

# 2. write fan_curve.py + fan-curve.service, enable and (re)start it. safe to run again to update,
#    it keeps the installed curve, or set one: add --curve "30:30,40:45,50:65,55:90,65:100" after bash "$f"
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Fan-control/py-nvtool/install_fan-curve.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Fan-control/py-nvtool/install_fan-curve.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

To install with your own fan curve (`temp(°C):fan(%)` points), add `--curve`:

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Fan-control/py-nvtool/install_fan-curve.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Fan-control/py-nvtool/install_fan-curve.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --curve "30:30,45:55,55:65,60:85,65:100"; rc=$?; rm -f "$f"; (exit $rc)
```

step 1 installs the RigControl copy of py-nvtool ([py-nvtool/py-nvtool.py](../py-nvtool/py-nvtool.py)), upstream v0.2.0 with one change: when a call resets the locked clocks (`--setcore 0` / `--setmem 0`) the core and mem offsets are applied first, upstream applies them last. unlocking the mem clock changes the GPU's power profile, and with a very high core offset still on the GPU can need a reset. a reset call should include `--setcoreoffset 0`. details in [NOTICE.md](../py-nvtool/NOTICE.md). the fan daemon does not use the offsets, so it works the same with the upstream original (`wget https://github.com/Akisoft41/py-nvtool/releases/download/v0.2.0/py-nvtool.py`, then `chmod +x` and `sudo cp` it to `/usr/sbin/py-nvtool`), only the reset order differs.

Needs the NVIDIA driver (`libnvidia-ml.so.1`), Python 3 (stdlib only) and root. NVIDIA persistence mode (`nvidia-persistenced`) is recommended. To upgrade py-nvtool on a worker that has it, run the command below: it replaces `/usr/sbin/py-nvtool` and restarts the fan service only if it is active (the daemon loads py-nvtool only when it starts). The overclock scripts run py-nvtool fresh each time and need no restart. For another location pass `--nvtool /path/to/py-nvtool` in the unit's `ExecStart` (or set `NVTOOL_PATH`).

```bash
sudo curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/py-nvtool/py-nvtool.py -o /usr/sbin/py-nvtool.new && sudo chmod +x /usr/sbin/py-nvtool.new && sudo mv -f /usr/sbin/py-nvtool.new /usr/sbin/py-nvtool && (systemctl is-active --quiet fan-curve.service && sudo systemctl restart fan-curve.service || true)
```


## Recommended

use one well planned fan curve at all times, for every algo. the fan speed is linearly interpolated between the curve points, so the gaps between points are averaged out: with `40:45,50:65` a GPU at 45°C runs the fans at 55%. a curve with a few well spaced points ends in smooth fan changes, no fixed speed per algo is needed, and the fans follow the temperature whatever is mining. per algo curves and fixed percents ([below](#fan-curve-per-algo--dashboard-overclocking-)) are optional extras.

## Files - py-nvtool/

| File | Purpose |
|---|---|
| [install_fan-curve.sh](py-nvtool/install_fan-curve.sh) | One-time setup for a new worker: writes `fan_curve.py` and `fan-curve.service`, enables and starts the service |
| [fan_curve.sh](py-nvtool/fan_curve.sh) | Rewrites only `/usr/local/bin/fan_curve.py` (the daemon) and restarts the service if it is installed. Update the daemon without touching the service settings: run the install command from step 2 above with `fan_curve.sh` in place of `install_fan-curve.sh` ( both in the url and in the `awk` path ) |
| [fan-curve.service.sh](py-nvtool/fan-curve.service.sh) | Rewrites only the systemd unit, then reloads and restarts it. Edit the `--curve` and other flags in this script, then run it |
| [gpu-burn-test.txt](py-nvtool/gpu-burn-test.txt), [render-stress-test.txt](py-nvtool/render-stress-test.txt) | Commands to load the GPUs (gpu-burn, a Blender render) while you watch the fan curve work |
| `/usr/sbin/py-nvtool` | The RigControl copy of [Akisoft41/py-nvtool](https://github.com/Akisoft41/py-nvtool) ([py-nvtool/](../py-nvtool/py-nvtool.py), offsets applied first on a clock reset). NVML bindings plus a command line tool (clocks, offsets, power limit, fans), also used by `gpu_reset_poststop.sh` (written by [gpu_reset - Nvidia(py-nvtool).sh](<../Overclocks/gpu_reset - Nvidia(py-nvtool).sh>)) |

## Usage

Manual test:

```bash
sudo python3 fan_curve.py                                  # all GPUs, default curve
sudo python3 fan_curve.py --index 0                         # GPU 0 only
sudo python3 fan_curve.py --curve "30:30,40:55,50:65,55:90,65:100"
```

| Flag | Default | Description |
|---|---|---|
| `--index` | `-1` (all GPUs) | GPU index to control, or `-1` for all |
| `--interval` | `2` | Seconds between temperature checks |
| `--hysteresis` | `5` | Minimum fan % change before a new fan-speed write, stops fan "hunting" when the temperature flickers by 1°C. keep it above the % a curve gains per °C (a curve climbing 4%/°C with a hysteresis of 2 flips the fan up and down on every degree) |
| `--curve` | `30:30,45:35,55:45,65:55,75:75,83:100` | Temp(°C):Fan(%) points, linearly interpolated. The service unit overrides it with `30:30,40:45,50:65,55:90,65:100` |
| `--cooldown-delta` | `10` | Temp drop (°C) below the recent peak that triggers a hold before the fan is lowered. `0` disables the hold |
| `--cooldown-seconds` | `15` | How long a drop must persist before the fan is lowered |
| `--resume-delay` | `10` | Seconds the GPUs must stay out of passthrough before fan control resumes, in case they go straight back to the VM |
| `--max-backoff` | `60` | Longest wait (seconds) between retries of a failing GPU read, fan write or NVML start. The waits grow 2, 5, 15, 30, 60s and reset when it works again |
| `--reinit-after` | `5` | Restart NVML after this many failed temperature reads in a row on a GPU, to drop stale handles. `0` disables it |
| `--ignore-after` | `10` | After this many failures in a row (temperature read or fan write) on a GPU, reset its fans to AUTO and stop controlling that GPU until the service is restarted. `0` disables it |
| `--nvtool` | `/usr/sbin/py-nvtool` | Path to upstream py-nvtool (or `NVTOOL_PATH`) |

The cooldown hold only delays fan *decreases*: after a temp dip of `--cooldown-delta` the fan keeps its speed for `--cooldown-seconds`, and the hold is cancelled if the temp climbs again. Increases are always instant.

### Service

To change only the curve, one command on the worker, the points are `temp(°C):fan(%)`. the service is updated and restarted, the other flags stay as they are:

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Fan-control/py-nvtool/fan-curve.service.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Fan-control/py-nvtool/fan-curve.service.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --curve "30:30,40:45,50:65,55:90,65:100"; rc=$?; rm -f "$f"; (exit $rc)
```

the same `--curve` option works for the install script. when it is left out, an install keeps the curve of the installed service.

The curve and the other flags (`--interval`, `--hysteresis`, `--cooldown-*`, `--resume-delay`, `--max-backoff`, `--reinit-after`, `--ignore-after`) live in the `ExecStart` line of [fan-curve.service.sh](py-nvtool/fan-curve.service.sh). Edit it, then:

to change other flags, download the script, edit them, run it:

```bash
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Fan-control/py-nvtool/fan-curve.service.sh -o fan-curve.service.sh
nano fan-curve.service.sh
sudo bash fan-curve.service.sh
```

The unit is `Type=notify` with `WatchdogSec=15`: the daemon pings systemd every loop, and if it hangs systemd sends SIGTERM (fans go back to AUTO first) and restarts it. Keep `WatchdogSec` above `--interval` plus the cooldown time. On stop or restart the fans are reset to automatic control:

```
[FAN] Shutdown requested, resetting fans to AUTO...
[FAN] GPU 0: reset 2 fan(s) to AUTO
[FAN] Clean exit.
```

When a GPU goes to a VM the log shows (and `systemctl status` shows `GPU passthrough (VM), fan control paused`):

```
[FAN] GPU passthrough detected (0000:01:00.0 bound to vfio-pci): fan control paused, NVML released (no reset is attempted)
[FAN] GPU passthrough ended, waiting 10s before resuming (in case it comes back)
[FAN] GPU passthrough ended, fan control resumed
```

### Fan curve per algo ( dashboard overclocking )

the fan curve does not have to be the same for every algo. in the dashboard's Overclock module every algo row has a Fan field, and the overclock script it generates (`/usr/local/bin/gpu_apply_ocs.sh <algo>`, run when the miner starts) applies that row's fan setting together with the clocks and power limit:

* a curve, `temp:percent` points like `30:30,40:45,50:65,55:90,65:100`: the script writes it as `--curve` into `/etc/systemd/system/fan-curve.service` and restarts the fan daemon, only when the curve actually changed
* a single number, like `70`: a fixed fan percent. the script stops `fan-curve.service` (it would override the fixed speed) and sets the percent with py-nvtool
* empty: the fans are left as they are

fan settings stay as they are until a new setting is applied: a curve stays in `fan-curve.service` and a fixed percent stays set, also after the miner stops or the algo changes to a row with an empty Fan field. only the next overclock script run with a curve or a percent changes them.

where the algo comes from: the algo name is the `ALGO` field of the flightsheet (the dashboard's Flightsheets module), or the `CUSTOM_MINER` name when a flightsheet has no algo. when a flightsheet is applied to a rig it is written to `/etc/rigcontrol/rig-gpu.json`, and when the miner starts the launcher reads `ALGO` from it. if the flightsheet has the Apply OC option on, the launcher then runs `/usr/local/bin/gpu_apply_ocs.sh <ALGO>`. the script lowercases the name and picks the matching `case` block, so the name in an Overclock row must match the flightsheet's algo (several names can share a row, separated by commas in the dashboard). a name without a row stops with `No OC profile defined for algo ...`, nothing is changed. the Overclock module can also run the script for one algo by hand, from its "apply" dropdown.

an example with three algo rows, the complete script the dashboard generates (`sudo tee` writes it to `/usr/local/bin/gpu_apply_ocs.sh`): `pearlhash` with its own curve, `keryxhash` and `keryx-miner` sharing one row (and one curve), and `neb_tess` with a fixed fan percent. the clock and power numbers are only an example:

```bash
sudo tee /usr/local/bin/gpu_apply_ocs.sh > /dev/null <<'EOF'
#!/bin/bash
# gpu_apply_ocs.sh <algo_name> / <custom miner name>
# Generated from the dashboard's Overclock module - edit there, not by hand.
# Note: a row's Algorithm field can list multiple comma-separated algo names
# (e.g. keryxhash,keryx-miner,keryx-minerx) - they're combined into one case
# pattern below, joined by '|', so they all share this row's OC settings.

ALGO="${1:-}"
if [[ -z "$ALGO" ]]; then
    echo "Usage: $0 <algo_name>"
    exit 1
fi

ALGO_LOWER=$(echo "$ALGO" | tr '[:upper:]' '[:lower:]')

case "$ALGO_LOWER" in
    pearlhash)
        CORE=0
        CORE_OFFSET=150
        MEM=0
        MEM_OFFSET=1000
        POWER_LIMIT=250
        FAN_MODE="curve"
        FAN_VALUE="30:30,40:45,50:65,55:90,65:100"
        ;;
    keryxhash|keryx-miner)
        CORE=0
        CORE_OFFSET=200
        MEM=0
        MEM_OFFSET=1500
        POWER_LIMIT=200
        FAN_MODE="curve"
        FAN_VALUE="30:40,40:55,50:75,60:100"
        ;;
    neb_tess)
        CORE=0
        CORE_OFFSET=100
        MEM=0
        MEM_OFFSET=800
        POWER_LIMIT=
        FAN_MODE="percent"
        FAN_VALUE="70"
        ;;
    *)
        echo "No OC profile defined for algo '$ALGO' - add a row for it in the dashboard's Overclock module"
        exit 1
        ;;
esac

echo "Setting GPU OC for algo '$ALGO': core=$CORE (+$CORE_OFFSET) mem=$MEM (+$MEM_OFFSET) power_limit=$POWER_LIMIT fan=$FAN_MODE:$FAN_VALUE"
py-nvtool --setmem "$MEM"
py-nvtool --setmemoffset "$MEM_OFFSET"
py-nvtool --setcore "$CORE"
py-nvtool --setcoreoffset "$CORE_OFFSET"
if [[ -n "$POWER_LIMIT" ]]; then
    py-nvtool --setpl "$POWER_LIMIT"
fi
if [[ "$FAN_MODE" == "percent" ]]; then
    # fan-curve.service polls temps and re-asserts its OWN fan speed on its own
    # schedule - left running, it fights (and eventually overrides) the static
    # percent we're about to set, so stop it first whenever this algo wants a
    # fixed percent instead of the curve. Waits (up to 5s, checking every 0.25s)
    # for systemd to actually report it inactive before running py-nvtool below -
    # `systemctl stop` returns as soon as the stop is REQUESTED, not once the
    # daemon has actually exited, so running --setfan immediately after could still
    # race a curve poll that's already in flight and get overwritten right after.
    if systemctl is-active --quiet fan-curve.service 2>/dev/null; then
        echo "Fan mode is 'percent' - stopping fan-curve.service so it doesn't override the fan percent..."
        systemctl stop fan-curve.service
        for _ in $(seq 1 20); do
            systemctl is-active --quiet fan-curve.service 2>/dev/null || break
            sleep 0.25
        done
    fi
fi
if [[ "$FAN_MODE" == "percent" ]]; then
    py-nvtool --setfan "$FAN_VALUE"
fi


# fan-curve.service is installed ONCE, separately (Fan-control/py-nvtool/install_fan-curve.sh) -
# this only ever updates its --curve value in place, and only restarts the already-running daemon
# when that value actually changed, instead of rewriting/bouncing the whole service on every single
# miner (re)start regardless of whether the curve differs from before.
if [[ "$FAN_MODE" == "curve" ]]; then
    FAN_SVC=/etc/systemd/system/fan-curve.service
    if [[ -f "$FAN_SVC" ]]; then
        CURRENT_CURVE=$(sed -n 's/.*--curve "\([^"]*\)".*/\1/p' "$FAN_SVC")
        if [[ "$CURRENT_CURVE" != "$FAN_VALUE" ]]; then
            echo "Fan curve changed - updating fan-curve.service and restarting it..."
            sed -i "s|--curve \"[^\"]*\"|--curve \"$FAN_VALUE\"|" "$FAN_SVC"
            systemctl daemon-reload
            systemctl restart fan-curve.service
        fi
    else
        echo "WARNING: fan-curve.service is not installed - run Fan-control/py-nvtool/install_fan-curve.sh once to set it up, then re-apply OC"
    fi
fi
EOF
sudo chmod +x /usr/local/bin/gpu_apply_ocs.sh
```

the dashboard's Fan field has an example button that fills in `30:30,40:45,50:65,55:90,65:100`. these scripts need py-nvtool and the fan service installed (see Install), the fan curve is only applied when the fan service exists. fans of a GPU passed through to a VM are not touched.

### Failures and back-off

a GPU that keeps failing is not hammered every tick. after a failed temperature read, fan write or NVML start the daemon waits 2s, then 5s, 15s, 30s and up to `--max-backoff` (60s) before trying that GPU again, the other GPUs keep running. the first failure is logged, then about once a minute (`still failing (N in a row)`), and `OK again after N failure(s)` when it works again. after `--reinit-after` failed temperature reads in a row the daemon restarts NVML (at most once every 5 minutes) to drop stale handles, for example after a GPU fell off the bus and came back. the systemd watchdog keeps being pinged during all waits.

after `--ignore-after` failures in a row on one GPU (a temperature read or a fan write, counted over NVML restarts) the daemon gives up on that GPU: it resets its fans to AUTO (best effort), logs `ignoring this GPU` and stops touching it, the other GPUs keep running. the GPU is controlled again after a service restart, or after a GPU passthrough pause (the hardware changed). use `--ignore-after 0` to keep retrying forever.

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| `fan control paused` in the log | A GPU is passed through to a VM, expected. It resumes when the GPUs return to the host |
| `could not load py-nvtool from ...` | `/usr/sbin/py-nvtool` is missing, install it or pass `--nvtool` |
| `nvmlInit failed` / `could not start NVML` | NVIDIA driver not installed or `libnvidia-ml.so.1` not on the library path |
| `WARN fan-set failed (Not Supported)` | This GPU/driver does not allow manual fan control through NVML |
| `WARN could not reset to auto` | `nvmlDeviceSetDefaultFanSpeed_v2` is not supported on that card |
| No log output | `PYTHONUNBUFFERED=1` is missing in the unit file |
| Fans "hunt" up and down | Raise `--hysteresis` above the % per °C of the curve at that temperature, or soften the steep part of the curve (command below) |

Change the hysteresis on an installed worker, then check the log (the log should show `Hysteresis=5.0%`):

```bash
sudo sed -i 's/--hysteresis [0-9.]*/--hysteresis 5/' /etc/systemd/system/fan-curve.service
sudo systemctl daemon-reload && sudo systemctl restart fan-curve.service
journalctl -u fan-curve.service -n 20 --no-pager
```

## License / attribution

`py-nvtool` is [Akisoft41/py-nvtool](https://github.com/Akisoft41/py-nvtool) (GPL-3.0-or-later), which embeds NVIDIA's pynvml bindings (BSD-3-Clause, © NVIDIA Corporation). A modified copy ( the offsets are applied first when the locked clocks are reset ) is kept in this repo ([py-nvtool/py-nvtool.py](../py-nvtool/py-nvtool.py), see [NOTICE.md](../py-nvtool/NOTICE.md)) and is what the install steps use. `fan_curve.py` and `fan-curve.service` are original to this project.
