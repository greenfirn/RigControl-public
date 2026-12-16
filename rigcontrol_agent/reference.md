[Agent README](README.md)

# Agent reference

## Updating an install

update an existing install (new files from github, your current settings and certificates are kept, no server, user or password needed):

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --update; rc=$?; rm -f "$f"; (exit $rc)
```

to update without any questions (replaces all the agent files), add `-y`:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --update -y; rc=$?; rm -f "$f"; (exit $rc)
```

* an update asks: replace (a) all agent files, or (f) ask y / n for each file (config, cmd, telemetry, agent, service). files you skip stay as they are, and if the service file is skipped the agent is not re-started (`sudo systemctl restart rigcontrol-agent.service` uses the new files). `-y` replaces all
* your current settings never change: every setting in `/etc/rigcontrol/rigcontrol-agent.conf` (server, user, password, certificates, service names, custom keys) and your changed flags in `rigcontrol_telemetry.py` (for example `EXCLUDE_FROM_TOTALS = True`) are written onto the new files line by line
* the connection settings stay exactly the same: server, port, user, password, TLS, certificate check and certificates. a connection setting your config never set keeps the way the agent behaved before, not the new default, and the script checks the connection is identical afterwards
* new options added in the new files appear in the new config with their defaults, the script lists them so you can set them later
* the old config is backed up (`rigcontrol-agent.conf.bak-<date>`) and the script checks that every old setting is in the new config

* `--new` / `--update` choose the mode without the question, `-y` needs one of them when an install exists
* a new install on a worker that has certificates turns them off (test mode), use `--update` to keep them

### Raspberry Pi / worker without a GPU

the Pi runs the same agent, command script and service as every worker, only the telemetry file is the limited one ( `rasp/rasp-telemetry.sh` ).

* add `--pi` to the agent install and to every agent update of that worker, without it the full telemetry is installed. `--pi` is only for the install / update
* certificates, signed commands and the other steps are the same as for every worker

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --server 10.10.0.10 --user admin --pass 'YOUR_MQTT_PASSWORD' --pi; rc=$?; rm -f "$f"; (exit $rc)
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --update --pi; rc=$?; rm -f "$f"; (exit $rc)
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/install.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --update --pi -y; rc=$?; rm -f "$f"; (exit $rc)
```

* the first line is a new install, the second an update ( keeps your settings and certificates ), the third an update without questions
* a Pi that still has the old separate Pi scripts: run the `--update --pi` line, it keeps the config and replaces the agent, command script and telemetry
* `EXCLUDE_FROM_TOTALS` is a flag in `/usr/local/bin/rigcontrol_telemetry.py` ( USER FLAGS block ), default `True` on the Pi so it is left out of the dashboard totals. set it to `False` to count the Pi, an update with `--pi` keeps your value
* the compare script ( `compare-agent-files.sh` ) compares the telemetry file with the full one, on a Pi it always shows `rigcontrol_telemetry.py` as different


## Rename the miner services in the agent conf

changes `docker_events_cpu` / `_gpu` / `_aux` to `miner-control_cpu` / `_gpu` / `_aux` in `/etc/rigcontrol/rigcontrol-agent.conf`, in the commented example lines ( `#GPU_SERVICE_NAME=...` ) and in an active `CPU_` / `GPU_` / `AUX_SERVICE_NAME` value. an agent update does not touch an existing conf. add `--restart` to restart the agent ( and the watchdog when it runs ) so the new names are reported, `--dry-run` only shows the changed lines.

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/update-service-names.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/update-service-names.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --restart; rc=$?; rm -f "$f"; (exit $rc)
```

* the old file is kept as `rigcontrol-agent.conf.bak-names-<date>`
* the services themselves are not touched, see [Miner-control](../Miner-scripts/Miner-control/README.md) ( `--rm-old` )

## Sort the agent conf

sort an older or messy `/etc/rigcontrol/rigcontrol-agent.conf`: the flags first in the same order as the current config template, the commented descriptions at the bottom. values are not changed and no restart is needed:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/rebuild-agent-conf.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/rebuild-agent-conf.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

to only look at the result, add `-s -- --dry-run`:

```
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/rebuild-agent-conf.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/rebuild-agent-conf.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f" --dry-run; rc=$?; rm -f "$f"; (exit $rc)
```

* the old file is kept as `rigcontrol-agent.conf.bak-<date>`, and nothing is written if an active setting would change
* flags that are not in the template go under `# --- other, not in the template ---`
* the descriptions are taken from the current template on GitHub, without internet the ones already in the file are kept
* it asks no questions, so it can also be sent with Send Cmd


## Useful commands


```bash
# show service status
systemctl status rigcontrol-agent.service --no-pager

# follow the agent log: ctrl+c to break/exit
journalctl -u rigcontrol-agent.service -f

# show the last 100 log lines
journalctl -u rigcontrol-agent.service -n 100 --no-pager

# reload systemd after editing the service file
sudo systemctl daemon-reload

# enable start on boot
sudo systemctl enable rigcontrol-agent.service

# disable start on boot
sudo systemctl disable rigcontrol-agent.service

# start the agent
sudo systemctl start rigcontrol-agent.service

# stop the agent
sudo systemctl stop rigcontrol-agent.service

# restart the agent
sudo systemctl restart rigcontrol-agent.service
```

![test-windows](../images/Screenshot-test-windows.png)
