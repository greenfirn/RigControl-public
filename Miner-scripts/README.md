[Get started](../README.md#get-started)

# Miner-scripts

> ⚠️ **For testing / experimental purposes only. Use extreme caution with any custom scripts — you're risking your host or account being banned.** OctaSpace gives a clear warning about mining outside of its own idle mining platform ([Idle jobs](https://docs.octa.space/idle-jobs), see "Do not run workloads outside idle jobs"): a miner started any other way keeps running during a rental and takes the GPU, CPU or memory the renter paid for, and a node caught doing this can be taken off the marketplace. On OctaSpace run the miner as an idle job instead, miner container images: [Container-images](Container-images). Test thoroughly before relying on this... not a good option for VastAI (CPU only) ... keep in mind power limit while idle mining will be what is shown in marketplace, so use locked core to limit power, Clore uses oc profiles that can't be over writen so not best if switching between mining very different coins

---

## What the scripts can do

- [Miner-control](Miner-control) watches Docker / Podman container events on a worker and starts / stops mining based on container state ( idle mining when no container runs, or only while a watched container runs ), Clore, Octaspace, Nosana (Podman), VastAI (CPU mining only, testing ). or just runs the miner while the service is active, no docker / podman needed
- apply or reset GPU overclocks based on container state
- for testing: start, stop, or pause an idle job on platform, watch logs etc to confirm expected behavior

> redesigned install paths... use binary short names etc. standard Linux (FHS) locations: configs in `/etc/rigcontrol/`, miner installs in `/opt/miners/`, persistent state (stats DB, cmd log) in `/var/lib/rigcontrol/`, PID/runtime miner logs in `/run/rigcontrol/`.

### Update the miner scripts

run this first on each worker ( before [Miner-control](#miner-control) ): it rewrites the miner scripts ( `/usr/local/bin/lib` ) from github, which miner-control uses. then restart the miner services.

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/write-script-files.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="Miner-scripts/write-script-files.sh" {print $1}')  $f" | sha256sum -c - \
  && bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

## Miner-control

`miner-control.sh` ( `/usr/local/bin/miner-control.sh` ), its settings `/etc/rigcontrol/miner-control.conf` and one service per type ( gpu, cpu, aux ). the install commands and every flag with its default are in [Miner-control/README.md](Miner-control/README.md). keryx-miner and keryxd notes ( escrow files, updating, logs ): [keryx.md](keryx/keryx.md)

## Miner downloads

- latest versions are on by default, see [Miner latest version](#miner-latest-version)
- sha256 check of miner downloads ( verified on one miner: onezerominer on Ubuntu ): downloads from GitHub releases are checked against the sha256 GitHub lists and the result is logged ( `sha256 OK`, `UNVERIFIED` or `>> FAILED SHA <<` ). a failure is only logged unless the miner is in `MINER_SHA256_REQUIRE` ( agent conf, comma separated, not set = none ), then the install is refused. suggested: `MINER_SHA256_REQUIRE=xmrig,srbminer,onezerominer,lolminer,wildrig-multi,rigel`. a miner added as a template ( Settings > Miners > Templates ) or a custom miner is checked as `custom` ( add `custom` to `MINER_SHA256_REQUIRE` to refuse a failed or unverifiable custom / template miner download, or just its own name, for example `rabid-miner-cpu` ): a GitHub release link is checked against the GitHub digest, any other link only when the template has `install_sha256_url`, a link to the checksum file the miner publishes next to the download ( text with the sha256 in it, for example `sha256sum` output ). `%INSTALL_URL%` in it is the install link and `%VERSION%` the version, for rabid-miner-cpu it is `%INSTALL_URL%.sha256`. the checksum file comes from the same host as the download, so it catches a broken or changed download, it does not help if that host itself is compromised

### Template versions

`update_template_versions.py` sets the `version` of the known miner templates in the server `templates.json` from the latest GitHub release: the built-in miners, and any template whose `install_url` is a GitHub release link ( a leading `v` is dropped when the link has `v%VERSION%` ). Dry run by default, `--write` saves. See [COMMANDS.md](COMMANDS.md#update-the-miner-template-versions--server-).

### Miner latest version

> **Optional: `GITHUB_TOKEN`** in `/etc/rigcontrol/rigcontrol-agent.conf` ( a token with no scopes ) raises GitHub's limit of about 60 requests an hour per IP. restart the miner service after adding it.

`MINER_LATEST_VERSIONS` in `/etc/rigcontrol/rigcontrol-agent.conf`, checked each time a miner service starts:

* `1` ( on, the default, also when the line is missing ): installs the latest GitHub release when it differs from the installed version
* `0` ( off ): installs the flightsheet's version, or its fallback version, when it differs from the installed version

* the flightsheet's Version field always wins, with the lookup on or off ( only for the flightsheet's miner )
* the fallback version is the `version` of the miner's template in `miners.json` ( Settings > Miners > Templates ), the dashboard writes it into the flightsheet as `version_fallback`. it is used when the lookup is off, or fails ( rate limit, no network ) for a miner that is not installed yet
* lookup fails and the miner is installed: the installed version is kept
* no version anywhere ( no flightsheet version, lookup off or failed, no fallback in the flightsheet ): the miner stops with `ERROR: no version for <miner>`, save the flightsheet again
* the latest release is GitHub's "latest" ( no pre-release or draft ), if a new release renames its Linux file the download fails: set `MINER_LATEST_VERSIONS=0` or put a version in the flightsheet
* there is no `/etc/rigcontrol/miner.conf` any more, the workers do not read it

## Overclock and power limit

oc reset/apply using `nvidia-smi` may not be reliable under all situations, see [py-nvtool-install-usage.txt](../py-nvtool/py-nvtool-install-usage.txt) for nvtool oc control.

**set power limit for rentals**

applied when the gpu reset runs ( the miner stopped, or the gpu service stopped ): set `RESET_POWER_LIMIT` ( watts ) in `miner-control.conf`, or in the flightsheet ( Advanced, `RESET_POWER_LIMIT` ). the flightsheet value wins over `miner-control.conf`. empty = the flightsheet's own `POWER_LIMIT` is used. see [miner-control options](Miner-control/README.md).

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
