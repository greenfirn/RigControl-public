[Main README](README.md)

# Templates ( templates.json )

Settings > Server > Templates edits `static/config/templates.json` on the dashboard server. Saved changes apply to every dashboard on its next page load ( or Reload from Server ).

## What it holds

* **example scripts:** the scripts the Flightsheets / Overclock / Watchdog tabs generate ( pool / coin auto-fill lookup tables, tee targets, systemctl service names, placeholders )
* **known_miners:** the master list of miners. For each miner: the pool command line, the miner api, the install link, log scraping and a fallback version. The flightsheet builder reads it and writes the values into the flightsheet, so the workers need no api conf or miner conf of their own.

## known_miners fields

The key is the miner name ( a flightsheet miner name that matches it uses the template ).

| field | what it does |
| --- | --- |
| `algo_flag` | algo flag put before the algo, `""` = the miner has no algo flag |
| `url_mode` | `full` = the pool URL as typed, `bare` = strips `stratum+tcp://` / `stratum+ssl://` only |
| `pool_join` | how several pools are joined: `repeat`, `comma` or `space` |
| `pool_template` | the pool part of the command, with `%POOL%`, `%WALLET%`, `%PASS%` |
| `suffix_template` | optional text added after the pool part |
| `api_host`, `api_port` | where the agent reads the miner stats. `api_port_cpu`, `api_port_gpu`, `api_port_aux` set a port per service |
| `api_args` | the flags added to the miner command ( not to the args ), with `%API_HOST%` and `%API_PORT%`. each flag is checked on its own: a flag, with its value, is left out when the args already have that flag, the others are still added. a flag with `%API_PORT%` is left out when the template has no `api_port` |
| `bin` | the miner executable name |
| `install_url` | download link of a miner that is not built in, `%VERSION%` is replaced by the version. A miner with an install link is loaded in the flightsheet as a custom miner, so the link can be changed and saved as a new flightsheet |
| `install_sha256_url` | link to the checksum file the miner publishes for its download ( text with the sha256, e.g. `sha256sum` output ), `%INSTALL_URL%` = the install link, `%VERSION%` is replaced. The worker checks the download against it ( not for an overridden link ) |
| `install_url_windows` | Windows download of the miner ( `.zip`, `.tar.gz` or `.exe`, `%VERSION%` is replaced ) for the Windows agent's built in miner control, it downloads into its `\miners` folder |
| `install_sha256_url_windows` | checksum link for the Windows download, `%INSTALL_URL%` = the Windows install link. GitHub release links ( `github.com/<owner>/<repo>/releases/download/...` ) are verified against the sha256 digest GitHub lists for the asset first, with no template field needed; this link is the backup when that lookup fails |
| `bin_windows` | the exe name of the Windows download when it differs from the miner name |
| `version` | the fallback version, see below |
| `log_path`, `log_style` | for miners with no api: the log the agent scrapes ( `%SLOT%` = gpu / cpu / aux ) and its style, `generic` or `blocks` |

## Buttons

* **Add/Edit miner template:** opens a popup with a Template select ( loads the current template, or an example for a new one ) and a JSON box.
  * **Test:** checks the JSON and the fields ( required fields, `%POOL%` in `pool_template`, port numbers, `%VERSION%` has a version, unknown fields )
  * **Apply:** adds or replaces the template in the templates.json text below and keeps the popup open. Nothing is saved on the server yet
  * **Reset:** loads the repo default of the picked template from GitHub, discarding the edits in the box ( for a new template: the example )
  * **Delete:** removes the picked template from the text below
  * **Close:** closes the popup
* **Add/Edit algo coin / Add/Edit pool coin hint:** one shared popup, same layout as the miner template one ( entry select, JSON box, Test / Apply / Reset / Delete ), for `flightsheet_derivation.algo_to_coin` ( `{"algo": "COIN"}` ) and `flightsheet_derivation.pool_coin_hints` ( `[["word", "COIN"]]`, the first matching hint wins ). Apply changes the text below, press Apply there to save on the server
* **Miner version update:** asks GitHub for the latest release of each known miner ( built-in miners, and templates whose `install_url` is a GitHub release link ) and sets `version` in the text below. Not saved until Apply. GitHub allows 60 requests an hour per IP without a token, a failed miner is listed and left unchanged
* **Copy api cmd:** copies a shell command to the clipboard that writes the api host / port of every known miner template ( the text below, saved or not ) into `/etc/rigcontrol/rigcontrol-agent.conf` as `<MINER>_API_HOST` / `<MINER>_API_PORT` ( xmrig as `XMRIG_CPU_` / `XMRIG_GPU_`, the srbminer family as `SRBMINER_` / `SRBMINER_CPU_`, wildrig-multi / wildrig as `WILDRIG_`, wildrig-ng as `WILDRIG_NG_` ). Run it on a worker that mines in a container ( for example an OctaSpace idle job ): the miner is not started by a flightsheet there, so the agent has no api port for it. An existing line for the same key is updated in place, a missing one is added at the end, nothing else in the conf is touched, the agent reads the conf live. The agent uses these lines first only for a miner that runs in a docker container, a miner started by a flightsheet keeps its flightsheet port ( the conf is only its fallback ). The miner in the container must have its api on that port and reachable from the host ( host network or a published port )
* **Reload and Apply:** loads templates.json from the server again, discarding unsaved edits, and uses it in this dashboard right away ( the update buttons and the templates )
* **Apply** ( bottom ): checks the JSON ( and every `known_miners` entry, a failing entry asks "Save anyway?" ), then saves it on the server

## Version = the fallback

A worker picks the miner version in this order: the flightsheet Miner version box, the latest GitHub release ( `MINER_LATEST_VERSIONS`, on by default ), then the template `version`. So the template version is only used when the latest lookup is off, or GitHub can not be reached for a miner that is not installed yet. See [Miner latest version](Miner-scripts/README.md#miner-latest-version).

The version is written into the flightsheet when it is saved ( `version_fallback` ), so **open and Save a flightsheet again** after the templates change, then apply it.

The same update can be run on the server with [`Miner-scripts/update_template_versions.py`](Miner-scripts/README.md#template-versions) ( dry run unless `--write` ).

## Updating the server

A plain server `--update` keeps your `templates.json`. `--update --all` adds the new fields and miners from the repo and keeps the values you already have. To get the repo default of one miner use Add/Edit miner template > Reset.
