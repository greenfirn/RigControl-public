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

use one well planned fan curve at all times, for every algo. the fan speed is linearly interpolated between the curve points, so the gaps between points are averaged out: with `40:45,50:65` a GPU at 45°C runs the fans at 55%. a curve with a few well spaced points ends in smooth fan changes, no fixed speed per algo is needed, and the fans follow the temperature whatever is mining. per algo curves and fixed percents ([below](#fan-settings-per-algo--dashboard-fan-tab-)) are optional extras.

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

### Fan settings per algo ( dashboard Fan tab )

the fan setting does not have to be the same for every algo. the dashboard's Fan tab has a row per algo with a Fan % or Curve field, and writes `/usr/local/bin/gpu_apply_fans.sh <algo>` on the workers (Send it !). miner-control runs it when the miner starts if the flightsheet has `APPLY_FANS` ticked ( separate from `APPLY_OC`, the overclock script does not touch the fans ). run it on its own with the Apply Algo option, `- Default -` runs it with no algo, which applies the default row:

* a curve, `temp:percent` points like `30:30,40:45,50:65,55:90,65:100`: the script writes it as `--curve` into `/etc/systemd/system/fan-curve.service` and restarts the fan daemon, only when the curve actually changed
* a single number, like `70`: a fixed fan percent. the script stops `fan-curve.service` (it would override the fixed speed) and sets the percent with py-nvtool
* empty, or an algo without a row: the fans are left as they are ( not an error ), unless the Fan tab has a **default** value ( the first row ): an algo without a row then goes back to the default, a curve updates `fan-curve.service`, a percent stops it and sets the fixed speed. a row with an empty Fan field still leaves the fans alone

fan settings stay as they are until a new setting is applied: a curve stays in `fan-curve.service` and a fixed percent stays set, also after the miner stops or the algo changes to one without a fan setting.

the Fan tab's **Fan Service Settings** box ( saved with each profile ) holds the daemon options `--interval`, `--hysteresis`, `--cooldown-delta`, `--cooldown-seconds`, `--resume-delay`, `--max-backoff`, `--reinit-after` and `--ignore-after`. with **Apply service settings on send** checked, Send it ! rewrites those flags in `fan-curve.service` and restarts it only when something changed, blank fields are left as they are on the worker. unchecked, they are only saved with the profile.

the Fan tab also has the install / remove buttons for `fan-curve.service` ( only needed for curves ). Install runs `install_fan-curve.sh` verified against SHA256SUMS, which enables and starts the service with the script's built in curve, or with the Fan tab's default value when that is a curve.

earlier versions had the fan setting inside the Overclocking tab ( a Fan % or Curve column ). when the Fan tab is opened for the first time, the fan values found in the saved overclock profiles are copied into Fan profiles of the same name. the overclock profiles are not changed, saving one again drops the fan lines from its script.

where the algo comes from: the algo name is the `ALGO` field of the flightsheet (the dashboard's Flightsheets module), or the `CUSTOM_MINER` name when a flightsheet has no algo. when a flightsheet is applied to a rig it is written to `/etc/rigcontrol/rig-gpu.json`, and when the miner starts the launcher reads `ALGO` from it. if the flightsheet has the Apply OC option on, the launcher then runs `/usr/local/bin/gpu_apply_ocs.sh <ALGO>`, which calls `gpu_apply_fans.sh <ALGO>`. the scripts lowercase the name and pick the matching `case` block, so the name in a Fan row must match the flightsheet's algo (several names can share a row, separated by commas in the dashboard).

an example with three algo rows, the complete script the Fan tab generates: `pearlhash` with its own curve, `keryxhash` and `keryx-miner` sharing one row (and one curve), and `neb_tess` with a fixed fan percent:

```bash
tee /usr/local/bin/gpu_apply_fans.sh > /dev/null <<'EOF'
#!/bin/bash
# gpu_apply_fans.sh [algo_name / custom miner name]  ( no algo = the default setting )
# Generated from the dashboard's Fan tab - edit there, not by hand.
# Called by gpu_apply_ocs.sh at the end of an overclock apply, or run on its own.
# An algo without a fan setting is left alone ( not an error ).

ALGO="${1:-}"
ALGO_LOWER=$(echo "$ALGO" | tr '[:upper:]' '[:lower:]')
FAN_MODE=""
FAN_VALUE=""

case "$ALGO_LOWER" in
    pearlhash)
        FAN_MODE="curve"
        FAN_VALUE="30:30,40:45,50:65,55:90,65:100"
        ;;
    keryxhash|keryx-miner)
        FAN_MODE="curve"
        FAN_VALUE="30:40,40:55,50:75,60:100"
        ;;
    neb_tess)
        FAN_MODE="percent"
        FAN_VALUE="70"
        ;;
    *)
        echo "No fan setting defined for algo '${ALGO:-none}' - fans left as they are"
        exit 0
        ;;
esac

if [[ "$FAN_MODE" == "percent" ]]; then
    # fan-curve.service re-asserts its own fan speed on its own schedule and would override
    # a fixed percent, so stop it first and wait ( up to 5s ) until systemd reports it inactive.
    if systemctl is-active --quiet fan-curve.service 2>/dev/null; then
        echo "Fan mode is 'percent' - stopping fan-curve.service so it doesn't override the fan percent..."
        systemctl stop fan-curve.service
        for _ in $(seq 1 20); do
            systemctl is-active --quiet fan-curve.service 2>/dev/null || break
            sleep 0.25
        done
    fi
    echo "Setting fans for algo '${ALGO:-none}': ${FAN_VALUE}%"
    py-nvtool --setfan "$FAN_VALUE"
elif [[ "$FAN_MODE" == "curve" ]]; then
    FAN_SVC=/etc/systemd/system/fan-curve.service
    if [[ -f "$FAN_SVC" ]]; then
        CURRENT_CURVE=$(sed -n 's/.*--curve "\([^"]*\)".*/\1/p' "$FAN_SVC")
        if [[ "$CURRENT_CURVE" != "$FAN_VALUE" ]]; then
            echo "Fan curve changed for algo '${ALGO:-none}' - updating fan-curve.service and restarting it..."
            sed -i "s|--curve \"[^\"]*\"|--curve \"$FAN_VALUE\"|" "$FAN_SVC"
            systemctl daemon-reload
            systemctl restart fan-curve.service
        elif ! systemctl is-active --quiet fan-curve.service 2>/dev/null; then
            echo "Fan curve unchanged but fan-curve.service is stopped - starting it..."
            systemctl start fan-curve.service
        fi
    else
        echo "WARNING: fan-curve.service is not installed - use Install in the Fan tab, then apply again"
    fi
else
    echo "No fan setting for algo '${ALGO:-none}' - fans left as they are"
fi
EOF
sudo chmod +x /usr/local/bin/gpu_apply_fans.sh
```

the dashboard's Fan tab has a curve example button that fills in `30:30,40:45,50:65,55:90,65:100`. the fan curve is only applied when the fan service exists. fans of a GPU passed through to a VM are not touched.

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
