# RigControl - Dashboard

## Description

A self-hosted worker monitoring dashboard for Ubuntu Server / Windows workers, Clore AI, Octaspace, Salad Hosts etc. Built with a Python telemetry agent, MQTT-based dashboard server, and a webpage frontend.

--> [Design](#design)

--> [Important update notes](IMPORTANT-UPDATES.md) ( Dec 9, 2026 )

--> Every file in the repo is listed with its sha256 in [SHA256SUMS](SHA256SUMS), the update commands and installers compare what they download with it ( [important update notes](IMPORTANT-UPDATES.md) ).

## Feature highlights

See [FEATURES.md](FEATURES.md).

## Work in progress...

> updated Stats:
>
> Full chart order now: Hashrate, GPU Core Clock, GPU Mem Clock, GPU Power, GPU VRAM, GPU Utl, GPU Temp,
>
> RAM Usage, Load Average, CPU Utl, CPU Temp.
>
> windows agent notes for running services, not tested
>

# Get started

- [rigcontrol_dashboard_server_pi](rigcontrol_dashboard_server_pi) - raspberry pi, or any docker compatible system
- [rigcontrol_dashboard_server_windows](rigcontrol_dashboard_server_windows) ( for testing )
- [Notify/windows-app](Notify/windows-app/README.md) - Windows taskbar app: popups for offline workers, action output, watchdog and miner updates
- [rigcontrol_agent](rigcontrol_agent)
- [Miner-scripts](Miner-scripts)
- [Miner-control](Miner-scripts/Miner-control)
- [py-nvtool](py-nvtool/py-nvtool-install-usage.txt)
- [Overclocks](Overclocks)
- [gpu-vram-temps](py-nvtool/gpu-vram-temps)
- [Fan-control](Fan-control)
- [themes](themes)
- keryx-miner: see [keryx.md](Miner-scripts/keryx/keryx.md)

Dashboard... Overview - Docker / miner details popout, GPU's, CPU's

![dashboard-overview](images/dashboard-overview.png)

![dashboard-gpus](images/dashboard-gpus.png)

![dashboard-cpus](images/dashboard-cpus.png)

Flightsheets... Apply to

![fs-apply-to](images/Screenshot-fs-apply-to.png)

X-files

![x-files](images/Screenshot-wp-x-files.png)

Fallout

![fallout](images/Screenshot-wp-fallout.png)

Alien

![alien](images/Screenshot-wp-alien.png)

Phantom Menace

![phantom-menace](images/Screenshot-wp-phantom-menace.png)

Render tuning... Advanced Server Settings

![render-tuning](images/Screenshot-render-tuning.png)

Themes... saved to browser data, profiles save on server

![color-shceme](images/Screenshot-color-scheme.png)

Multi-gpu pane in details popout, main list shows total watts, highest temp, highest watts, etc

![Dashboard Screenshot](images/Screenshot-gpus-pane2.png)

Search workers multi term coma seperated

![search](images/Screenshot-search-multi.png)

Worker Statistics -- saves to worker local db, skip gpu stats rules still apply

![Dashboard Screenshot](images/Screenshot-rig-stats.png)

![Dashboard Screenshot](images/Screenshot-rig-stats2.png)

Remote access view only mode... with email unlock [2FA.md](rigcontrol_dashboard_server_pi/guides/2FA.md)

![unlock](images/Screenshot-view-only.png)

Unlock... 3 attempts per 24h, 60 second sleep

![unlock](images/Screenshot-view-only-dialog.png)

Unlock email...

![unlock](images/Screenshot-view-only-unlock.png)

# Design:

![server-tree](images/rigcontrol_full_worker_server_tree.png)

![broadcast-flow](images/rigcontrol_server_broadcast_flow.png)

[RigControl - Dashboard](#rigcontrol---dashboard)

[Get started](#get-started)

---

## Support

Donations are appreciated:

MetaMask supported chains (Base/Eth/Clore)
<img src="https://raw.githubusercontent.com/base/brand-kit/main/logo/TheSquare/Digital/Base_square_blue.svg" width="16" height="16" /> <img src="https://assets.coingecko.com/coins/images/279/standard/ethereum.png?1696501628" width="20" height="20" /> <img src="https://assets.coingecko.com/coins/images/30959/standard/CLORE_Logo_200x200_PNG.png?1696529798" width="16" height="16" />

```
0xe65b5d7B7D43D77eF585CCF4a675832d0d23f806
```
