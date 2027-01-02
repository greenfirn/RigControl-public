# rigtune

View and tune NVIDIA GPUs from the command line. Version 1.29.

rigtune is one Python file with nothing else to install. It controls core and memory clocks, offsets, power limit and fans, and it can read the XBAR (fabric) clock and both voltage rails on RTX 50 cards. Lowering the XBAR clock and the core voltage are included as experiments.

## Contents

1. [Install](#install)
2. [Quick start](#quick-start)
3. [Commands](#commands)
4. [Settings](#settings)
5. [Profile files](#profile-files)
6. [Fan curve](#fan-curve)
7. [Reading `fabric`](#reading-fabric)
8. [XBAR writes (experimental)](#xbar-writes-experimental)
9. [Core voltage offset (experimental)](#core-voltage-offset-experimental)
10. [Health checks and exit codes](#health-checks-and-exit-codes)
11. [Tuning a 5070 Ti for Pearl](#tuning-a-5070-ti-for-pearl)
12. [Limits and warnings](#limits-and-warnings)
13. [Troubleshooting](#troubleshooting)
14. [How it works](#how-it-works)

## Install

You need Python 3 and the NVIDIA driver. `fabric` works on Linux only.

On the rig:

```bash
sudo install -m 755 rigtune.py /usr/local/bin/rigtune
rigtune --version
```

From Windows Command Prompt to a rig (replace `user` and `RIG_IP`):

```bat
scp C:\temp\rigtune\rigtune.py user@RIG_IP:/tmp/
ssh -t user@RIG_IP "sudo install -m 755 /tmp/rigtune.py /usr/local/bin/rigtune && rigtune --version"
```

Reading most values works as a normal user. Changing anything needs `sudo`, and `fabric` should be run with `sudo` too.

## Quick start

```bash
rigtune list                                    # one line per GPU
rigtune show -g 0                               # everything about GPU 0
sudo rigtune set -g 0 -n core=2960 mem=405      # dry run: checks, changes nothing
sudo rigtune set -g 0 core=2960 mem=405         # apply
sudo rigtune fabric -g 0                        # XBAR clock and voltages
sudo rigtune reset -g 0                         # back to driver defaults (not fans)
sudo rigtune reset -g 0 --fans                  # the same, plus fans to automatic
```

## Commands

| Command | What it does | Needs sudo |
|---|---|---|
| `list` | One line per GPU | No |
| `show` | All readings, plus the range each setting accepts | No |
| `clocks` | Clock speeds the driver accepts | No |
| `watch` | Repeats `list`; `-i` seconds between, `-c` how many | No |
| `fabric` | XBAR clock, ratio and voltage rails (read-only) | Yes |
| `health` | Finds lost, passed-through or driverless GPUs | Only for Xid history |
| `xbar` | Experimental: lowers the XBAR clock | Yes |
| `voltage` | Experimental: lowers the core voltage | Yes |
| `set` | Changes settings now | Yes |
| `apply` | Applies a profile file | Yes |
| `reset` | Clocks, offsets, power limit and XBAR to defaults. See [Reset options](#reset-options) | Yes |
| `fan-curve` | Runs a fan curve until stopped | Yes |

Options:

- `-n` on `set`, `apply` and `reset` is a dry run.
- `--json` on `list`, `show`, `watch`, `fabric` and `health` gives machine-readable output.
- `--force` on `set` and `apply` skips most range checks and lets the driver decide.
- `--raw FILE` on `fabric` also saves the undecoded driver replies.

### Reset options

`reset` puts clocks, offsets, the power limit and XBAR back to stock. Two options change that:

| Option | Effect |
|---|---|
| `--power` | Sets your own power limit instead of stock |
| `--fans` | Also returns fans to automatic. Without it, fans are left alone |

`--power` takes watts, `0` for stock or `-` to leave the limit alone:

```bash
sudo rigtune reset --power 250                  # 250 W on every GPU
sudo rigtune reset --power 150,0,100,-,320      # one value per GPU
```

In the second line, GPU 0 gets 150 W, GPU 1 stock, GPU 2 100 W, GPU 3 is left alone and GPU 4 gets 320 W. The values always go by GPU number, even with `-g`. If the list is shorter than the rig, the last value carries on to the remaining GPUs, including `0` and `-`: `150,0` sets GPU 0 to 150 W and every other GPU to stock. Spaces work as well as commas, and `1` still means "leave alone" so older stop scripts keep working.

If a value is wrong or outside a card's range, that card's power limit is left alone and everything else is still reset. The exit code is then 1.

### Stop script

`gpu_reset_poststop.sh` in this package replaces the older py-nvtool version and takes the same arguments:

```bash
sudo install -m 755 gpu_reset_poststop.sh /usr/local/bin/
sudo /usr/local/bin/gpu_reset_poststop.sh                  # stock power limit
sudo /usr/local/bin/gpu_reset_poststop.sh 150,0,100,-,320  # one per GPU
```

### Choosing GPUs

Every command takes `-g`. **Without it, the command applies to all GPUs.**

| Example | Selects |
|---|---|
| `-g 0` | GPU 0 |
| `-g 0,2` | GPUs 0 and 2 |
| `-g 1-3` | GPUs 1 to 3 |
| `-g 2b:00.0` | By PCI address |
| `-g GPU-fbd25e49` | By the start of its UUID |
| `-g "5070 Ti"` | Every GPU with that in its name |

## Settings

A `set` that names any clock setting ( core, core-offset, mem, mem-offset, xbar, voltage ) puts the clock settings it doesn't name back to default. `power`, `fan`, `temp-target`, `persistence` and `compute` change only when named, so `power=300` on its own only sets the power limit.

Use these with `set`, or in a profile file.

| Setting | Values | Example |
|---|---|---|
| `core` | MHz, LOW-HIGH, or `0` to unlock | `core=2960` |
| `core-offset` | MHz, positive or negative, `0` for stock | `core-offset=+490` |
| `core-offset-delay` | Seconds to wait after the locks before raising the core offset, 0 to 600. Without it the wait is 1 second | `core-offset-delay=5` |
| `xbar` | Experimental, Linux only: XBAR ratio (`0.60`) or clock offset (`-300`), 0 = factory. Set after the core offset, also after its delay | `xbar=0.60` |
| `voltage` | Experimental, Linux only, RTX 50: core voltage offset in mV, 0 = none. With any clock setting ( core, mem, offsets, xbar, voltage ), a voltage offset that is still on is cleared first, then XBAR goes back to factory, then a core offset that is on is cleared; the new XBAR and voltage go on last | `voltage=-5` |
| `mem` | MHz, LOW-HIGH, or `0` to unlock | `mem=405` |
| `mem-offset` | MHz, in the driver's own units, `0` for stock | `mem-offset=500` |
| `power` | Watts, percent, or `0` for the stock limit | `power=250`, `power=90%` |
| `fan` | Percent, or `0` for automatic | `fan=60` |
| `fan.0`, `fan.1` | One fan only | `fan.1=70` |
| `temp-target` | Degrees C | `temp-target=80` |
| `persistence` | `on` or `off` | `persistence=on` |
| `compute` | `default`, `exclusive`, `prohibited` | `compute=default` |

`0` means stock for clocks, offsets, power and fans, so a fan can't be fixed at 0%. The words `auto` and `default` still work. `temp-target`, `persistence` and `compute` have no `0`.

### Different values per GPU

One value goes to every GPU. Use commas to give each GPU its own, in GPU order:

```bash
sudo rigtune set core=2960,3015,2960 core-offset=490,475,490 mem=405
```

GPU 0 gets 2960/+490, GPU 1 gets 3015/+475 and GPU 2 gets 2960/+490. All three get memory 405.

- Works for every setting, in `set` and in profile files. Don't put spaces after the commas in a command.
- `-` leaves that setting alone on that GPU: `power=250,-,230`.
- The list needs exactly one value per GPU. If the count is wrong, nothing is changed.
- With `-g`, the list covers only the GPUs you picked, lowest number first: `-g 1,3 core=2960,3015` sets GPU 1 and GPU 3. In a profile file it covers the GPUs of that section.
- A GPU that has failed but is still counted by the driver keeps its place in the list. If the driver no longer counts it, GPU numbers change and the count won't match, so the command is refused.

`reset --power` uses the same `0` and `-`, but always goes by GPU number. See [Reset options](#reset-options).

### Checks and results

Before writing, rigtune checks every value against the card's limits. If one is wrong, nothing is changed on any GPU.

After writing, each line shows a result:

| Result | Meaning |
|---|---|
| `verified` | The driver read the new value back |
| `accepted` | The driver took it, but it can't be read back. Normal for clock locks |
| `MISMATCH` | The driver reports a different value |
| `FAILED` | The driver refused. Later changes to that GPU are skipped |
| `skipped` | Not supported on this card (`reset` only) |

### Core offset and order

A positive core offset with a locked core clock is an **undervolt**: the card runs the same clock at a lower voltage.

**The offset is only safe while the clock is locked.** With a high offset and no lock, the card can boost far past stock with too little voltage. It may then hang and report that it needs a reset. This can happen for just a moment if settings are changed in the wrong order.

**Removing or changing a memory lock with high offsets still applied is also risky.** The card switches performance state at that moment, and the core can jump past its limit even with a core lock set. This applies to both the core offset and the memory offset.

The core lock is what holds the core during that switch, so it goes on first and comes off last.

rigtune handles the order:

| When | Order |
|---|---|
| Raising the offset | Lock the core, wait 1 second, then raise the offset |
| Lowering the offset | Lower the offset, wait 1 second, then change the lock |
| Applying core and memory together | Core offset to 0, lock the core, memory offset to 0, change the memory lock, memory offset, then the core offset last. Steps that aren't needed are left out |
| `mem=0` | The same, but offsets stay at 0 unless you give new ones in the command. With `core=0` too, the core is unlocked last |
| `reset` | Core voltage offset to 0 if one is on, core offset to 0, memory offset to 0, unlock memory, unlock the core, waiting 1 second between each. Then power, fans (only with `--fans`) and XBAR |

It refuses to raise the offset without `core=` in the same command, to lock memory to a new clock while an offset is active without `core=`, or to use `core=0` while an offset is left on. `--force` overrides that. If `reset` can't clear the offset, it keeps the core and memory locked and says so. If only the memory offset won't clear, memory stays locked.

If you use another tool in a script, follow the same order. The safest stop script is one line:

```bash
/usr/local/bin/rigtune reset
```

### Delaying the core offset

`core-offset-delay=5` sets the locks first, waits 5 seconds, then raises the core offset:

```
sudo rigtune set core=2960 core-offset=490 mem=405 core-offset-delay=5
```

- With several GPUs, all of them get their locks first and wait at the same time.
- The core lock is sent again just before the offset, in case something released it during the wait.
- If a lock fails, or you press Ctrl+C during the wait, the offset is not applied.
- The delay counts from when the locks are set, not from when a miner starts. rigtune doesn't watch the miner.
- It only applies when a core offset is being raised. Lowering one happens right away.
- Don't run `rigtune reset` during the wait: the offset and core lock would still go on afterwards.

## Profile files

One section per GPU or group. Later sections override earlier ones.

```ini
# rig.ini
[all]
persistence = on

[5070 Ti]
core = 2960
core-offset = +490
core-offset-delay = 5
mem = 405
```

```bash
sudo rigtune apply -n rig.ini     # check first
sudo rigtune apply rig.ini
```

## Fan curve

Give TEMP:PERCENT points. The first sets the lowest speed, the last sets the highest, and speeds in between are worked out for you. There is no target temperature.

```bash
sudo rigtune fan-curve -g all 45:35 60:55 70:80
```

Fans speed up at once, but slow down only after a 4 degree drop (`--hysteresis` changes that). They return to automatic when you stop it with Ctrl+C or `systemctl stop`, or if a temperature can't be read. **`kill -9` skips this and leaves the fans fixed.**

Don't run it alongside another fan-control service. If fans are ever left fixed, `sudo rigtune reset --fans` returns them to automatic.

## Reading `fabric`

```
  core       2962 MHz measured   offset +0 MHz ...
  xbar       1780 MHz measured   offset +0 MHz ...
  xbar/core ratio setting 0.8999 (factory 0.8999)
  NVVDD core    target 905 mV   floor 800 (+0)   ceiling 1005
  MSVDD fabric  target 800 mV   floor 800 (+0)   ceiling 955   <- at its floor
```

- **offset** on the core and memory lines is the normal offset, the one miners and `rigtune set` use. Before 1.26 those two lines wrongly showed +0.
- **NVVDD** is the core voltage. **MSVDD** is the fabric voltage, which feeds XBAR.
- **core sensors** and **other sensors** are voltages measured on the chip. The layout comes from an RTX 5090 and also gave sensible readings on an RTX 3090. "Other" is probably the fabric voltage.
- **target** is the voltage the driver is asking for. It is not a sensor reading.
- **floor** and **ceiling** are the card's limits. They differ from chip to chip.
- **Run it while mining.** An idle card shows low clocks and floor voltages whatever is set.

It can't show everything:

- WildRig's `--gpu-xbar-limit` and `--gpu-msvdd-min` don't appear as settings. You only see their effect: a lower XBAR clock or MSVDD target.
- The core offset can read +0 here even when one is set. Use `rigtune list` for that.
- Cards older than RTX 50 show clocks and offsets, but not voltages. `fabric` then ends with a `!` line and exit code 1, which is normal there.
- An RTX 4070 Ti Super has a single voltage rail that feeds both core and XBAR, so it has no MSVDD line.

## XBAR writes (experimental)

RTX 50 on Linux, plus `ratio` only on the RTX 3090 ([see below](#xbar-on-an-rtx-3090)). The ratio has been tested on one real 5070 Ti (5950x-1, driver 615.71.09): 0.60 took XBAR from 2300 to 1780 MHz and saved 4.3 W with no hashrate change, and the undo worked. The offset has not been tested on a real card. For mining, WildRig's `--gpu-xbar-limit` does the same job.

```bash
sudo rigtune xbar -g 0 ratio=0.60               # preview, changes nothing
sudo rigtune xbar -g 0 ratio=0.60 --test 30     # try for 30 seconds, then undo
sudo rigtune xbar -g 0 ratio=0.60 --keep        # leave it on
sudo rigtune xbar -g 0 reset                    # back to factory
```

| Setting | Accepts | Effect |
|---|---|---|
| `ratio` | 0.50 to the factory value | Caps XBAR at about this fraction of the core clock |
| `offset` | -1000 to 0 MHz | Shifts the XBAR clock. Other projects report it does nothing while the core clock is locked |

At 2960 MHz core, 0.60 is about 1780 MHz. A ratio above about 0.78 did nothing useful on our card, because XBAR was already below that.

- **Test while mining, without `--gpu-xbar-limit`.** Otherwise the miner's limit hides the effect.
- **It only goes down.** On an RTX 5090, other people found that raising XBAR too far gave wrong results without crashing.
- `--test` undoes the change on Ctrl+C or `systemctl stop` too. `kill -9` or a crash skips that, so run `reset`.
- If the driver doesn't keep the exact value, the old one is put back.
- **It needs driver 595 or newer.** The driver layouts were checked on 610, 615 and 620. On 595, only `fabric` has been run, on an RTX 4070 Ti Super. On any other driver it shows a note, checks every block, and sends the current settings back unchanged before the first change. If that doesn't read back the same, it stops.
- `rigtune reset` undoes this too, along with an XBAR ratio or offset left by another miner. `rigtune xbar reset` does only the XBAR part.

### XBAR on an RTX 3090

The 3090 has separate core and fabric voltage rails like a 5070 Ti, and the same kind of ratio. Its factory ratio is 0.95. Tested on one real 3090 (driver 595.112.07, core 1650 MHz): 0.60 took XBAR from 1561 to 990 MHz and power from about 191.4 to 188.5 W with hashrate unchanged at 137.4 TH/s, and the undo worked.

- `ratio=` works. `offset=` and the `voltage` command don't: that part of the driver data is laid out differently.
- The driver doesn't give the 3090's voltage targets and limits, so the `!` line about voltage rails is normal. `fabric` shows measured voltages instead, and `xbar` shows the highest core sensor as NVVDD and the other sensor as MSVDD.
- On that card at 1650 MHz/+250, the core measured 756-762 mV and the other sensor 850 mV. Both rails list 750 mV, which is probably their minimum.
- `rigtune reset` puts the ratio back to factory, the same as on a 5070 Ti.

## Core voltage offset (experimental)

RTX 50 on Linux only, and **not yet tested on a real card**. It asks for a few millivolts less at every core clock, on top of any core offset. WildRig's `--gpu-vddc-offset` is the miner's version.

```bash
sudo rigtune voltage -g 0 offset=-5              # preview, changes nothing
sudo rigtune voltage -g 0 offset=-5 --test 60    # try for 60 seconds, then undo
sudo rigtune voltage -g 0 offset=-5 --keep       # leave it on
sudo rigtune voltage -g 0 reset                  # back to stock
```

- **Too low hangs the card, and then `--test` can't undo it.** The rig may need a reboot. Other people report an RTX 5080 hanging at -20 mV and a 5070 Ti at -60 mV.
- **Only use it with the core clock locked.** rigtune can't check that.
- **Go down 5 mV at a time** and mine for at least 30 minutes at each step. Accepts -100 to 0 mV.
- A bigger change is made in 5 mV steps, 2 seconds apart. If the card hangs, the last line shows how far it got.
- A core offset already lowers the voltage, so the two add up. The higher your core offset, the less room is left.
- The core has a minimum voltage (`floor` in `fabric`). Once NVVDD is there, a lower offset may do nothing.
- Needs driver 595 or newer, with the same checks as `xbar`.
- Don't use it together with a miner's own voltage flags.
- `rigtune reset` clears it first, before touching any clock. If that fails, the clock locks stay on.
- While it's on, `set` refuses to unlock the core or change memory.

## Health checks and exit codes

```bash
sudo rigtune health
sudo rigtune health --expect 1      # fail unless at least 1 GPU works
rigtune health --json               # for scripts
```

`health` compares the PCI bus with what the NVIDIA driver offers, so it can report GPUs the driver can't see. It always checks every GPU. The PCI comparison is Linux only.

| Status | Meaning | Exit code |
|---|---|---|
| `ok` | Working | 0 |
| `lost` | Fell off the bus | 3 |
| `needs reset` | The driver wants a GPU reset or reboot | 3 |
| `not responding` | Listed, but the driver can't talk to it | 3 |
| `not listed` | Held by the NVIDIA driver but not offered. It failed to start, or this container wasn't given it | 3 |
| `passthrough` | Held by `vfio-pci` for a virtual machine | 4 |
| `no driver` | No working NVIDIA driver for it | 5 |

If several apply, the exit code is the most serious: 3, then 5, then 4. It is also 3 if no GPU is found at all. Use `--expect` to catch a card that vanishes from the bus completely.

With `sudo`, it also shows any Xid errors since boot. Xid 79 means the GPU fell off the bus.

Exit codes for every command:

| Code | Meaning |
|---|---|
| 0 | Success |
| 1 | Another failure, or something couldn't be read |
| 2 | Bad setting or option; nothing was changed |
| 3 | GPU lost, not responding or needs a reset |
| 4 | GPU in passthrough (`health` only) |
| 5 | Driver missing or not working |
| 6 | Needs `sudo` |

One dead GPU doesn't stop commands for the others. You get a warning, and with `-g all` the exit code is 3. If you name only working GPUs with `-g`, it stays 0.

Example for a script:

```bash
rigtune health --expect 1 > /tmp/gpu-health.txt
case $? in
  0) ;;
  3) echo "GPU lost on $(hostname)" ;;
  5) echo "Driver problem on $(hostname)" ;;
esac
```

## Tuning a 5070 Ti for Pearl

Results from our rigs on 30 December 2026, using WildRig 1.0.17. Every card is a little different.

WildRig flags:

```
--gpu-reset-oc --gpu-delay-oc 5 --gpu-core-clock 2960 --gpu-core-offset 490 --gpu-memory-clock 405 --gpu-xbar-limit 1780
```

| Card | Before | After | Hashrate after |
|---|---|---|---|
| 5950x-1 (ASUS) | 185.6 W | 181.4 W | 211.2 TH/s |
| 5950x-2 (ASUS) | 206-208 W | 194 W | 211.5 TH/s |
| 5950x-3 (ASUS) | 207 W | 195 W | 211.3 TH/s |
| 5950x-8 (MSI) | 218-220 W | 206 W | 211.1 TH/s |
| **All eight** | about 1,635 W | 1,561 W | 1.69 PH/s |

"Before" is +475 with no XBAR limit. 5950x-1 was measured 30 seconds apart in one run, at +475 throughout, so it is the reliable figure for XBAR alone. The other rows compare readings from different times and may overstate the saving. +490 has not had a long stability run yet. On 5950x-3 and 5950x-8 we have not confirmed that the XBAR limit is active, because WildRig showed `n/a` there.

What we learned:

- **Pearl doesn't need XBAR speed.** Going from about 2300 to 1780 MHz cost no hashrate.
- **1780 is low enough.** On 5950x-1, MSVDD had already fallen from 945 mV to its 800 mV floor.
- **`--gpu-msvdd-min 750` adds little.** On 5950x-1 it took MSVDD to 780 mV, worth an estimated 1 W or less.
- **Offsets above +475 showed no measurable gain** on 5950x-1.
- **3015 MHz added 4 TH/s for 14-15 W** on 5950x-1 and 5950x-2. At $0.08/kWh that was not worth it.
- **Stopping WildRig normally cleared the XBAR limit** when we tested it. A crash or hard kill has not been tested.

To test a change fairly:

1. Compare a card only with itself, never with another card.
2. Compare at the same uptime, three minutes or later. The first minute reads low on watts.
3. Use the 60s or 15m hashrate. The 10s figure dips for a moment after each `new job`.
4. Go back 30 MHz on the offset after a crash or an invalid share. An occasional *rejected* share is normal.

### Miner in Docker

If WildRig shows `n/a` for Vddc and Xbar, it may not have enough access to the driver. Check on the host while mining:

```bash
sudo rigtune fabric -g 0
```

If XBAR is still around 2300, try adding this to the container and check again:

```
--cap-add SYS_ADMIN
```

This gives the container broad power over the host. Use it only for your own miner image, **never for anything a renter can use**.

## Limits and warnings

- **The only voltage rigtune changes is the core voltage offset, and only downwards.** The MSVDD floor and other limits are read-only. Use the miner's flags for those.
- **Settings don't survive a reboot or driver reload.** Apply them again at startup.
- **The last tool to write wins.** Let either the miner or rigtune own a setting, not both.
- **`reset` leaves some things alone:** temperature target, persistence, compute mode, and fans unless you add `--fans`.
- **`reset` sets the power limit to the card's stock value** unless you use `--power`. If the driver reports no stock value, or one outside the card's own range, the limit is left alone and it says so.
- **`reset` can't clear every private setting.** It clears a core voltage offset, but only reports XBAR, SYS and video voltage offsets, and SYS or video clock offsets, but doesn't change them. It can't see a limit set with WildRig's `--gpu-xbar-limit` at all. That cleared when WildRig was stopped normally, but a hard kill has not been tested. A reboot clears everything.
- **`fabric` and `xbar` use a private driver interface.** NVIDIA doesn't document it and a driver update can break it. rigtune checks the layout and shows a `!` line if something looks wrong.
- **`fabric`, `xbar` and `voltage` are Linux only.** The Windows driver has these controls too, but through a different interface that rigtune doesn't use.
- **Be careful with driver 621 and later.** The Windows tool mVolt+ reports that on RTX 50 cards it ignores voltage-limit changes. We haven't tested this on Linux. rigtune accepts these drivers, so check with `fabric` that a change really took effect.
- **Everything else** (`set`, `apply`, `reset` of clocks, power and fans) uses the official NVML library and has no driver 595 limit.

What has been tested:

| Feature | Tested on |
|---|---|
| `fabric`, `reset`, core lock and unlock, `xbar ratio` | Real 5070 Ti, driver 615.71.09 |
| Other `set` values, `apply`, `fan-curve` | Simulated driver only |
| `xbar offset` | Simulated driver, plus replies recorded from a real 5070 Ti |
| `health` | Simulated failures only; no real lost or passed-through GPU |

Try anything not in the first row on one rig first.

## Troubleshooting

| Problem | Try |
|---|---|
| `Insufficient Permissions` | Run it with `sudo` |
| `NVIDIA driver library not found` | Check that `nvidia-smi` works on that machine |
| `no GPU matches '1'` | Numbering starts at 0. Run `rigtune list` |
| `driver does not list 500 MHz` | Pick one of the choices shown, or run `rigtune clocks` |
| Settings vanish while mining | Another tool or script reset the GPU. Restart the miner, then look for the cause |
| `GPU lost` or exit code 3 | Run `sudo rigtune health`. Check riser, power cable and undervolt, then power-cycle |
| "GPU requires reset" after changing clocks | Usually a high offset with no clock lock. See [Core offset and order](#core-offset-and-order) |
| A `!` line in `fabric` | That part couldn't be read. Save it with `--raw fabric.json` |

## How it works

Clocks, offsets, power and fans go through NVML, NVIDIA's documented management library.

`fabric`, `xbar` and `voltage` talk to `/dev/nvidiactl` directly, because NVML has no XBAR or voltage-rail calls. The command numbers and layouts come from work published by these MIT-licensed projects:

- [LACT pull request 1158](https://github.com/ilya-zlobintsev/LACT/pull/1158)
- [pantsoftime/LACT](https://github.com/pantsoftime/LACT)
- [nvoc](https://github.com/martinstark/nvoc)
