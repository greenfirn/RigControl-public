[Get started](../README.md#get-started)

-- service status, log -- developed with help from and description by claude.ai

![log-Screenshot](../images/Screenshot-status-log.png)

-- credit to https://github.com/Akisoft41/py-nvtool for py-nvtool fan control --

# NVML Fan Curve

A small headless NVIDIA fan curve daemon. It sets fan speed from GPU temperature through NVML (`libnvidia-ml.so`, the same library `nvidia-smi` uses): no X server, no `nvidia-settings`, no Coolbits, and it works the same when the GPU is idle or under full load. The usual `nvidia-settings` method needs a fake Xorg on a headless worker, and repeated NV-CONTROL calls under heavy load can upset the GPU's GSP firmware (Xid 109/119/154 errors).

> **GPU passthrough:** fans can not be controlled while a GPU is passed through to a VM (for example an [OctaSpace VM rental](https://docs.octa.space/vm-mode-gpu-passthrough)). The GPU belongs to the VM then, the host can not see it through NVML and the renter controls its fans. The daemon notices GPUs bound to `vfio-pci`, pauses and releases NVML so the host stops holding the GPUs, and resumes by itself 10 seconds after they come back to the host (the wait restarts if they go straight back to the VM). **Not tested yet:** this detection has not been tried on a real OctaSpace VM rental. It does not try to reset the fans or anything else once a GPU is passed through, the hand-over resets the GPU by itself and a reset from the host would only fail or hang.

## Install

```bash
# 1. upstream py-nvtool, the daemon loads it as a library
wget https://github.com/Akisoft41/py-nvtool/releases/download/v0.2.0/py-nvtool.py
chmod +x py-nvtool.py
sudo cp py-nvtool.py /usr/sbin/py-nvtool

# check it works
sudo py-nvtool

# 2. write fan_curve.py + fan-curve.service, enable and start
sudo bash install_fan-curve.sh
```

If the upstream download is ever unavailable, this repo keeps a backup copy of py-nvtool ([py-nvtool/py-nvtool.py](../py-nvtool/py-nvtool.py)), install it instead of the download in step 1:

```bash
sudo curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/py-nvtool/py-nvtool.py -o /usr/sbin/py-nvtool && sudo chmod +x /usr/sbin/py-nvtool
```

Needs the NVIDIA driver (`libnvidia-ml.so.1`), Python 3 (stdlib only) and root. NVIDIA persistence mode (`nvidia-persistenced`) is recommended. To upgrade py-nvtool, replace `/usr/sbin/py-nvtool` and restart the fan service (`sudo systemctl restart fan-curve.service`), the daemon loads py-nvtool only when it starts. The overclock scripts run py-nvtool fresh each time and need no restart. For another location pass `--nvtool /path/to/py-nvtool` in the unit's `ExecStart` (or set `NVTOOL_PATH`).

## Files - py-nvtool/

| File | Purpose |
|---|---|
| [install_fan-curve.sh](py-nvtool/install_fan-curve.sh) | One-time setup for a new worker: writes `fan_curve.py` and `fan-curve.service`, enables and starts the service |
| [fan_curve.sh](py-nvtool/fan_curve.sh) | Rewrites only `/usr/local/bin/fan_curve.py` (the daemon) and restarts the service if it is installed. Re-run it to update the daemon without touching the service settings |
| [fan-curve.service.sh](py-nvtool/fan-curve.service.sh) | Rewrites only the systemd unit, then reloads and restarts it. Edit the `--curve` and other flags in this script, then run it |
| [gpu-burn-test.txt](py-nvtool/gpu-burn-test.txt), [render-stress-test.txt](py-nvtool/render-stress-test.txt) | Commands to load the GPUs (gpu-burn, a Blender render) while you watch the fan curve work |
| `/usr/sbin/py-nvtool` | **Upstream** [Akisoft41/py-nvtool](https://github.com/Akisoft41/py-nvtool), a backup copy is kept in [py-nvtool/](../py-nvtool/py-nvtool.py). NVML bindings plus a command line tool (clocks, offsets, power limit, fans), also used by `gpu_reset_poststop.sh` (written by [gpu_reset - Nvidia(py-nvtool).sh](<../Overclocks/gpu_reset - Nvidia(py-nvtool).sh>)) |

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
| `--hysteresis` | `2` | Minimum fan % change before a new fan-speed write, stops fan "hunting" on small temp noise |
| `--curve` | `30:30,45:35,55:45,65:55,75:75,83:100` | Temp(°C):Fan(%) points, linearly interpolated. The service unit overrides it with `30:30,40:45,50:65,55:90,65:100` |
| `--cooldown-delta` | `10` | Temp drop (°C) below the recent peak that triggers a hold before the fan is lowered. `0` disables the hold |
| `--cooldown-seconds` | `15` | How long a drop must persist before the fan is lowered |
| `--resume-delay` | `10` | Seconds the GPUs must stay out of passthrough before fan control resumes, in case they go straight back to the VM |
| `--nvtool` | `/usr/sbin/py-nvtool` | Path to upstream py-nvtool (or `NVTOOL_PATH`) |

The cooldown hold only delays fan *decreases*: after a temp dip of `--cooldown-delta` the fan keeps its speed for `--cooldown-seconds`, and the hold is cancelled if the temp climbs again. Increases are always instant.

### Service

The curve and the other flags (`--interval`, `--hysteresis`, `--cooldown-*`, `--resume-delay`) live in the `ExecStart` line of [fan-curve.service.sh](py-nvtool/fan-curve.service.sh). Edit it, then:

```bash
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

an example with three algo rows (the generated `case` blocks), one with its own curve, one sharing a row with a second miner name (`keryxhash,keryx-miner`), and one with a fixed fan:

```bash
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

esac
```

the dashboard's Fan field has an example button that fills in `30:30,40:45,50:65,55:90,65:100`. these scripts need py-nvtool and the fan service installed (see Install), the fan curve is only applied when the fan service exists. fans of a GPU passed through to a VM are not touched.

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| `fan control paused` in the log | A GPU is passed through to a VM, expected. It resumes when the GPUs return to the host |
| `could not load py-nvtool from ...` | `/usr/sbin/py-nvtool` is missing, install it or pass `--nvtool` |
| `nvmlInit failed` / `could not start NVML` | NVIDIA driver not installed or `libnvidia-ml.so.1` not on the library path |
| `WARN fan-set failed (Not Supported)` | This GPU/driver does not allow manual fan control through NVML |
| `WARN could not reset to auto` | `nvmlDeviceSetDefaultFanSpeed_v2` is not supported on that card |
| No log output | `PYTHONUNBUFFERED=1` is missing in the unit file |
| Fans "hunt" up and down | Increase `--hysteresis` |

## License / attribution

`py-nvtool` is [Akisoft41/py-nvtool](https://github.com/Akisoft41/py-nvtool) (GPL-3.0-or-later), which embeds NVIDIA's pynvml bindings (BSD-3-Clause, © NVIDIA Corporation). A backup copy is kept in this repo ([py-nvtool/py-nvtool.py](../py-nvtool/py-nvtool.py), see [NOTICE.md](../py-nvtool/NOTICE.md)) in case the upstream release is removed. `fan_curve.py` and `fan-curve.service` are original to this project.
