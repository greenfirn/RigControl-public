[Main README](README.md)

# Important update notes

newest first.

* **Dec 9, 2026**
  * **New dashboard service control: the miner services are now `miner-control_gpu`, `miner-control_cpu` and `miner-control_aux`.** the dashboard ( start / stop / restart / enable / disable, flightsheet and overclock restart, boot safety ), the agent, the watchdog and the update scripts now control these names by default, they no longer touch `docker_events_gpu` / `_cpu` / `_aux`. the miner script is [Miner-control](Miner-scripts/Miner-control/README.md) ( one script for docker, podman or no container, replacing the separate docker events, podman and no docker scripts, those are in `Miner-scripts/archived` ). update the server and the agents together, then do this on each worker:
    * **before updating, stop / disable the old services and rm the old service files:** `sudo systemctl disable --now docker_events_gpu docker_events_cpu docker_events_aux` ( names that do not exist just print an error, ignore it ), then `sudo rm -f /etc/systemd/system/docker_events_*.service` and `sudo systemctl daemon-reload`. the miner-control install script does this for you with `--rm-old`. if the old service is left running next to the new one two miners start on the same gpu
    * update the server ( `--update` Pi, `-Update` Windows ) and the agent, then install the new files from [Miner-control](Miner-scripts/Miner-control/README.md): with the [install script](Miner-scripts/Miner-control/README.md#install--update) ( one command, takes options for the conf, `--service gpu --enable` writes and starts the service ). the dashboard Docs tab has the command
    * check the worker afterwards ( old services gone, new gpu service active, last 15 log lines ):

      ```
      # old services gone: both should show nothing ( "0 unit files listed" / "No such file" )
      systemctl list-unit-files 'docker_events_*' --no-legend
      ls /etc/systemd/system/docker_events_* 2>&1
      # new gpu service: should print "active" and "enabled"
      systemctl is-active miner-control_gpu
      systemctl is-enabled miner-control_gpu
      # last 15 lines of the gpu service log
      sudo journalctl -u miner-control_gpu.service -n 15 --no-pager
      ```

    * a worker that sets `CPU_SERVICE_NAME`, `GPU_SERVICE_NAME` or `AUX_SERVICE_NAME` in `/etc/rigcontrol/rigcontrol-agent.conf` keeps that value, change it or remove the line - or run [update-service-names.sh](rigcontrol_agent/reference.md#rename-the-miner-services-in-the-agent-conf) on the worker, it renames the commented lines and the values in the agent conf ( `curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/update-service-names.sh | sudo bash -s -- --restart` )
    * flightsheets and overclock scripts you saved with `sudo systemctl restart docker_events_gpu` lines keep the old name, edit them to `miner-control_gpu` ( or apply the flightsheet again from the dashboard )
    * Windows workers: the NSSM services have to be named `miner-control_cpu` / `_gpu` / `_aux`, see `rigcontrol_agent/windows/README-windows-services.txt`
* **Dec 8, 2026**
  * Dashboard: on first open it could show old data ( up to hours old ) before the workers had reported. now it only shows what the workers reported lately: workers that have not reported in show `--` ( uptime too ) until their reply to the refresh arrives, about 3 seconds, and a worker that misses a refresh shows `--` on the next update instead of its old values. update the server with `--update` ( Pi ) or `-Update` ( Windows ), no agent change needed
* **Dec 7, 2026**
  * Dashboard: any command sent from the dashboard now ends with a summary line in the action output once every worker has replied, naming the action and the result ( `Done: Rebooting 3 workers - 2 OK, 1 failed` ). Send It buttons with `Confirm` unchecked now send straight to the action output, not through Send Cmd or its history. update the dashboard files only ( static folder ), no server or agent change needed
  * Stats: the time range is now days + hours ( default 6 hours ) and a stats request asks the worker for at most 4000 samples, spread over the range, so a 5 day range loads ( before, the browser dropped the connection on the very large answer ). update the server, and the agents to use hours ( an agent that is not updated only takes whole days )
  * Agent conf: new script `rebuild-agent-conf.sh` sorts an older or messy `/etc/rigcontrol/rigcontrol-agent.conf` ( flags first in the same order as the template, the commented descriptions at the bottom, values unchanged, old file kept as `.bak-<date>`, no questions so it also runs from Send Cmd ): [Sort the agent conf](rigcontrol_agent/reference.md#sort-the-agent-conf). new installs get the same layout, and flags kept from an old config by `install.sh --update` go under `# --- other, not in the template ---`. update the agent files to get the new layout
  * Overclock: `Manual - py-nvtool Command` is now a multi-line box ( drag the corner to make it taller ) with one `py-nvtool` call per line, the same as the overclock apply script, which is a safer way to apply an overclock: each clock and offset is set by its own command instead of one long line with every option. the Overclock module also has a note above the per-algorithm settings: it is best to use the miner's own overclocking commands, this is meant as a backup option, and an overclock is only used when the flightsheet has APPLY_OC enabled
  * server improvements, update the server with `--update` ( Pi ) or `-Update` ( Windows ), no agent change needed. the dashboard looks the same, it just does less waiting and less disk work, which helps a Raspberry Pi that also runs other things
    * **nothing blocks the server loop:** disk, database and email / SMS work runs in threads, a dashboard that stops answering is dropped after 5 seconds without holding up the others, and an MQTT publish gives up after 10 seconds
    * **one scheduler task** now does the refresh, the offline checks and the maintenance sweep, replacing the separate loops
    * **one push per refresh:** the server waits for the workers to answer ( `WS push min interval` ) and sends one update with all of them, also when the first dashboard opens after a server restart. a browser console now shows one `Render complete` every refresh
    * **fewer disk writes:** settings are written only when something changed, and changes reported by workers ( service states, applied flightsheet / overclock ) are saved once, 5 seconds later, not on every report. settings files are written safely ( temp file, then replace )
    * **offline rule:** while a dashboard is open a worker shows offline after `Missed Refresh Threshold` + 1 refreshes without a report ( never longer than `Offline Threshold` ), with no dashboard open and for the email / SMS alerts `Offline Threshold` is used. the stale check runs every 5 seconds
    * the MQTT handler and the offline / docker alerts are split into small functions, behaviour is the same
    * the design pictures in the [main README](README.md) are redrawn for this
    * checked with a test harness ( 33 checks, both servers, the new code against the old for the same messages ), not on a live broker with real workers
* **Dec 6, 2026**
  * the Pi limited telemetry agent was using an older agent version, it has been updated to use the same agent as every worker, with a different telemetry file
    * update the Pi with `--pi`: [update the agent on a Raspberry Pi](rigcontrol_agent/reference.md#raspberry-pi--worker-without-a-gpu)
  * command acknowledgements now say what happened: `received` ( will run ), `rejected` ( bad signature ) or `duplicate` ( already seen ). the server notes when a worker received a command but never reported a result ( `CMD_EXEC_WARN_AFTER`, default 900 seconds, 0 = off ) and the Ubuntu agent now reports a result when running the command fails. update the agents and the server, older agents keep working without the new notice
  * the server now checks that the rig named in a command ack or command result matches the worker topic it arrived on ( `rigcontrol/<rig>/cmd_ack`, `cmd_response` ), a mismatch is ignored and logged, so one worker can not clear another worker's waiting command or post a result for it. update the server with `--update --all`, no agent change needed
    * check it in the server logs ( run from the server folder, `docker compose ls` shows where it is ): `docker compose logs --tail 200 | grep -E "CMD_ACK|CMD_RESPONSE|ignored"`, send a command from the dashboard, a normal one shows `[CMD_ACK]` and `[CMD_RESPONSE]` lines and no `ignored` line. `stage=received?` is an agent that has not been updated yet, it does not send a stage
    * to test a rejection, publish an ack on one worker's topic naming another: `mosquitto_pub -h <broker> -t rigcontrol/rig-a/cmd_ack -m '{"rig":"rig-b","id":"x","stage":"received"}'` ( with broker topic rules on, use the server login ), the log shows `[MQTT] ignored cmd_ack: payload rig 'rig-b' does not match topic rig 'rig-a'`
  * Windows agent: now uses the paho-mqtt 2.x callback API, which removes the `DeprecationWarning` on start. update with `update.bat` ( [update a Windows worker](rigcontrol_agent/README.md#windows-worker---update) ), it installs the new `requirements.txt` ( it now asks for `paho-mqtt>=2.0` ) and restarts the agent
  * sha256 check for miner downloads ( verified on one miner: onezerominer on Ubuntu ): the miner installer ( `01-miner_install.sh` ) checks every miner download from a GitHub release against the sha256 GitHub lists for that file
    * **log:** each download prints `Checking sha256 of <file> ...` and then `sha256 OK`, `sha256 UNVERIFIED` ( no sha256 listed: not a GitHub release, older release files have none, rate limit, no network ) or a `>> FAILED SHA <<` block when the hash does not match
    * **by default nothing is refused:** a failure is only logged, the miner is installed anyway
    * **`MINER_SHA256_REQUIRE` ( optional ):** in `/etc/rigcontrol/rigcontrol-agent.conf`, a comma separated list of the miners that must be verified. one in the list is refused on a mismatch or a missing sha256: the download is deleted and the install stops, the installed miner stays as it was. suggested: `MINER_SHA256_REQUIRE=xmrig,srbminer,onezerominer,lolminer,wildrig-multi,rigel` ( the miners whose current releases carry a sha256 ), `all` for every miner. names and details: [Miner-scripts README](Miner-scripts/README.md)
    * **latest miner versions ( on by default, set `MINER_LATEST_VERSIONS=0` in the agent conf to turn off ):** each time a miner service starts, the latest GitHub release is compared with the installed version and installed when it differs, so miners now update by themselves. which version is used, first match wins: the flightsheet's Version field, the latest release, the installed version ( lookup failed ), `miner.conf` ( only a miner that is not installed yet ). `miner.conf` is a fallback only, with `MINER_LATEST_VERSIONS=0` it is used again as before and is not required while the lookup is on. new installs and `install.sh --update` add the line `MINER_LATEST_VERSIONS=1`, a worker with no line counts as on. a new release that renames its Linux file fails the install, set it to `0` or put the version in the flightsheet. details: [Miner latest version](Miner-scripts/README.md#miner-latest-version)
    * **new docker-events scripts ignore a missing `miner.conf`** when `MINER_LATEST_VERSIONS=1`
    * **get a GitHub token:** the latest-version and sha256 checks use api.github.com, about 60 requests an hour per IP without a token. create a personal access token ( no scopes needed ) and add `GITHUB_TOKEN=your_token` to `/etc/rigcontrol/rigcontrol-agent.conf` on each worker, then restart the miner service. details: [Miner latest version](Miner-scripts/README.md#miner-latest-version)
    * **refused twice = service stopped:** a miner in the list that is refused two times in a row ( counted in `/var/lib/rigcontrol/sha_fail` ) stops its service instead of retrying every 10 seconds, fix the cause and start the service again
    * **not covered:** gminer, teamredminer and trexminer older release files have no sha256 on GitHub, so they stay unverified. the check catches a corrupt or swapped download, not a release published with a bad file
    * update the workers: rewrite the scripts with `write-script-files.sh` ( the installers on the worker are in `/usr/local/bin/lib` ). `install.sh --update` adds the flag description and a commented example line to the agent conf
  * the remote unlock cookie is now `secure`, the browser only keeps it over https ( Tailscale https, the https :8081 address, or localhost )
  * Pi server: `accessKeys.csv` is no longer copied into the docker image, it is mounted from `rigcontrol-ws/accessKeys.csv` at runtime ( read / write, so importing it in Settings > Backups still works ). update the server with `--update --all` and rebuild, then remove the old image layers with `docker image prune`
* **Dec 5, 2026**
  * boot safety: the server keeps what each worker looked like before it went down and checks it when the worker boots, before the miner services start. this helps a worker that crashes or loses power come back the way you left it, and stops a bad flightsheet or overclock from starting by itself after a boot crash.
    * **remembered per worker:** whether the cpu, gpu, aux and watchdog services are enabled or disabled, the applied flightsheet id of the cpu, gpu and aux service, and the applied overclock id ( ids only, no copies ), saved in `rigcontrol_config.json`
    * **kept up to date from:** what each worker reports, and from the commands sent from the dashboard: `systemctl enable` / `disable`, a flightsheet apply and an overclock apply, also while the worker is offline ( the action output at the top says `worker is offline: ... applied when it boots!` )
    * **at boot:** the server sends enable / disable for each remembered service, so a service you disabled stays off after a crash or power loss
    * **ids differ:** if the worker boots with a different flightsheet or overclock id than the dashboard applied, for example a command that never reached it, that service is disabled instead ( an overclock mismatch disables the gpu service ) and the action output shows `... gpu service disabled, apply the flightsheet again and enable the service!`. the message is kept for 24 hours and shown to a dashboard page that opens later. the service stays disabled, also on later boots, until you apply a flightsheet with the enable option ticked or send an enable command
    * **not triggered when:** a command that is still waiting to be re-sent sets a flightsheet or overclock id for that service ( it is applied when the worker comes back ), nothing is remembered for that service yet, or the worker is not a boot ( an uptime over 10 minutes )
    * **commands for an offline worker:** the last command sent to an offline worker is re-sent whenever it reports back in, with no time limit ( `Command Retry Max Age` is now 0 by default, it was 10 minutes ), so a flightsheet or overclock applied while it was away is applied when it returns. a restart of the server forgets a waiting command
    * **limits:** it only knows what the last refresh or a dashboard command told it, a change made by hand on the worker is not remembered
    * needs the updated agent ( it sends `enabled` per service and the applied ids when it connects ) and server, update the workers and the server in either order, the check only runs once both are updated. set `SERVICE_RESTORE=0` in the server `.env` to turn it off
* **Dec 4, 2026**
  * everything the server sends a worker is now signed, and the broker can limit each worker to its own topics
    * commands, refresh, check, stats requests and settings are all signed, also the ones sent to all workers
    * with `COMMAND_SIGN_REQUIRE=1` on a worker, unsigned messages are refused, so update the server first when it is already on
    * broker topic rules ( optional ): a worker can only use its own topics, steps in the [broker topic rules guide](rigcontrol_dashboard_server_pi/guides/mosquitto-acl.md)
    * signed commands steps are in the [signed commands guide](rigcontrol_dashboard_server_pi/guides/command-signing.md)
* **Dec 3, 2026**
  * latest server and agents need updating together
    * workers must be updated first, then the server
    * includes a command / reply design change
    * a new command ack is sent by the worker instantly to acknowledge the command was received, before it runs, and command ids are now more robust and unique
    * a command sent while a worker is offline or rebooting is no longer lost, the server re-sends the last command once the worker reports back in and has not acknowledged it (no time limit by default, set `Command Retry Max Age` in the server settings to limit it, 0 = no limit)
    * agent and cpu, gpu, aux service file update: the cpu, gpu and aux services wait for the agent to establish a server connection before starting
    * the agent now waits up to 30s on boot for a missed message re-send (a command sent while the worker was rebooting) to finish before it counts as started
    * this should help get out of a gpu, cpu or aux boot crash: send a disable command while the worker is booting, the agent runs it before the miner services start
  * update the workers: [update an installed agent](rigcontrol_agent/README.md#1-install-the-agent)
  * update the server: [Pi server](rigcontrol_dashboard_server_pi/README.md#update-the-server-from-github) or [Windows server](rigcontrol_dashboard_server_windows/README.md#update)
