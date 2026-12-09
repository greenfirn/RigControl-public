[Get started](../README.md#get-started)

# Miner-scripts

> ⚠️ **For testing / experimental purposes only. Use extreme caution with any custom scripts — you're risking your host or account being banned.** OctaSpace gives a clear warning about mining outside of its own idle mining platform ([Idle jobs](https://docs.octa.space/idle-jobs), see "Do not run workloads outside idle jobs"): a miner started any other way keeps running during a rental and takes the GPU, CPU or memory the renter paid for, and a node caught doing this can be taken off the marketplace. Test thoroughly before relying on this... not a good option for VastAI (CPU only) ... keep in mind power limit while idle mining will be what is shown in marketplace, so use locked core to limit power, Clore uses oc profiles that can't be over writen so not best if switching between mining very different coins

---

## What the scripts can do

- Watch Docker/Podman container events on a worker and automatically start/stop mining and/or apply overclocks based on container state — Clore, Octaspace, Nosana (Podman), VastAI (CPU mining only, testing)
- one script for it all: [Miner-control](Miner-control)
- Start/stop mining when no containers are running / when an active idle container appears or disappears
- Apply or reset GPU overclocks based on container state
- for testing: start, stop, or pause an idle job on platform, watch logs etc to confirm expected behavior
- Includes `-retry-on-failure` in most examples that loop on Docker events in case of disconnects/failures

> redesigned install paths... use binary short names etc

## Install and update

standard Linux (FHS) locations: configs in `/etc/rigcontrol/`, miner installs in `/opt/miners/`, persistent state (stats DB, cmd log) in `/var/lib/rigcontrol/`, PID/runtime miner logs in `/run/rigcontrol/`.

### Update the miner scripts

run on each worker to rewrite the miner scripts ( `/usr/local/bin/lib` ) from github. then restart the miner services.

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/write-script-files.sh" | bash
```

> miner-control ignores a missing `miner.conf` when `MINER_LATEST_VERSIONS=1`.

## Miner-control

[Miner-control](Miner-control) is the one script that starts / stops the miner: `miner-control.sh` ( written to `/usr/local/bin/miner-control.sh` ), its settings `miner-control.conf` ( `/etc/rigcontrol/miner-control.conf` ) and one service per type ( gpu, cpu, aux ). see [Miner-control/README.md](Miner-control/README.md) for the settings and install commands.

keryx-miner and keryxd notes ( escrow files, updating, logs ): [keryx.md](keryx/keryx.md)

## Miner downloads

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

---

## Useful commands

```bash
# Show currently running containers/images
sudo docker ps

# Follow live logs
sudo journalctl -u miner-control_gpu.service -f

# Show more log history
sudo journalctl -u miner-control_gpu.service -e
# (Ctrl+C to exit logs)

# GPU monitoring
sudo apt install -y nvtop   # NVIDIA
rocm-smi                    # AMD
```

---

## Development Notes

Built with assistance from ChatGPT, DeepSeek, Claude ai
