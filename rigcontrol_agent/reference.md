[Agent README](README.md)

# Agent reference

## Updating an install

update an existing install (new files from github, your current settings and certificates are kept, no server, user or password needed):

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh | sudo bash -s -- --update
```

to update without any questions (replaces all the agent files), add `-y`:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh | sudo bash -s -- --update -y
```

* an update asks: replace (a) all agent files, or (f) ask y / n for each file (config, cmd, telemetry, agent, service). files you skip stay as they are, and if the service file is skipped the agent is not re-started (`sudo systemctl restart rigcontrol-agent.service` uses the new files). `-y` replaces all
* your current settings never change: every setting in `/etc/rigcontrol/rigcontrol-agent.conf` (server, user, password, certificates, service names, custom keys) and your changed flags in `rigcontrol_telemetry.py` (for example `EXCLUDE_FROM_TOTALS = True`) are written onto the new files line by line
* the connection settings stay exactly the same: server, port, user, password, TLS, certificate check and certificates. a connection setting your config never set keeps the way the agent behaved before, not the new default, and the script checks the connection is identical afterwards
* new options added in the new files appear in the new config with their defaults, the script lists them so you can set them later
* the old config is backed up (`rigcontrol-agent.conf.bak-<date>`) and the script checks that every old setting is in the new config

* `--new` / `--update` choose the mode without the question, `-y` needs one of them when an install exists
* a new install on a worker that has certificates turns them off (test mode), use `--update` to keep them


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
