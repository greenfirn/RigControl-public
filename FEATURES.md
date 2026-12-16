[Main README](README.md)

# Feature highlights

> **description:** the dashboard controls three systemd services on each worker, cpu, gpu and aux, for mining or running a node
>
> **note:** miner-control can be installed and used on its own, without the miner scripts and without a flightsheet: set `MINER_START_STOP` false and the gpu / cpu / aux services run the `miner-control.conf` settings only ( overclocks, start / stop scripts ), for easy custom setups, see [Miner-control](Miner-scripts/Miner-control/README.md)
>
> **troubleshooting:** set `LOG_EVENTS` true ( `--log-events true` ) in `miner-control.conf` to log every docker / podman event miner-control receives ( type, action, container name, image ), to see why a miner started or stopped, off by default. for troubleshooting a flightsheet, click `> Raw Content <` and look at `miner_command`, it is the same as a miner batch file command
>
> **offline ping:** the server's offline ping is intentionally just a ping, to keep worker and network traffic minimal. the watchdog runs on the actual workers

* **TLS:** the connection between the server and the workers is encrypted, each worker verifies the server's certificate, and the broker requires every worker to present its own certificate, so only your workers connect, see [verified certificates](rigcontrol_dashboard_server_pi/step-by-step.md#4-verified-certificates--recommended-)
* **signed messages:** everything the server sends a worker ( commands, refresh, check, stats requests, settings ) is signed with a key only the server holds, and workers refuse anything that is not signed, see [signed commands](rigcontrol_dashboard_server_pi/step-by-step.md#7-signed-commands--optional-)
* **update from github:** toolbar buttons update the agent on the selected workers ( full worker agent or the Pi limited agent ) and the dashboard server from GitHub, your settings are kept, Ctrl+click compares the files with GitHub without changing anything
* **sha256 verified updates from github:** the agent, miner-control, watchdog and plain dashboard server updates compare every downloaded file with its line in `SHA256SUMS` ( repo root ) before anything is installed, a file that does not match is refused and nothing is changed, see [important update notes](IMPORTANT-UPDATES.md)

## Agent ( worker )

* **rental platform details:** shows the docker containers running on each worker and their image names
* **OctaSpace node stats:** uses OctaSpace's own worker service stats, so the stats are not collected twice, see [OctaSpace node stats](rigcontrol_agent/step-by-step.md#6-octaspace-node-stats--optional-)
* **sha256 miner verification ( verified on one miner: onezerominer on Ubuntu ):** miner downloads from GitHub releases are checked against the sha256 GitHub lists for the file and every result is logged, a mismatch shows as `>> FAILED SHA <<`. enable refusing by uncommenting `#MINER_SHA256_REQUIRE` in the agent conf, the miners in its list are then refused when the check fails, see [miner downloads](Miner-scripts/README.md)
* **latest miner versions ( on by default ):** each time a miner service starts the latest GitHub release is compared with the installed version and installed when it differs. the version set in the flightsheet always wins, the fallback is the miner template `version` saved in the flightsheet ( no `miner.conf` on the workers ). turn the lookup off with `MINER_LATEST_VERSIONS=0` in the agent conf ( `/etc/rigcontrol/rigcontrol-agent.conf` ). if the lookup fails the installed version is kept, see [miner latest version](Miner-scripts/README.md#miner-latest-version)
* **shared telemetry collection:** the agent refresh, the watchdog and the stats db share one telemetry collection through a lock file: a call within 5 s ( `TELEMETRY_SHARE_SECONDS`, 0 = off ) of the last collection with the same groups reuses its result instead of reading the GPUs again, a call that arrives while another is collecting waits for it, so they do not run at the same time
* **flightsheet OC / custom scripts only:** a flightsheet can run with no miner: set `MINER_START_STOP` false in its Advanced group and it runs only the overclock ( `OC_ALGO`, optional `RESET_OC_ON_IDLE` / `RESET_POWER_LIMIT` ), only the custom `START_SCRIPT` / `STOP_SCRIPT`, or both, can be applied with a flightsheet or set in `miner-control.conf` for a global default, see [Miner-control](Miner-scripts/Miner-control/README.md)

## Server ( dashboard )

* **known miner templates ( Settings > Server > Templates ):** the master list of miners, `known_miners` in the server `templates.json`: pool command line, api host / port and flags, install link, log scraping and a fallback `version` for each miner. The flightsheet builder uses it and writes the values into the flightsheet, so workers need no api or miner conf. Add your own miner with **Add/Edit miner template** ( Test checks it, Apply adds it, Reset loads the repo default ), **Miner version update** sets each `version` from the latest GitHub release ( the template version is only the fallback when the latest lookup is off ), then Apply saves it on the server. A miner whose template has an install link is loaded as a custom miner, so the link can be changed and saved as a new flightsheet. See [Miner-scripts README](Miner-scripts/README.md#template-versions)
* **email / sms notifications:** worker offline, docker state change and watchdog alerts by email and sms, sms uses Twilio and a paid subscription may be needed after the free trial ( [Twilio sign up and free trial docs](https://www.twilio.com/docs/usage/trials) )
* **remote access with Tailscale:** reach the dashboard from anywhere with no router ports opened, behind a login, and view-only until you unlock it with an emailed code, see [Tailscale](rigcontrol_dashboard_server_pi/guides/tailscale.md) and [2FA](rigcontrol_dashboard_server_pi/guides/2FA.md)
* **MQTT topic rules:** the broker only lets each worker use its own topics and read the broadcasts, so workers are isolated from each other, see [broker topic rules](rigcontrol_dashboard_server_pi/step-by-step.md#8-broker-topic-rules--optional-)
* **boot safety:** the server remembers each worker's enabled / disabled services and applied flightsheet and overclock ids, restores the services at boot and disables a service whose flightsheet or overclock id does not match, see the Dec 5, 2026 entry in [important update notes](IMPORTANT-UPDATES.md)
* **re-send offline worker command:** the last command sent to an offline worker is re-sent when it comes back online, so a flightsheet change sent while it was off is applied on its next boot
