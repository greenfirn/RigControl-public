[Main README](README.md)

# Important update notes

newest first.

> **Always, before any update:** stop the workers ( miner services ) before making any changes to the mining script files ( `Miner-scripts`, `miner-control.sh` ), or a reboot may be necessary to clear an orphaned running miner.

* **Dec 14, 2026**
  * **IMPORTANT: miner api, install urls and flags are kept in the server `templates.json` and written into the flightsheet.** the known miner templates ( Settings > Server > Templates, `known_miners`, new Add known miner template button ) are now the master list of miners: each one holds the pool command line, the api ( `api_host`, `api_port`, `api_args` ), the install link ( `bin`, `install_url` ) and for miners with no api the log scraping ( `log_path`, `log_style` ). when a flightsheet is built or opened in the dashboard these values are written into the flightsheet itself ( the api flags into the miner command, `api_host` / `api_port` / `log_path` / `log_style` and the install link into the flightsheet item ), so the worker only needs the flightsheet. nothing is set per worker any more: `/etc/rigcontrol/api.conf` is no longer read ( delete it, `write-api.conf` is gone ), miner-control and the manual start scripts do not add api flags, API discovery does not save what it finds. `<MINER>_API_HOST` / `_API_PORT` ( `_LOG_PATH` / `_LOG_STYLE` ) in `rigcontrol-agent.conf` still override. a template miner that is not a built-in one is installed and started like a custom miner, picking it loads it as a custom miner so the install url can be changed and saved as a new flightsheet. changing a template only changes flightsheets built or opened after that, apply them again to push it to the workers
    * **server:** update with `--update --all` ( a plain `--update` keeps your `templates.json`, so it would not get the new fields ), then Ctrl+F5 ( [Pi server](rigcontrol_dashboard_server_pi/README.md#update-the-server-from-github), [Windows server](rigcontrol_dashboard_server_windows/README.md#update) ). if you edited a known miner template, check it in Settings > Server > Templates
    * **after the update, load and re-save every flightsheet ( open it, Save, apply it again ).** the api flags, `api_host` / `api_port`, install links and the fallback version come from the templates and are only written into a flightsheet when it is saved, a flightsheet saved before the update keeps the old values. the same applies later: after **Miner version update** or any template change, re-save a flightsheet to get the new values
    * **every flightsheet that runs a known miner: open it, check the raw content has the api flag and `api_host` / `api_port`, Save, and apply it again.** an older flightsheet has no api flags in its command and no host / port, without it the miner starts with no api and the agent shows no stats for it
    * **agent, on each worker:** update it ( [update an installed agent](rigcontrol_agent/README.md#1-install-the-agent) ) and restart it if it is running. **miner scripts and miner-control, on each worker:** update both ( [Miner scripts](Miner-scripts/README.md#update-the-miner-scripts) does not update miner-control, run its installer too, see the Commands page ), then apply the flightsheet. an old miner-control with a new flightsheet adds the api flag a second time
    * **miner versions:** the fallback version is now the template `version` ( Settings > Server > Templates ) saved in the flightsheet as `version_fallback`, workers do not read `/etc/rigcontrol/miner.conf` any more ( delete it, `write-miner_conf.sh` is gone ). order: flightsheet Miner version, latest release, fallback. open, Save and apply each flightsheet again so it carries the fallback, update the miner scripts on the workers ( `write-script-files.sh` )
    * custom miners: add their api flags to the args yourself and set `<NAME>_API_HOST` / `_API_PORT` in `rigcontrol-agent.conf`, or make a template for them
  * **Flightsheets, overclocks and wallets are now stored by ID, the name is a separate field ( database change ).** the server migrates your saved flightsheets, overclocks and wallets the first time it starts after the update, then names can repeat. a flightsheet keeps its `flightsheetID` and an overclock its `# overclockingID` as the key ( the agent still uses them to check what is applied, nothing changes there ), a wallet gets a new generated id. the old name is kept as the name.
    * **server only:** update it ( [Pi server](rigcontrol_dashboard_server_pi/README.md#update-the-server-from-github) or [Windows server](rigcontrol_dashboard_server_windows/README.md#update) ), then Ctrl+F5 in the browser. update the server and refresh every open dashboard together, an old page open against the new server shows ids instead of names. workers and agents need nothing
    * **backup:** before changing anything the server copies each database next to the original as `<db>.pre-ids-<time>.bak` ( `rigcontrol_flightsheets.db`, `rigcontrol_overclocks.db`, `rigcontrol_wallets.db` ). to go back to the old version: stop the server, put the `.bak` files back as the `.db` files, then install the older server. the migration only runs once, it does nothing on later starts
    * **good to know:** wallet names are no longer given the algo added ( `Name (ALGO)` ), existing wallets keep the name they had, rename them if you want. a wallet's Algo field can be a comma separated list ( `pearl,pearlhash` ). a saved or exported copy made before this update has no names, restoring it shows the ids as names. the AWS ( DynamoDB ) option is not migrated
* **Dec 13, 2026**
  * **Watchdog: new action Restart: Docker ( testing ).** a docker row ( a miner running in a container, for example `octa_idle_job` ) can now restart its mining container when its hashrate or power check fails. tick **Docker** under Restart in the row's When Triggered, the watchdog runs `docker restart` on the running container(s) whose name has the row's word, and logs `[docker-restart]`. new log line each check in docker mode: `[docker] actions on fail [row]: ...` lists the enabled actions. only tested with a fake `docker` so far, not yet on real workers.
    * **watchdog, on each worker:** run the installer again, no `--clean`, your config is kept ( if the watchdog is running, restart it afterwards )

      ```
      curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/watchdog/rigcontrol_watchdog.sh | bash
      ```

    * **server:** update it ( [Pi server](rigcontrol_dashboard_server_pi/README.md#update-the-server-from-github) or [Windows server](rigcontrol_dashboard_server_windows/README.md#update) ), then Ctrl+F5 in the browser. needed for the Docker checkbox in the Watchdog Config
    * Restart CPU / GPU / AUX restart the miner-control services, not the container: untick them on that row if only the container should restart. set the row's cooldown longer than the container's start-up time, the hashrate is 0 while it starts
  * **Docker: more info per container.** the docker popout in the worker row now shows each container's CPU used ( % ), memory ( used / limit ), network I/O ( received / sent ) and disk read / write ( block I/O: data read from and written to disk since the container started, not disk space used ). the agent reads them with `docker stats --no-stream`, only when containers are running, once per `DOCKER_STATS_SECONDS` ( 30 s by default ), on by default, `DOCKER_STATS=0` in the agent conf turns it off.
    * **agent, on each worker with docker containers:** update it ( [update an installed agent](rigcontrol_agent/README.md#1-install-the-agent), a Raspberry Pi limited agent too ), restart it if it is running. the values show in the dashboard after the agent update, Ctrl+F5 in the browser
* **Dec 11, 2026**
  * **Watchdog: testing the miner container ( OctaSpace idle jobs ).** new in the watchdog: a Docker column in the Mining tab to watch a miner running in a docker container ( matched by a word in the container name, for example `octa_idle_job` ), a Miner column before Algorithm, a pause when the container is gone, resume delays after a miner start ( `MINER_RESUME_DELAY_SECONDS`, `DOCKER_RESUME_DELAY_SECONDS`, 30 s by default ) and failing checks shown live in Action output ( red border ). the container rows are only tested on a few workers so far.
    * **watchdog, on each worker:** run the installer with `--clean` ( a fresh empty config, no backup, so the old watchdog config and its action counts are removed ). build the config again in the dashboard and apply it

      ```
      curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/watchdog/rigcontrol_watchdog.sh | bash -s -- --clean
      ```

      just run it with `--clean`, do not try to keep or reuse an old watchdog config
    * **server:** update it ( [Pi server](rigcontrol_dashboard_server_pi/README.md#update-the-server-from-github) or [Windows server](rigcontrol_dashboard_server_windows/README.md#update) ), then Ctrl+F5 in the browser. needed for the new columns and the live fail lines
    * **agent:** update it too ( [update an installed agent](rigcontrol_agent/README.md#1-install-the-agent) ), the watchdog uses the agent's telemetry file. new: the agent and the watchdog share one telemetry collection ( `TELEMETRY_SHARE_SECONDS`, default 5, 0 = off ), so a worker only shares it once both run the new telemetry file
* **Dec 9, 2026**
  * **New dashboard service control: the miner services are now `miner-control_gpu`, `miner-control_cpu` and `miner-control_aux` ( were `docker_events_*` ).** the dashboard, agent and watchdog control these names by default, the miner script is [Miner-control](Miner-scripts/Miner-control/README.md). update the server and the agents together.
    * **server:** update with `--update` ( Pi ) or `-Update` ( Windows ). your `templates.json` is kept, edit the restart lines in Settings > Templates from `docker_events_` to `miner-control_`. saved flightsheets are renamed when the dashboard loads them, overclock scripts and watchdog configs with `docker_events_` lines have to be edited
    * **agent, on each worker:** stop / disable / rm the old services and install Miner-control ( `cpu` / `aux` for the other types ), then update the agent and rename the names in its conf:

      ```
      curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh" | bash -s -- --rm-old --service gpu --enable
      curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/update-service-names.sh" | sudo bash -s -- --restart
      ```

      update the agent: [update an installed agent](rigcontrol_agent/README.md#1-install-the-agent). a worker that sets `CPU_SERVICE_NAME`, `GPU_SERVICE_NAME` or `AUX_SERVICE_NAME` in the agent conf keeps that value ( the second command renames `docker_events_*` values ). Windows workers: name the NSSM services `miner-control_cpu` / `_gpu` / `_aux`, see `rigcontrol_agent/windows/README-windows-services.txt`
* **Dec 5, 2026**
  * boot safety: the server remembers each worker's service enabled / disabled state and applied flightsheet / overclock ids and checks them when the worker boots, before the miner services start. needs the updated agent and server, update in either order, the check only runs once both are updated. `SERVICE_RESTORE=0` in the server `.env` turns it off
  * a command sent to an offline worker is re-sent when it reports back in, with no time limit ( `Command Retry Max Age` is now 0 by default, it was 10 minutes )
* **Dec 4, 2026**
  * everything the server sends a worker is now signed. with `COMMAND_SIGN_REQUIRE=1` on a worker, unsigned messages are refused, so update the server first when it is already on
  * optional broker topic rules: [broker topic rules guide](rigcontrol_dashboard_server_pi/guides/mosquitto-acl.md), [signed commands guide](rigcontrol_dashboard_server_pi/guides/command-signing.md)
* **Dec 3, 2026**
  * the server and agents need updating together, workers first, then the server. command / reply design change: the worker sends an instant command ack, a command sent while a worker is offline is re-sent when it reports back in, and the cpu, gpu and aux services wait for the agent to connect to the server before starting
  * update the workers: [update an installed agent](rigcontrol_agent/README.md#1-install-the-agent)
  * update the server: [Pi server](rigcontrol_dashboard_server_pi/README.md#update-the-server-from-github) or [Windows server](rigcontrol_dashboard_server_windows/README.md#update)
