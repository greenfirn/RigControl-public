[Get started](../README.md#get-started)

# Overclocks

OC scripts for NVIDIA (py-nvtool, needs [py-nvtool](../py-nvtool/py-nvtool-install-usage.txt)) and AMD cards. the dashboard's Overclock module writes `gpu_apply_ocs.sh`, which applies the clocks, offsets and power limit for an algo when the miner starts, and then calls `gpu_apply_fans.sh` ( written by the dashboard's Fan tab ) for the fan setting, see the [Fan-control README](../Fan-control/README.md#fan-settings-per-algo--dashboard-fan-tab-).

the NVIDIA `gpu_apply_ocs` scripts here are examples from my own rigs, from before the fan settings moved to the Fan tab ( they still contain their own fan stop/curve handling ). the AMD scripts are simple fixed scripts. for your own rigs, generate `gpu_apply_ocs.sh` from the dashboard's Overclock module and use these as a reference for values.

## Reset the clocks when an OctaSpace idle job stops

![octaspace-stop-script](../images/octaspace-stop-script.png)

[gpu_reset-Nvidia(py-nvtool).sh](gpu_reset-Nvidia(py-nvtool).sh) can be used as the **Stop script** of a custom [OctaSpace idle job](https://docs.octa.space/idle-jobs) (mining between rentals), to put the GPUs back to their default clocks and power limit when the job stops. the stop script runs on the host after the job stops, a renter then gets the cards without the mining overclock.

1. write the script on the node once (it writes `/usr/local/bin/gpu_reset_poststop.sh`, py-nvtool must be installed):

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Overclocks/gpu_reset-Nvidia(py-nvtool).sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Overclocks/gpu_reset-Nvidia(py-nvtool).sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

2. in CUBE, **Hosting → Idle Jobs**, open the custom job and set the **Stop script** field to the command, it must start with `sudo` (the script needs root to change clocks):

```
sudo /usr/local/bin/gpu_reset_poststop.sh
```

3. to check it, run it by hand, it resets the core and memory clocks and offsets of every GPU and sets the power limit back to the card's default:

```
sudo /usr/local/bin/gpu_reset_poststop.sh
```

the stop script can also set a power limit, add it after the path in the **Stop script** field, for example 200 W for every GPU:

```
sudo /usr/local/bin/gpu_reset_poststop.sh 200
```

keep the power limit consistent between rentals and idle mining (the same value in the node's rental GPU profile and here), so the node shows properly on the marketplace.

power limit argument(s), one value or one per GPU:

- one value is applied to every GPU
- several values are applied per GPU, in `nvidia-smi` GPU index order (0, 1, 2 ...), the same order nvtop lists the GPUs and the miner binds them
- `0` in place of a value sets that GPU to its own default power limit
- `1` in place of a value skips that GPU (its power limit is left untouched)
- no argument sets every GPU back to its default power limit
- values must be whole numbers in watts, anything else is skipped with a warning

examples (in the **Stop script** field, or run by hand to test):

```
# 150 W on every GPU
sudo /usr/local/bin/gpu_reset_poststop.sh 150

# GPU0 150 W, GPU1 200 W, GPU2 180 W
sudo /usr/local/bin/gpu_reset_poststop.sh 150 200 180

# GPU0 150 W, GPU1 default, GPU2 100 W, GPU3 skipped, GPU4 320 W
sudo /usr/local/bin/gpu_reset_poststop.sh 150 0 100 1 320
```

the script waits up to 10 seconds for the nvidia driver to come back before resetting, and prints `[GPU-RESET]` lines for each GPU, so you can check what was applied in the job's log.

## nvidia-smi version

[gpu_reset-Nvidia(nvidia-smi).sh](gpu_reset-Nvidia(nvidia-smi).sh) does the same reset without py-nvtool. `-rgc` resets the locked core clock and `-rmc` resets the locked memory clock, with a 2 second gap between them. that is the full set of clock resets `nvidia-smi` can do.

the offsets are reset too, but only as part of those clock resets. `nvidia-smi` has no option to set or reset core or memory **offsets** on their own (offsets are only set through NVML, which py-nvtool uses, or `nvidia-settings`), so you can't clear an offset without also resetting that clock.
