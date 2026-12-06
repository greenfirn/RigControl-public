[Get started](../README.md#get-started)

# Miner-scripts

> ⚠️ **For testing / experimental purposes only. Use extreme caution with any custom scripts — you're risking your host or account being banned.** OctaSpace gives a clear warning about mining outside of its own idle mining platform ([Idle jobs](https://docs.octa.space/idle-jobs), see "Do not run workloads outside idle jobs"): a miner started any other way keeps running during a rental and takes the GPU, CPU or memory the renter paid for, and a node caught doing this can be taken off the marketplace. Test thoroughly before relying on this... not a good option for VastAI (CPU only) ... keep in mind power limit while idle mining will be what is shown in marketplace, so use locked core to limit power, Clore uses oc profiles that can't be over writen so not best if switching between mining very different coins

---

## What the scripts can do

- Watch Docker/Podman container events on a worker and automatically start/stop mining and/or apply overclocks based on container state — Clore, Octaspace, Nosana (Podman), VastAI (CPU mining only, testing)
- easiest to use 'no-container-docker_events_monitor'
- Start/stop mining when no containers are running / when an active idle container appears or disappears
- Apply or reset GPU overclocks based on container state
- for testing: start, stop, or pause an idle job on platform, watch logs etc to confirm expected behavior
- Includes `-retry-on-failure` in most examples that loop on Docker events in case of disconnects/failures

> redesigned install paths... use binary short names etc

## Install and update

standard Linux (FHS) locations: configs in `/etc/rigcontrol/`, miner installs in `/opt/miners/`, persistent state (stats DB, cmd log) in `/var/lib/rigcontrol/`, PID/runtime miner logs in `/run/rigcontrol/`.

### Update the miner scripts

run on each worker to rewrite the miner scripts ( `/usr/local/bin/lib` and the launchers ) from github. then restart the miner services.

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/write-script-files-LATEST.sh" | bash
```

> **New docker-events script needed.** The older docker-events monitor and launcher scripts ( [Docker-Events](Docker-Events/), [no-docker_launcher.sh](no-docker_launcher.sh) and the manual start/stop scripts ) exit with `Missing miner.conf` when `/etc/rigcontrol/miner.conf` does not exist, so they would stop a worker that relies on the latest versions. Use the updated scripts from this repo ( they only print a notice and go on ) and restart the service. Updating the library with `write-script-files-LATEST.sh` alone is not enough, these scripts are separate files. A worker that keeps its `miner.conf` works with either.

## Launcher scripts

the launcher scripts only write the script ( `/usr/local/bin/docker_events_universal.sh` ), the services are written once with the service files for the type of launcher. restart the service from the dashboard after an update.

### no container ( docker events monitor )

- with screen session: [no-container-docker_events_monitor--LATEST-log.sh](Docker-Events/no-container-docker_events_monitor--LATEST-log.sh), best for keryx-miner, see [keryx.md](keryx/keryx.md)
- no screen ( logs in service ): [no-container-docker_events_monitor--no-screen-log-aux-FIXED.sh](Docker-Events/no-container-docker_events_monitor--no-screen-log-aux-FIXED.sh)
- service files: [gpu](Docker-Events/service-files/docker_events_gpu-service.sh), [cpu](Docker-Events/service-files/docker_events_cpu-service.sh), [aux](Docker-Events/service-files/docker_events_aux-service.sh)

### no docker

- with screen session: [no-docker_launcher.sh](no-docker_launcher.sh)
- no screen ( logs in service ): [no-docker_launcher--no-screen-aux-FIXED.sh](no-docker_launcher--no-screen-aux-FIXED.sh)
- service files: [gpu](no-docker-service-files/no-docker_gpu-service.sh), [cpu](no-docker-service-files/no-docker_cpu-service.sh), [aux](no-docker-service-files/no-docker_aux-service.sh)

### manual install ( one script per cpu / gpu, docker / podman )

- scripts: [manual install](<Docker-Events/manual install/>) ( write `docker_events_cpu.sh` / `docker_events_gpu.sh` )
- service files: [cpu](<Docker-Events/manual install/service-files/docker_events_cpu-manual-service.sh>), [cpu podman](<Docker-Events/manual install/service-files/docker_events_cpu-podman-manual-service.sh>), [gpu](<Docker-Events/manual install/service-files/docker_events_gpu-manual-service.sh>), [gpu podman](<Docker-Events/manual install/service-files/docker_events_gpu-podman-manual-service.sh>)

### platform specific ( clore, vast, nosana / podman, idle image )

- scripts: [platform-specific](Docker-Events/platform-specific/), [idle-image](Docker-Events/idle-image-docker_events_monitor.sh) ( naming/layout may have changed for platform specific clore, nosana, etc )
- service files: the no container ones above

keryx-miner and keryxd notes ( escrow files, updating, logs ): [keryx.md](keryx/keryx.md)

## Miner downloads

- run once `sudo apt install -y unzip` for custom miner zip archives
- latest versions are on by default, see [Miner latest version](#miner-latest-version)
- sha256 check of miner downloads ( verified on one miner: onezerominer on Ubuntu ): downloads from GitHub releases are checked against the sha256 GitHub lists and the result is logged ( `sha256 OK`, `UNVERIFIED` or `>> FAILED SHA <<` ). a failure is only logged unless the miner is in `MINER_SHA256_REQUIRE` ( agent conf, comma separated, not set = none ), then the install is refused. suggested: `MINER_SHA256_REQUIRE=xmrig,srbminer,onezerominer,lolminer,wildrig-multi,rigel`

### Miner latest version

> **Get a GitHub token.** The latest-version check and the sha256 check both call api.github.com, which allows only about 60 requests an hour per IP without a token. Several workers behind one IP, or miners that restart often, will hit that and the check falls back ( kept installed version / sha256 `UNVERIFIED` ). Create a token at github.com > Settings > Developer settings > Personal access tokens ( no scopes needed, public read only ), then add `GITHUB_TOKEN=your_token` to `/etc/rigcontrol/rigcontrol-agent.conf` on each worker ( an environment variable of the same name overrides the file ). Restart the miner service to use it. Keep the token private, it is stored in plain text in that file.

on by default. each time a miner service starts, the latest GitHub release of the miner is compared with the installed version and installed when it differs. `miner.conf` is only a fallback.

which version is used, first match wins:

1. **the flightsheet's Version field**, when the miner being installed is the flightsheet's miner. it overrides everything below, `MINER_LATEST_VERSIONS` and `miner.conf` included
2. **the latest GitHub release** ( `MINER_LATEST_VERSIONS=1`, the default )
   * installed version equals the latest and the binary is there: nothing is downloaded, the log shows `latest version check: ...: up to date` and then `already installed ... skipping`
   * installed version differs, or the miner is not installed: the latest is downloaded, checked ( sha256 ) and installed, the log shows `latest version check: ...: installing the latest ( miner.conf has <version> )`
3. **the installed version**, when the lookup fails ( rate limit, no network ): nothing is downloaded, the log shows `... keeping the installed version`
4. **`miner.conf`**, only for a miner that is not installed yet when the lookup fails

to turn the lookup off set `MINER_LATEST_VERSIONS=0` in `/etc/rigcontrol/rigcontrol-agent.conf` ( an environment variable of the same name overrides the file ). then the version in `miner.conf` is used and compared with the installed one, as before, and the flightsheet version still wins. the line is added as `MINER_LATEST_VERSIONS=1` by new installs and `install.sh --update`, a worker that already set it keeps its value, a worker with no line counts as on.

notes:

* `miner.conf` is never changed by this
* `miner.conf` is not required while the lookup is on ( the default ): a worker without the file starts normally. a miner with no version anywhere ( no flightsheet version, GitHub not reachable, not installed, no line in `miner.conf` ) stops with `ERROR: no version for <miner>`. with `MINER_LATEST_VERSIONS=0` the version has to come from the flightsheet or `miner.conf`
* the flightsheet version is only used when the installer runs for the flightsheet's miner ( the normal service start ), a manual `01-miner_install.sh <miner>` with a name ignores it
* the latest release is GitHub's "latest" ( not a pre-release or a draft ). the leading `v` is removed for xmrig, onezerominer and teamredminer
* `GITHUB_TOKEN` ( agent conf or environment ) is used for the lookup when set, see the note at the top of this section
* if a new release renames its Linux file the download fails and there is no fallback to the `miner.conf` version, set the flag to `0` or fix `miner.conf`, or put the version you want in the flightsheet

## Overclock and power limit

oc reset/apply using `nvidia-smi` may not be reliable under all situations, see [py-nvtool-install-usage.txt](../py-nvtool/py-nvtool-install-usage.txt) for nvtool oc control.

set power limit for rentals, applies when gpu reset is called or gpu service is stopped:

![set-power-limit](/images/set-power-limit.png)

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
