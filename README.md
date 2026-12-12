# RigControl - Dashboard

## Description

A self-hosted worker monitoring dashboard for Ubuntu Server / Windows workers, Clore AI, Octaspace, Salad Hosts etc. Built with a Python telemetry agent, MQTT-based dashboard server, and a webpage frontend.

--> [Design](#design)

--> [Important update notes](IMPORTANT-UPDATES.md) ( Dec 9, 2026 )

## Feature highlights

* **cpu / gpu / aux services:** the dashboard controls three systemd services on each worker, cpu, gpu and aux, for mining or running a node
* **rental platform details:** shows the docker containers running on each worker and their image names
* **OctaSpace node stats:** uses OctaSpace's own worker service stats, so the stats are not collected twice, see [OctaSpace node stats](rigcontrol_agent/README.md#6-octaspace-node-stats--optional-)
* **email / sms notifications:** worker offline, docker state change and watchdog alerts by email and sms, sms uses Twilio and a paid subscription may be needed after the free trial ( [Twilio sign up and free trial docs](https://www.twilio.com/docs/usage/trials) )
* **remote access with Tailscale:** reach the dashboard from anywhere with no router ports opened, behind a login, and view-only until you unlock it with an emailed code, see [Tailscale](rigcontrol_dashboard_server_pi/guides/tailscale.md) and [2FA](rigcontrol_dashboard_server_pi/guides/2FA.md)
* **TLS:** the connection between the server and the workers is encrypted, each worker verifies the server's certificate, and the broker requires every worker to present its own certificate, so only your workers connect, see [verified certificates](rigcontrol_dashboard_server_pi/README.md#4-verified-certificates--recommended-)
* **signed messages:** everything the server sends a worker ( commands, refresh, check, stats requests, settings ) is signed with a key only the server holds, and workers refuse anything that is not signed, see [signed commands](rigcontrol_dashboard_server_pi/README.md#7-signed-commands--optional-)
* **MQTT topic rules:** the broker only lets each worker use its own topics and read the broadcasts, so workers are isolated from each other, see [broker topic rules](rigcontrol_dashboard_server_pi/README.md#8-broker-topic-rules--optional-)
* **sha256 miner verification ( verified on one miner: onezerominer on Ubuntu ):** miner downloads from GitHub releases are checked against the sha256 GitHub lists for the file and every result is logged, a mismatch shows as `>> FAILED SHA <<`. enable refusing by uncommenting `#MINER_SHA256_REQUIRE` in the agent conf, the miners in its list are then refused when the check fails, see [miner downloads](Miner-scripts/README.md)
* **latest miner versions ( on by default ):** each time a miner service starts the latest GitHub release is compared with the installed version and installed when it differs. the version set in the flightsheet always wins and `miner.conf` is only a fallback. turn the lookup off with `MINER_LATEST_VERSIONS=0` in the agent conf ( `/etc/rigcontrol/rigcontrol-agent.conf` ). if the lookup fails the installed version is kept, see [miner latest version](Miner-scripts/README.md#miner-latest-version)
* **shared telemetry collection:** the agent refresh, the watchdog and the stats db share one telemetry collection through a lock file: a call within 5 s ( `TELEMETRY_SHARE_SECONDS`, 0 = off ) of the last collection with the same groups reuses its result instead of reading the GPUs again, a call that arrives while another is collecting waits for it, so they do not run at the same time
* **flightsheet OC / custom scripts only:** a flightsheet can run with no miner: set `MINER_START_STOP` false in its Advanced group and it runs only the overclock ( `OC_ALGO`, optional `RESET_OC_ON_IDLE` / `RESET_POWER_LIMIT` ), only the custom `START_SCRIPT` / `STOP_SCRIPT`, or both, can be applied with a flightsheet or set in `miner-control.conf` for a global default, see [Miner-control](Miner-scripts/Miner-control/README.md)
* **boot safety:** the server remembers each worker's enabled / disabled services and applied flightsheet and overclock ids, restores the services at boot and disables a service whose flightsheet or overclock id does not match, see the Dec 5, 2026 entry in [important update notes](IMPORTANT-UPDATES.md)
* **re-send offline worker command:** the last command sent to an offline worker is re-sent when it comes back online, so a flightsheet change sent while it was off is applied on its next boot
* **update from github:** toolbar buttons update the agent on the selected workers ( full worker agent or the Pi limited agent ) and the dashboard server from GitHub, your settings are kept, Ctrl+click compares the files with GitHub without changing anything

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
