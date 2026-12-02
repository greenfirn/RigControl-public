[Get started](../README.md#get-started)

# Overclocks

OC scripts for NVIDIA (py-nvtool, needs [py-nvtool](../py-nvtool/py-nvtool-install-usage.txt)) and AMD cards. the dashboard's Overclock module writes `gpu_apply_ocs.sh`, which applies the clocks, offsets, power limit and fan setting for an algo when the miner starts, see the [Fan-control README](../Fan-control/README.md#fan-curve-per-algo--dashboard-overclocking-).

## Reset the clocks when an OctaSpace idle job stops

![octaspace-stop-script](../images/octaspace-stop-script.png)

[gpu_reset - Nvidia(py-nvtool).sh](<gpu_reset - Nvidia(py-nvtool).sh>) can be used as the **Stop script** of a custom [OctaSpace idle job](https://docs.octa.space/idle-jobs) (mining between rentals), to put the GPUs back to their default clocks and power limit when the job stops. the stop script runs on the host after the job stops, a renter then gets the cards without the mining overclock.

1. write the script on the node once (it writes `/usr/local/bin/gpu_reset_poststop.sh`, py-nvtool must be installed):

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Overclocks/gpu_reset%20-%20Nvidia(py-nvtool).sh" | bash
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

the argument is one value for all GPUs (`200`), or one per GPU in `nvidia-smi` order (`150 200 180`, `0` = the card's default power limit, `1` = leave that GPU's power limit alone). without an argument the power limit goes back to each card's default.
