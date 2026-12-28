[Main README](README.md)

# Templates, miners and mappings

These tabs edit JSON files in `static/config/` on the dashboard server, each with its own text box ( under **Raw Content** ): **Settings > Miners > Templates** ( `miners.json` ), **Settings > Miners > Mappings** ( `mappings.json` ), **Settings > Server > Templates** ( `templates.json` ), and the coins of **Profitability > Coin Profit Panels** ( `coins.json` ). **Settings > Miners > Versions** is the miner version check ( see below ). Saved changes apply to every dashboard on its next page load ( or right away in the dashboard that pressed Apply ). `miners.json` and `mappings.json` used to be inside `templates.json` ( `known_miners`, `flightsheet_derivation` ), the server moves them out on its first start ( `templates.json.bak-miners` / `.bak-mappings` are the backups ).

## What it holds

* **example scripts ( Settings > Server > Templates ):** the scripts the Flightsheets / Overclock / Watchdog tabs generate ( pool / coin auto-fill lookup tables, tee targets, systemctl service names, placeholders )
* **Settings > Miners > Templates ( `miners.json` ):** the master list of miners. For each miner: the pool command line, the miner api, the install link, log scraping and a fallback version. The flightsheet builder reads it and writes the values into the flightsheet, so the workers need no api conf or miner conf of their own.
* **Settings > Miners > Mappings ( `mappings.json` ):** the lookup tables the flightsheet builder uses to fill in the coin: `algo_to_coin`, `pool_coin_hints`, `ambiguous_algo_defaults`, `pool_slug_overrides`.
* **Profitability > Coin Profit Panels ( `coins.json` ):** the coin definitions of the earnings panels.
* **Profitability ( `profitability.json` ):** its sub tabs, see below.

## Miner fields ( Settings > Miners > Templates )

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
| `project_home` | optional. The miner's project page ( GitHub or GitLab ), for reference |
| `oc_template` | optional. The miner's own overclock flags with their values, inserted as they are by the **oc_template** token of the flightsheet editor's click-to-fill list, for example WildRig: `--gpu-reset-oc --gpu-delay-oc 0 --gpu-core-clock 0 --gpu-core-offset 0 --gpu-memory-clock 0 --gpu-memory-offset 0 --gpu-powerlimit 0` ( 0 = the starting value to edit ) |
| `oc_note` | optional. A short note shown under the template in the **oc_template** token's tooltip, for example Rigel: `'X' to reset` |
| `oc_optional` | optional. Extra optional flags of the miner, inserted by the **oc_optional** token of the click-to-fill list, for example BzMiner: `--cpu_threads %CPU_THREADS% --nc 0 --nvidia 1 --amd 0` |
| `oc_optional_note` | optional. Default / range notes for the `oc_optional` flags, one line each, shown in the **oc_optional** token tooltip |
| `bin` | the miner executable name |
| `install_url` | download link of a miner that is not built in, `%VERSION%` is replaced by the version. A miner with an install link is loaded in the flightsheet as a custom miner, so the link can be changed and saved as a new flightsheet |
| `install_sha256_url` | link to the checksum file the miner publishes for its download ( text with the sha256, e.g. `sha256sum` output ), `%INSTALL_URL%` = the install link, `%VERSION%` is replaced. The worker checks the download against it ( not for an overridden link ) |
| `install_url_windows` | Windows download of the miner ( `.zip`, `.tar.gz` or `.exe`, `%VERSION%` is replaced ) for the Windows agent's built in miner control, it downloads into its `\miners` folder |
| `install_sha256_url_windows` | checksum link for the Windows download, `%INSTALL_URL%` = the Windows install link. GitHub release links ( `github.com/<owner>/<repo>/releases/download/...` ) are verified against the sha256 digest GitHub lists for the asset first, with no template field needed; this link is the backup when that lookup fails |
| `bin_windows` | the exe name of the Windows download when it differs from the miner name |
| `version` | the fallback version, see below |
| `log_path`, `log_style` | for miners with no api: the log the agent scrapes ( `%SLOT%` = gpu / cpu / aux ) and its style, `generic` or `blocks` |

## Buttons

Settings > Miners > Templates:

* **Miner template finder:** the box left of Add/Edit miner template lists the known miners ( type to search ); picking one opens the popup on that miner, `-new-` at the top opens it on a new entry. The button itself always opens the popup on a new entry.
* **Add/Edit miner template:** opens a popup with a Template select ( loads the current template, or an example for a new one ) and a JSON box.
  * **Test:** checks the JSON and the fields ( required fields, `%POOL%` in `pool_template`, port numbers, `%VERSION%` has a version, unknown fields )
  * **Apply:** adds or replaces the template in the miners.json text below and keeps the popup open. Nothing is saved on the server yet
  * **Reset:** loads the repo default of the picked template from GitHub, discarding the edits in the box ( for a new template: the example )
  * **Delete:** removes the picked template from the text below
  * **Close:** closes the popup
* **Miner version update:** asks GitHub for the latest release of each known miner ( built-in miners, and templates whose `install_url` is a GitHub release link ) and sets `version` in the text below. Not saved until Apply. GitHub allows 60 requests an hour per IP without a token, a failed miner is listed and left unchanged
* **Copy api cmd:** copies a shell command to the clipboard that writes the api host / port of every known miner template ( the text below, saved or not ) into `/etc/rigcontrol/rigcontrol-agent.conf` as `<MINER>_API_HOST` / `<MINER>_API_PORT` ( xmrig as `XMRIG_CPU_` / `XMRIG_GPU_`, the srbminer family as `SRBMINER_` / `SRBMINER_CPU_`, wildrig-multi / wildrig as `WILDRIG_`, wildrig-ng as `WILDRIG_NG_` ). Run it on a worker that mines in a container ( for example an OctaSpace idle job ): the miner is not started by a flightsheet there, so the agent has no api port for it. An existing line for the same key is updated in place, a missing one is added at the end, nothing else in the conf is touched, the agent reads the conf live. The agent uses these lines first only for a miner that runs in a docker container, a miner started by a flightsheet keeps its flightsheet port ( the conf is only its fallback ). The miner in the container must have its api on that port and reachable from the host ( host network or a published port )
* **Load from server / Apply** ( bottom right of each tab ): Load from server puts the saved file from the server back into the box, discarding unsaved edits ( an undo ), it does not change the dashboard. Apply checks the JSON ( on the miners tab every miner entry too, a failing entry asks "Save anyway?" ), saves it on the server and uses it in this dashboard right away

Settings > Miners > Mappings:

* **Entry finders:** a search box left of each Add/Edit button lists the algo coin entries / pool coin hints; picking one opens the popup on it, `-new-` opens it on a new entry.
* **Add/Edit algo coin / Add/Edit pool coin hint:** one shared popup, same layout as the miner template one ( entry select, JSON box, Test / Apply / Reset / Delete ), for `algo_to_coin` ( `{"algo": "COIN"}` ) and `pool_coin_hints` ( `[["word", "COIN"]]`, the first matching hint wins ). Apply changes the text below, press Apply there to save on the server

Settings > Server > Templates: the example scripts text, with **Load from server** and **Apply**.

Settings > Miners > Versions: the nightly miner version check ( Check time, Save, Check now ). The GitHub token for it is under Settings > Server > GitHub Token.

## Version = the fallback

A worker picks the miner version in this order: the flightsheet Miner version box, the latest GitHub release ( `MINER_LATEST_VERSIONS`, on by default ), then the template `version`. So the template version is only used when the latest lookup is off, or GitHub can not be reached for a miner that is not installed yet. See [Miner latest version](Miner-scripts/README.md#miner-latest-version).

The version is written into the flightsheet when it is saved ( `version_fallback` ), so **open and Save a flightsheet again** after the templates change, then apply it.

The same update can be run on the server with [`Miner-scripts/update_template_versions.py`](Miner-scripts/README.md#template-versions) ( dry run unless `--write` ).

## Profitability sub tabs ( profitability.json )

`static/config/profitability.json` lists the sub tabs of the **Profitability** tab ( after Watchdog ). It is a file only, there is no Settings tab for it: edit it on the server, the dashboard reads it each time the Profitability tab is opened ( Ctrl+F5 not needed ). The file lists **`sources`**: one entry per service ( hashrate.no ), with the settings all its tabs share and a `tabs` list with one entry per api endpoint ( GPU Estimates, Coins ). A source has `id`, `label` ( the top tab, with the logo ) and any of the fields below that are the same for all its tabs ( `logo_url`, `site_url`, `docs_url`, `key_param`, `key_label`, `key_placeholder`, `min_interval_s`, `call_limit`, `call_limit_period`, `note` ), each tab then only needs what differs ( `id`, `label`, `title`, `note`, `api_url`, `params`, `filter_label`, `name_fields` ). A field set in a tab wins over the source. All tabs of a source use the API key and the call count of its **first** tab ( no `shares` needed ), and the source's tabs become the second row of sub tabs under its top tab. The older flat list `sub_tabs` ( one entry per tab, `group` and `shares` fields ) still works, it is read as well.

Fields of an entry ( a tab, or a flat `sub_tabs` entry ):

| field | what it does |
| --- | --- |
| `id`, `label`, `title` | the key ( 1 - 24 lower case letters, digits, `-`, `_`, unique ), the sub tab name, the heading above the answer |
| `note`, `docs_url` | the text shown on top of the sub tab and an optional https link ( docs ) |
| `group` | optional text: entries with the same `group` share one top tab ( named by the group, with the logo of the first entry that has a `logo_url` ), and each entry becomes a sub tab under it, shown whenever a group has more than one entry; an entry without `group` is its own top tab |
| `shares` | optional id of another sub tab: this one uses its API key and its call count ( no key box of its own ), it must be a sub tab that has its own key |
| `site_url` | optional https link shown at the top of the sub tab, opens in a new browser tab |
| `logo_url` | optional public https image shown in the sub tab button ( loaded by the browser from that address, nothing is stored here; hidden if it does not load ) |
| `api_url` | the address the server asks ( public https only ), the answer must be JSON |
| `key_param` | the query parameter the API key goes in, default `apiKey`. The key is saved on the server and never sent to the browser |
| `key_label`, `key_placeholder` | the key box label and hint |
| `params` | extra query parameters, `%KWH%` = the electricity price of Settings > Coins ( left out when it is not set ) |
| `filter_label`, `name_fields` | the dropdown label and which fields of an item hold its name, the dropdown lists the names found in the answer |
| `min_interval_s` | least seconds between two refreshes ( 5 - 3600, default 10 ) |
| `call_limit`, `call_limit_period` | the calls the service allows ( 0 = no limit ) and how often the count starts again: `day`, `month` or `none`. The server counts every Refresh, the info line shows it and Refresh asks at the limit |

The api is only called when Refresh is pressed. The last answer is kept on the server.

## Updating the server

A plain server `--update` keeps your `templates.json`, `miners.json`, `mappings.json`, `coins.json` and `profitability.json`. `--update --all` adds the new fields, miners, sub tabs and entries from the repo and keeps the values you already have. The first update that has these files needs `--update --all` once ( it adds their lines to `docker-compose.yml` ), a plain `--update` stops with a message until then. To get the repo default of one miner use Add/Edit miner template > Reset. To replace whole files with the repo version, tick them under **replace json(s) with latest** in the Update Server dialog ( `--update --jsons miners.json,mappings.json` ), the old file is kept in `json-backups/`.
