[Get started](../README.md#get-started)

# Miner-scripts

> ⚠️ **For testing / experimental purposes only. Use extreme caution with any custom scripts — you're risking your host or account being banned.** OctaSpace gives a clear warning about mining outside of its own idle mining platform ([Idle jobs](https://docs.octa.space/idle-jobs), see "Do not run workloads outside idle jobs"): a miner started any other way keeps running during a rental and takes the GPU, CPU or memory the renter paid for, and a node caught doing this can be taken off the marketplace. Test thoroughly before relying on this... not a good option for VastAI (CPU only) ... keep in mind power limit while idle mining will be what is shown in marketplace, so use locked core to limit power, Clore uses oc profiles that can't be over writen so not best if switching between mining very different coins

---

## What the scripts can do

- [Miner-control](Miner-control) watches Docker / Podman container events on a worker and starts / stops mining based on container state ( idle mining when no container runs, or only while a watched container runs ), Clore, Octaspace, Nosana (Podman), VastAI (CPU mining only, testing ). or just runs the miner while the service is active, no docker / podman needed
- apply or reset GPU overclocks based on container state
- for testing: start, stop, or pause an idle job on platform, watch logs etc to confirm expected behavior

> redesigned install paths... use binary short names etc

## Miner-control

`miner-control.sh` ( `/usr/local/bin/miner-control.sh` ), its settings `/etc/rigcontrol/miner-control.conf` and one service per type ( gpu, cpu, aux ). the install commands and every flag with its default are in [Miner-control/README.md](Miner-control/README.md). keryx-miner and keryxd notes ( escrow files, updating, logs ): [keryx.md](keryx/keryx.md)

## Install and update

standard Linux (FHS) locations: configs in `/etc/rigcontrol/`, miner installs in `/opt/miners/`, persistent state (stats DB, cmd log) in `/var/lib/rigcontrol/`, PID/runtime miner logs in `/run/rigcontrol/`.

### Update the miner scripts

run on each worker to rewrite the miner scripts ( `/usr/local/bin/lib` ) from github. then restart the miner services.

```
curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/write-script-files.sh" | bash
```

## Miner downloads

- latest versions are on by default, see [Miner latest version](#miner-latest-version)
- sha256 check of miner downloads ( verified on one miner: onezerominer on Ubuntu ): downloads from GitHub releases are checked against the sha256 GitHub lists and the result is logged ( `sha256 OK`, `UNVERIFIED` or `>> FAILED SHA <<` ). a failure is only logged unless the miner is in `MINER_SHA256_REQUIRE` ( agent conf, comma separated, not set = none ), then the install is refused. suggested: `MINER_SHA256_REQUIRE=xmrig,srbminer,onezerominer,lolminer,wildrig-multi,rigel`

### Miner latest version

> **Get a GitHub token.** The latest-version check and the sha256 check both call api.github.com, which allows only about 60 requests an hour per IP without a token. Several workers behind one IP, or miners that restart often, will hit that and the check falls back ( kept installed version / sha256 `UNVERIFIED` ). Create a token at github.com > Settings > Developer settings > Personal access tokens ( no scopes needed, public read only ), then add `GITHUB_TOKEN=your_token` to `/etc/rigcontrol/rigcontrol-agent.conf` on each worker ( an environment variable of the same name overrides the file ). Restart the miner service to use it. Keep the token private, it is stored in plain text in that file.

| `MINER_LATEST_VERSIONS` ( in `/etc/rigcontrol/rigcontrol-agent.conf` ) | what happens when a miner service starts |
|---|---|
| `1` ( on, the default, also when the line is missing ) | the latest GitHub release is installed when it differs from the installed version, `miner.conf` is not needed |
| `0` ( off ) | the version in `miner.conf` is installed when it differs from the installed version |

* the flightsheet's Version field always wins, with the lookup on or off ( only for the flightsheet's miner )
* lookup fails ( rate limit, no network ): the installed version is kept, `miner.conf` is used only for a miner that is not installed yet
* no version anywhere: the miner stops with `ERROR: no version for <miner>`
* the latest release is GitHub's "latest" ( no pre-release or draft ), if a new release renames its Linux file the download fails: set `MINER_LATEST_VERSIONS=0` or put a version in the flightsheet
* `miner.conf` is never changed by this, `GITHUB_TOKEN` ( agent conf or environment ) is used for the lookup when set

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
