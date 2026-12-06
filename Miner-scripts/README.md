[Get started](../README.md#get-started)

# Miner-scripts

> ⚠️ **For testing / experimental purposes only. Use extreme caution with any custom scripts — you're risking your host or account being banned.** OctaSpace gives a clear warning about mining outside of its own idle mining platform ([Idle jobs](https://docs.octa.space/idle-jobs), see "Do not run workloads outside idle jobs"): a miner started any other way keeps running during a rental and takes the GPU, CPU or memory the renter paid for, and a node caught doing this can be taken off the marketplace. Test thoroughly before relying on this... not a good option for VastAI (CPU only) ... keep in mind power limit while idle mining will be what is shown in marketplace, so use locked core to limit power, Clore uses oc profiles that can't be over writen so not best if switching between mining very different coins

---

# Important

> redesigned install paths... use binary short names etc

keryx-miner and keryxd notes ( escrow files, updating, logs ): [keryx.md](keryx/keryx.md)

## Notes

with screen session:

- [no-docker_launcher.sh](no-docker_launcher.sh)
- [no-container-docker_events_monitor--LATEST-log.sh](Docker-Events/no-container-docker_events_monitor--LATEST-log.sh)
- best for keryx-miner, see [keryx.md](keryx/keryx.md)

no screen versions: logs in service

- [no-docker_launcher--no-screen-aux-FIXED.sh](no-docker_launcher--no-screen-aux-FIXED.sh)
- [no-container-docker_events_monitor--no-screen-log-aux-FIXED.sh](Docker-Events/no-container-docker_events_monitor--no-screen-log-aux-FIXED.sh)
- naming/layout may have changed for platform specific clore, nosana, etc

-- oc reset/apply using 'nvidia-smi' may not be reliable under all situations... see [py-nvtool-install-usage.txt](../py-nvtool/py-nvtool-install-usage.txt) for nvtool oc control --

- run once 'sudo apt install -y unzip' for custom miner zip archives
- to enable, change `MINER_LATEST_VERSIONS=0` to `MINER_LATEST_VERSIONS=1` in `/etc/rigcontrol/rigcontrol-agent.conf` ( environment variable overrides ): each time a miner service starts, compare the latest GitHub release tag with the installed version ( logged as `latest version check: ...: up to date` or `installing the latest` ) and install the latest instead of the version in miner.conf. off by default, missing or `0` = off. a failed lookup ( rate limit, no network ) keeps the installed version ( the miner.conf version if it is not installed yet ), a new release that renames its Linux file makes the install fail, set it back to `0`. `GITHUB_TOKEN` is used for the lookup when set
- sha256 check of miner downloads ( verified on one miner: onezerominer on Ubuntu ): miner downloads from GitHub releases are checked against the sha256 GitHub lists for the file. each download logs `Checking sha256 ...` and then `sha256 OK`, `sha256 UNVERIFIED` ( none listed: not a GitHub release url, no digest on older files, rate limit, no network ) or a `>> FAILED SHA <<` block ( red when run in a terminal ) when the hash does not match. a miner not in `MINER_SHA256_REQUIRE` is always installed, a failure is only logged. a miner in the list is refused on a mismatch or when no sha256 is listed, the download is deleted and the install stops. refused two times in a row = the miner service is stopped so it does not keep retrying, fix the cause and start it again. `MINER_SHA256_REQUIRE` is a worker setting in `/etc/rigcontrol/rigcontrol-agent.conf`, a comma separated list of miners. not set = none required. suggested: `MINER_SHA256_REQUIRE=xmrig,srbminer,onezerominer,lolminer,wildrig-multi,rigel`, `all` for every miner, `none` for no miner ( an environment variable of the same name overrides the file ). names: xmrig, wildrig-multi, bzminer, srbminer, srbminer-cpu, rigel, lolminer, onezerominer, gminer, teamredminer, trexminer, custom. the suggested list is the miners whose current releases carry a sha256 on GitHub, gminer, teamredminer and trexminer older release files have none, so they stay unverified unless you add them. `GITHUB_TOKEN` is used for the lookup when set. the check protects against a corrupt or swapped download, not against a release that was published with a bad file
- Scripts use standard Linux (FHS) locations
- configs live in /etc/rigcontrol/, miner installs in

  /opt/miners/, persistent state (stats DB, cmd log) in
  /var/lib/rigcontrol/, and PID/runtime miner logs in /run/rigcontrol/.

# set power limit for rentals, applies when gpu reset is called or gpu service is stopped

![set-power-limit](/images/set-power-limit.png)

## What the scripts can do

- Watch Docker/Podman container events on a worker and automatically start/stop mining and/or apply overclocks based on container state — Clore, Octaspace, Nosana (Podman), VastAI (CPU mining only, testing)
- easiest to use 'no-container-docker_events_monitor'
- Start/stop mining when no containers are running / when an active idle container appears or disappears
- Apply or reset GPU overclocks based on container state
- for testing: start, stop, or pause an idle job on platform, watch logs etc to confirm expected behavior
- Includes `-retry-on-failure` in most examples that loop on Docker events in case of disconnects/failures

---

## Platform-specific monitors

| Platform | Script | `TARGET_NAME` |
|---|---|---|
| VastAI (CPU mining only, testing) | [no-container-docker_events_monitor--no-screen-vast.sh](Docker-Events/platform-specific/no-container-docker_events_monitor--no-screen-vast.sh), [no-container-docker_events_monitor-vast.sh](Docker-Events/platform-specific/no-container-docker_events_monitor-vast.sh) | `vast` |
| Nosana / Podman (testing) | [podman_events_monitor--no-screen.sh](Docker-Events/platform-specific/podman_events_monitor--no-screen.sh), [podman_events_monitor.sh](Docker-Events/platform-specific/podman_events_monitor.sh) | `podman` |

> VastAI Note: gpu idle mining not possible using this method, will interfere with benchmarking... a short server test seems to run around benchmark time — likely the platform confirming host specs.

For Podman idle detection, keep `PODMAN_IDLE_CONFIRM_LOOPS` and `IDLE_CONFIRMATION_THRESHOLD` at **4 or higher** to safely cover the gap between container load/unload.

---

## Useful commands

```bash
# Show currently running containers/images
sudo docker ps

# Follow live logs
sudo journalctl -u docker_events_gpu.service -f

# Show more log history
sudo journalctl -u docker_events_gpu.service -e
# (Ctrl+C to exit logs)

# GPU monitoring
sudo apt install -y nvtop   # NVIDIA
rocm-smi                    # AMD
```

---

## Development Notes

Built with assistance from ChatGPT, DeepSeek, Claude ai
