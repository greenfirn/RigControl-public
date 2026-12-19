Change log with the reasoning behind each change. Code comments stay minimal (just what's needed to follow the logic in place) - the "why" lives here instead, so it doesn't rot inline and doesn't bloat the scripts.

## Scan site: "keep as it is" shows what it keeps

- **What:** The first entry of each pick list ( hashrate, block time, reward, price ) said only "- keep as it is -". It now shows what is kept: the current field of that line in the coin JSON ( `path ( address )`, or `value 60`, with the multiplier when there is one, or `not set` ) plus ", nothing matched" when the scan found nothing for that line. It updates when you pick something.
- **Verified:** `node --check`, jsdom run with the shipped coins.json ( labels show the current path / value, update after a pick ). Not looked at in a browser.

## Scan site: block height hint

- **What:** New **block height** box among the hint boxes. An address that shows a number within 2 % ( at least 50 blocks ) of it is taken as the chain info address: all its numbers are marked "chain info address" and listed first ( after the numbers close to your other hints ), and a note names the field. The height itself is not used as a source value. If nothing matches the hint is ignored and a note says so. Both servers.
- **Verified:** `py_compile` both servers; scanner run against a fake API ( height 123456, hint 123500: the address is marked and a note names the field ); `node --check`. Not run against a real explorer or in a browser.

## Scan site: difficulty hint

- **What:** New **difficulty** box among the hint boxes ( `123456789`, `1.2e9`, `12.3 G` ). The scan looks for numbers within 30 % of it. With a block time hint too, such a number is listed in the hashrate list as "difficulty / block time" and picking it writes a `multiplier` of 1 / block time ( right for CryptoNote / RandomX style coins, a Bitcoin style difficulty needs another factor, a note says so ). Without a block time a note says one is needed. A hashrate found directly in H/s still comes first and drops the derived entries. Both servers.
- **Verified:** `py_compile` both servers; scanner run against a fake API ( difficulty 3e6, block time 60: listed as a hashrate with multiplier 1/60 ); `node --check`. Not run against a real explorer or in a browser.

## Scan site: a unit choice alone works as a hashrate hint

- **What:** Choosing a unit in the hashrate unit list ( KH/s, MH/s, GH/s, TH/s, PH/s ) without typing a hashrate number now tells the scan the site shows the network hashrate in that unit: the numbers whose name says hashrate are listed with that multiplier, and picking one writes `multiplier` into the source. With a number typed the unit still belongs to the number as before. Both servers.
- **Verified:** `py_compile` both servers; scanner run against a fake API with only `hashrate_unit: M` ( `network_hashrate` listed with scale 1000000 ); jsdom run of the popup ( the unit is sent with the hints ). Not run against a real explorer or in a browser.

## Scan site: hashrate hint with units, other units found on the site

- **What:** The network hashrate hint takes a unit: type `1.5 GH/s` ( H/s, KH/s, MH/s, GH/s, TH/s, PH/s, also `ghs` ), or a plain number plus the new unit list beside the box. The scan also finds the hashrate when the site shows it in another unit ( KH/s ... TH/s ); picking that sets a new `multiplier` on the source ( `{url, path, multiplier: 1000000}` ), the server multiplies the number by it, Test / Save accept it ( both servers ). If a number in H/s is found, the numbers in other units are dropped from the hashrate list ( H/s found first wins ).
- **Verified:** `py_compile` both servers; scanner run against a fake API ( MH/s number found with multiplier 1000000, dropped when an H/s number is also there ), `_coin_source_value` with a multiplier gives 1480000000, jsdom run ( unit list appended to the hint, picking sets the multiplier ). Not run against a real explorer or in a browser. I took "miner hash rate hint" to mean the network hashrate hint.

## Scan site: current hashrate / block time / reward / price as hints

- **What:** A row of four boxes in the Add/Edit coin popup ( network hashrate like `1.5 GH/s`, block time in s, block reward, price in USD ). The scan lists the numbers it finds that are close to what you typed first, in the list of the matching line, even when the field name says nothing: hashrate within 30 %, block time within 10 %, reward within 5 %, price within 20 % ( hashrate moves fast, so only a close match is wanted ). Each such entry shows how far off it is. A reward the site gives in a smaller unit ( 1e-6, 1e-8, 1e-9, 1e-12 of the coin ) also matches and picking it sets `reward_divisor` for you. Page text numbers are matched the same way. Both servers.
- **Verified:** `py_compile` both servers; scanner run against a local fake API ( hashrate 1.48e9 near 1.5 GH/s, price 0.068 near 0.07, block time 62 near 60, reward 3e8 found as 3 with divisor 1e8 ); jsdom run ( hints sent, label shows the % off, picking the reward sets `reward_divisor` 100000000 ). Not run against a real explorer or in a browser. Only a hashrate in H/s is matched, a site giving it in KH/s or MH/s is not ( the sources have no unit setting ).

## Add/Edit coin popup: picking an existing coin fills the scan boxes

- **What:** Picking a coin that already exists in the Coin list now fills the coin name and ticker boxes from it, and the Explorer box from the address of its first source ( only when that box is empty ), so a scan of a known coin uses its name / ticker as keywords without retyping. Picking New clears the name and ticker boxes.
- **Verified:** `node --check`, jsdom run with the shipped coins.json ( ZMR gives Zecnero / ZMR / https://explorer.zecnero.org, New clears them ). Not looked at in a browser.

## Add/Edit coin popup: bottom right corner sizer

- **What:** The Add/Edit coin popup in Settings, Coins has the same bottom right corner sizer as the Manage Pools popup ( drag to change width and height, the JSON box grows with it ). Minimum size 520 x 380 px, the body scrolls when it gets small. The Mappings popups ( Add/Edit algo coin, Miner ) are unchanged.
- **Verified:** HTML / CSS only, uses the existing resize code ( `initDialogResizeHandles` finds the handle by its class ). Not looked at in a browser.

## Scan site: keywords ignored when they find nothing useful

- **What:** The coin name / ticker keywords only reorder the scan results now when something actually matches them. The keyword probe addresses no longer use up the 30 request limit of the normal scan. When nothing matches, the results are the same as a scan without keywords and a note says the keywords were ignored. Both servers.
- **Verified:** `py_compile` both servers; scanner run against a local fake site ( matching keywords list the keyword hits first, non-matching keywords give the normal result plus the note ). Not run against a real explorer.

## Scan site: coin name and ticker used as keywords

- **What:** When a coin name and / or ticker is typed in the Add/Edit coin popup, the scan also uses them as keywords: it tries coin-specific API paths ( `/api/coins/<ticker>`, `/api/v1/<ticker>/stats`, `/api/<ticker>`, ... and `<the address>/<ticker>` ), looks at the addresses that contain a keyword first ( the 30 request limit hits the others last ), and lists numbers written next to the keyword in the page text ( for example "ZMR price $0.07" ) in the "Other numbers found" group as fixed values. Both servers.
- **Verified:** `py_compile` both servers; scanner run against a local fake site ( without keywords nothing found, with ticker `zmr` the `/api/coins/zmr` endpoint and the page number next to ZMR are listed ). Not run against a real explorer.

## Scan site: live JSON, coin name and ticker boxes

- **What:** In the Add/Edit coin popup, picking an option in a scan list now updates the coin JSON below at once ( the Use picked button is gone ). Right of the Coin list are two boxes, **coin name** and **ticker**, to fill in before scanning: for a new coin the name goes into `name` and the ticker becomes the symbol in the JSON as you type; the scan sends both, lists the numbers whose path or address mention them first, and in ticker lists picks the coin's own row with a `[key=text]` path ( for example `tickers[ticker_id=ZMR_USDT].last_price` ) instead of a position number. When an existing coin is picked the boxes are only search hints and do not change its JSON. Both servers.
- **Verified:** `py_compile` both servers, `node --check`, jsdom run ( typing name / ticker renames the new coin, scan sends both, picking price / hashrate fills the sources live ), scanner run against a fake ticker list ( ZMR row found by `[ticker_id=...]` ). Not run against a real explorer or in a browser. Picking "keep as it is" again does not undo an earlier pick.

## Scan site: every number can be picked for every line

- **What:** The four pick lists after a scan ( hashrate, block time, reward, price ) showed only the numbers whose names matched, so a line with no match had just "- keep as it is -" and no choice. Now each list shows the matching numbers first, then an "Other numbers found" group with every other numeric field the scan saw ( up to 200 ), so any field can be picked for any line. A line with no match says "nothing matched". The scan result has a new `others` list ( both servers ).
- **Verified:** `py_compile` both servers, `node --check`, jsdom run ( an "other" number picked for reward lands in `sources.reward` ). Not run against a real explorer / in a browser.

## Scan site: also accepts an API root address

- **What:** The Explorer box of the Add/Edit coin popup now also takes an API address ( the root like `https://api.example.org/api/v1`, or one endpoint ). If the address answers with JSON it is analysed itself, address-like strings inside it ( an endpoint index ) are followed, and common sub paths under it ( `/difficulty`, `/supply`, `/stats`, `/info`, `/network`, `/getinfo`, ... ) plus the usual explorer paths on the host are tried. An address that answers an HTTP error ( often 404 on an API root ) is no longer a failure, the sub paths are still tried and a note says so. Same 30 request limit and public-address-only checks as before.
- **Verified:** `py_compile` both servers; scanner run against a local fake API ( root with an endpoint index followed to `/chain`, a 404 root with `/difficulty` found under it ). Not run against a real API or on the real server, needs `--update --all`.

## Add/Edit coin popup: Scan site

- **What:** The Add/Edit coin popup has an Explorer address box and a **Scan site** button. The dashboard server ( new `POST /api/coin-profit/scan`, both servers ) reads that page, looks for JSON API addresses in the page and up to 6 of its own script files, also tries the usual explorer paths ( `/api/v1/difficulty`, `/api/stats`, `/api/getinfo`, ... ), at most 30 requests, and lists the numbers whose names look like network hashrate, block time, reward or price. It also reads labelled numbers from the page text ( for example "Network Hashrate 1.5 GH/s" ), those are fixed values, not live. You pick one per line from drop-downs, **Use picked** writes them as the coin's sources ( `{url, path}` or `{value}` ), then Test and Apply as before. The server only fetches public http / https addresses: every redirect and every resolved address is checked, localhost and private ranges are refused. If nothing is found it says so ( pages that fill their numbers in with JavaScript from an address not written in their files can not be scanned, the browser Network tab shows that address ).
- **Verified:** `py_compile` both servers, the scanner run against a local fake explorer ( redirect followed, script file read, API path found, page text numbers read, hashrate / block time / reward / price listed ), jsdom run of the popup ( scan result lists, Use picked fills sources, Test passes ). NOT run against a real explorer, in a real browser or on the real server. A reward in the smallest unit still needs `reward_divisor` set by hand.

## Settings, Coins: Add/Edit coin popup

- **What:** New **Add/Edit coin** button next to Save / Refresh now in Settings, Coins. It opens a popup in the same dark flat grey frame as the other popups, with a Coin picker ( New = example, or a current coin ), a JSON box, and Test, Apply, Delete, Close. Test checks the same rules the server enforces on Save ( symbol, algos, worker_types, the three sources, price_usd, numbers ). Apply puts the coin into the coin JSON box ( same symbol is replaced ), Delete removes the picked coin from it. Nothing is stored until you press Save in the tab. Apply and Close use the popup theme colours ( same as the Add/Edit algo coin popup ). The button is disabled in view-only mode like Save.
- **Verified:** `node --check`, a jsdom run of the popup functions ( open fills the picker, Test on the example, Apply adds a coin, Delete removes one, bad algos and bad JSON give a message ). Not looked at in a real browser, the URL check is lighter than the server's ( the server still rejects private addresses on Save ).

## Add/Edit algo coin popup: Apply and Close use the popup theme colours

- **What:** In Settings, Templates, Mappings, the Add/Edit algo coin popup had plain default buttons. Its Apply and Close now use the same theme colours as Quick Actions and Update Agent ( `--button-apply-qa-*`, `--button-close-qa-*` ), so they follow the Colors tab. Test, Reset and Delete are unchanged. The dark flat frame, thin grey line and 3px ring of the dialog were already shared with the other popups. The Miner popup next to it is unchanged.
- **Verified:** CSS only, the selectors and variable names were checked against the existing rules. Not looked at in a browser.

## Worker panel title row stays below the info panels

- **What:** with Tab Layout "Above info panels" the worker detail title row ( back arrow, worker name ) was placed right after the tab rows, so it moved up between the tabs and the info panels. It is back at the end of the top block, below the info panels, in both layouts ( it only follows the tab rows when they are at the end of that block, as before ).
- **Verified:** `node --check`; jsdom: in "Above info panels" the detail bar is the last child of the top block ( after `#header-bar` ), in "Below info panels" it follows the tab rows, in the side layout it is last. Not seen in a browser.

## Miner version check log line says what is installed

- **What:** for a flightsheet with a fixed GitHub install link the line read "install link 1.0.13, latest on GitHub 1.0.14: installing the latest" even when 1.0.14 was already installed ( it compared the link with GitHub, not with the installed version; the download itself was skipped because the folder was there ). The line now includes the installed version: "install link 1.0.13, installed 1.0.14, latest on GitHub 1.0.14: up to date", or "installing the latest" only when the installed version differs. Log text only, nothing is installed differently.
- **Verified:** `py_compile` only. Hashed file: rerun `tools\make-sha256sums.bat`, push, `update.bat`.

## get-update.bat: timeout 10 at the end

- **What:** `get-update.bat` ends with `timeout /t 10` ( also before each error exit ) so the window stays 10 seconds and then closes; no "Press any key". Run by the dashboard ( no keyboard ) `timeout` returns at once.
- **Verified:** read only, not run. Hashed file: rerun `tools\make-sha256sums.bat`.

## update.bat: timeout 30 instead of "Press any key"

- **What:** every `pause` at the end of `update.bat` ( the finish and all the error exits ) is now `timeout /t 30`: the window stays 30 seconds ( any key closes it ) and closes by itself. `--nopause` still skips it. When a command window has no keyboard ( run from the dashboard ) `timeout` prints "Input redirection is not supported" and returns at once.
- **Verified:** read only, not run. Hashed file: rerun `tools\make-sha256sums.bat`.

## update.bat: ends agent + service host at 3 s ( NSSM stays in STOP_PENDING )

- **What:** the new output of `update.bat` showed `net stop` accepted and the service in `STOP_PENDING` for the whole wait, also after the agent processes were ended at 5 s: NSSM does not finish the stop quickly, so the agent can not make it faster. At 3 s `update.bat` now ends the agent's python processes and right after that the service host ( the PID from `sc queryex`, `taskkill /f /pid`, no `/t` ), so Windows marks the service stopped within a second or two. The fallback `taskkill /t` now comes after 12 s ( was 20 s ). Since the agent is already gone when the host is ended, nothing is left under it and the miners should keep running ( earlier kills of the host with the agent gone left them running ).
- **Verified:** batch read, not run ( no Windows here ). Why NSSM stays in STOP_PENDING is not known ( a guess: it works through the processes it started ). Expect about 5 s for the stop. Check after the next update that the miners are still running ( the agent log should say "still running ... keeping it" at its start ). Hashed file: rerun `tools\make-sha256sums.bat`, push, `get-update.bat`, `update.bat`.

## get-update.bat: no "Press any key"

- **What:** the `pause` lines are removed from `get-update.bat` ( success and error ), so it also finishes when the dashboard runs it as a command. Errors are still printed and the exit code is 1; from a double-click the window now closes right after, so run it from a command prompt if you want to read an error.
- **Verified:** read only, not run. Hashed file: rerun `tools\make-sha256sums.bat`.

## update.bat: shows what net stop says and the service state

- **What:** a real run showed the service still not stopped 15 s after the agent processes were ended, so the stop is stuck in NSSM / the service, not in the agent. `net stop` output was hidden. Now its output goes to `netstop.log` in the agent folder, and `update.bat` prints it together with the service STATE line 3 s into the wait and again before it ends the service process ( the log stays in the agent folder after the run and is overwritten by the next one ).
- **Verified:** batch read through, not run ( no Windows here ). The `^>` / `2^>^&1` escapes in the `start` line are the usual cmd way, untested here. Hashed file: rerun `tools\make-sha256sums.bat`, push, `get-update.bat`, `update.bat`.

## update.bat: ends the agent process after 5 s instead of waiting 20 s

- **What:** agent logs of a real update show that during `net stop` neither NSSM's Ctrl+C nor the `stop.request` file reached the agent for the whole 20 s wait ( it got "Shutdown requested by user" only when `update.bat` killed the service process at the end ), so the wait only delayed the kill. Now, 5 s into the wait, `update.bat` ends the agent's own python processes ( the `.venv` launcher and the interpreter running `rigcontrol_agent_win.py`, not nssm ); NSSM is already stopping, sees its app exit and finishes the stop. The 20 s `taskkill` of the service process stays as the fallback. The miners are separate processes and are not touched.
- **Verified:** batch read, not run ( no Windows here ). Expect the stop to take about 6-8 s. Why the Ctrl+C and the stop file do not reach the agent during a service stop is not known. Hashed file: rerun `tools\make-sha256sums.bat`, push, `get-update.bat`, then `update.bat`.

## Windows agent: exits at once on Ctrl+C ( the service stop took 20 s )

- **What:** on a service stop NSSM's Ctrl+C reaches the agent ( the agent log of the stopped runs ends with "Shutdown requested by user" and "MQTT disconnected gracefully" ), but the process then stayed alive until NSSM's timeout and the 20 s kill of `update.bat`; in that state the `stop.request` watcher did not react either ( a separate test of the watcher, with the agent running normally, worked: file removed, "Stop requested" logged ). Most likely Python was held in its normal shutdown ( a non-daemon thread or cleanup ). The Ctrl+C handler now logs "The agent exits now, the miners keep running" and ends the process with `os._exit(0)` right after the MQTT disconnect; the same for the `__main__` handler. The miners are separate processes and are not touched. The stop.request path stays.
- **Verified:** `py_compile`. Not run on a rig: that the cause is the Python shutdown hang is a deduction from the logs, not confirmed. Check on the next update: the log should end with "The agent exits now" and `update.bat` should not print "still not stopped after 20 seconds". Hashed file: rerun `tools\make-sha256sums.bat`, push, then get-update.bat / update.bat. The running agent is still the old one for the first update after this, so the 20 s wait will most likely show once more.

## update.bat: says whether the agent took stop.request

- **What:** 3 seconds into the service stop wait, `update.bat` prints either "The agent took the stop request." ( the file is gone, the agent's watcher read and removed it ) or "The agent has not picked up stop.request yet ..." ( the file is still there ). Needed to find out why the stop still takes 20 s on a rig: the agent log showed no "Stop requested" line, only the Ctrl+C path ( "Shutdown requested by user" ).
- **Verified:** batch read through, not run ( no Windows here ). Hashed file: rerun `tools\make-sha256sums.bat`, push, then `get-update.bat` and run `update.bat` on the rig.

## Update Agent popup: third option "Windows" ( windows.agent.update )

- **What:** the Update Agent popup has a third button, Windows, next to Yes ( full agent ) and No ( Pi limited agent ), with a line of help text. It sends the plain command `windows.agent.update` ( `updates.agent_update_windows` in `templates.json`, also built into the dashboard as a default, so an older `templates.json` still works ). The Windows agent answers that command by starting its own `update.bat` as the one-off scheduled task; the earlier trick of recognising the Ubuntu `install.sh --update` line is removed. An Ubuntu worker that gets the command by mistake just answers "command not found".
- **Verified:** `node --check`, `py_compile`; jsdom: the three buttons send the full line, the Pi line and `windows.agent.update`, and the action output label is "Updating the Windows agent on {n}". The Windows agent side ( the command reaching `start_agent_update` ) was not run on a real rig. Rigs need this agent version once ( update by hand ); the dashboard needs push + `--update` + Ctrl+F5. Hashed files: rerun `tools\make-sha256sums.bat`.

## update.bat: find nssm.exe like install-service.bat

- **What:** `update.bat` set the shorter NSSM stop wait ( `AppStopMethodConsole 4000` ) only when `nssm.exe` sat in the agent folder; with nssm in `C:\nssm` or on the PATH the old 15 s wait stayed, which fits a stop that still takes about 20 s. It now looks in the agent folder, the PATH and `C:\nssm` ( same order as `install-service.bat` ).
- **Verified:** batch read only, not run. This is not a confirmed cause of the slow stop: if the running agent has the `stop.request` watcher the stop should take 1-3 s whatever NSSM waits for. `logs\agent.log` should show "Stop requested ( stop.request )" at the time of the update; if that line is missing the running agent did not see the file.

## Toolbar agent update on Windows: runs as a one-off scheduled task

- **What:** changes the entry below. The agent no longer starts `update.bat` with `start`; it registers a scheduled task `RigControlAgentUpdate` ( PowerShell `Register-ScheduledTask`: action `cmd /c ""<agent>\update.bat" --nopause > update.log 2>&1"`, user SYSTEM, highest run level, no trigger, 1 h limit ) and starts it at once, so `update.bat` is not a child of the agent and survives the service stop. The task is removed at the next agent start ( `update_task_cleanup` ). If the task can not be made ( PowerShell error ) it falls back to the `start` method and says so in the answer and the agent log.
- **Verified:** `py_compile`; the PowerShell text was not run ( no Windows / PowerShell here ), so the exact quoting of the task action is untested. Test on one rig first ( `update.log`, agent log, Task Scheduler ). Hashed file: rerun `tools\make-sha256sums.bat`.

## Windows agent: toolbar "Update agent" runs its own update.bat

- **What:** the toolbar's agent update sends the Ubuntu line ( curl, sha256, `sudo bash install.sh --update -y` ) which a Windows worker can not run. The agent now recognises it ( `rigcontrol_agent/install.sh` + `--update` ) and starts its own `update.bat` with `cmd /c start "" ... update.bat --nopause` in a new process of its own, output into `update.log` in the agent folder, and answers "agent update started". `update.bat` then downloads / verifies as usual, stops the service / agent, copies the files and starts the service again. New `update.bat --nopause` option: every `pause` in the script is skipped ( the update runs hidden from the service, a pause would hang it ). The Ctrl+click compare command is not handled ( still not available on Windows ).
- **Verified:** `py_compile`; batch read through, the 19 `pause` lines now read `if not defined NOPAUSE pause`. NOT run on Windows: whether the new process survives the service stop ( NSSM ends the agent's child processes; the `start` process should not count as the agent's child once cmd has exited, not confirmed ), whether the hidden update works from a service, and the whole restart sequence are untested. Test on one rig first and look at `update.log` and the agent log. The rig needs this version of the agent and `update.bat` before the toolbar button works ( update it by hand once ). Hashed files: rerun `tools\make-sha256sums.bat`.

## Action output box 30 px longer than its content

- **What:** the box is 30 px wider than its longest line ( every single-line row ends in a 30 px inline spacer, `.action-output-row.single-line::after` ), so the box background extends 30 px past the text. When there is not enough room the spacer is cut first ( before the text and its ellipsis ). Replaces the separate 30 px gap between the box and the x buttons ( removed again ). Multi-line command replies ( pre-wrap rows ) get no spacer.
- **Verified:** CSS only, not seen in a browser ( an inline-block spacer before text-overflow ellipsis was not checked in any browser ).

## Action output left aligned, 30 px from the left edge

- **What:** the action output ( with its clear x and the yellow x ) is left aligned instead of centred, with a 30 px gap before it. The gap is a flex spacer ( `.action-status::before`, basis 30 px ) that shrinks to 0 first when the line needs the room; if the line is still too long it is cut with an ellipsis at the page width minus 52 px, so the clear x stays on screen. The 30 px is measured from the left edge of the page content area ( the body keeps its own side padding ), not from the browser window edge.
- **Verified:** CSS only, not seen in a browser ( the 52 px reserve for the buttons is an estimate ).

## Action output width: visible line when collapsed, longest line when expanded

- **What:** refines the entry below. Collapsed, only the first ( visible ) row counts for the width: the other rows are `display: none` while collapsed ( the box only has room for one line anyway ), so a long older row no longer widens it. Expanded, every row counts, the box is as wide as its longest line ( at most the page width ). `app.css` only.
- **Verified:** CSS only, not seen in a browser ( the width change on expand / collapse and its transition were not checked ).

## Action output sizes to its longest line

- **What:** the action output box no longer takes the worker list width ( `--worker-list-width` ): it is as wide as its longest line of content ( every row counts, also rows not visible while it is collapsed ), at least 320 px and at most the page width, then lines are cut with an ellipsis as before. The clear x and the yellow dismiss x sit right after it. `app.css` only.
- **Verified:** CSS only, not seen in a browser ( how it looks when collapsed with a long hidden row, and the expanded 200 px state, were not checked ).

## Action output stays visible on every tab

- **What:** on the tabs without the toolbars ( everything except Overview, GPU's, CPU's ) the whole top block `#sticky-top-wrap` was hidden, which hid the action output with it. Now only the info panels ( `#action-stats-bar` ) and the tab rows are hidden there; the action output ( and the view-only banner ) stay. The `--header-bar-height: 0px` override for these tabs is removed, since the header bar keeps its height.
- **Verified:** CSS only, not seen in a browser ( sticky offset of the panels below the header bar was not checked ).

## One-off remove-old-*.bat files no longer in the zip

- **What:** `remove-old-windows-launchers.bat`, `remove-old-miner-control-file.bat` and `remove-old-fan-files.bat` are taken out of the delivered files ( they were one-time cleanups, they delete themselves when run ). If the three launcher files ( `start-logs.bat`, `start-quanpool-miner.bat`, `start-neb-log-output.bat` in `rigcontrol_agent\windows` ) are still in your repo, delete them by hand. Agent scripts such as `remove-service.bat` stay.
- **Verified:** zip listing only.

## Miner update message: yellow dismiss x

- **What:** a yellow "x" now sits after the clear x of the action output, visible only while the pinned "Workers need a miner update ..." ( or "Templates have available updates" ) line is shown. Clicking it hides that line in this browser only ( localStorage `rigcontrol_miner_updates_dismissed` holds the hidden text ). The line comes back when the list of outdated workers / templates changes ( a different text ); it is not tied to a timer. The normal clear x does not touch the setting. `index.html`, `app.js`, `app.css`.
- **Verified:** `node --check`; jsdom: button hidden without a message, shown with it, click hides both, same list stays hidden, changed list shows again, empty list hides the button. Not seen in a browser ( colour / position ).

## kill-service.bat: stops the miners cleanly through the agent, then the service

- **What:** `kill-service.bat` used to force-kill every miner ( `Stop-Process -Force` ). It now first stops the service in the background and writes `miners` into `stop.request`; the agent ( `stop_request_watch` ) then stops every running miner gracefully in parallel ( Ctrl+C, 10 s wait, then kill, and the GPU reset of flightsheets with reset_oc ), logs "Miners stopped: ...", and exits. The slots stay "should run", so `start-service.bat` starts them again. `kill-service.bat` waits up to 45 s for the agent to be gone, then the old force-kill part still runs for anything left ( miners, fan curve, agents in a window ), the fans go back to automatic and the service stays disabled as before. New `shutdown_all()` and `stop_slot(slot, keep_desired=True)` in the miner control; `README-windows-services.txt` line updated. `update.bat` still writes plain `stop.request` ( the miners keep running ).
- **Verified:** `py_compile`; batch read through, not run ( no Windows here ): neither the graceful stop nor the wait loop were run on a rig. An agent from before this version does not know `stop.request`: kill-service.bat then waits the 45 s and force-kills as before, so the clean path works from the next update on. Hashed files: rerun `tools\make-sha256sums.bat`.

## Old Windows launcher files removed

- **What:** `rigcontrol_agent/windows/start-logs.bat`, `start-quanpool-miner.bat` and `start-neb-log-output.bat` ( launchers from the NSSM miner service days ) are deleted from the repo. They are not in `update.bat`'s copy list, so rigs are not touched. Delete them in your repo with `remove-old-windows-launchers.bat` in the repo root ( run it once, it deletes itself ), then run `tools\make-sha256sums.bat` before pushing.
- **Verified:** grep: nothing else in the repo names the three files. The remove bat was not run ( no Windows here ), it follows the format of `remove-old-fan-files.bat`.

## Windows agent: old miner-control_* service code removed

- **What:** the agent runs the miners itself and is the only service, so the old Windows miner services are gone: `rigcontrol_cmd.bat` no longer has `cpu|gpu|aux .start/.stop/.restart` and `mode.set` ( `sc start/stop miner-control_*`, the `stop_*.flag` files in ProgramData, `sc config ... start=` ), the batch keeps its other commands ( reboot, miners, gpustatus, processes, network, disks, raw commands ). In the agent a start / stop / restart for a slot with no flightsheet from this agent now answers "no flightsheet has been applied to this slot yet" ( returncode 1 ) instead of falling through to the old services. `rigcontrol_telemetry.py` no longer runs `sc query CPU_Miner_Service` / `GPU_Miner_Service` ( cpu_service / gpu_service start as "inactive" and become active when the miner control runs the slot ). `README-windows-services.txt` lost its "Creating the CPU / GPU / AUX Services" part ( NSSM per miner ) and the sentence about slots falling back to services. Kept: the `journalctl -u miner-control_*` translation ( the dashboard still sends that unit name ), the `systemctl restart miner-control_*` parsing of flightsheet commands, the old launcher files ( start-logs.bat, start-quanpool-miner.bat, start-neb-log-output.bat ), the rigcontrol-agent service scripts.
- **Verified:** `py_compile` agent + telemetry; grep: no `SERVICE` / `STOP_FLAG` left in `rigcontrol_cmd.bat`, no `Miner_Service` left in telemetry. NOT run on Windows: no batch run, no telemetry run on a rig. Hashed files: rerun `tools\make-sha256sums.bat`; `update.bat` copies the files.

## Windows agent: latest version also for a fixed GitHub install link

- **What:** a worker's log showed the new latest-version lookup never ran: the flightsheet's `install_url_windows` was a fixed link ( the version already written in, no `%VERSION%` ), the miner ran from a folder named after a hash of the link, and no "latest version check" line appeared. The lookup now also handles a fixed GitHub release link when the flightsheet has no version and `MINER_LATEST_VERSIONS` is on: the repo is read from the link, the latest tag is looked up, and when it differs the old version text in the link ( and checksum link ) is replaced with the new one and installed under the new version; same version = nothing changes, failed lookup = the link as it is. A version set in the flightsheet still wins. Links with `%VERSION%` work as before. Only GitHub links ( not GitLab, so not rabid-miner-cpu ).
- **Verified:** `py_compile`; python test of `resolve_miner` with a stubbed lookup ( 1.0.13 link, latest 1.0.14 -> new link + checksum link + version; same version unchanged; lookup failure unchanged; pinned flightsheet version wins ). NOT run on a Windows rig: real lookup / download untested. The replace swaps the old version text everywhere in the link, so a release that renames its file differently will fail to download ( then set the version in the flightsheet or MINER_LATEST_VERSIONS=0 ). Hashed file: rerun `tools\make-sha256sums.bat`.

## Windows agent: clean stop for update.bat ( stop.request )

- **What:** `update.bat` always ended in "still not stopped after 20 seconds, ending its process": under NSSM the Ctrl+C of `net stop` never reaches the agent ( so it waited out the NSSM timeout, then was killed ). The agent now watches for a file `stop.request` in its folder ( thread `stop_request_watch`, checked every second ); `update.bat` starts `net stop` in the background, waits 2 s so NSSM is already stopping ( it must not restart the agent ), then creates the file. The agent logs "Stop requested", disconnects MQTT and exits, the miners keep running ( the next agent run adopts them ). The old 20 s wait / process kill stays as the fallback, and `update.bat` removes a leftover `stop.request`.
- **Verified:** `py_compile`; batch read through. NOT run on Windows. The rig being updated still runs the old agent without the watcher, so THIS update still ends with the 20 s kill; the clean stop only works from the next update on. Why NSSM's Ctrl+C does not reach Python was not confirmed ( likely the new process group NSSM starts it in ). Hashed files: rerun `tools\make-sha256sums.bat`.

## Windows agent: latest miner version on every miner start ( MINER_LATEST_VERSIONS )

- **What:** the Ubuntu workers install the latest GitHub release of a miner every time it starts ( `MINER_LATEST_VERSIONS`, default on ); the Windows agent only used the version in the flightsheet, so a restart never updated the miner ( and without a flightsheet version the `%VERSION%` in the install link stayed unresolved ). Now `resolve_miner` does the same: a version set in the flightsheet wins; otherwise, when the template's `install_url_windows` is a GitHub release link with `%VERSION%`, the latest release tag is looked up ( cached 10 min, `v` stripped when the link has `v%VERSION%` ) and installed if it is not there yet; a failed lookup keeps the newest installed version, else the flightsheet fallback ( `version_fallback` ). New `rigcontrol_agent.conf` keys: `MINER_LATEST_VERSIONS=1` ( 0 turns it off ) and optional `GITHUB_TOKEN`. Restarting the miner from the dashboard ( gpu / cpu restart ) now picks up the latest.
- **Verified:** `py_compile`; python test of `resolve_miner` with a stubbed lookup: latest tag fills both links, a flightsheet version wins, fallback used when the lookup is off or fails. NOT run on a Windows rig: the real GitHub lookup, the download and a miner restart are untested. If a new release renames its Windows file the download fails ( set a version in the flightsheet or `MINER_LATEST_VERSIONS=0` ). This assumes "agent did not auto update version" meant the miner version; if you meant the agent's own version, tell me. Hashed files: rerun `tools\make-sha256sums.bat`; `update.bat` adds the new conf keys.

## update.bat: stop retry every 4 s, kill after 20 s

- **What:** a real run showed `net stop` answering "The service is starting or stopping. Please try again later." ( the service was in a pending state, probably the NSSM restart cycle ) and `kill-service.bat` fixed it. `update.bat` now repeats `net stop` every 4 s while it waits, and ends the service process after 20 s ( was 40 s, one `net stop` ).
- **Verified:** not run ( no Windows here ), batch read through only. Hashed file: rerun `tools\make-sha256sums.bat`.

## Windows agent: update.bat waits for the service to stop

- **What:** `update.bat` ran `net stop` and checked once for STOPPED, so a service that was still stopping ( slow agent exit ) gave "the rigcontrol-agent service did not stop, run as administrator" and nothing was updated. Now it first checks it runs as administrator ( clear message if not ), then waits up to 40 s for STOPPED, and if the service is stuck it ends the service process ( `taskkill /f /t` on the PID from `sc queryex` ) and checks once more before giving up. Same "Nothing was changed" exit when it still fails.
- **Verified:** not run ( no Windows here ), batch read through only: labels `waitsvc` / `svcstuck` / `svcstopped` are new and do not clash with the existing ones. Hashed file: rerun `tools\make-sha256sums.bat`. You can finish the update right now by running `net stop rigcontrol-agent` as administrator ( or `sc queryex rigcontrol-agent` for the PID and `taskkill /f /t /pid <PID>` ) and then update.bat again.

## Windows agent: update.bat stops the service faster

- **What:** the agent service ( NSSM ) was installed with `AppStopMethodConsole 15000`: on `net stop` NSSM sends Ctrl+C and waits up to 15 s before it escalates, so when the agent does not exit on that Ctrl+C the stop took the full 15 s ( and then the forced steps ). `install-service.bat` now installs with 4000, and `update.bat` sets 4000 on an existing service ( if `nssm.exe` is in the agent folder ) right before `net stop`. After the wait NSSM escalates exactly like before ( window close, thread stop, terminate ), `update.bat` also kills leftovers afterwards.
- **Verified:** not run ( no Windows here ): batch edits read only. I did not find out why the agent does not exit on Ctrl+C; if stop is still slow, the agent log ( `logs\agent.log` ) around the stop should say which step takes the time. Hashed files: rerun `tools\make-sha256sums.bat`; the first `update.bat` run still stops with the old 15 s, since the new update.bat must be the one running.

## "Workers need a miner update" message now updates when a worker reports the new version

- **What:** the server kept the miner version each worker reports, but only told the open dashboards the list of outdated workers when a page connected or after a version check, so after updating the rigs the message stayed ( with the old rigs ) until a reload or the next check. Now, when a worker's reported miner version changes, the server compares the outdated list with the last one sent and pushes it to the dashboards if it differs ( `push_miner_updates_if_changed`, both servers ). The message then drops each worker as it reports the new version, and goes away when none is left.
- **Verified:** `py_compile` both servers; logic read through only, not run against real workers. Note the list is built from the versions workers report, so a rig whose miner was not restarted after the update ( the message says "restart miners to update" ) still reports the old version and stays listed; and the message listing the one remaining rig is expected. Restart the dashboard server container ( or `--update`, which restarts it ) for this to apply.

## Windows agent: gpu / cpu / aux start, stop, restart never reached miner control

- **What:** in `rigcontrol_agent_win.py` the command dispatch was `if flightsheet / elif oc script / elif FAN_CONTROL_AVAILABLE / else cpu|gpu|aux.start|stop|restart`. When the fan module is present (the normal install) the fan branch was always taken, `fan_control.handle()` returned None for `gpu.restart`, and the command fell through to `rigcontrol_cmd.bat`, which does `sc stop / sc start miner-control_gpu` - a service that does not exist when the agent runs the miners itself - so nothing happened. Now the fan handler is tried and, when it is not a fan command, `cpu|gpu|aux .start/.stop/.restart` goes to `miner_control.control()` ( the agent's own miner control ).
- **Verified:** `py_compile`; read through the dispatch. NOT run on a Windows rig: restart on a real worker not tested. This file is hashed: rerun `tools\make-sha256sums.bat`, push, then update the agent on the rig ( `update.bat` ) and restart the agent.

## Themes > Colors and sizes: "Text" group moved to the bottom right

- **What:** the "Text" box moved from the top of the left column to the bottom of the right column, under "Worker list". Contents and ids unchanged. Markup move only.
- **Verified:** jsdom: the Text group is in the last column after "Worker list", all its inputs still exist once. Not seen in a browser.

## Themes > Colors and sizes: background / frame rows moved to "Page and tabs"

- **What:** All Backgrounds, Flat Panel Background, Tab Frame Border and Tab Frame Background moved from "Popouts and modules" to the end of the "Page and tabs" box. Same ids, so saving, themes and the All Backgrounds behaviour are unchanged. Markup move only.
- **Verified:** jsdom: each id exists once and sits in the "Page and tabs" group, none left in "Popouts and modules". Not seen in a browser.

## Themes > Colors and sizes: new "Popouts" group

- **What:** the popout related rows moved out of "Popouts and modules" into a new "Popouts" box right under it: Docker/Miner Popout, Docker Detail Boxes, Miner Details Bg, Docker Header Text, Miner Details Text, Popout Border. Same input ids, so saving, themes and the colour/size mapping are unchanged; "Popouts and modules" keeps the list, background, frame, Input and Editor rows. Markup move only.
- **Verified:** jsdom: all six ids exist once, now inside the new group, and the old group has none of them; HTML parses. Not seen in a browser (column height / layout).

## Tab Layout labels shortened

- **What:** the options read "Below info panels" / "Above info panels" (word "Tabs" removed). Label text only.
- **Verified:** not run.

## Tab Layout labels: "Tabs above info panels" / "Tabs below info panels"

- **What:** the two top choices in Tab Layout are now labelled "Tabs below info panels" (value `top`, as before) and "Tabs above info panels" (value `under-output`, tabs under the action output line). Label text only.
- **Verified:** not run; text change in `index.html`.

## Tab Layout: new "Top tabs (under action output)" option

- **What:** Themes > Style > Page Layout > Tab Layout has a third choice, "Top tabs (under action output)": the tab rows sit directly under the action output line and above the info panels. The existing "Top tabs" is renamed "Top tabs (below info panels)" (same behaviour, same saved value `top`). The new value is `under-output`; it is saved in themes and the theme loader accepts it. Styling is the same as Top tabs (`tabs-top` body class); the worker detail bar follows the tab rows.
- **Verified:** `node --check`; jsdom: switching the select moves `#view-tabs` / `#view-tabs-sub` into `#header-bar` before `#action-stats-bar`, and back into `#sticky-top-wrap` / `#side-nav` for the other options. Not seen in a browser (sticky height and spacing not checked).

## Reverted: "+ Add to coins.json" button

- **What:** the button that saved a hashrate.no coin into coins.json as fixed numbers is removed again (fixed values go stale). `app.js` is back to how it was before that change.
- **Verified:** `node --check`; no reference to the button left. Not run in a browser.

## Back arrow: no left padding

- **What:** tab headers that contain the "←" button have their left padding removed (`.cmd-header:has(> .tab-back-btn, > .profit-back)`), so the button sits on the left edge of the header. Other headers unchanged.
- **Verified:** CSS only; not seen in a browser. I read "left edge padding" as the header's 12px left padding; if you meant something else (page margin, button inner padding) tell me.

## Back arrow button: rectangle in the info panel style

- **What:** the "←" button is no longer a circle. It is a rectangle using the info panel's corner radius (`--stat-panel-radius`) and padding vars, plus the same background / border as the info panels. Info panel shape/size theme settings change it. The info panel background *image* is not applied.
- **Verified:** CSS only; not seen in a browser.

## Back arrow: larger, in a circle, info panel colours

- **What:** the "←" back button (all tabs) is now a 36px round button with a 22px arrow, filled with the info panel background (`--surface-panel`, with the same wallpaper fade) and border (`--border-panel`), so it follows the Info Panels theme colours. CSS only.
- **Verified:** not run, not seen in a browser.

## Profitability: back button is just the arrow

- **What:** the Profitability header button now shows only "←" (no "Overview" word); title text is not shown there. Tooltip still "Back to the Overview".
- **Verified:** markup change only; not run.

## Back arrow + hidden tab rows on all tabs except Overview / GPU's / CPU's

- **What:** every other tab (Stats, Status Log, Settings, Wallets, Flight Sheets, Scheduler, Overclocking, Fan, Watchdog) gets a "←" button left of its title that returns to Overview, and the header, tab rows and info panels are hidden on those tabs (same as Profitability, which keeps "← Overview"). Buttons are added by `addTabBackButtons()` in `switchViewTab`.
- **Verified:** `node --check`; jsdom: arrow added once per tab, click returns to Overview, hide class set on those tabs and cleared on Overview/GPU's/CPU's. Not seen in a browser; header title markup on each tab was not individually inspected.

## Profitability tab: "← Overview" back button, tab rows hidden

- **What:** the "Profitability" title in the tab header is now a "← Overview" button that returns to the Overview tab. While Profitability is open the tab rows (`#side-nav`, `#view-tabs`, `#view-tabs-sub`) are hidden too, so the back button is the way out.
- **Verified:** `node --check`; jsdom: clicking the button switches to Overview and clears the hiding class. Not seen in a browser.

## Profitability tab: toolbars and info panels hidden

- **What:** while the Profitability tab is open the top header ( the toolbar buttons and the info panels / stats bar, the `#sticky-top-wrap` block ) is hidden, they come back when you open another tab. Only the tab rows stay on top. Done with a `tab-no-header` class on the body that `switchViewTab` sets for this tab.
- **Verified:** `node --check`; jsdom: the class is set when the tab opens and removed when another tab opens; display / sticky offsets of the tab bar not seen in a browser. Only `app.js` / `app.css`: push, `--update`, Ctrl+F5.

## profitability.json: sources with tabs ( one service, shared settings )

- **What:** `static/config/profitability.json` is now a list of **`sources`**, each with the settings the whole service shares ( `label` = top tab, `logo_url`, `site_url`, `docs_url`, `key_param`, `key_label`, `key_placeholder`, `min_interval_s`, `call_limit`, `call_limit_period` ) and a `tabs` list with only what differs per endpoint ( `id`, `label`, `title`, `note`, `api_url`, `params`, `filter_label`, `name_fields`, `site_url` ). The file now says once that GPU Estimates and Coins are from hashrate.no. Both servers flatten it when reading: every tab gets the source's fields ( its own win ), `group` = the source label, and all tabs after the first use the API key and call count of the first tab ( `shares` is set for them ), so the keys, call counts and last answers already stored under `hashrateno` / `coins` keep working. The old flat `sub_tabs` list ( with `group` / `shares` ) is still read, so an existing server file keeps working, if both exist the flat entries win on equal ids.
- **Verified:** both servers `py_compile`; the reading function extracted and run: the new file gives `hashrateno` ( group hashrate.no, own key ) and `coins` ( shares `hashrateno`, own site_url, inherited key / limit / logo ), a flat `sub_tabs` file still reads, a source with no tabs and a non-object tab are rejected and logged. Not run on a real server. Server change: push, `--update`. Your server file keeps the old flat form until you replace it: save it aside ( `mv profitability.json profitability.json.bak` in `rigcontrol-ws/static/config` ) and run `--update --all` so the repo version is installed ( I did not run that path ), or copy the repo file there.

## Profitability tab: second row of sub tabs under a provider tab

- **What:** new optional `group` in a `profitability.json` entry ( both servers pass it on ). Entries with the same `group` share one top tab ( the hashrate.no logo tab ), and under it a second row of sub tabs, one for each entry ( **GPU Estimates**, **Coins** ), appears whenever a group has more than one entry. An entry without `group` is its own top tab as before, a group with a single entry shows no second row. The tab you were on is remembered per group. In the repo file the first entry's label is now `GPU Estimates` ( was `hashrate.no` ) and both entries have `"group": "hashrate.no"`.
- **Verified:** both servers `py_compile`, `node --check`; jsdom: top row `hashrate.no`, second row `GPU Estimates`, `Coins`, clicking Coins shows its panel, clicking the top tab again returns to the remembered one. CSS / look not seen in a browser. Server + app change: push, `--update`, Ctrl+F5. Your own `profitability.json` is kept by a plain `--update`: add `"group": "hashrate.no"` to both entries and set the first `label` to `GPU Estimates` ( or use `--update --all` ).

## Profitability tab: coin comparison table, your earnings, custom hashrate and power

- **What:** when the answer is the hashrate.no coins list ( a map of coins with `price`, `estimate`, `network` ) the Coins sub tab shows a sortable table instead of only JSON: coin, algorithm, price, 24h / 7d / 30d change, network hashrate, revenue per unit per day ( the unit is picked so the number is readable, from the per H/s `estimate.revenue` ), **Your hashrate**, **Your revenue / day**, **Your profit / day**, **Custom profit / day**. Your numbers: the hashrate of every algorithm your workers mine now ( all workers, not only the selected ones ), matched to the coin by algorithm name ( normalised, `sha256d` = `sha256`, `rx/0` = `randomx`, plus the algos of the coin in coins.json and the `algo_to_coin` mappings, so `pearlhash` finds PRL ), times the coin's revenue per H/s per day; power = the worker's GPU power or the CPU watts as in the coin panels, times the electricity price. The same algorithm on several coins ( kawpow: RVN, XNA, QUAI ) gives one row per coin, so you compare what the same hardware would earn. Coins from coins.json that hashrate.no does not list ( ZMR, KRX ) are added as rows marked `*`, worked out from the dashboard's own coin numbers ( price, network hashrate, block time, reward, pool fee ). **Coins I can mine first** checkbox ( on by default ), click a row for a detail panel: price with 1 h - 1 year changes and volume, estimate, network ( hashrate, difficulty, block time and reward, emission, height ) and your workers ( rigs, hashrate, power, revenue, power cost, profit ).
- **Custom hashrate and power:** a table above the coin table to try a coin with a hashrate and power of your own ( a rig you do not have yet, a tuned card ): pick a coin, **+ Add**, type the hashrate ( H/s to PH/s ) and the watts, the row shows revenue, power cost and profit per day and the number also appears in the **Custom profit / day** column. Rows are saved in this browser ( `profitCustom_<sub tab id>` in the local storage ), ✕ removes one.
- **Verified:** `node --check`; jsdom with 3 coins from your sample, 2 fake workers ( kawpow 50 MH/s, pearlhash 3 TH/s ) and a KRX entry: the table lists QUAI, RVN, PRL with your hashrate / revenue / profit and the KRX row with `*`, a custom RVN row ( 100 MH/s, 300 W ) shows 0.28 revenue / -0.29 profit and the same number in the main table, the detail panel opens with 4 cards. The numbers were not compared with a real answer or real workers, the revenue per unit is hashrate.no's estimate without a pool fee, the layout / CSS was not seen in a browser. Only `app.js` / `app.css`: push, `--update`, Ctrl+F5.

## Profitability tab: Coins sub tab ( hashrate.no /v2/coins ), shared key and call count

- **What:** new sub tab **Coins** after hashrate.no in `profitability.json`, calling `https://hashrate.no/api/v2/coins`. New entry field `shares` ( id of another sub tab, both servers ): the sub tab uses that tab's API key and counts its calls in the same counter ( hashrate.no's 100 calls are one limit, so a Coins refresh shows up in the "Calls used" of both ), its own key box is hidden and it says so. Its answer is kept separately ( `last` per sub tab ), nothing is requested until Refresh like the first sub tab. `shares` must name a sub tab with its own key, otherwise the entry is left out and logged. The Coin dropdown uses `name`, `coin`, `ticker`, `symbol`, `id` as name fields, I have not seen a real `coins` answer, so the table / filter may need adjusting: paste a short sample ( no key ) and I will build a proper coin table.
- **Verified:** both servers `py_compile`; `profit_sub_tabs` / call counter extracted and run: two entries read, shared counter shows 2 for both after one call each, a self share, a missing owner and a chained share are rejected and logged; jsdom: the Coins panel hides the key box and the electricity box, shows the "uses the API key" text. Not run against hashrate.no or a real server. Server change: push, `--update`. Your own `profitability.json` is kept by a plain `--update`: use `--update --all` or add the entry by hand.

## Profitability tab: API key box sized to its hint text

- **What:** the API key box is as wide as the longer of its two hints ( the entry's `key_placeholder` and "a key is saved ( type a new one to replace it )" ) plus 4 characters, instead of stretching to a fixed range.
- **Verified:** `node --check`, jsdom run still passes; the width is set in `ch` units, not measured in a browser. Push, `--update`, Ctrl+F5.

## Profitability tab: one "GPU Estimates" header

- **What:** the sub tab title in `profitability.json` is now `GPU Estimates` ( was `gpuEstimates` ) and the second header above the table is gone, so there is one header. A plain `--update` keeps your own `profitability.json`: change `"title"` there by hand ( or with the python one-liner given in chat ).
- **Verified:** `node --check`; not run in a browser. Push, `--update`, Ctrl+F5.

## Profitability tab: Refresh button after the GPU type filter

- **What:** the **Refresh** button moved from the API key row to the filter row, right after the GPU type dropdown ( Electricity, Save, API key, Save on the first row; GPU type, Refresh on the second ).
- **Verified:** `node --check`; jsdom run: Refresh still asks the server once and fills the table. CSS not rendered in a browser. Push, `--update`, Ctrl+F5.

## Theme item: All Backgrounds ( color-bg-all )

- **What:** new picker **All Backgrounds** in Themes > Colors, above Module Backgrounds. Choosing a colour sets Info Panels ( `--surface-panel` ), Module Backgrounds ( `--surface-modal`, `--surface-modal-panel`, `--surface-refresh-modal-panel` ) and Flat Panel Background ( `--surface-flat` ) in one go, shows the same colour in those three pickers and drops their own saved values, so the one colour wins. Changing one of the three afterwards still works for that one ( the all-colour is applied first, the single ones after it ). It is a normal theme item ( `color-bg-all` in `COLOR_SCHEME_MAP` ), so it is saved, exported / imported in theme JSON and reset like the others. Existing themes need no change.
- **Verified:** `node --check`; jsdom: the picker exists, choosing a colour sets all five variables and the three pickers, a later change of Flat Panel Background wins for that one and survives a reload of the saved values; not viewed in a browser. Push, `--update`, Ctrl+F5, and run `tools\make-sha256sums.bat` before pushing.

## Profitability tab: electricity price in the same row as the API key

- **What:** the electricity box and its Save are now the first items of the API key row ( Electricity USD per kWh, Save, API key, Save, Refresh ), the separate strip and its "Electricity price" header at the top are gone. It is still the one global value ( Settings > Coins ), every sub tab shows the same number. It was removed from the view-only disabled id list because the box has no fixed id any more ( the whole tab is not available in view-only mode ).
- **Verified:** `node --check`; jsdom run updated for the new box. CSS not rendered in a browser. Push, `--update`, Ctrl+F5.

## Profitability tab: GPU type filter in its own row

- **What:** the GPU type dropdown moved out of the API key / Save / Refresh row into its own grey strip below the info line and above the table, same look as the other strips.
- **Verified:** `node --check`; jsdom: filter still lists the GPUs, filters the table and the raw content. CSS not rendered in a browser. Push, `--update`, Ctrl+F5.

## Profitability tab: clicking a table row no longer changes the GPU filter

- **What:** a click on a row only opens the detail panel of that GPU above the table ( the row is highlighted, click it again to close ), the GPU type dropdown and the rows listed stay as they are. Picking a GPU in the dropdown still filters the table and shows its detail panel.
- **Verified:** `node --check`; jsdom: clicking a row shows its detail panel, the dropdown value and the row count do not change, clicking again hides it. CSS not rendered in a browser. Push, `--update`, Ctrl+F5.

## Profitability tab: same classes as the Fan / Watchdog tabs for every element

- **What:** went through each element of the tab and gave it what the Fan / Watchdog tabs use: the sub tab bar uses the Watchdog sub tab classes ( `wdconfig-main-tabs` / `wdconfig-main-tab-btn` ) instead of the Settings ones, **Save** buttons are the plain `cmd-btn` like the Fan Save ( no orange `send-it` ), the "My GPUs first" box is a `checkbox-label` with `checkbox-text`, the sub tab content starts with a section header, the table area has a "GPU estimates" section header and the **Raw content** toggle is a section header too ( ▼ / ▲ ).
- **Verified:** `node --check`; jsdom run passes ( sub tab built, table, detail, raw toggle, no errors ); CSS not rendered in a browser. Push, `--update`, Ctrl+F5.

## Profitability tab: border widths like the other tabs

- **What:** the detail panel and the GPU table now sit in a 2 px rounded frame ( 6 px radius, 8 px padding ) like the framed sections of the Fan / Watchdog tabs, the lines inside tables and under section headers stay 1 px as there, the four cards keep a thin 1 px box.
- **Verified:** `node --check`; jsdom run of the table / detail test passes; CSS not rendered in a browser. Push, `--update`, Ctrl+F5.

## Profitability tab: every grey line follows Tab Frame Border

- **What:** the section header line, the table row / header lines, the detail panel and its cards now use `--border-frame` ( Themes > Colors > **Tab Frame Border** ), the same single setting as the frame of the other tabs, instead of Popout Border / the Watchdog table colours.
- **Verified:** CSS only, not rendered in a browser. Push, `--update`, Ctrl+F5.

## Profitability tab: Fan tab theme colour rules

- **What:** the Fan tab gets its colours ( dialog background, header strip, frame, buttons, field boxes ) from about 50 selector lists that name `#fan-modal` in the theme sections of `app.css`; the Profitability tab only had the layout rules, so it kept the default blue-grey. Added `#profit-modal` next to the generic ones ( dialog, header, body, buttons, fields ), not the Fan specific ones ( fan list, curve, plot ).
- **Verified:** braces balanced and the rules read through; not rendered in a browser. Only `app.css`: push, `--update`, Ctrl+F5.

## Profitability tab: same frame and controls as the Fan tab

- **What:** the tab was laid out with plain page elements ( big labels, big note text, full width, no frame ). It now uses what the Fan tab uses: the same centered dialog width, the `tab-upper-frame` frame with the 2 px border, section headers in the accent colour ( "Electricity price" ), the grey strip for the electricity row and the API key / Save / Refresh / GPU type row ( small muted labels, `fs-field-input` boxes ), small help text for the note, and the `wdconfig-table` table style of the Watchdog / Fan tables for the GPU table and the ranked list. The detail panel title is a section header.
- **Verified:** from your two screenshots ( Profitability and Fan ) compared to the CSS; jsdom run still passes ( table, detail, raw toggle ), but the CSS itself was not rendered, so check it in the browser. Only `index.html`, `app.js`, `app.css`: push, `--update`, Ctrl+F5.

## Profitability tab: grey borders like the other tabs

- **What:** the table, the ranked list, the detail panel and its cards get the same grey border and line colour as the Watchdog tables ( `--border-modal`, header on `--surface-modal-panel`, header text `--text-secondary` ), replacing the stripes and borderless blocks of the last two changes.
- **Verified:** CSS only, not run in a browser. Push, `--update`, Ctrl+F5.

## Profitability tab: theme colours only

- **What:** profit green / red now use the theme colours `--text-success` / `--text-danger` and the row hover uses the worker list hover colour, so no fixed colours are left in the tab and a theme change colours it too.
- **Verified:** CSS only, not run in a browser. Push, `--update`, Ctrl+F5.

## Profitability tab: flat dark styling like the other tabs

- **What:** table headers are small, muted, upper case with one line under them ( like the GPU list of the worker popover ), the detail panel and its four cards are flat blocks with the row colours of the theme, no borders or rounded corners.
- **Verified:** CSS only, not run in a browser. Push, `--update`, Ctrl+F5.

## Profitability tab: row spacing and stripes like the worker list

- **What:** the table rows use the same padding as a worker list row ( 6 px / 10 px ) and the same alternating row colours ( `--surface-row-alt` / `--surface-row` ), no grid lines between rows.
- **Verified:** CSS only, not run in a browser. Push, `--update`, Ctrl+F5.

## Profitability tab: table and detail panel use the worker list font sizes

- **What:** the GPU table, ranked list and detail panel now use the theme sizes of the worker list ( `--font-size-main-list-table`, headers `--font-size-main-list-table-header` ), so a theme change of the worker list sizes also changes this tab.
- **Verified:** CSS only, not run in a browser. Push, `--update`, Ctrl+F5.

## Profitability tab: smaller, plain fonts in the table and detail panel

- **What:** removed the bold text and the enlarged coin name in the GPU detail panel and the bold on your GPUs in the table ( they are marked by the coloured bar at the left ). Everything uses the normal size now.
- **Verified:** CSS only, not run in a browser. Push, `--update`, Ctrl+F5.

## Profitability tab: website link at the top of the sub tab

- **What:** new optional `site_url` in a `profitability.json` entry ( https only, both servers pass it on ): a link "hashrate.no website" at the top of the sub tab, opens in a new browser tab ( `noopener` ). The repo entry points to `https://hashrate.no/`.
- **Verified:** `node --check`, both servers `py_compile`; not run in a browser. Server code changed: push, `--update`, Ctrl+F5. Your own `profitability.json` is kept by a plain `--update`, add `"site_url": "https://hashrate.no/",` under `logo_url` by hand ( or `--update --all` ).

## Profitability tab: sub tab shows only the logo when it loads

- **What:** when a sub tab has a `logo_url` and the image loads, the name text is dropped ( the name stays as the tooltip ), if the image does not load the name is shown as before.
- **Verified:** `node --check` only, not run in a browser. Only `app.js`: push, `--update`, Ctrl+F5.

## Profitability tab: ranked coins in the GPU detail panel

- **What:** the detail panel of a GPU now starts with a ranked list of the coins in its four views ( profit, profit 24h, revenue, revenue 24h ), one row per coin, best profit first, with profit / revenue / yield per day and which views the coin won ( so 1 to 4 coins, no extra API call ). The service only returns the best coin per view, a real top 5 would need more calls ( `benchmarks` / `coins` ), not done.
- **Verified:** `node --check`; jsdom: a GPU with a different coin in the revenue view gives 2 rows, ranked by profit. Only `app.js` / `app.css`: push, `--update`, Ctrl+F5.

## Profitability tab: hidden parts really hide

- **What:** the page has no general `.hidden` rule and the answer box had `display: block` from its own rule, so the Raw content box stayed visible and the toggle did nothing ( also the hidden sub tab panels and the table area ). Added `#profit-modal .hidden { display: none !important; }`. This was missed because the jsdom test does not load the CSS.
- **Verified:** reading the CSS only, not run in a browser. Push, `--update`, Ctrl+F5.

## Profitability tab: sortable GPU table, my GPUs first, GPU detail panel

- **What:** when the answer is a map of GPUs with `profit` / `revenue` blocks ( hashrate.no gpuEstimates ), the sub tab shows a table above the raw content: GPU, brand, **Mine** ( how many of that GPU are on your workers ), best coin, profit, revenue, yield, best-revenue coin and its profit. Click a header to sort ( click again to reverse, default profit high to low ), click a row ( or pick the GPU in the filter ) to show a **detail panel** with the four views side by side ( best profit, profit 24h, best revenue, revenue 24h: coin, profit / day, revenue / day, yield / day ) and the rigs that have it. The **My GPUs first** checkbox ( on by default, remembered in the browser ) pins your GPUs on top. Your GPUs are matched by name: the worker's GPU name ( "NVIDIA GeForce RTX 4070 Ti SUPER" ) is compared to the service's name ( "RTX 4070 Ti Super" ) ignoring brand words, spaces and a trailing memory size, the longest name contained wins so a Ti is not counted as the plain card. The bar above the table says how many of your GPUs matched. Values are shown as the service reports them ( per day, with the electricity price sent ). Nothing new on the servers.
- **Verified:** jsdom with a 7 GPU answer and fake workers: pinned order, 2x / 1x counts, sort by GPU, detail panel with 4 cards and the rig name, raw toggle, unmatched GPU is just not counted; `node --check`. Not run in a browser, so layout / colours on your theme are unseen. Only `app.js` / `app.css` changed: push, `--update`, Ctrl+F5.

## Profitability tab: raw content hidden by default

- **What:** the answer box of each sub tab is now under a **Raw content** toggle ( ▼ show / ▲ hide ), hidden by default and hidden again after a page reload. The GPU filter and Refresh still work on it while it is hidden.
- **Verified:** `node --check` only, not run in a browser.

## Profitability tab: logo in the sub tab

- **What:** new optional `logo_url` in a `profitability.json` entry ( public https image, checked by both servers ). The browser loads it from that address and shows it small ( 16 px high ) before the sub tab name; if it does not load it is simply not shown. The hashrate.no entry points to the logo on their site ( `https://image.hashrate.no/gfx/logo.png` ), no copy is stored in the repo.
- **Verified:** `node --check`, both servers `py_compile`; not run in a browser, so I have not seen how the logo looks on your theme ( if it is too wide or too dark, set `logo_url` to `https://image.hashrate.no/gfx/logoIcon.png` ). Your `profitability.json` is kept by a plain `--update`, add the `logo_url` line by hand or use `--update --all`. Update the server, Ctrl+F5.

## Profitability tab: GPU filter finds names in a map with extra entries

- **What:** the filter only accepted a list or a map where every value was an item, so one extra plain entry ( a timestamp, a status ) or a wrapper made the dropdown stay disabled. It now takes the entries that have a name from any list or map ( top level, or one or two levels down ) and ignores the rest; filtering keeps the matching ones and the wrapper.
- **Verified:** the search and filter functions run in Node on a map, a map with an extra text entry, a wrapped map, a doubly wrapped map and a list; not run in a browser or against your real answer. If the dropdown is still disabled after Ctrl+F5, hover it: the tooltip says whether the answer was not read as JSON or no names were found.

## Profitability tab: GPU filter no longer needs the new profitability.json

- **What:** a plain `--update` keeps your existing `profitability.json`, which has no `device.name` in `name_fields`, so the dropdown stayed disabled. The client now always also tries `device.name`, so the old file works.
- **Verified:** `node --check` only; not run in a browser. Ctrl+F5.

## Profitability tab: GPU filter works on hashrate.no's answer shape

- **What:** the real gpuEstimates answer is a map keyed by id ( `"4080": { "device": { "name": "RTX 4080", ... }, ... }` ), not a list, so the GPU type dropdown stayed disabled. The filter now also accepts such a map ( the values are the items, filtering keeps the matching keys ) and `name_fields` accept dotted paths; `profitability.json` lists `device.name` first. The whole answer is still kept and shown, the dropdown only filters what is displayed, nothing is added to the API call.
- **Verified:** `node --check` only; the code change was not run against your sample in jsdom or a browser. Ctrl+F5 ( no server update needed ), and `--update --all` or edit `profitability.json` is not needed if you re-copy it; the file in the repo has the new field.

## Profitability tab: electricity price at the top

- **What:** an **Electricity ( USD per kWh )** box with a Save button above the sub tabs of the Profitability tab. It is the same single value as Settings > Coins ( `coin_profit.kwh_price_usd` ), not a second one: saving it sends it with the new `PUT /api/coin-profit/kwh` ( 0 - 100, both servers, only the price is changed, the coins and CPU watts are not touched ), updates the coin panels at once and fills the Settings > Coins box too. It is read from the server when the tab opens. The value is also what the sub tabs send as the power cost ( `%KWH%` in `profitability.json` ). Not available in view-only mode.
- **Verified:** `py_compile` both servers; jsdom: the box is above the sub tabs, shows the server value, saving 0.125 puts it on the server and in the Settings > Coins box, 150 is refused with a message. Not run in a browser or on the real server. Update the dashboard server ( `--update` ), Ctrl+F5.

## Profitability tab: sub tabs from static/config/profitability.json, hashrate.no first

- **What:** new main tab **Profitability** after Watchdog ( icon editable like the others ). Its sub tabs are defined by the new file `static/config/profitability.json` ( `sub_tabs` list ), the dashboard builds the tab bar and each panel from it. The first entry is **hashrate.no**: an API key box ( password field ), **Save** ( an empty box with a saved key asks to remove it ), **Refresh**, a filter dropdown ( `- All -` first, here "GPU type" ) and a read-only box with the answer. Fields of an entry: `id`, `label`, `title`, `note`, `docs_url`, `api_url` ( public https only ), `key_param` ( the query parameter the key goes in ), `key_label`, `key_placeholder`, `params` ( extra query parameters, `%KWH%` = the electricity price of Settings > Coins, dropped when it is not set ), `filter_label`, `name_fields` ( which fields of an item hold its name, for the dropdown ), `min_interval_s`, `call_limit` and `call_limit_period` ( `day`, `month` or `none` ). A bad entry is left out and logged. Both servers: `GET /api/profitability` ( the validated sub tabs, whether a key is saved, the last answer and the call count of each, never a key ), `PUT /api/profitability/{id}/key`, `POST /api/profitability/{id}/refresh`; keys, call counts and the last answer ( up to 400 KB ) are saved in `rigcontrol_config.json` under `profitability`, so a restart does not need a new call. The server makes the request, the key never goes to the browser and is replaced by `***` in error text.
- **Only on Refresh:** nothing is requested from the api when the tab is opened or the dashboard loads, opening only shows the last answer the server kept. The server counts every Refresh ( the count starts again each day / month as `call_limit_period` says ), the info line shows `Calls used: N of 100 this month`, and at the limit the Refresh button asks before it calls again ( it does not block ). hashrate.no is set to 100 calls a `month` in the file: I do not know their period, change `call_limit_period` if it is different. A refresh must be at least `min_interval_s` apart and one at a time.
- **GPU type dropdown:** built from the answer: the first list of objects found ( top level, or one or two levels down ) whose items have a text in one of `name_fields`; choosing one shows the answer with that list cut to the chosen item, `- All -` shows everything, the choice is remembered in the browser. If no such list is found the dropdown stays disabled. The tab is not available in view-only mode.
- **Install:** `profitability.json` is handled like coins.json / miners.json / mappings.json: mounted in `docker-compose.yml`, kept on `--update`, `--update --all` adds new sub tabs / keys, a plain `--update` on a compose file without the mount line stops and asks for `--update --all` once, the compare script lists it.
- **Verified:** server functions in a harness against a local fake of the endpoint on both servers ( sub tab validation: bad id, http, private address, bad key_param and bad params are left out; OK answer with the power cost in the url; 401 with the key redacted; power cost left out when unset; call count, month change resets it ); jsdom on the real index.html + app.js: the tabs and panels are built from the template ( also with two sub tabs ), save / remove, refresh with three answer shapes, filter and `- All -`, the confirm at the call limit, and the only requests are GET on opening and POST on Refresh. NOT run: the real hashrate.no ( no key here ), the server, docker, `install.sh`, a browser. Paste me an answer ( cut to a few GPUs, no key ) and I will build a table and match the GPU type to your workers' GPUs. Run `tools\make-sha256sums.bat`, then `--update --all` once on the server ( new mount line ), Ctrl+F5.

## Coins: Keryx ( KRX ) added

- **What:** `KRX` in `static/config/coins.json`: algo `keryxhash` ( already mapped to KRX in mappings.json ), GPU workers. All values come from the Keryx explorer api: `https://keryx-labs.com/api/v1/network` gives `hashrate` ( H/s, about 696 MH/s ), `block_time` ( 0.1 s ) and `block_reward` ( 4.95 KRX, already in coins so `reward_divisor` is 1 ), and the price is `price_usd` of `https://keryx-labs.com/api/v1/market` ( it matches NonKYC's KRX/USDT, the explorer page shows it ). Pool fee is 0 because I do not know the pool's fee, change `pool_fee_pct` in Settings > Coins.
- **Verified:** coins.json validates with the server's `validate_coin_profit_coins`; the paths run against the live responses I read from the explorer in the browser ( hashrate 695841761.95, block_time 0.1, block_reward 4.95182184, price 0.00040393 ); the per day maths with block_time 0.1 gives 4,278,374 KRX per day, the same as the explorer's `emission_24h`. NOT run: the dashboard panel on a worker mining keryxhash, and the server fetching these urls itself. The server keeps its own coins.json: `--update --all` adds the missing KRX coin ( your values are kept ), or add the entry in Settings > Coins. Run `tools\make-sha256sums.bat`.

## Docs: tab names after the Miners / Mappings / Templates moves

- **What:** README and guide lines that sent you to Settings > Templates / Settings > Server > Templates for miner templates now say Settings > Miners ( agent README + step-by-step incl. Copy api cmd, Windows services readme, both server READMEs, Miner-scripts README, keryx notes ), the `rabid-miner-cpu` entry is from `miners.json`, a server code comment names the Miners tab. Older IMPORTANT-UPDATES entries are history and were left as they were. The dashboard Docs dropdown lists the same files, nothing to change there.
- **Verified:** text only ( grep for the old tab names ). Run `tools\make-sha256sums.bat`.

## Settings: Templates tab moved before Server

- **What:** the Templates button now sits right before Server ( order: Docs, Miners, Coins, Mappings, Miner Versions, Agent, Templates, Server, Browser ), after Agent instead of before it. Only the button position in index.html changed.
- **Verified:** jsdom reads the new tab order. Not run in a browser. Ctrl+F5.

## Miners / Mappings tabs: textarea styling and a fallback when the server has no endpoint

- **What:** the `#miners-config-raw` and `#mappings-config-raw` boxes were missing from the app.css rule that styles `#templates-config-raw` ( full width, monospace, editor colours, border, resize ), so they showed unstyled. Added them to that rule. The tabs also load the file from `static/config/` when `/api/miners-config` or `/api/mappings-config` answers with an error ( a server that was not updated / restarted yet ), so the box is filled either way; saving still needs the updated server.
- **Verified:** `node --check`; jsdom still loads both boxes. The styling was NOT looked at in a browser ( the sandbox has none ), it is the same rule the Templates box uses. If a box is still empty after Ctrl+F5, the server is not running the new code yet ( update / restart it ). Run `tools\make-sha256sums.bat`.

## Settings: Templates tab moved before Agent

- **What:** the Templates button of the Settings tabs now sits right before Agent ( order: Docs, Miners, Coins, Mappings, Miner Versions, Templates, Agent, Server, Browser ). Only the button position in index.html changed.
- **Verified:** jsdom on the real index.html reads the new tab order. Not run in a browser. Ctrl+F5.

## Mappings tab: the flightsheet mappings live in static/config/mappings.json

- **What:** `flightsheet_derivation` ( `algo_to_coin`, `pool_coin_hints`, `ambiguous_algo_defaults`, `pool_slug_overrides` ) moved out of `templates.json` into the new `static/config/mappings.json`, with a new **Mappings** settings tab between Coins and Miner Versions: its own text box ( the whole file ), Reload and Apply, Apply ( saves through the new `GET /api/mappings-config` / `POST /api/mappings-config/save` ) and the Add/Edit algo coin / Add/Edit pool coin hint buttons moved there from Templates ( they now edit the mappings text, their Reset reads the repo's mappings.json ). The dashboard loads mappings.json next to templates.json and merges it into the same `TEMPLATES_CONFIG.flightsheet_derivation`, so the flightsheet builder code is unchanged. Both servers: `migrate_mappings()` runs at start and moves a `flightsheet_derivation` found in templates.json into mappings.json once ( your entries win, entries you lack are filled from the repo file, a list you have is kept as it is ), then removes it from templates.json ( backup `templates.json.bak-mappings` ); a new backup target `mappings` ( DynamoDB table name `RigControlMappings` ).
- **Verified:** `migrate_mappings()` in a harness on both servers ( user values win, list kept, missing keys filled, second run does nothing ), jsdom on the real index.html + app.js: tab order Docs | Templates | Miners | Coins | Mappings | Miner Versions, the file loads into the box, both buttons are in the Mappings panel and not in Templates, adding an algo and a pool hint changes the mappings text, Apply posts to `/api/mappings-config/save`. `node --check`, `py_compile`. NOT run: the real server, docker, a browser, the backup page with the new target. I read "flightsheet mappings" as `flightsheet_derivation`; the `flightsheet` example scripts ( cpu / gpu / aux templates ) stay in templates.json.

## Miners tab: the known miners live in static/config/miners.json

- **What:** `known_miners` moved out of `templates.json` into the new `static/config/miners.json` ( the file is the map of miners itself ) with a new **Miners** settings tab between Templates and Coins: its own text box, Reload and Apply, Apply ( `GET /api/miners-config` / `POST /api/miners-config/save` ) and the buttons Add/Edit miner template, Miner version update and Copy api cmd moved there from Templates ( all work on the miners text; Reset reads the repo's miners.json ). The dashboard loads miners.json next to templates.json into `TEMPLATES_CONFIG.known_miners`. Both servers: `_known_miners()` and the automatic template version update ( backup now `miners.json.bak-versions` ) use miners.json, `migrate_known_miners()` moves a `known_miners` found in templates.json into miners.json once at start ( your miners and values win, keys you lack are filled from the repo file, miners only in the repo are added, backup `templates.json.bak-miners` ), new backup target `miners`. `Miner-scripts/update_template_versions.py` defaults to miners.json ( an old templates.json with `known_miners` still works ). Texts that said Settings > Templates for miners now say Settings > Miners.
- **Verified:** migration harness on both servers ( edited wildrig-ng kept with its old api_args and the new Windows keys filled, a custom miner kept, a miner missing from the old file added, second run does nothing ), jsdom: the tab and its order, the file loads, the three buttons are in the Miners panel, the modal lists 19 miners + New, Apply adds a miner to the text, Delete removes one, the save posts to `/api/miners-config/save` with the edited content, Copy api cmd works on the miners text. `node --check`, `py_compile`, `update_template_versions.py` runs ( GitHub lookup blocked in the sandbox ). NOT run: the real server, docker, a browser, a real GitHub lookup from the Miner version update button.
- **Install ( coins.json, miners.json, mappings.json ):** `docker-compose.yml` mounts all three, `install.sh` keeps them on `--update` and `--update --all` adds new entries / keys ( json merge, backup `<file>.bak-<date>` ), a plain `--update` on a compose file that lacks a mount line stops before changing anything and asks for `--update --all` once, the compare script lists the three. Not run: `install.sh`, only `bash -n`, and the compose merge adding a missing mount line ( run on a sample ). Run `tools\make-sha256sums.bat` ( three new hashed files ) after the push.

## Coins: the definitions live in static/config/coins.json only

- **What:** the coin definitions ( ZMR, PRL: algos, sources, fee, price ) are the new file `static/config/coins.json`, handled like `templates.json`. Both servers: the hard-coded default dict and `_coin_profit_default()` are gone, `read_coins_file` / `write_coins_file` / `load_coin_profit_coins` load and save the file ( atomic write with the bind-mount fallback ), Settings > Coins ( `PUT /api/coin-profit/config` ) writes it, `rigcontrol_config.json` keeps only enabled / refresh / CPU watts / kWh price. Coins saved by an older version in `rigcontrol_config.json` are moved into the file once on the first start ( the saved values win, a key that was empty gets the repo value so ZMR gets its price, coins only in the repo are added ), then the config is saved without them ( if the file can not be written the coins stay in the config ). A missing or invalid coins.json loads no coins and logs why. Install: `docker-compose.yml` mounts `coins.json` ( `:rw`, like templates.json ), `install.sh` keeps your file on `--update`, `--update --all` adds new coins / keys with the same json merge as templates.json ( backup `coins.json.bak-<date>` ), a plain `--update` on a compose file without the mount line stops before changing anything and asks for `--update --all` ( otherwise the file would be lost when the container is recreated ), the compare script lists it. Docs: server-reference.md, step-by-step.md, FEATURES.md, IMPORTANT-UPDATES.md.
- **Verified:** server functions run in a harness with stubs on both servers ( file load, migration of saved coins with a null ZMR price and an edited PRL fee, saved-without-coins, invalid file -> no coins, write failure keeps coins in the config ), `py_compile` both, `bash -n` install.sh and the compare script, the compose merge adds the new mount line. NOT run: the real server, docker, install.sh `--update` / `--all`, the Settings > Coins UI ( client code is unchanged, it still uses the same API ). The Windows server only needs the file in `static\config` ( it ships with the repo ). Push, run `tools\make-sha256sums.bat` ( coins.json is a new hashed file ), then `--update --all` once.

## Coins: ZMR price from NoirTrade, JSON path can pick a list item by key

- **What:** the ZMR coin now has a price source: `price_usd` = `https://noirtrade.com/api/v1/tickers` ( public, no key ), path `[ticker_id=ZMR_USDT].last_price`. USDT is taken as 1 USD. The endpoint returns a list, so `json_path_get` ( both servers ) got a new step `[key=text]` that picks the list item whose `key` equals `text`, used like the other steps ( `[ticker_id=ZMR_USDT].last_price`, also `[0]`, `[-1]`, `a.b[2].c` as before ). A string price is converted to a number by the existing code.
- **Verified:** `json_path_get` run on the ticker sample you pasted: `[ticker_id=ZMR_USDT].last_price` -> 0.562001, an unknown pair -> none, `[1]`, `[-1]`, `a.b[0].c`, `items[-1]` unchanged, `[x]` -> none; `py_compile` of both servers. NOT run against the live NoirTrade endpoint ( robots.txt blocks my fetch tool ) or in the dashboard. The server keeps its own saved coin JSON, so the new default only applies to a fresh config: in Settings > Coins set ZMR `"price_usd": {"url": "https://noirtrade.com/api/v1/tickers", "path": "[ticker_id=ZMR_USDT].last_price"}` ( or reset to the defaults ), then Refresh. NoirTrade is a thin market ( about $2.8K a day volume, bid 0.562 / ask 0.61 ) so the last price can jump.

## Update notes: the Windows agent runs as a service, run.bat is optional

- **What:** IMPORTANT-UPDATES.md ( Dec 18 entry ) and FEATURES.md now say the agent can run as a service ( `install-service.bat` ), that only the agent is the service, `run.bat` in a console is optional ( not both ), what the service scripts do ( incl. `kill-miners-fans.bat` ) and the no-visible-miner-console caveat. Docs only.
- **Verified:** text only; the service itself is still NOT tested on a real Windows rig. Run `tools\make-sha256sums.bat`.

## Windows agent: kill-miners-fans.bat for when the agent is not running

- **What:** new `rigcontrol_agent\windows\kill-miners-fans.bat`. It stops what an agent that is no longer running left behind: every program started from `miners\` and the fan curve daemon, deletes the PID files in `miner-control\pids` ( so a later agent start does not try to adopt them ) and sets the fans back to automatic with `py-nvtool.py --setfan 0`. It does not touch the agent or the service, needs no administrator, and refuses to run while the agent is running ( the agent would start the miners again 10 s later; use `kill-service.bat` or close the agent window ). `update.bat` downloads it, README line added.
- **Verified:** the batch file was written with labels/goto instead of `( )` blocks; NOT run anywhere ( no Windows in the sandbox ), the PowerShell process matching is the same as `kill-service.bat`. Run `tools\make-sha256sums.bat`, push, then `get-update.bat` / `update.bat` to get the file.

## Flightsheet builder: api flags of a template are checked one by one

- **What:** `knownMinerApiArgs` ( the template `api_args`, used for every known and template miner ) was all-or-nothing: if the args had any one of the flags, none of the template's flags were added, so `--ui-plain` in Args dropped `--api-port` too. It now splits `api_args` into flags with their values ( `--api-host %API_HOST%`, `--api-port %API_PORT%`, `--ui-plain`, `--api=%API_HOST%:%API_PORT%` ), leaves out only the flags the args already have ( whole word, `--flag value` or `--flag=value` ) and adds the rest; a flag that needs `%API_PORT%` is left out when the miner has no api port, the others are still added ( before: nothing ). Fixes the caveat of the wildrig-ng `--ui-plain` entry above. TEMPLATES.md and the template info text say so.
- **Verified:** the function run in node on 12 cases ( nothing in args; `--ui-plain` in args; `--api-port 4001`; both; `--api-port=4001`; `--api-port-x` not matching; host + port with one of them in args; `=` form; no api port ), `node --check`. Not run in a browser. Re-save and resend a flightsheet to rebuild its miner command. Ctrl+F5.

## Templates: wildrig-ng gets --ui-plain with its api flag

- **What:** the `wildrig-ng` template's `api_args` is now `--ui-plain --api-port %API_PORT%`, so the flightsheet builder adds `--ui-plain` to the miner command ( not to Args ) together with the api port. Plain console output is readable in the dashboard's miner log view and in `miner-control\logs\miner-<slot>.log`, the default status panel is not. Like the api port, it is not added when Args already has `--ui-plain` or `--api-port` ( the api flags are all-or-nothing ), so do not put them in Args.
- **Verified:** templates.json is valid JSON; not run in a browser. The server keeps its own copy of the templates: `--update --all` only adds missing keys and does not change a value you already have, so change `api_args` of wildrig-ng in Settings > Templates ( or edit it in the server's `templates.json` ), then re-save and resend the flightsheet. Run `tools\make-sha256sums.bat`.

## Dashboard: Install buttons of the Fan, Scheduler and Watchdog rows no longer trigger the miner-control install

- **What:** the Fan tab Install button said "No workers selected" even with a worker picked next to it or selected in the main list. The Fan, Scheduler and Watchdog install buttons share the CSS class `fs-install-service` with the three miner-control slot buttons ( cpu / gpu / aux ), and one global handler bound every `.fs-install-service` button to the miner-control install ( `fsInstallService( button.dataset.service )` ), which reads the Flightsheets "Apply to" list, not the one next to the button. So that handler alerted when the flightsheet list was empty, and when it was not empty it would have sent the miner-control installer with the service name `undefined` to the workers. The fan / scheduler / watchdog handler of the button ran as well. The global handlers ( install and remove ) now bind only buttons that have a `data-service` ( the miner-control ones ).
- **Verified:** reproduced in a simulated browser ( jsdom: loaded index.html + app.js, picked a worker in the Fan row, clicked Install: two "No workers selected" alerts from `fsInstallService` ); after the fix no alert and the fan install command is posted to `/command` for the picked worker with its `# APPLY_TO=` line. `node --check`. Not tried in a real browser. Ctrl+F5 after the update.

## Windows agent: install-service.bat downloads NSSM ( 2.24-101 pre-release ) when it is missing; get-update.bat check fixed

- **What:** `install-service.bat` no longer stops with "nssm.exe not found": it downloads `nssm-2.24-101-g897c7ad.zip` from nssm.cc ( the 2.24 release fails to start services on Windows 10 Creators Update and later ), checks its SHA1 against the one listed on nssm.cc/builds ( `ca2f6782...d11d`, a mismatch deletes the zip and stops ), extracts only `win64\nssm.exe` next to the script with `tar` and removes the zip and the folder. An existing `nssm.exe` ( agent folder, PATH, `C:\nssm` ) is used as before. Agent README and README-windows-services.txt updated. **Also fixed a bug in `get-update.bat`:** its SHA256 check was written inside nested `( )` blocks, where `%GOT%` and `%WANT%` are expanded before they are set, so the comparison was always empty = equal and the file was accepted without being verified. It now uses labels and goto, so the check runs for real ( mismatch aborts, SHA256SUMS missing or not listing update.bat only warns ). The other new .bat files were checked for the same pattern, none had it.
- **Verified:** read through only ( no Windows here ). The SHA1 was read from nssm.cc/builds. Not run: the download, `certutil`, `tar -xf` of one member, and the get-update.bat check. Run `tools\make-sha256sums.bat`.

## Windows agent: kill-service.bat ( stop everything, fans back to automatic )

- **What:** new `rigcontrol_agent/windows/kill-service.bat` ( administrator ): stops the `rigcontrol-agent` service, then force-stops every program started from the agent's `miners` folder, the fan curve process and any agent in a window, deletes the miner PID files, and runs `py-nvtool.py --setfan 0` so the fans are on automatic control again ( the fan curve is killed, not stopped with Ctrl+C, so it can not reset them itself ). It also disables the service ( `sc config rigcontrol-agent start= disabled` ) so it does not start at boot; to use it again run the new `start-service.bat` ( administrator: `sc config rigcontrol-agent start= auto`, then `net start rigcontrol-agent`, it needs the service to be installed ), the saved state is not changed so the slots that were running start again. `start-service.bat` is in the update.bat download list too. Not run, no Windows here. In the update.bat download list, documented next to the service scripts.
- **Verified:** read through only ( no Windows here ). Not run: the process matching, `--setfan 0` from the script, and the default miners folder only ( `RIGCONTROL_MINERS_DIR` outside the agent folder is not covered ). Run `tools\make-sha256sums.bat`.

## Windows agent: optional Windows service ( install-service.bat / remove-service.bat )

- **What:** `rigcontrol_agent/windows/install-service.bat` installs only the agent as the service `rigcontrol-agent` with NSSM ( administrator, `nssm.exe` in the agent folder / `C:\nssm` / PATH, the `.venv` from `run.bat` ): starts at boot, restarts 5 s after the agent exits or crashes ( throttle 10 s ), stop method Ctrl+C with 15 s, stdout and stderr to `logs\agent.log` rotated at 5 MB, `PYTHONUNBUFFERED`. `remove-service.bat` removes it. `update.bat` now stops the service before updating ( aborts when it can not, run as administrator ) and starts it again instead of opening `run.bat` ( `--no-start` prints `net start rigcontrol-agent` ); both bat files are in its download list. Docs: agent README section "Windows worker - run as a service" and README-windows-services.txt. Miners and the fan curve stay started by the agent.
- **Verified:** the .bat files and the update.bat change were only read through ( no Windows, no NSSM here ), the label structure of update.bat was rechecked. NOT run: install / remove, restart on a crash, log rotation, the graceful miner stop and console read from inside a service ( a service has no desktop, miner consoles are invisible ), NvAPI core offset from a service, and whether stopping the service also stops the miners ( NSSM kills the child process tree ). Run `tools\make-sha256sums.bat`.

## IMPORTANT-UPDATES / FEATURES: the Windows agent accepts the Fan tab and Apply OC like the Ubuntu agents

- **What:** the Dec 18 note in IMPORTANT-UPDATES.md is reworded to say the Windows agent now accepts the Fan tab ( Install, Remove, Send it with a default only, Load from worker, service log, APPLY_FANS ) and Apply OC the same as the Ubuntu agents, with the fan curve as its own agent-managed process and the `miner-control` / `fan` folders; new line in FEATURES.md.
- **Verified:** text only.

## Windows fan curve: applying a curve installs it when it was not installed yet

- **What:** sending a fan curve ( or a flightsheet with APPLY_FANS ) to a Windows worker where Install was never used only logged "the fan curve is not installed - use Install ... apply again". On Windows "installed" only means the agent runs the curve ( the files come with the agent update ), so applying a curve now marks it installed, saves the curve and starts it. A fixed percent never needed it. Remove still turns it off.
- **Verified:** sandbox test with a stub daemon: a fresh setup, apply of the default curve: installed, curve saved, running. `py_compile`. Not run on Windows.

## Fan tab: Send it works with only a default fan value

- **What:** Send it refused with "Add at least one algo row" when only the default fan value was set. It now sends when there is at least one algo row or a default value ( the generated `gpu_apply_fans.sh` then has just the default `*)` block, every algo uses it ). Same for sending checked saved profiles: a worker whose profiles have no rows but a default value gets the command; the "no rows" message only shows when there is neither.
- **Verified:** `node --check`; the script the tab builds with no rows `bash -n` ok and the Windows agent's parser reads it ( `{'*': ('curve', '30:30,65:100')}` ). Not run in a browser. Ctrl+F5 after the update.

## rigcontrol_agent README: get-update.bat in Windows worker - update

- **What:** the Windows worker update steps now start with the `get-update.bat` curl block ( download it, run `.\get-update.bat`, then `.\update.bat` ) and say to run it before every update; the `update.bat.new` note points to it.
- **Verified:** text only.

## Windows agent: get-update.bat ( fetches the newest update.bat first )

- **What:** new `rigcontrol_agent/windows/get-update.bat`. A newer `update.bat` was only saved as `update.bat.new` ( the running file can not replace itself ), so changes to update.bat itself needed a second run. Run `get-update.bat` first: it downloads the newest `update.bat` from GitHub, checks it against SHA256SUMS ( aborts on a mismatch, warns when SHA256SUMS is not reachable or does not list it ) and replaces `update.bat`, then run `update.bat`. It is not part of the update.bat download list, copy it once ( or `curl.exe -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/windows/get-update.bat -o get-update.bat` ).
- **Verified:** read through only, no Windows in the sandbox. Run `tools\make-sha256sums.bat` before pushing ( the new file is hashed ), push first, the download comes from GitHub.

## Windows agent: miner control moved into a `miner-control` folder

- **What:** `rigcontrol_miner_control_win.py` is now `rigcontrol_agent/windows/miner-control/rigcontrol_miner_control_win.py`, and the files it keeps moved with it into the agent's `miner-control` folder: `rig-cpu.json` / `rig-gpu.json` / `rig-aux.json`, `miner_control_state.json`, `gpu_apply_ocs.sh`, `pids\` ( also the fan curve PID ) and `logs\` ( `miner-<slot>.log` with `MINER_CONSOLE=0` ). `miners\` ( the downloaded miners ) and `py-nvtool.py` stay in the agent folder, the fan files stay in `fan\`. The first start of the new module moves the old files from the agent folder over ( only when the new place has none ), so an existing worker keeps its flightsheets, desired state and PID files. The agent, the telemetry and the fan module add the folder to the import path. `update.bat` downloads the module into `miner-control` ( checked against SHA256SUMS ), copies `fan` and `miner-control` with one shared routine, skips stale flat copies in its update folder and deletes the old copies from the agent folder. If the module was already copied into `rigcontrol_agent/windows` of your repo, run `remove-old-miner-control-file.bat` once ( deletes itself ).
- **Verified:** sandbox: the layout and migration in a fake agent folder ( rig file, state, OC script, PID and miner log moved, an unrelated log left ), imports from the subfolder, the fan module with it, `py_compile` of all changed files; `update.bat` only read through ( no Windows ). I also fixed a duplicated section I had introduced into `update.bat` while editing it, the final file was reread. Run `tools\make-sha256sums.bat`.

## Windows agent: fan curve ( Fan tab ), started and stopped by the agent

- **What:** the Fan tab now works on Windows workers. `rigcontrol_agent/windows/fan/rigcontrol_fan_curve_win.py` is the Windows copy of the Linux `fan_curve.py` ( same curve code; only the default py-nvtool path and Ctrl+Break handling differ; GPU passthrough detection is Linux only, it finds nothing on Windows ). It runs as its own process, not inside the agent, and `fan/rigcontrol_fan_control_win.py` starts, stops and restarts it ( no Windows service, no scheduled task: the agent starts it at agent start when it was installed, keeps a running one across an agent restart, restarts it 5 s after an exit, stops it with Ctrl+C so the fans go back to automatic ). All fan files are in the `fan` folder of the agent ( the two python files, `fan_curve.json`, `gpu_apply_fans.sh`, `fan-curve.log` ), `py-nvtool.py` stays in the agent folder. Its output goes to `fan\fan-curve.log` ( follow it with `Get-Content fan\fan-curve.log -Wait`, the dashboard's fan service log view shows its tail ). The dashboard's commands are answered by the agent: **Install** ( curve optional ), **Remove**, the Fan tab apply ( saves `fan\gpu_apply_fans.sh`, applies the fan service settings from the sed lines to `fan\fan_curve.json` and restarts the curve when they changed, then applies the algo ), Load from worker ( a synthetic `fan-curve.service` text with the settings and curve ), and the fan service log. A flightsheet with **APPLY_FANS** applies the algo's fan setting before the miner starts ( `FAN_ALGO` / ALGO, like Ubuntu ): a percent stops the curve and sets the fans with py-nvtool `--setfan`, a curve is saved and the curve restarted when it changed. `update.bat` downloads the two files into `fan` ( checked against SHA256SUMS ) and removes copies of them from the agent folder. If the two files were already copied into `rigcontrol_agent/windows` of your repo, run `remove-old-fan-files.bat` once ( deletes itself ).
- **Verified:** sandbox test with a stub daemon and stub py-nvtool using the script the Fan tab generates ( install with a curve, load settings, script + service settings + apply, percent stops the curve, unknown algo uses the default, log tail, remove ), `py_compile`, daemon `--help`. NOT run on Windows or with real fans: the real daemon on NVML / Windows, the hidden console + Ctrl+C stop, and the fan reset to automatic on exit. Run `tools\make-sha256sums.bat`; new files: the two in `rigcontrol_agent/windows/fan`.

## Windows miner control: Apply OC ( apply_oc <algo> ) with the dashboard's OC script

- **What:** the Windows agent now catches the `gpu_apply_ocs.sh` command the Overclocking tab sends ( the same command Ubuntu workers get ) and keeps it as `gpu_apply_ocs.sh` in the agent folder ( the Logs / Config view `cat /usr/local/bin/gpu_apply_ocs.sh` shows it ). A flightsheet with **Apply OC** ( `apply_oc` ) on gpu / aux slots then applies the algo's profile before every miner start, algo = the flightsheet `OC_ALGO` ( `mc_oc_algo` ), else its ALGO, like miner-control on Ubuntu. The profile ( lock core / mem, core / mem offset, power limit ) is read from the script's case block and applied to every NVIDIA GPU with py-nvtool in the same order as the script ( mem, mem offset, core, core offset, power limit ), empty values are skipped, a failing step is logged as `[OC] WARNING ...` and the rest still runs. A miner kept across an agent restart is not re-overclocked. Algo not in the script, no script yet, or no py-nvtool: logged and skipped, the miner still starts.
- **Verified:** sandbox test with the script the dashboard generates ( taken from `app.js`: saved, parsed, multi algo `a|b)` patterns, empty values skipped, unknown algo, a refused offset on one GPU logged and the rest applied ) using stub `py-nvtool` / `nvidia-smi`, `py_compile`. Not run on Windows or a real GPU; the offsets rely on py-nvtool, which the user's `gpu_reset()` test showed working there. Send the OC script from the Overclocking tab to the Windows worker once ( after the agent update ), then the flightsheet with Apply OC.

## Windows miner control: restarting the agent keeps the running miners

- **What:** at agent start a miner of the earlier agent run that is still running ( PID file, and the program is inside the `miners` folder ) used to be stopped and started again. It is now kept: the agent takes it over, watches it by PID, and stop / restart / flightsheet apply / the 10 second restart after an exit work on it as before. Only at agent start; a stopped miner stays stopped, a missing or foreign PID falls back to the old behavior ( stop leftovers, start a new one ). `update.bat` stops only the agent processes ( not the miner consoles ), so an update no longer interrupts mining.
- **Verified:** sandbox test with a fake miner started by an "earlier run": kept ( same PID, supervised ), then stopped gracefully through the agent. `py_compile`. Not run on Windows: a real miner console surviving the agent stop, and the Windows PID checks.

## Windows telemetry: a GPU whose NVML core offset is unsupported is not asked again

- **What:** NVML was asked for the core offset on every poll and answered NOT_SUPPORTED each time before NvAPI was used. A GPU that answers NOT_SUPPORTED is now remembered and goes straight to NvAPI ( the NvAPI struct version that worked was already remembered ). Per GPU, until the agent restarts.
- **Verified:** `py_compile` only. NvAPI read confirmed on the user's Windows rig ( GPU 0 +200 ).

## Windows telemetry: core offset read through NvAPI when NVML does not support it

- **What:** on most Windows drivers `nvmlDeviceGetGpcClkVfOffset` answers NOT_SUPPORTED, so the Core Offset column stayed `--`. For the GPUs NVML gave no offset for, the agent now reads it through `nvapi64.dll` ( `NvAPI_GPU_GetPstates20`, the graphics clock delta of the highest performance state, kHz to MHz ), matching GPUs to nvidia-smi indexes by PCI bus number. NVML is still tried first. The agent console logs once: `[Telemetry] core offset: NvAPI loaded ...`, or why it could not ( missing function, `NvAPI_GPU_GetPstates20 returned <rc>`, e.g. -9 = struct version not accepted ).
- **Verified:** only the parsing and the bus matching, with a fake NvAPI in the sandbox ( `py_compile` too ). The NvAPI struct layout ( version 2, size 7416, 44 byte clock entries ) is from memory of the public headers and NOT run against a real driver, so it may need adjusting from the log line. Memory offset is not read ( the dashboard has no field for it ). Note: py-nvtool uses the same NVML offset calls, so `--setcoreoffset` / `--setmemoffset` ( and the reset_oc offset step ) are likely unsupported on Windows too.

## IMPORTANT-UPDATES: "Windows agent finally gets miner control"

- **What:** new Dec 18 entry at the top of IMPORTANT-UPDATES.md with that headline, the Windows miner control summary, the GitHub digest and Args notes, and what to update ( server, Windows workers, Ubuntu workers ).
- **Verified:** text only.

## Windows update.bat: stops the agent for real, and says so when it can't

- **What:** the stop step killed the matching python processes once, with no output and no check, so a process it could not stop ( for example an agent started as administrator while update.bat was not ) kept running the old code. It now also closes the `run.bat` window of this folder, tries up to 6 times, prints each process it stopped or could not stop ( with the reason ), and if the agent is still there it stops with an error before copying anything. Miner consoles are not touched ( no `/T` ).
- **Verified:** `update.bat` was only read through, not run: no Windows or PowerShell in the sandbox. A newer update.bat is saved as `update.bat.new`, so `move /y update.bat.new update.bat` and run it again.

## Windows agent: dashboard Logs / Config calls are answered with Windows equivalents

- **What:** the dashboard sends Ubuntu commands for its Logs and Config views; on a Windows worker they did nothing useful. The agent now answers them itself ( after the signature check, before `rigcontrol_cmd.bat` ): `tail -n N /run/rigcontrol/<cpu|gpu|aux>_miner.log` = the last N lines of the miner's console screen buffer ( a short helper attaches to the miner's console, the window can stay minimized; with `MINER_CONSOLE=0` the `logs\miner-<slot>.log` file ), `journalctl -u rigcontrol-agent.service` = the agent's own log ( last 3000 lines kept in memory since the agent started ), `journalctl -u miner-control_<slot>` = its `[MinerControl]` lines, `cat /etc/rigcontrol/rig-<slot>.json` and `rigcontrol-agent.conf` = the files in the agent folder, `df -h` = PowerShell drive list, `ps -eo ...` = top processes by CPU. Ubuntu-only things ( watchdog, fan-curve, systemd unit files, miner-control.conf ) answer "not available on Windows".
- **Verified:** sandbox test of the command translation with stubs ( all patterns above, non-matching commands fall through ), `py_compile`. NOT run on Windows: the console-buffer read ( AttachConsole / ReadConsoleOutputCharacter ) and the PowerShell `df` / `ps` replacements. Needs a restart of the agent.

## Miner downloads (Windows and Ubuntu): GitHub release digest first, checksum link as backup

- **What:** every miner download from a GitHub release link is checked against the `digest` ( `sha256:<hex>` ) GitHub lists for the asset ( api.github.com `releases/tags/<tag>` ), before extracting ( `>> FAILED SHA <<` on mismatch ). No template field needed. `install_sha256_url` / `install_sha256_url_windows` is the backup when the digest is not available ( non-GitHub link like Gitlab, rate limit, no digest on the asset ). Windows agent: new in `rigcontrol_miner_control_win.py`. Ubuntu miner-control already read the digest, but only when the flightsheet had no checksum link, and never fell back to it; now the digest is tried first and the checksum link is the backup ( `lib/01-miner_install.sh` and its copy in `write-script-files.sh` ). `MINER_SHA256_REQUIRE` and the failure handling are unchanged. With nothing to check against the miner installs unverified with a warning.
- **Verified:** Windows: sandbox test with a mocked api response ( match, mismatch, no digest with and without the checksum link ), `node --check`, `py_compile`, templates.json valid. Ubuntu: `bash -n` on both files only, the new order was not run against the real GitHub API or on a worker.

## Windows miner control: %WALLET% and the other command tokens are replaced

- **What:** the Windows agent only replaced `%WORKER_NAME%`, so a flightsheet command went to the miner with a literal `--user %WALLET%` (pool: "invalid wallet"). It now resolves the same tokens as miner-control on Ubuntu: `%WALLET%` (wallet template with `%WALLET%`/`%WAL%` replaced by the wallet address, `%WORKER_NAME%` inside it too), `%WAL%`, `%PASS%`, `%URL%`, `%URL%[n]`, `%ALGO%`, up to 5 passes.
- **Verified:** sandbox test with a sample flightsheet (wallet, worker name, two pool urls, pass, algo all resolved), `py_compile`. Not run on Windows or against a real pool.

## Flightsheet: the api flag is never added to Args (custom miners too)

- **What:** Args are only what the user types. Removed the last place that appended the template api flag (e.g. `--api-port 4000`) to `user_config`: custom miners whose name matches a template.
- **Verified:** `node --check static/js/app.js`. Not run in a browser. Custom miners that relied on this to get the api flag must now put it in Args themselves.

## Flightsheet: the template api flag stays out of the args of built-in miners

**What:** for the built-in known miners ( wildrig-ng, wildrig-multi, gminer, rigel, ... ) the api flag of the template ( `--api-port 4000` ) is no longer written into `user_config` / the Args box, it is only in `miner_command`, which is what the workers run. This reverses the earlier "api flags in user_config for all known miners" change. Flightsheets saved before this still have the flag in their args ( it is kept as saved ): delete it from the Args box and save again. Custom miners that match a template are unchanged.
**Verified:** `node --check` only; not tried in the browser.

## Flightsheet: the args saved in the miner configuration now update `tpl_args` in the raw content

**What:** for a template miner ( `tpl_miner` ) the Args box of the miner configuration was saved to `user_config` and into the `miner_command`, but `miner_config.tpl_args` in the raw content kept the old value from the saved flightsheet, and when the flightsheet is loaded again `tpl_args` is read before `user_config`, so the old args came back. `tpl_args` is now written with the same args text ( set to `""` when the args are emptied and the key was there ).
**Verified:** `node --check` only; not tried in the browser. Flightsheets saved before this keep their old `tpl_args` until they are saved again.

## Windows miner control: %CPU_THREADS% and %CPU_AFFINITY% like the Ubuntu miner-control

**What:** the Windows agent now fills the two tokens the way `lib/03-cpu_threads.sh` does on Ubuntu: `%CPU_THREADS%` is all threads minus one ( it was all threads ), `%CPU_AFFINITY%` is `--cpu-affinity=<mask>` with core 1 left out ( 31 / 23 threads ) only for xmrig and rabid-miner-cpu on a 32 or 24 thread CPU ( for example `0xFFFFFFFD` on 32 ), and empty on every other CPU.
**Verified:** the command line built for 32, 24, 16 and 1 threads in the sandbox ( the masks match the Ubuntu script ). NOT run on Windows. Note: a CPU with more than 64 logical processors uses Windows processor groups, not handled.

## Windows GPU reset: py-nvtool driver errors are caught, its output is logged

**What:** py-nvtool prints a driver error as `SET ... [error]` and still exits 0, so the reset only looked at the exit code and a refused step counted as success ( found when your first test run showed 0 warnings and no output ). The reset now logs what py-nvtool printed and treats a `SET ... [error]` line as a failed step: a refused offset reset aborts the whole reset as intended, a refused clock, fan or power limit step is a `[GPU-RESET] WARNING` and the reset goes on.
**Verified:** in the Linux sandbox with a stub py-nvtool that prints `[Not Supported]` and exits 0: the offset step aborted the reset, and with the error removed the reset ran to the end with 0 warnings. NOT re-run on the real GPU yet ( your first run was before this change ).

## Windows agent update.bat also downloads py-nvtool.py

**What:** `update.bat` downloads the RigControl `py-nvtool/py-nvtool.py` from GitHub into the agent folder with the other files ( checked against its line in `SHA256SUMS`, the same rules as the other files: a mismatch stops the update before anything is copied ), so the GPU reset finds it without a manual download. An older `py-nvtool.py` in the folder is saved in the backup folder first. `:verify` takes an optional second argument, the path as listed in `SHA256SUMS`.
**Verified:** batch syntax checked by reading only, NOT run ( no Windows here ). Rerun `tools\make-sha256sums.bat` before pushing ( `update.bat` changed ), and push first: the update downloads from GitHub.

## Windows agent: how to get py-nvtool ( notes only )

**What:** README-windows-services.txt now says how to put py-nvtool on a Windows worker: the RigControl `py-nvtool.py` ( standard library only, it loads `nvml.dll` itself ) goes into the agent folder with a PowerShell download that checks it against `SHA256SUMS`, plus a test call; the agent's GPU reset already looks there ( or at `PY_NVTOOL_PATH` ). No code changed.
**Not verified:** the PowerShell lines were not run ( no PowerShell here ), `py-nvtool.py` was not run on Windows, and NVML fan control on a Windows driver is untested.

## rabid-miner-cpu: Windows download in the miner template

**What:** the `rabid-miner-cpu` known miner template has `install_url_windows` = `https://gitlab.com/api/v4/projects/81073769/packages/generic/rabid-miner-cpu/v%VERSION%/rabid-miner-cpu-%VERSION%-windows-x64.zip` ( your 6.27.3-rabid link with `%VERSION%` ), `install_sha256_url_windows` = `%INSTALL_URL%.sha256` ( the `.sha256` link you gave, so the Windows agent verifies the download ) and `bin_windows` = `rabid-miner-cpu.exe` ( the name the agent telemetry already looks for; I did not open the zip to check ).
**Verified:** `templates.json` parses; the zip and the checksum file were not downloaded here. Not run on Windows. Update the templates on the server with `--update --all` ( adds the new fields to your existing miners, your values are kept ) or add the fields in Settings > Templates.

## wildrig-ng: Windows download in the miner template

**What:** the `wildrig-ng` known miner template has `install_url_windows` = `https://github.com/andru-kun/wildrig-ng/releases/download/%VERSION%/wildrig-ng-windows-%VERSION%.zip` ( the 1.0.13 link you gave, with `%VERSION%` ), and its template version is now `1.0.13` ( was `1.0.12`, only the fallback / default version, the Linux install still uses the latest release or the version of the flightsheet ). The Windows exe is `wildrig-ng.exe` ( `bin_windows`, confirmed by you ). No checksum link ( GitHub does not publish one for it ), so the Windows agent logs that the download is not verified. Flightsheets for the built in miners ( not only the template-only ones ) now also get `install_url_windows` / `install_sha256_url_windows` / `bin_windows` from the template when it has them.
**Verified:** `templates.json` parses and `node --check` only; the zip was not downloaded here ( the exe name is the one you confirmed ). Not run on Windows. Update the templates on the server with `--update --all` ( adds the new fields to your existing miners, your own values are kept, so the template version stays as you have it ) or add the fields in Settings > Templates.

## Windows GPU reset: a failed offset reset aborts the reset

**What:** if resetting the core or mem clock offset of a GPU fails, the Windows agent's GPU reset stops there with `[GPU-RESET] WARNING ... reset ABORTED`: the locked clocks, fans and power limit are not touched ( on that GPU or the ones after it ), so the clocks are never unlocked with an offset still applied. A missing py-nvtool is not a failure, the offset step is just skipped as before. The later steps still never abort the reset.
**Verified:** in the Linux sandbox with a stub py-nvtool that fails `--setmemoffset`: the sequence stopped after the offset calls with the warning. NOT run on Windows or a real GPU.

## Windows GPU reset: power limit as the last step

**What:** the Windows agent's GPU reset ( flightsheet `reset_oc` true ) has a 4th and last step, after the fans: the power limit goes back to the card's default ( `py-nvtool --setpl 0`, or without py-nvtool the default read from `nvidia-smi` and set with `nvidia-smi -pl` ), or to the watts of the flightsheet's `mc_reset_power_limit` when it has one ( a number above 1 ). Like the other steps it is logged and never fatal.
**Verified:** in the Linux sandbox with stub nvidia-smi / py-nvtool, the three paths ( py-nvtool default, flightsheet watts, nvidia-smi default ). NOT run on Windows or a real GPU.

## Windows miner control: GPU reset for flightsheets with reset_oc true

**What:** when a flightsheet has `reset_oc` true, the Windows agent resets the NVIDIA GPUs after that flightsheet's miner has been stopped ( gpu and aux slots, only when a miner was really running, so a repeated stop does not reset again ), in the same order as the Ubuntu reset: 1. core and mem clock offsets to 0, 2. locked core and mem clocks to default, 3. static fan settings back to automatic ( `--setfan 0` ). Every step is its own call with a 15 s limit and is never fatal: a failing step is logged as `[GPU-RESET] WARNING` and the next one still runs, a missing nvidia-smi or no GPU is logged and ignored. Offsets and fans use py-nvtool ( `py-nvtool.py` in the agent folder, or `PY_NVTOOL_PATH` in `rigcontrol_agent.conf`, or on the PATH ); without it only the locked clocks are reset ( `nvidia-smi -rgc` / `-rmc` ) and the other two steps are logged as skipped. The `reset_oc` value used is the one of the flightsheet the miner was started with, so a restart for a new flightsheet resets for the old one. The power limit is not touched.
**Verified:** in the Linux sandbox with stub `nvidia-smi` and py-nvtool: the call order per GPU, a failing call ( logged, the rest ran ), the no py-nvtool path, the reset running once for two stops in a row. NOT run on Windows or on a real GPU ( the agent needs to run as administrator for the driver to accept it ). The Ubuntu reset script is unchanged.

## Windows miner control: PID file and a graceful stop like miner-control

**What:** the Windows agent saves each miner's PID in `pids\<slot>_miner.pid` ( removed when the miner ends ) and stops it in the same order as miner-control on Ubuntu: Ctrl+C is sent to the miner ( a short helper process attaches to the miner's console and sends `CTRL_C_EVENT`, the agent's own console is not touched ), the miner gets 10 s to close on its own, then it is killed with its child processes ( `taskkill /T /F` ), the result is checked, retried once after 5 s and the PID file removed. A miner of an earlier agent run that is still alive ( the PID file, and only when it is a program from the `miners` folder ) is stopped the same way before a new one starts.
**Verified:** in the Linux sandbox with SIGINT in place of the Windows Ctrl+C: a miner that handles Ctrl+C was stopped after 1 s, one that ignores it was killed after the 3 s test wait, the PID files were created and removed, no miner was left running. NOT run on Windows: the console attach / `CTRL_C_EVENT` helper, `taskkill`, the minimized console window.

## Windows agent: built in miner control ( flightsheets, miner downloads, start / stop )

**What:** the Windows agent can run the miners itself, no NSSM services. A flightsheet sent from the dashboard ( the same `tee /etc/rigcontrol/rig-<slot>.json ... EOF` + restart command the Ubuntu workers get ) is recognized by the agent, saved as `rig-cpu.json` / `rig-gpu.json` / `rig-aux.json` in the agent folder, and the miner is downloaded into the agent folder's `\miners\<name>\<version>` folder ( new `rigcontrol_miner_control_win.py` ), verified against the sha256 of the checksum link when there is one ( mismatch = `>> FAILED SHA <<`, nothing installed ), started with the flightsheet's `miner_command` ( `%WORKER_NAME%`, `%CPU_THREADS%` filled ) and kept running ( started again 10 s after it exits ). `cpu` / `gpu` / `aux` `.start` / `.stop` / `.restart` use it for a slot that has had a flightsheet from this agent ( other slots keep using the old service commands ), a slot that was running is started when the agent starts, and the telemetry reports the slot as the cpu / gpu / aux service state.
**Miners run as their own process in a visible console window, minimized by default** ( `MINER_CONSOLE`, `MINER_MINIMIZED` in `rigcontrol_agent.conf`; `MINER_CONSOLE=0` runs hidden and writes `logs\miner-<slot>.log`, needed when the agent runs as a Windows service ), so the telemetry finds them by process name; the flightsheet's `api_host` / `api_port` are exported as `<MINER>_API_HOST` / `_API_PORT` for the telemetry.
**Templates:** known miner templates get optional `install_url_windows`, `install_sha256_url_windows` and `bin_windows`; they are checked in Settings > Templates and copied into the flightsheet when it is saved ( `%VERSION%` and `%INSTALL_URL%` work like the Linux fields ). A flightsheet without `install_url_windows` is saved but the miner is not started ( the agent log says so ). `update.bat` now downloads the new file too.
**Not included yet:** overclocks, fans, the scheduler and the other miner-control features of the Ubuntu workers; `.7z` miner downloads.
**Verified:** in the Linux sandbox with a fake miner: flightsheet parsing, download, sha256 match / mismatch, extract, start with the command line, stop, start again, no re-download of an installed version, the api environment variables; `py_compile` of the agent and telemetry, `node --check` of app.js. NOT run on Windows ( the console window, minimized start, taskkill, STARTUPINFO ), not with a real miner, not through MQTT. Rerun `tools\make-sha256sums.bat` ( new file ) before pushing.

## Coin numbers arrive with the websocket connection

**What:** the server sends the coin numbers to a dashboard right when its websocket connects ( before the worker snapshot ), so the earnings panels no longer wait for the separate page request; the earnings then show as soon as the workers' hashrates are in the first snapshot. With Full refresh on those are already fresh; with it off the workers answer the first refresh in about the WS Push Min Interval ( 1.2 s ). The page still reloads the numbers every minute.
**Verified:** both servers parse, `node --check` only; the timing was not measured on a real server.

## Feature notes updated

**What:** FEATURES.md no longer has the "offline ping is intentionally just a ping" note, and has two new Server entries: the coin earnings panels ( Settings > Coins ) and the full refresh option.
**Verified:** read back; no code changed.

## Full refresh option ( on by default ), the offline ping is off while it is on

**What:** the Refresh group in Settings > Server has a **Full refresh** checkbox, checked by default. While it is on and no dashboard is open, the server asks every worker for a full report each Normal Interval ( the same refresh a dashboard gets ) instead of the lightweight offline ping, so the data is already there when a dashboard opens ( and the coin earnings can show at once ). The Offline Ping ( s ) box is greyed out while it is checked; unchecking it brings the old behaviour back ( offline ping only when a notification channel is on ). A dashboard that is open is refreshed as before. Saved with the Save button ( `POST /api/set-full-refresh`, kept as `full_refresh` in `rigcontrol_config.json` ) on both servers.
**Note:** with it on the workers report every Normal Interval around the clock, so there is more MQTT and worker load than with the hourly offline ping; uncheck it to go back.
**Verified:** both servers parse and `node --check` only; not run against real workers or a running server.

## Settings tabs: Agent before Server, Browser after it

**What:** the Settings main tabs are now Docs, Templates, Coins, Miner Versions, Agent, Server, Browser.
**Verified:** order checked in the HTML; not opened in a browser.

## Browser settings tab moved before Server

**What:** the Settings main tabs are now Docs, Templates, Coins, Agent, Miner Versions, Browser, Server.
**Verified:** order checked in the HTML; not opened in a browser.

## Coins is a main Settings tab after Templates

**What:** the Coins tab moved from the Server sub-tabs to the main Settings tabs, right after Templates. Nothing in it changed.
**Verified:** `node --check` only; not opened in a browser.

## Info panel titles default to top

**What:** the built-in default for the info panel Title setting is now Top ( was Bottom ), so a browser with no saved setting and a theme without `infoPanelTitle` shows the title above the value. A saved choice is kept.
**Verified:** `node --check` only; not opened in a browser.

## Themes: info panel titles on top

**What:** every file in `themes/` now sets `"infoPanelTitle": "top"` ( the title above the value in each info panel ); the two themes that had `bottom` were changed to `top` as well. Loading a theme applies it; the Title option in the Info panels settings still changes it per user.
**Verified:** all theme files still parse as JSON; not loaded in a browser. Update the themes on the server with `--update --themes` ( or re-import ).

## Coin earnings show up sooner after the server starts

**What:** the server waited 25 s after starting before its first fetch of the coin numbers ( now 3 s ), and the page only asked again every 60 s, so a dashboard opened right after a server start could wait up to a minute for the earnings. While any coin has no numbers yet the page now asks again every 5 s ( up to a minute ). Once the server has fetched them ( every 10 min after that ) they are there at once; the earnings still need the workers' hashrates, which arrive with the first worker data.
**Verified:** both servers parse, `node --check` only; the timing was not measured on a real server.

## Overview: Earnings - profit / month, CPU coins first

**What:** a second `Earnings - profit / month` panel ( 30 days ) follows the day one at the end of the second info row, and the per-coin day panels list the CPU coins ( ZMR ) before the GPU coins ( PRL ).
**Verified:** `node --check` only; not opened in a browser.

## Overview: no line under the info panels, second row for the panels after GPU Watts

**What:** the divider line under the info panels ( the header bar's bottom border ) is removed, and on the overview the panels after GPU Watts ( mining algos, efficiency, the coin panels ) start a second row of info panels; the first row keeps Workers, GPU, Docker, the services panels and GPU Watts. Other tabs are unchanged apart from the line.
**Verified:** `node --check` only; not opened in a browser. If a different line was meant ( for example the one above the panels ) tell me which.

## Overview earnings - profit panel is last

**What:** the `earnings - profit / day` panel is now the last coin panel on the overview, after the per-coin panels.
**Verified:** `node --check` only.

## Overview all coins panel: one row, earnings - profit

**What:** the first overview coin panel is a single row of USD, `earnings - profit` for the day ( for example `$5.05 - $3.90` ), labelled `Earnings - profit / day`; `--` for a part that is not available yet.
**Verified:** `node --check` only.

## Overview info panels back to the original layout

**What:** Workers, GPU, Docker, CPU Services, GPU Services, AUX Services and GPU Watts are separate panels again, as before the combining and the extra rows ( the GPU Watts electricity rows are removed ). The per-coin profit panels on the overview and the coin panels on the GPUs / CPUs tabs are kept.
**Verified:** `node --check` only; not opened in a browser.

## Services and GPU Watts panels without a bottom title

**What:** the overview Services panel and the GPU Watts panel no longer have a title line at the bottom; the GPU Watts panel's first row is now named `GPU Watts` ( then kWh/day, Cost/day ).
**Verified:** `node --check` only.

## Services panel title moved to the last row

**What:** the overview Services panel ( CPU / GPU / AUX rows ) now has its "Services" label at the bottom, like the other panels.
**Verified:** `node --check` only.

## GPU Watts panel: Watts, kWh, cost, then GPU

**What:** the overview GPU Watts panel has three two-column rows ( Watts, kWh/day, Cost/day, name left and number right ) and the label `GPU` at the bottom. Cost shows `--` until Electricity ( USD per kWh ) is set in Settings > Server > Coins.
**Verified:** `node --check` only; not opened in a browser.

## Overview: Workers / GPU / Docker in one info panel, CPU / GPU / AUX services in another

**What:** the overview info panels Workers, GPU and Docker are now one panel with three rows ( name on the left, number on the right, Workers on top, then GPU, then Docker ), and CPU Services, GPU Services and AUX Services are one panel with three rows ( CPU, GPU, AUX ) under a "Services" label. The tooltips ( running containers, active AUX service, mining / active ) are on the rows. The Info panels hide options still work per row; a panel disappears when all its rows are hidden. GPU Watts, algos, efficiency and the coin panels are unchanged.
**Verified:** `node --check` only; not opened in a browser.

## CPU dropdown + watts box + Apply in Settings > Server > Coins

**What:** above the CPU watts JSON there is a CPU dropdown ( CPU models your workers report plus the ones already in the list ), a Watts box and an **Apply** button: pick a CPU, type the watts ( the box shows the current value ), Apply writes it into the list and saves. The JSON box still works for editing by hand.
**Verified:** `node --check` only; not opened in a browser.

## Coin panel rows are two columns

**What:** in the coin panels ( GPUs / CPUs tabs ) and the All coins totals, each of the three lines is now two columns: the coin amount, kWh or the word `profit` / `revenue` on the left, the USD value on the right ( the USD is no longer in brackets ).
**Verified:** `node --check` only; not opened in a browser.

## Overview: slim per-coin day panels and an all coins panel

**What:** the overview ( and the other tabs that keep the normal panels ) show, at the end of the row, an **All coins / day** panel first ( Earnings on the top row, Profit under it, both USD, profit = earnings minus power cost, `--` until prices and the electricity price are set ), then one slim panel per coin being mined by the selected workers: coins per day on the left, USD on the right, `<coin> / day` at the bottom. The GPUs / CPUs tabs keep the three-row Day / Week / Month panels.
**Verified:** `node --check` only; not opened in a browser.

## Coin info panels are three levels: coins, power, profit

**What:** each Day / Week / Month coin panel on the GPUs and CPUs tabs now has three lines and the coin name at the bottom: line 1 the coins per period ( USD in brackets with a price ), line 2 the power used in kWh ( cost in brackets when an electricity price is set ), line 3 the profit ( coin value minus power cost, `--` until the coin has a price and the electricity price is set ). Power is counted from the selected workers actively mining that coin's algorithm: CPU workers use the CPU watts settings, GPU workers use their live GPU power. This replaces the separate CPU power panels from the previous entry. Hover a panel for the per-worker watts.
**Verified:** `node --check` only; not opened in a browser or run on real workers.

## CPU watts and a power panel on the CPUs tab

**What:** Settings > Server > Coins has a **CPU watts** box ( `{ "Ryzen 9 5950X": 105 }`: text matched inside the worker's reported CPU name, case ignored, longest match wins ), a **Default CPU watts** for CPUs not listed, and **Electricity ( USD per kWh )**. On the CPUs tab three extra panels ( day / week / month ) show kWh used by the selected workers that are actively mining on the CPU, with the power cost in brackets when a price is set; the label shows the total watts and how many CPUs have no watts set, the tooltip lists each worker, CPU and watts. Saved with the existing Save button in `coin_profit` ( `cpu_watts`, `cpu_default_watts`, `kwh_price_usd` ) on both servers.
**Verified:** both servers parse; the page was not opened in a browser and not run against real workers.

## Pearl ( PRL ) added to the coin profit panels

**What:** a second built-in coin, **PRL ( Pearl )** on GPU workers, algos `pearlhash` / `pearl`. Sources are the prlscan.com API: network hashrate = last point of `analytics/hashrate?range=24h`, block reward from the latest block ( `reward_grains` / 1e8, about 2087 PRL ), USD price from `market/prl` ( CoinMarketCap aggregate ), so the GPUs tab shows PRL/day, /week, /month with the USD value in brackets. Block time is a fixed 200 s ( about 433 blocks a day from the 24h issuance ), the 1% pool fee is a guess, edit both in Settings > Server > Coins. The JSON path syntax now accepts negative list indexes ( `items[-1]` ) on both servers.
**Note:** coins already saved in `rigcontrol_config.json` override the defaults, so on an existing install paste the PRL block into Settings > Server > Coins ( or clear the coins list and save to get both defaults ).
**Verified:** field names and values read from the live api.prlscan.com responses in a browser; `json_path_get` negative index not run on a server here. Not run against a real worker.

## Coin profit panels ( ZMR first ) on the GPUs and CPUs tabs

**What:** on the GPUs and CPUs tabs the info panels show, per coin being mined by the **selected workers** ( all workers when none are selected, workers set to exclude-from-totals skipped, like the other totals ), a Day, a Week and a Month panel: `0.807 ZMR/day`, the algorithm name under it, and the USD value in brackets after the amount when the coin has a price. The Workers ( overview ) tab and every other tab keep the current panels; when no coin applies to the tab ( for example the GPUs tab with only ZMR set up ) the current panels show there too. Coins are matched by algorithm name ( ignoring case and punctuation ) and by worker type.

**How the numbers get there:** the dashboard server ( both the Pi and the Windows server ) fetches the sources every `refresh_minutes` ( default 10 ), keeps them in memory and serves them at `GET /api/coin-profit`; the page reads that every minute and on tab changes. coins per day = your hashrate / network hashrate * ( 86400 / block time ) * miner reward * ( 1 - pool fee ). The coin definitions live in `rigcontrol_config.json` under `coin_profit` and ship with one coin: **ZMR ( Zecnero )** on CPU workers, algos `rx/zecnero2` / `randomzecnero` / `rx/zecnero`, network hashrate from the last-1152-block window of `explorer.zecnero.org/api/v1/difficulty`, block time and miner reward ( subsidy less the 3% founder stream ) from the explorer API, 1% pool fee, `price_usd` null ( no USD value shown until a price is set ).

**Settings:** new **Settings > Server > Coins** sub-tab: on / off, refresh minutes, the coin JSON in a box, Save ( validated server side, then fetched ), Refresh now. Source URLs must be public http / https addresses ( no localhost or private IP literals ), `PUT /api/coin-profit/config`, `POST /api/coin-profit/run`, `GET /api/coin-profit/config`.

**Verified:** py_compile of both servers; the fetch / json-path / validation / payload code run on a stub ( both servers ): ZMR numbers computed from sample explorer answers, bad coin JSON and a localhost source URL rejected; `node --check`; the panel builder run on a node stub ( day / week / month values, USD in brackets with a price, case-insensitive algo match, cpu vs gpu split, `--` when the numbers are missing ). NOT run: the real explorer JSON ( I only read its API docs, so the exact field paths are from the docs ), a real dashboard / server / worker, any browser rendering. Whether the dashboard's CPU algorithm name for the Zecnero miner matches one of the three aliases is unchecked: if the panel does not appear, tell me the algorithm name shown on the Workers tab and I will add it. Rerun `tools\make-sha256sums.bat` before pushing, then update the server ( `--update` ).

## Toolbars slide away when scrolling down

**What:** the header bar ( with the info panels ), action bar and filter bar slide up out of view while you scroll down the page, and slide back when you scroll up, reach the top ( within 40px ), or move the mouse to the very top edge of the window. While hidden the sticky list headers move up to the top too ( the bar height variables are 0 ). `app.js`, `app.css`. **Verified:** `node --check`; not run in a browser. The scroll thresholds ( 6px per scroll step, 40px from the top ) and the 0.25s slide are guesses, and I have not checked that every sticky header below the bars lines up while the bars are away. Rerun `tools\make-sha256sums.bat` before pushing.

## Header, action and filter bars: no background

**What:** removed the solid full-width background of the header bar, action bar and filter bar ( and the sticky wrapper and info panel row ), in every theme. They stay sticky, but scrolled rows now show behind the buttons and panels instead of being hidden, and the wallpaper / Effect shows across the top. This replaces the worker-list-fade version from the previous change. `app.css`. **Verified:** not rendered; text of scrolled rows can run behind the toolbar buttons, tell me if that is hard to read and I can bring back a light tint. Rerun `tools\make-sha256sums.bat` before pushing.

## Active wallpaper shows through the toolbars and info panels

**What:** the toolbars, tab strips, info panels and similar surfaces fade their background by `--wallpaper-row-fade`, which was only above 0 when an image wallpaper was set, so with just an Effect they stayed solid and hid the stars. While an Effect is on and there is no image wallpaper the fade is now 0.6 ( surfaces about 40% opaque ), and it goes back to 0 when the Effect is turned off. Image wallpapers keep using their own opacity. `app.js`. **Verified:** `node --check`; not run in a browser, so how see-through it looks is untested ( 0.6 is a guess, tell me if you want more or less, or a control ). Rerun `tools\make-sha256sums.bat` before pushing.

## Active wallpaper: "Animate anyway" checkbox

**What:** on the older Surface tablet the effect showed one still frame because the system asks the browser for reduced motion ( Windows Show animations off / battery saver ) and the effect respects that. The Active wallpaper dialog has a new **Animate anyway** checkbox that keeps it moving; it is saved per browser and in the theme ( `starfieldAnimate`, only when on ). `app.js`, `index.html`. **Verified:** `node --check`; the stub run with the setting on and off; the reduced-motion branch itself and the tablet are NOT tested here. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog tables: left justified, hidden columns collapse

**What:** the System, Mining and Logs tables shrink to their content and are left justified ( the On boxes too ) instead of stretching across the whole width, so the columns after a hidden one move left. A column is hidden with its title when no row uses it: System Temp / Power / Hosts ( as before ) and now Mining Miner when every row is in Container mode. Hosts / Contains / Not Contains boxes have a 200px minimum width and Algorithm 130px so the shrunken table stays usable. `app.js`, `app.css`. **Verified:** `node --check`; not run in a browser, the widths in particular are a guess, tell me which column looks too narrow or wide. Rerun `tools\make-sha256sums.bat` before pushing.

## Send Cmd: less padding inside the Output box

**What:** the Output box has the same 6 / 8px inner padding as the command box ( was 10px ); the frame padding around it already matches from the previous change. `app.css`. **Verified:** not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Send Cmd: less padding around the command box

**What:** smaller padding in the tab frame ( 2 / 4 / 4px ), around the tab buttons, inside the command box ( 6 / 8px instead of 10px ), and 6px side margins on the frames, toolbar and list instead of 8px. `app.css`. **Verified:** not rendered; tell me which edge still looks too wide. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner configuration popup: bottom frame lines up with the frames above

**What:** from a screenshot, the bottom frame ( version / Clear / Cancel / Apply ) was inset more on the right and bottom than the frames above it, because it sat outside the popup body with its own margins. It is now the last item inside the popup body, so it has exactly the same left / right edges and spacing as the other frames; it sticks to the bottom of the body when the body scrolls. `index.html`, `app.css`. **Verified:** div balance; not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner configuration popup: less spacing around the bottom frame

**What:** the bottom frame ( version row with Clear / Cancel / Apply ) has a smaller inner padding ( 4px / 6px ), 8px below it instead of 14px, and the popup body has 8px of bottom padding instead of 14px. Side margins still line up with the frames above. `app.css`. **Verified:** not rendered; if an edge still looks too wide, tell me which one. Rerun `tools\make-sha256sums.bat` before pushing.

## Send Cmd: line inside the command box removed

**What:** the command box ( `#cmd-input` ) had a 1px bottom border from its old divider styling, which showed as a line inside the box now that the frame surrounds it. Border removed. `app.css`. **Verified:** not rendered; if a line still shows, tell me where ( above / below the text, or at the box edge ). Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog tab: tabs line inside the frame

**What:** the System / Mining / Logs tab line and the three tab panels are inside one 2px `--border-frame` frame ( the panels no longer have a frame each ). Same ids and classes. `index.html`, `app.css`. **Verified:** div balance; not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner configuration popup: one frame around the tabs and the upper fields

**What:** the GPU / CPU / AUX tab line no longer has its own frame; it is the first row inside the same frame as the custom miner, ALGO, WALLET, POOL, PASS and ARGS fields. Same tab ids and classes. `index.html`, `app.css`. **Verified:** div balance; not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Christmas themes: snow

**What:** the three Christmas themes ( `christmas - candy cane`, `christmas - colors`, `christmas - santa clause` ) now turn on the Snow effect ( speed 4, 250 flakes ) when loaded. Added `starfield`, `starfieldDirection`, `starfieldSpeed`, `starfieldCount` to each theme file, nothing else changed. **Verified:** each file still parses as JSON with the new keys. NOT run: loading them in the dashboard. They need the server update with `--themes` to reach the server. Rerun `tools\make-sha256sums.bat` before pushing.

## Active wallpaper: reset buttons

**What:** a small reset ( circular arrow ) button next to Speed ( back to 5 ) and Count ( back to 300 ); the Color keeps its **Auto** button ( back to the effect's own colour ). `index.html`, `app.js`, `app.css`. **Verified:** `node --check`; not run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Active wallpaper: colour option

**What:** the Active wallpaper dialog has a **Color** picker and an **Auto** button. Every effect is drawn in the picked colour ( brighter / dimmer shades of it, Matrix rain heads and Network dots in a lighter tint ); Auto goes back to each effect's own colour. Fleet keeps its green / amber / red status colours. Saved in the theme as `starfieldColor` ( only when set ). `app.js`, `index.html`. **Verified:** `node --check`; all 14 effects run 400 frames in a node stub with a custom colour and with Auto; not run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Active wallpaper dialog centered

**What:** the thin Active wallpaper dialog is centered on the screen ( was under the toolbar ). `app.css`. **Verified:** not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Send Cmd: Output box framed and fills the open area

**What:** the Output text area has the 2px `--border-frame` border, and in the Output tab the tab frame now stretches to fill the whole open area ( the toolbar and list are hidden there, and the output bar is not needed ). `app.css`. **Verified:** not rendered; the fill rests on the dialog being a column flex box as before, tell me if a gap remains. Rerun `tools\make-sha256sums.bat` before pushing.

## Send Cmd: resize bars between the frames

**What:** the drag bars ( command box height, History list height, Output height ) moved out of the tab frame to sit between the tab frame and the toolbar frame, visible again as a thin line ( accent colour on hover / drag ). Only the bar for the open tab shows ( the modal gets a `data-cmd-tab` attribute ). Same ids and same drag code. `index.html`, `app.js`, `app.css`. **Verified:** `node --check`; div balance; not run in a browser, so dragging each bar is untested. Rerun `tools\make-sha256sums.bat` before pushing.

## Active wallpaper toolbar button and thin dialog

**What:** new toolbar button ( sparkles icon ) right after the Themes button. It opens a thin one-row dialog under the toolbar with the Effect dropdown, Speed, Count and Close; the page stays usable while it is open and the button toggles it. The three controls moved there from the Color Scheme footer ( same ids, so saving with a theme and loading are unchanged ). View-only mode disables the button like the Themes one. The dialog uses the same grey popup theme rules. `index.html`, `app.js`, `app.css`. **Verified:** `node --check`; div balance; not run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## New theme "Starfield (Windows 3.1)" with an animated star field wallpaper

**What:** new `themes/Starfield (Windows 3.1).json` ( black backdrop, near-black panels, cyan accents, transparent page surfaces ) and a live star field drawn on a canvas behind the dashboard ( stars flying toward you, brighter / bigger as they get close ). The effect is one **Effect** dropdown: Off, Stars - toward, Stars - left, Stars - right ( nearer stars move faster ), Stars - hyperspace ( streaks ), Snow ( flakes drifting down with a slight sway ), Rain, Matrix rain, Embers, Fireflies, Bubbles, Network ( dots joined by lines when close ), Aurora, Fog, or Fleet ( one glowing dot per worker: green = miner running, amber = online with no miner, red = no data ), saved as `starfield` + `starfieldDirection` ( the effect name for the others ). The Color Scheme footer has that dropdown plus **Speed** ( 1-10 ) and **Count** ( 50-1000 ) sliders; the three values are saved in the theme ( `starfield`, `starfieldSpeed`, `starfieldCount` ), loading any theme without them turns the stars off, Reset turns them off. The animation pauses while the browser tab is hidden and draws one still frame when the system asks for reduced motion. It is not applied unless the theme is chosen. `app.js`, `index.html`, `app.css`, new theme file. **Verified:** `node --check`; the star motion / reset / settings clamping run in a node stub ( 200 frames, no errors ); theme JSON loads. NOT run: anything in a real browser ( look, speed, CPU use ), loading the theme through the server. Install the new theme with the server update `--themes`. Rerun `tools\make-sha256sums.bat` before pushing ( new file ).

## Send Cmd: resize divider lines hidden

**What:** the horizontal divider bars under the command box, under the History list and under the Output box no longer draw a line. They still resize by dragging ( same spot, same cursor ) and show the accent line on hover / while dragging. `app.css`. **Verified:** not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Send Cmd: "Ctrl+Enter to send" note moved to a tooltip

**What:** the note under the command box is removed; the command box now shows "Ctrl+Enter to send" as its tooltip. `index.html`. **Verified:** not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Logs / Config and Send Cmd: divider lines removed

**What:** the thin vertical separators inside the Logs / Config toolbar are hidden, and the Send / History / Output tab strip in Send Cmd no longer draws its bottom line ( the frames now do the separating ). `app.css`. **Verified:** not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Logs / Config: toolbar framed

**What:** the Logs / Config toolbar ( worker, log type, lines ... ) has the 2px `--border-frame` frame; nothing else in that panel is framed. `app.css`. **Verified:** not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Send Cmd: frame treatment

**What:** three 2px `--border-frame` frames in the Send Cmd panel: one around the tabs ( Send / History / Output ) and their contents, one around the toolbar, one around the saved list. The tabs and panels are now inside a wrapper div ( `cmd-upper-frame` ), same ids. `index.html`, `app.css`. **Verified:** div balance; not rendered. The command box / history / output resizers sit inside the new wrapper and were not tried, so check dragging them. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner configuration / Custom miner popups: tabs background transparent

**What:** the GPU / CPU / AUX tab strip had its own `--surface-modal` background while the rest of the popup uses the flat dark `--surface-flat` ( the grey popup rules made the header, body and footer transparent but missed the tabs ). Now transparent like the rest. `app.css`. **Verified:** not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner configuration popup: fields above the Click to insert box in one frame

**What:** the custom miner, ALGO, WALLET, POOL, PASS and ARGS fields are wrapped in one 2px `--border-frame` frame ( same slot ids, the script still fills them ). `index.html`, `app.css`. **Verified:** div balance; not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner configuration popup: "use args only" inside the Click to insert frame

**What:** the "use args only, ignore other fields" checkbox now sits at the top of the Click to insert box instead of its own row above it. `index.html`, `app.js`. **Verified:** `node --check`; order of the two moves checked ( checkbox first ); not run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner configuration popup: less spacing on the edges

**What:** the tabs frame and the bottom frame now line up with the popup body ( 14px side margin ) instead of adding their own 8px on top of the existing padding, and the tabs frame padding is smaller. `app.css`. **Verified:** not rendered; tell me if a particular edge still looks too wide. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner configuration popup: footer divider line removed

**What:** the footer row inside the new bottom frame no longer draws its own top divider line ( and padding / background ), the frame border is the only separation. `app.css`. **Verified:** not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog Timings popup joins the grey popup theme

**What:** checked that the new tabs ( Scheduler, Fan, Miner Versions, GitHub Token, Watchdog tables ) and all the new frames use the same theme variables as the older tabs ( `--border-frame`, `--frame-fill`, `--surface-flat`, `--surface-modal-panel`, no hard-coded greys ). The one gap was the new Watchdog Timings popup, which was missing from the "grey popups" rules; added to every one of them. `app.css`. **Verified:** brace count balanced; grep of selectors; not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Fan tab: note text

**What:** the top note now reads "- Fan settings are only used when the flightsheet has APPLY_FANS enabled, previous settings remain". `index.html`. **Verified:** not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Fan tab: service settings hidden unless "Apply service settings on send" is checked

**What:** the Interval / Hysteresis / Cooldown ... boxes are hidden while the checkbox is un-checked and shown when checked ( CSS only, so loading a profile follows the checkbox too ). The values are kept. `app.css`. **Verified:** not rendered; needs a browser with `:has()` support ( current Chrome / Edge / Firefox ). Rerun `tools\make-sha256sums.bat` before pushing.

## Flightsheets: DISABLE / ENABLE / RESTART no longer start disabled

**What:** the three boxes had a hard-coded `disabled` in the HTML that only cleared after a miner edit, so they looked disabled when the tab opened. Removed; the row-wide lock ( slot not checked ) is now the only disable rule. `index.html`. **Verified:** grep for other `disabled` writes on these ids ( only the old enable call, now a no-op ); not run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Flightsheets: checkbox row shows disabled when the slot is not checked

**What:** the VERSION box and SSL / TLS / APPLY_* / DISABLE / ENABLE / RESTART row are greyed out and unclickable when the active GPU / CPU / AUX slot is not checked in "Apply to slot", ( same look as the locked fields panel ). They unlock as soon as the slot is checked. Miner choice does not matter. `index.html`, `app.js`, `app.css`. **Verified:** `node --check`; not run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Flightsheets: VERSION box moved before SSL

**What:** the VERSION box moved from the Miner configuration popup footer to the start of the checkbox row, before SSL. Same id, so the existing version logic is untouched. `index.html`, `app.css`. **Verified:** div balance; not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Flightsheets: checkbox row at the bottom of the tabs frame

**What:** the SSL / TLS / APPLY_OC / APPLY_FANS / RESET_OC / DISABLE / ENABLE / RESTART row moved to the bottom of the frame holding the GPU / CPU / AUX tabs ( they apply per tab ), and stays out of the Miner configuration popup. `index.html`. **Verified:** div balance; not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog System table: unused columns hidden with their titles

**What:** the Temp Limit, Power Limit and Hosts columns ( title and cells ) are hidden whenever no rule row uses them, and shown again as soon as a row with a matching hardware type exists. `app.js`. **Verified:** `node --check`; not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog tables: hidden options use display:none

**What:** the System Temp / Power / Hosts boxes and the Mining Miner box that don't apply to a row are now removed from the layout ( `display: none` ) instead of being invisible placeholders. Mode's container name / image boxes already worked that way. `app.js`. **Verified:** `node --check`; not rendered. Mining Min/Max and Logs boxes have no "does not apply" case yet, so nothing was hidden there. Rerun `tools\make-sha256sums.bat` before pushing.

## Fan tab: less space under the APPLY_FANS note

**What:** removed the extra 1em spacer under "- Fan settings are only used when the flightsheet has APPLY_FANS enabled." `index.html`. **Verified:** not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Overclocking: "Manual - py-nvtool Command" hidden by default

**What:** the command text area and its copy / send buttons are hidden until the title is clicked. Title shows down arrows when hidden, up arrows when shown. `index.html`, `app.js`, `app.css`. **Verified:** `node --check`; not run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Wallets: filter/search row inside the list frame

**What:** the algo filter and search row moved into the top of the Wallets list frame; the toolbar frame, which only held that row, is removed. `index.html`, `app.css`. **Verified:** div balance only; not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Flightsheets, Overclocking, Watchdog: filter/search row inside the list frame

**What:** the algo / miner / status filter and search row moved from the bottom of the toolbar frame to the top of the list frame ( same as the Scheduler ). Empty toolbar bottom rows removed. `index.html`, `app.css`. **Verified:** div balance only; not rendered, no browser here. Rerun `tools\make-sha256sums.bat` before pushing.

## Scheduler: filter row inside the list frame

**What:** the algo / miner / search filter row moved from the upper area into the top of the Scheduler list frame. `index.html`. **Verified:** div balance only; not rendered. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner configuration popup: checkbox row and footer in one frame

**What:** in the Miner configuration popup the checkbox row ( SSL, TLS, APPLY_OC, APPLY_FANS, RESET_OC, and DISABLE / ENABLE / RESTART in the footer ) and the footer row ( version, Clear, Cancel, Apply ) are wrapped in one 2px `--border-frame` rounded frame. The checks slot moved from the popup body to the frame ( same id, the script still fills it ). The checkboxes are hidden in the Flightsheets tab itself ( they only show in this popup ), so the earlier move of that row into the toolbar frame is undone. `index.html`, `app.css`. **Verified:** div balance; not rendered, no browser here, send a screenshot if the popup layout looks off. Rerun `tools\make-sha256sums.bat` before pushing. The GPU / CPU / AUX tabs and the "Click to insert into the active field" tokens box each get their own frame too.

## Stats: toolbar framed

**What:** the Stats controls row ( Worker, Time Range, Start Date, Load, Algorithm, Hashrate Scale ) has the same 2px `--border-frame` rounded frame as the other tab toolbars, in place of the thin line under it. `app.css`. **Verified:** not rendered, no browser here. Rerun `tools\make-sha256sums.bat` before pushing.

## Wallets: form, toolbar and list framed

**What:** the Wallets tab has the same framing as Flightsheets: the form panel, the toolbar ( wrapped in `tab-toolbar-frame` ) and the list panel each have the 2px `--border-frame` rounded border. `index.html`, `app.css`. **Verified:** div balance; not rendered, no browser here. Rerun `tools\make-sha256sums.bat` before pushing.

## Fan and Scheduler: upper area framed

**What:** everything above the toolbar in the Fan tab ( install / remove services row, settings sections, Fan Service Settings ) and in the Scheduler tab ( install / remove services row, schedule settings ) sits in one frame with the same 2px `--border-frame` rounded border as the toolbar and list. `index.html`, `app.css`. **Verified:** div balance; not rendered, no browser here. Rerun `tools\make-sha256sums.bat` before pushing.

## Status Log: equal spacing around the search row controls

**What:** the Status Log search row ( severity filter, search boxes ) had 0 padding above and 12px below its controls, it now has 10px above and below. `app.css`. **Verified:** not rendered, no browser here. Rerun `tools\make-sha256sums.bat` before pushing.

## Flightsheets, Scheduler, Overclocking, Fan: lists and forms framed like the toolbar

**What:** in these tabs the toolbar sits between the form and the lists inside the same body ( not below it like in Status Log ), so a ring around the body can not separate them. The list panel ( all four tabs ) and the form panel ( Flightsheets, Overclocking ) now have the same 2px `--border-frame` rounded frame as the toolbar, so form, toolbar and list read as three separate blocks. The Scheduler and Fan settings sections above the toolbar are not framed. `app.css`. **Verified:** not rendered, no browser here, send a screenshot if the lists look cramped or overflow. Rerun `tools\make-sha256sums.bat` before pushing.

## Flightsheets, Scheduler, Overclocking and Fan: toolbars in a frame

**What:** the toolbar of each of these tabs is wrapped in a `tab-toolbar-frame`, the same 2px `--border-frame` rounded border as the Watchdog tab frames. `index.html`, `app.css`. **Verified:** div balance only; not rendered, no browser here, send a screenshot if a toolbar looks cramped. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog tab: Enable row and toolbar in a frame

**What:** the row with the Enable System Monitor / Mining Watchdog / Log Watcher checkboxes and the toolbar under it ( profile name, Apply to, buttons ) are wrapped in one frame with the same 2px `--border-frame` border as the panels above. `index.html`, `app.css`. **Verified:** div balance; not rendered, no browser here. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog Logs tab: Stale Log (s) box styled

**What:** the Stale Log (s) box in the Logs tab had no styling ( the number box rules only covered the Mining tab's panel and the loops row ). It now has the same size, border, background and font as the other small number boxes. `app.css`. **Verified:** not rendered, no browser here. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog: grey frame on the System, Mining and Logs tabs

**What:** the System, Mining and Logs panels of the Watchdog tab have a 2px border in `--border-frame` ( Themes > Colors > Tab Frame Border ), rounded, with 10px below it so it is clearly set apart from the toolbar under it ( 1px in the List Border color was too faint ). `app.css`. **Verified:** not rendered, no browser here. Rerun `tools\make-sha256sums.bat` before pushing.

## Mining tab: Miner box hidden in Container mode

**What:** the Miner box of a Mining row is hidden ( the cell keeps its width ) while the row's Mode is Container, it was greyed out. Its value is still left out of the saved row. `app.js`. **Verified:** `node --check`; not run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog System tab: unused limit boxes are hidden

**What:** the Temp Limit, Power Limit and Hosts boxes of a System rule are hidden ( the cell keeps its width, so the columns stay aligned ) when the rule's Hardware does not use them, they were greyed out before. GPU crash uses none, CPU temp only Temp Limit, GPU temp / power Temp Limit and Power Limit, Internet only Hosts. `app.js`. **Verified:** `node --check`; not run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog: Mode cell sizes to its content

**What:** the Mode select is sized to its selected text by the script ( `field-sizing: content` is not in every browser ), and the container name / image boxes are only shown in Container mode ( 84px each ), so a Regular or Both row has a narrow Mode column. `app.js`, `app.css`. **Verified:** `node --check`; not rendered, no browser here, send a screenshot if it still looks off. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog: Timings dropdown always says Configure

**What:** the Timings dropdown in the System, Mining and Logs tables always shows `Configure` ( no `Default` / changed state ), clicking it opens the Timings dialog. `app.js`. **Verified:** `node --check`; not run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog: Timings right after Severity

**What:** Timings is the column after Severity in the System, Mining and Logs tables ( order: On, Severity, Timings, Mode, ... ), the Mining number box width rule follows. `index.html`, `app.js`, `app.css`. **Verified:** `node --check`; header order read back below; not run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog: Mode and Timings controls styled like the other table controls

**What:** the Mode select and its container name / image boxes and the Timings select had no styling in the System and Logs tables ( the table rules only styled their own selects and `wdconfig-input` boxes ). They now use the same padding, border, background, text color and font size as the Severity and Slot selects. `app.css`. **Verified:** not rendered, no browser here, send a screenshot if anything still looks off. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog: Mode right after Severity in System and Logs

**What:** in the System and Logs tables Mode moved to the column after Severity ( header and cell ), the same place as in the Mining table. `index.html`, `app.js`. **Verified:** `node --check`; cells are read by class; not run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Mining tab: Mode before Miner, Container rows have no miner

**What:** the Mining table has Mode before the Miner column. In Container mode the Miner box is disabled and its value is not used ( it is left out of the `[docker=name~image:algo]` header, the label and the counts key ), the container name and image pick the row. `index.html`, `app.js`. **Verified:** `node --check`; not run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog: Severity is the second column

**What:** Severity moved to the column right after On in the System, Mining and Logs tables ( header and cell ). The Mining table width rule for the number boxes follows the new column positions. `index.html`, `app.js`, `app.css`. **Verified:** `node --check`; the severity select is read by class, not position; not run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog: new rows default to Mode Regular

**What:** a new System, Mining or Logs row starts with Mode Regular ( System and Logs rows were Both ). Rows loaded from a saved config keep their saved mode, a System / Logs row saved without a mode is still read as Both, so old configs behave as before. `app.js`. **Verified:** `node --check`; not run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog: Grace / Cooldown / Stop After Fails in a dialog

**What:** the three columns of the System, Mining and Logs tables are one **Timings** column with a dropdown. It shows `Default` while the row has the values a new row starts with ( Mining 3 / 600 / 5, System 3 / 600 / 0, Logs 1 / 600 / 5 ) and `Configure` once they were changed ( never the values ), clicking it opens a dialog with Grace Checks, Cooldown (s) and Stop After Fails ( OK / Cancel ). The three values are still stored in the row ( hidden inputs ), so the config text is unchanged. `index.html`, `app.js`, `app.css`. **Verified:** `node --check`; not run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog: Mode cell sizes to the column

**What:** in the Mode cell the select is as wide as its text ( `field-sizing: content` where the browser has it ) and the container name / image boxes share the rest of the column width ( the controls sit in a flex row ). `app.js`, `app.css`. **Verified:** `node --check`; not rendered, no browser here. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog: Taken column removed

**What:** the Taken column is gone from the System, Mining and Logs tables ( header and cell ). The Refresh Counts buttons are still there, they have no column to fill now. The worker still counts actions for Stop After Fails. `index.html`, `app.js`. **Verified:** `node --check`; the code that filled the cells already skips missing cells; not run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog: On checkbox on every row

**What:** a checkbox as the first column of the System, Mining and Logs tables ( off rows are dimmed ) and the note `* only enable rows you want actively checked` above each table. An off row stays in the config but the watchdog skips it ( no counters, no actions ): Mining block `ENABLED "0"` ( written only when off ), `SYSTEM_RULES` 11th field, `LOG_WATCHER_TERMS` 10th field; rows without it are on, new rows start on. Mining table CSS column widths shifted by one column. Worker ( `.sh` / `.py` ), `index.html`, `app.js`, `app.css`, IMPORTANT-UPDATES. **Verified:** py_compile, stub tests ( Mining enabled / disabled blocks, System 11 field and Logs 10 field parsing, disabled rows skipped in the Mining rows, the summary line says disabled ), `node --check`, div balance; NOT run on a real worker or in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog: warning when a row Mode is set to Both

**What:** choosing Both in a row's Mode ( System, Mining, Logs ) asks first with a popup that lists what it can complicate ( actions firing while a container runs another workload, container hashrate counted under the same algorithm, counters running across both situations ), Cancel keeps the old mode. Not asked when a saved config is loaded. `app.js`. **Verified:** `node --check`; not run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog: Mode ( Regular / Container / Both ) on System, Mining and Logs rows

**What:** every row has a Mode cell ( select + container name word + image word ). Regular = only while no container runs, Container = only while a running container matches the name and image words ( blank part matches anything ), Both = always ( this is also the way to keep a row watched while a container exists ). Worker: `parse_scope`, `scope_active`, `container_matches`, `docker_containers` ( `docker ps` name + image ); Mining rows ( `[docker=name~image:...]` header for Container, `SCOPE "both"` in the block for Both, Regular default ), `SYSTEM_RULES` 10th field, `LOG_WATCHER_TERMS` 9th field. A running container that no Container or Both row matches still backs off ( nothing checked, state `no_match` ). Removed the docker take over / pause logic, `DOCKER_RESUME_DELAY_SECONDS` ( worker, dashboard field, merge keys ), the fail counter clear when containers start / stop, and the `active_docker_rows` function. The restart docker action matches containers by name and image. `watchdog/rigcontrol_watchdog.sh` and `.py` ( same code ), `static/index.html`, `static/js/app.js`, `static/css/app.css`, `watchdog/README.md`, IMPORTANT-UPDATES. **Verified:** py_compile of the watchdog, stub tests of scope parsing / matching, the monitored rows with and without containers, the System and Logs field parsing ( 5 cases ); `node --check`; div balance. NOT run on a real worker, with real docker, or in a browser, so the new Mode cells have not been looked at. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: Check time font size

**What:** the Check time label and time box use the same font size and color as the checkbox labels above them ( `var(--font-size-checkbox-label)`, secondary text color ) instead of inheriting the larger modal size. `app.css`. **Verified:** not rendered, no browser here. Rerun `tools\make-sha256sums.bat` before pushing.

## GitHub token moved to Settings > Server > GitHub Token

**What:** new Server sub tab **GitHub Token** ( Settings, Backups, GitHub Token ) holds the token box, Save token, Test token, the Workers dropdown and Apply token to workers, with its own status line. The Miner Versions tab only has the note `GitHub rate limit token: see Settings > Server > GitHub Token`. `index.html`, `app.js`, IMPORTANT-UPDATES. **Verified:** `node --check`, div balance below; not rendered, no browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: Apply token to workers shows replies and a Done line

**What:** Apply token to workers now uses the same reply tracking as the other worker commands: each worker's reply is printed in Action Output as it arrives and a `Done: Applying the GitHub token on N workers - X OK, Y failed` summary follows. `app.js`. **Verified:** `node --check`; not run in a browser or on workers. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: Test token button

**What:** a **Test token** button next to Save token. The server asks GitHub `/rate_limit` with the token typed in the box ( or the saved one when the box is empty, or none ) and the status line shows `token accepted, N of 5000 requests left this hour`, `rejected ( bad or expired )` or why it could not be reached. Nothing is saved by testing. Both servers ( `POST /api/miner-version-check/token/test` ), `index.html`, `app.js`. **Verified:** py_compile of both servers, `node --check`; not run against GitHub, no browser here. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: apply the GitHub token to workers

**What:** the Miner Versions tab has the usual Workers dropdown ( `-Workers-` = the selected workers, Select All, Clear, specific workers ) and an **Apply token to workers** button. The server sets `GITHUB_TOKEN` in `/etc/rigcontrol/rigcontrol-agent.conf` on those workers ( replaces an existing line ), or removes the line when no token is saved. Workers already read it from there for miner downloads and version lookups ( `01-miner_install.sh` ), nothing to restart. The token is only put into the command on the server ( `POST /api/miner-version-check/token/apply` ), never given to the browser, not written to the server log and the command is not kept for a re-send, so an offline worker misses it, apply again when it is back. The token is still in the MQTT command and may show in the worker's agent log. Token characters are limited to letters, digits, `_` and `-`. Both servers, `index.html`, `app.js`. **Verified:** py_compile of both servers, `node --check`; the worker command was not run on a real worker, nothing run against a real server or browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: GitHub token tooltip

**What:** the GitHub token box tooltip says where to create the token ( profile picture > Settings > Developer settings > Personal access tokens > Tokens ( classic ) > Generate new token ). `index.html`. **Verified:** text only. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: GitHub token box

**What:** a password type **GitHub token** box with a **Save token** button on the Miner Versions tab. The token is saved in the server's `rigcontrol_config.json` ( `miner_version_check.github_token` ) and used for the GitHub lookups ( the `GITHUB_TOKEN` environment variable is still the fallback ). It is never sent back to the dashboard, only a "token saved" placeholder; saving the empty box removes it. Note it is in the config file, so it is also in server backups of that file. The Templates tab Miner version update button used to call GitHub from the browser, it now asks the server ( `GET /api/github-latest-tag?repo=owner/name` ) so the saved token is used for every GitHub call the dashboard makes. Both servers ( `PUT /api/miner-version-check/token` ), `index.html`, `app.js`, IMPORTANT-UPDATES. **Verified:** py_compile of both servers, `node --check`; not run on a real server or against GitHub, no browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: only the version actually running

**What:** each telemetry report now replaces what is recorded for that worker, so a miner that is no longer running ( stopped or switched ) is dropped instead of keeping its old version. Check now rows read `rig2: xmrig up to date ( 6.25.0 )` and `rig3: no miner running`. Both servers. **Verified:** py_compile of both servers; not run on a real server. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: skip workers excluded from totals

**What:** workers set to Exclude from totals are not recorded, not listed in the Action Output message and not reported by Check now. Both servers ( `rig_excluded()` ). **Verified:** py_compile of both servers; not run on a real server. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions is a main Settings tab

**What:** the Miner Versions tab moved out of the Server sub tabs ( Settings, Backups ) to a main Settings tab between Agent and Server. `index.html`, `app.js`, docs now say Settings > Miner Versions. **Verified:** `node --check`; not rendered, no browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: Check now reports every worker

**What:** Check now adds one Action Output row per worker and miner: `rig1: xmrig 6.25.0 is up to date`, `rig2: xmrig 6.24.0 -> 6.25.0 available` ( red border ), `could not check the latest version`, or `no miner version reported yet`. The nightly check only keeps the pinned message. Both servers ( `/api/miner-version-check/run` returns `report` ), `app.js`. **Verified:** py_compile of both servers, `node --check`; report function not run on a real server, no browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: Check time not bold

**What:** the Check time label and time box are forced to normal weight, font and size ( `app.css` ). **Verified:** not rendered, no browser here; if it still looks off, send a screenshot. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: checkbox label

**What:** the "Workers miner versions" checkbox is now "Workers running miners". `index.html`. **Verified:** text only. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: checkbox label

**What:** the "Check workers for newer miner versions" checkbox is now "Workers miner versions". `index.html`. **Verified:** text only. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: group title

**What:** the group title "Newer Miner Versions" is now "Check Miner Versions". `index.html`. **Verified:** text only. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: checkbox labels

**What:** "Check for newer miner versions" is now "Check workers for newer miner versions", "Update the templates automatically" is now "Update versions in templates". `index.html`, IMPORTANT-UPDATES. **Verified:** text only. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: template check and auto update cover all templates

**What:** reverted the narrowing. With "Check template versions too" ticked the check looks up every known miner template and "Update the templates automatically" updates all templates that are behind. The worker message still lists only the miners the workers run, the template part is only `Templates have available updates`. With the template box off, only miners the workers run are looked up ( so only those can be auto updated ). Both servers, index.html tooltip, IMPORTANT-UPDATES. **Verified:** py_compile of both servers, record / lookup stub test; not run on a real server. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: template check only covers miners in use

**What:** "Check template versions too" no longer looks up every known miner. It compares only the templates of miners the workers have reported ( same as the auto update ), so nothing outside the miners in use is checked or updated. Both servers, index.html tooltip, IMPORTANT-UPDATES. **Verified:** py_compile of both servers, record / lookup stub test; not run on a real server. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: time box width

**What:** the Check time box got the same `fs-field-input` class as the Scheduler time boxes and a fixed 120px width. `index.html`, `app.css`. **Verified:** not rendered, no browser here. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: auto update only for miners the workers run

**What:** "Update the templates automatically" now only updates the templates of miners that workers have reported, also when "Check template versions too" is ticked ( that box only adds the `Templates have available updates` notice ). Both servers. **Verified:** py_compile of both servers; not run on a real server. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: restart hint in the worker message

**What:** the workers part of the Action Output message ends with `( with MINER_LATEST_VERSIONS on restart miners to update )`. `app.js`. **Verified:** `node --check` only, not in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: Check time row no longer wraps

**What:** the "Check time" label, time box and "daily, server time" text stay on one line ( `app.css`, `.miner-check-row` rules ). **Verified:** not rendered, sandbox has no browser; CSS only. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: template notice without names

**What:** with "Check template versions too" ticked and templates behind, the Action Output message gets a plain `Templates have available updates` part, no names ( the worker part still lists workers ). app.js, index.html tooltip.

**Verified:** `node --check`. NOT run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: Action Output only lists workers

**What:** the Action Output message only notifies about workers that need a miner update. The "Check template versions too" box no longer adds a `Templates behind` part to it, templates behind are only counted in the Miner Versions status line ( and updated when auto update is on ). app.js, index.html tooltip.

**Verified:** `node --check`. NOT run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions: optional template check

**What:** new checkbox "Check template versions too" ( off by default, `check_templates` ) in Settings > Server > Miner Versions. When on, the daily check / Check now also looks up every known miner template and the Action Output message gets a `Templates behind: name cur -> latest` part. The auto update checkbox is unchanged and also updates those templates when this box is on. Both servers, app.js, index.html.

**Verified:** py_compile of both servers, `node --check`. NOT run on a real server or browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner version check: based on what the workers report

**What:** the template `version` is only a fallback, so the check no longer compares against it. While a dashboard is open the server records the miner version each worker reports ( `miner_<name>` telemetry, saved in `rigcontrol_config.json` under `miner_version_check.seen` ). The daily check and Check now look up the latest GitHub release of only those miners and the pinned Action Output message lists the workers that are behind, e.g. `Workers need a miner update: xmrig 6.25.0: rig1 6.24.0, rig2 6.23.1`. It clears once a worker reports the new version. Miners without a GitHub repo ( rabid-miner-cpu, custom log miners ) are skipped. Auto template update now only touches the templates of the checked miners. Both servers, `static/js/app.js`, `static/index.html` tooltips, IMPORTANT-UPDATES, FEATURES.

**Verified:** stub test of record / lookup / list on both servers ( behind worker listed, current and newer-than-latest not, unknown version and custom log skipped, nothing recorded without a dashboard, srbminer listed once ); py_compile of both servers, `node --check`. NOT run on a real server, real workers or GitHub, no browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner version message: one line per download

**What:** templates that share a download ( the five srbminer ones, same GitHub repo ) are listed once in the pinned "Newer miner versions available" message and in the automatic update notice ( the first name, e.g. `srbminer 3.0.0 -> 3.1.0` ). The automatic update still writes the new version into every template that shares it.

**Verified:** stub test with the five srbminer templates + xmrig: message lists 2 entries, auto update sets all five srbminer versions; py_compile of both servers. NOT run on a real server. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner Versions tab layout

**What:** the Miner Versions tab layout was broken ( checkbox text ran into the time label, buttons stacked far right ). It is now one column: the two checkboxes, a Check time row ( time box and "daily, server time" ), a Save / Check now row, then the last check line. Own classes `miner-check-box` / `miner-check-row`.

**Verified:** div balance only, NOT run in a browser ( no screenshot from here ), so check it in yours.

## Miner Versions has its own tab under Server

**What:** the Miner Versions box moved out of Settings > Server > Settings into its own sub-tab, **Settings > Server > Miner Versions** ( next to Settings and Backups ). Same checkbox, automatic update checkbox, time, Save and Check now.

**Verified:** `node --check`, div balance of the moved block and the new panel; NOT run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Action Output server notices stay until cleared

**What:** the server notices that are kept for dashboards that open later ( worker booted / service disabled, miner templates updated automatically ) are no longer dropped after 24 hours: every dashboard that connects gets them until Action Output is cleared. The Clear button now also tells the server ( `DELETE /api/action-notices` ), so cleared notices are not shown again on the next open. They are also saved in `rigcontrol_config.json` ( `action_notices` ) so a server restart keeps them. Still the last 20 only. Old ones show with their date and time in front ( as before for notices older than a minute ). Clearing on one dashboard does not remove the rows already shown on another open dashboard until it reloads.

**Verified:** py_compile of both servers, `node --check`; NOT run: a real server, the Clear button or a reconnect in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Miner version check: automatic template update option ( off by default )

**What:** new checkbox **Update the templates automatically** in Settings > Server > Miner Versions ( off by default, saved with the check setting as `auto_update` ). When it is on and a check finds newer versions ( the nightly one or Check now ), the server writes them into the `version` of the known miner templates in `templates.json` itself ( 4 space layout like the Templates tab saves, the old file is kept as `templates.json.bak-versions` ), shows "Miner template versions updated automatically: xmrig 6.21.0 -> 6.22.0" in Action Output ( kept like other server notices ) and the pinned "newer versions" message goes away. Off = only reported, as before. Workers are not touched, they pick the template version up from the flightsheet the next time it is applied.

**Verified:** py_compile of both servers; stub test on a temp templates.json: with the option off nothing is written and the update list stays, with it on the version is written, other content ( including non ASCII ) is kept, the backup holds the old version, the update list empties and the notice is sent. NOT run: a real server, real GitHub, the checkbox in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Nightly check for newer miner versions

**What:** Settings > Server has a new **Miner Versions** box: a **Check for newer miner versions** checkbox ( on by default ), a **Check Time** ( 00:00 by default, the server's local time ), **Save** and **Check now**. The dashboard server ( Pi and Windows ) runs a daily task: at that time it looks up the latest GitHub release of every known miner in `templates.json` ( same repos and version rules as the Miner version update button ) and keeps the results in `rigcontrol_config.json` ( `miner_version_check` ). If the server was off at that time the check runs when it is next up, the same day. A miner is flagged when its latest release differs from the template `version`. A flagged list is a pinned, yellow bordered message at the top of Action Output ( "Newer miner versions available: xmrig 6.21.0 -> 6.22.0 ... " ) sent to every dashboard when it connects and when a check finishes; Clear does not remove it. It goes away by itself once the templates hold the new versions ( the server re-evaluates when `templates.json` is saved ). New endpoints `GET / PUT /api/miner-version-check` and `POST /api/miner-version-check/run`. `GITHUB_TOKEN` in the server environment is used when set ( rate limit ).

**Verified:** py_compile of both servers; the lookup / compare / push functions run with a stubbed GitHub lookup on a temp templates.json ( two miners flagged, one custom miner from its install_url repo, the message list empties after the template versions are bumped, bad time falls back to 00:00 ); `node --check`. NOT run: the real server loop at midnight, real GitHub calls, the Settings box and the pinned row in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Install / remove services row is a dark grey banner

**What:** the install / remove service row at the top of the Flightsheets, Scheduler, Fan and Watchdog tabs ( `.fs-install-services` ) has a dark grey background ( `#2f3237` ), padding and rounded corners instead of the line under it.

**Verified:** CSS only, NOT run in a browser, the grey is a fixed color not a theme color so it does not follow color schemes.

## Watchdog opens on the System tab

**What:** the Watchdog config tabs now start on **System** ( was Mining ), same order System, Mining, Logs. The tab you click still sticks until the page reloads.

**Verified:** page text only, NOT run in a browser. Rerun `tools\make-sha256sums.bat` before pushing.

## Commands page: Install / update miner-control starts with the no-service example

**What:** the first example in "Install / update miner-control" ( Settings > Docs > Commands ) is now the install / update only command with no `--service` ( any worker, no GPU needed, no service written or restarted ), the GPU `--service gpu --enable` one is the second.

**Verified:** text only. Rerun `tools\make-sha256sums.bat` before pushing.

## Update notes: stop the services first

**What:** the "every worker" steps in the Dec 17 notes now start with stopping the services ( miner-control gpu / cpu / aux and the watchdog, with the `systemctl stop` command ) before any update, and end with starting them again. The agent is not stopped ( the worker would show offline ).

**Verified:** text only.

## Update notes: what needs updating

**What:** the Dec 16 notes for this work moved under a new **Dec 17, 2026** heading and now say what to update: APPLY_FANS / FAN_ALGO ( server update + templates.json section replace, workers: miner scripts and miner-control then restart the service, re-save and apply overclock profiles, tick APPLY_FANS ), the watchdog ( System tab, Severity, Mock Triggers: server update, watchdog installer without `--clean` on the workers, restart, send the config again ), and the Docs Services page ( nothing, loads from GitHub ).

**Verified:** text only, the COMMANDS.md anchors were not clicked.

## FAN_ALGO replaces APPLY_FANS_NO_MINER

**What:** the true / false `APPLY_FANS_NO_MINER` setting ( previous entry ) is replaced by **FAN_ALGO**, the same pattern as OC_ALGO: miner-control conf `FAN_ALGO`, `--fan-algo NAME` in install.sh ( letters, digits . _ - only ), flightsheet Advanced text field `FAN_ALGO` ( `mc_fan_algo` / `MC_FAN_ALGO` ). When set, miner-control runs `gpu_apply_fans.sh <FAN_ALGO>` when the miner would start: with MINER_START_STOP false it applies only the fans ( and the OC profile too if OC_ALGO is set ), with MINER_START_STOP true it does it before the miner start when the flightsheet APPLY_FANS is off, and when APPLY_FANS is on the miner start uses FAN_ALGO instead of the flightsheet algo. With MINER_START_STOP false the fan profile apply sets the same stop state as the OC profile apply ( `oc_only` ), so the reset on stop ( RESET_OC / RESET_OC_ON_IDLE, when set ) still runs after a fans-only start, whether or not an OC profile was applied. With neither OC_ALGO nor FAN_ALGO nothing is applied and nothing is reset, as before. Own call counter `fan_start_calls` with the OC start call limit. The fan log line no longer says APPLY_FANS.

**Verified:** `bash -n` of install.sh, miner-control.sh, the conf, write-script-files.sh and the lib files, `node --check`; stub test of `start_miner`: start / stop false with FAN_ALGO only ( fans for it, no OC, stop state set ), both ( OC then fans, oc_only set ), neither ( nothing ), start / stop true with FAN_ALGO and APPLY_FANS off ( fans, then miner ), APPLY_FANS on ( FAN_ALGO used by `_apply_fans` ). NOT run: install.sh `--fan-algo` on a worker, a real miner-control, the Advanced field in a browser, the jq mapping on a real rig json. Rerun `tools\make-sha256sums.bat` before pushing.

## APPLY_FANS_NO_MINER: fans with MINER_START_STOP false ( off by default )

**What:** new miner-control setting `APPLY_FANS_NO_MINER` ( `--apply-fans-no-miner true|false` in install.sh, conf default `false` ) and a flightsheet override in the Advanced section ( dropdown "APPLY_FANS_NO_MINER ( conf ) / true / false", saved as `mc_apply_fans_no_miner`, read as `MC_APPLY_FANS_NO_MINER` like MINER_START_STOP ). When it is true and MINER_START_STOP is false ( no miner start, only the overclock profile ) miner-control also runs `gpu_apply_fans.sh` at the same moment as the OC profile: for OC_ALGO, or ALGO / CUSTOM_MINER, or with no argument ( the Fan tab default row ) when there is nothing else, even if OC_ALGO is empty. Same call limit as the OC profile apply. `_apply_fans` was split into `_apply_fans` ( the flightsheet APPLY_FANS check ) and `_run_fans <algo>` ( the call ). With MINER_START_STOP true nothing changes, the flightsheet APPLY_FANS decides. Also in the conf comments, install.sh help and `COMMANDS.md` table.

**Verified:** `bash -n` of install.sh, miner-control.sh, the conf, write-script-files.sh and the lib files, `node --check`; stub test of `start_miner`: start / stop false with the flag off ( OC only ), on with OC_ALGO ( OC then fans for OC_ALGO ), on without OC_ALGO ( fans for ALGO ), off without OC_ALGO ( nothing ), and start / stop true with the flag on ( OC then miner, no fans ). NOT run: install.sh with the new flag on a worker, a real miner-control, the Advanced dropdown in a browser, the jq mapping on a real rig json. A stop with the fans-only case sets the same `oc_only` state as the OC profile, so RESET_OC_ON_IDLE would reset the clocks on stop as it does for the OC profile. Rerun `tools\make-sha256sums.bat` before pushing.

## Fan tab note: only used with APPLY_FANS

**What:** a note at the top of the Fan tab in the same style as the Overclocking one: "- Fan settings are only used when the flightsheet has APPLY_FANS enabled."

**Verified:** page text only, NOT run in a browser.

## APPLY_FANS flightsheet option, miner-control applies the fans

**What:** replaces the previous "gpu_apply_ocs.sh always applies the fans" change. New **APPLY_FANS** checkbox next to APPLY_OC in the flightsheet ( saved as `apply_fans`, also an Apply Fans checkbox in the per slot toolbar options, shown in the flags list and kept out of the clipboard copy like APPLY_OC ). Miner scripts: `apply_fans` is read into `APPLY_FANS` ( `00-get_rig_conf.sh`, `02-load_configs.sh` and their copies in `write-script-files.sh` ). miner-control: new `_apply_fans`, called right after the OC apply when the miner is started ( both start paths ): runs `/usr/local/bin/gpu_apply_fans.sh <ALGO>` ( CUSTOM_MINER when there is no ALGO, no argument = the Fan tab default row when there is neither ), skipped with a log line when the script is not installed, a failure is logged and does not stop the start. The Overclocking script template ( built-in and `templates.json` ) has no fan call at all, so `gpu_apply_ocs.sh` only does clocks and power. Fans are only applied at miner start, nothing is reset on stop. Not covered: the `MINER_START_STOP=false` OC-profile-only path and the old `manual_start_gpu*.sh` scripts do not apply fans.

**Verified:** `bash -n` of miner-control and the three lib / write-script files, `node --check`, built-in OC template identical to the `templates.json` section and without a fan call; stub test of `_apply_fans`: unset / false = nothing ( also under `set -u` ), true with ALGO, with CUSTOM_MINER only, with neither ( no argument ), script missing = log line. NOT run: a real worker, the flightsheet checkbox in a browser, the jq mapping of `apply_fans` on a real rig json. Rerun `tools\make-sha256sums.bat` before pushing.

## gpu_apply_ocs.sh always applies the fans

**What:** the fan script call moved from the end of `gpu_apply_ocs.sh` to before the algo match. It now runs for every call, also for an algo with no row in the Overclocking table ( that call used to exit 1 at "No OC profile defined" before reaching the fan call ). It still exits 1 for an unknown algo, only the fans are applied first. Changed in the built-in template and in `templates.json`, docs and notes updated. Servers that keep their own `templates.json` need the same `overclocking` section replace as in the previous note ( the command in IMPORTANT-UPDATES ), re-save and apply the overclock profiles after.

**Verified:** generated the script from the template and ran it with stub `py-nvtool` and a stub fan script: known algo ( fans called, OC applied, rc 0 ), unknown algo ( fans called, rc 1 ), no fan script ( nothing, rc 1 ); the built-in template and `templates.json` section are identical. NOT run on a worker. Rerun `tools\make-sha256sums.bat` before pushing.

## templates.json overclocking section had the old fan lines

**What:** `static/config/templates.json` still held the old Overclocking script template ( FAN_MODE / FAN_VALUE per algo, fan-curve.service handling ). The dashboard loads that file over its built-in copy, so the generated `gpu_apply_ocs.sh` would have gone back to fan lines. The `overclocking` section now matches the built-in one: no fan lines, it calls `gpu_apply_fans.sh <algo>` if installed. Only that section changed, the rest of the file is byte for byte the same ( round trip checked ).

**Verified:** JSON loads, `overclocking` has no FAN_MODE / Fan Mode / Fan Value. NOT run: the dashboard loading it. A server that keeps its own copy still has the old section: `--update --all` only adds missing options and keeps existing values, so it does not replace it. IMPORTANT-UPDATES has a command that replaces only the `overclocking` section ( backup first ), tested on a copy of the file only, not on a server. Rerun `tools\make-sha256sums.bat` before pushing.

## Docs tab: Services page, default is Add a new worker

_( Services page: bold warning above the agent remove command that it removes the worker from the dashboard )_

_( Services page Miner-control: first command is install / update only, the second adds `--service gpu --enable` )_

_( the intro line of SERVICES.md also names the Flightsheets tab's miner-control install / remove buttons )_

**What:** the Settings Docs dropdown now opens on "Add a new worker" ( was Commands ), with a new **Services** entry right after it. It loads the new `SERVICES.md`: install and remove commands for every worker service ( agent, miner-control gpu / cpu / aux, watchdog incl. clean install, scheduler, fan curve ) plus status / journal commands, each in a code block with the viewer's copy button. The script commands use the same download, sha256 check, run pattern as `COMMANDS.md`, the remove commands for watchdog, scheduler ( `--remove` ) and fan are the ones the tabs' Remove buttons send. The Miner-control section notes that gpu / cpu / aux are the default service names only, custom names are not installed or removed by those commands. The agent and miner-control remove commands are new, written from the unit file names in their installers.

**Verified:** page text only. NOT run: the commands on a worker ( the agent and miner-control removes especially ), the Docs tab in a browser ( the page loads from GitHub, so it shows after you push ). Rerun `tools\make-sha256sums.bat` before pushing ( new file `SERVICES.md`, changed `static/index.html` ).

## Fan tab: double-click a Fan % or Curve box opens its graph

**What:** double-clicking a Fan % or Curve box opens the plot popup for that box, same as its gear button ( it stays open if it was already showing that box ).

**Verified:** `node --check` only. NOT run in a browser.

## Fan tab: section notes moved into tooltips

**What:** the notes after the "Per-Algorithm Fan Settings" and "Fan Service Settings" titles are now the titles' tooltips, same text.

**Verified:** page text only, NOT run in a browser.

## Overclocking rows get the active row highlight

**What:** Overclocking rows now highlight the row you click or edit, same as Scheduler and Fan, and the starter row is highlighted when the tab opens. Clearing the table is not covered, the next click or edit sets it.

**Verified:** `node --check` only. NOT run in a browser.

## Scheduler and Fan: starter row is selected when the tab opens

**What:** opening the Scheduler tab highlights its starter row, and opening the Fan tab ( or Clear, or Load from worker ) highlights the starter row below the default row, the same highlight a clicked row gets, as long as no row is already highlighted. Overclocking rows have no row highlight at all, so nothing changed there.

**Verified:** `node --check` only. NOT run in a browser.

## Watchdog tab popup text

**What:** the popup shown when opening the Watchdog tab now reads "in development, use with caution" / "test with mock option, only alerts sent" ( was the octaspace container miners note ).

**Verified:** `node --check` only.

## Mock Triggers checkbox ( watchdog test mode )

**What:** new **Mock Triggers** checkbox left of Confirm in Watchdog Config. It is saved in the config as `MOCK_TRIGGERS "1"`. With it on, the worker watchdog runs everything as usual ( checks, grace, cooldown, Taken counts, stop-after counters ) and still publishes the Status Log alert, but every action is only logged as `[MOCK] would ...`: service restarts, docker restart, custom script, stop mining, reboot, shutdown, and stopping the watchdog service itself. The alert reasons start with `[MOCK - nothing was done]`, email / sms notifications are still sent so they can be tested. It is read each cycle, so sending the config with it unticked makes actions real again without restarting the watchdog ( a log line says when it changes ).

**Verified:** stub test on the worker: all actions ( restart cpu / gpu / aux / fan, custom script, stop mining, reboot, stop watchdog service, docker ) produced `[MOCK]` lines and no subprocess call, alert text marked, turning it off makes `restart_service` real again; `node --check`, `bash -n`. NOT run: browser, a real worker. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog alert flashes its own severity, then returns to the highest

**What:** a new watchdog alert flashes the border in its own severity color ( e.g. Warn ), then the border goes back to the highest severity held since the last clear ( e.g. Critical ). Before, a lower alert flashed in the held highest color.

**Verified:** `node --check`, CSS read through. NOT run in a browser.

## Action Output: other messages flash over the watchdog color, then it comes back

**What:** while a watchdog alert color is held, a normal message ( or a failure ) flashes in its own accent / red color as before, then the border returns to the watchdog severity color. A new watchdog alert flashes in its severity color and keeps it.

**Verified:** `node --check`, CSS selectors read through. NOT run in a browser.

## Watchdog alert border color stays until Action Output is cleared

**What:** when a watchdog alert ( Mining, Logs or System ) arrives, the Action Output border takes its severity color and keeps it, it no longer fades after the flash. It shows the highest severity received since the last clear ( Critical over Important over Warn over Good ) and goes away when Action Output is cleared. Other messages still flash and fade as before. Replaces the previous "highest within the flash window" behavior.

**Verified:** `node --check` only. NOT run in a browser.

## Action Output border follows the highest recent severity

**What:** the Action Output flash border takes the highest severity among the alerts that arrived during the current flash window ( Critical over Important over Warn over Good ), instead of the latest alert's. A lower severity arriving later does not lower it, it resets when the flash ends.

**Verified:** `node --check` only. NOT run in a browser.

## Severity for System and Mining rows, colored Action Output alerts

**What:** System rules and Mining ( per algorithm ) rows got a **Severity** column ( Good, Warn, Important, Critical, same colors as the Watch Terms table ). Worker: new 9th field in `SYSTEM_RULES` and a `SEVERITY` key in each algorithm block ( added with `warn` to existing configs by the conf merge ), the alert title is now `[SEVERITY] ...` ( System: `[WARN] system gpu_temp`, Mining: `[WARN] <algo> unhealthy` ), so the Status Log entry shows the severity color and counts in the severity filter / rig badge like Watch Terms already did. Dashboard: the alert row in Action Output gets a border in the severity color and the box flashes in that color ( was the plain accent color ). Applies to all three tabs since they share the alert path.

**Verified:** worker: system rule parse with and without the 9th field, conf merge adds `SEVERITY "warn"` to a block; `node --check`, `bash -n`. NOT run: browser rendering of the new column and colors, real workers. Existing Mining alert titles now carry `[WARN]` by default. Rerun `tools\make-sha256sums.bat` before pushing.

## Watchdog System tab ( System Monitor )

**What:** new **System** tab in Watchdog Config, before Mining. A table of rules: Hardware ( GPU crash, GPU temp / power, CPU temp, Internet not responding ), Temp Limit, Power Limit, Hosts, Grace Checks, Cooldown ( s ), Stop After Fails, Taken ( Refresh Counts reads `/run/rigcontrol/system_watchdog_counts.json` ), with a When Triggered action box and per rule Custom Script. Fields not used by the chosen hardware are disabled, rows with no hardware chosen are skipped. **Enable System Monitor** and its interval ( min 5, default 10 ) are the first box of the loops row. Worker: `rigcontrol_watchdog.sh` / `.py` read `SYSTEM_WATCHDOG_ENABLED`, `SYSTEM_INTERVAL_SECONDS`, `SYSTEM_RULES` and `SYSTEM_RULE_SCRIPT_BEGIN/END`, and run their own loop with the log watcher style grace / cooldown / stop after. New actions `ACTION_STOP_MINING` and `ACTION_SHUTDOWN`. Alerts from it show "Rule" in the server's alert label. A "lower power limit" action is not implemented.

**Verified:** worker side with stub `nvidia-smi`, fake hwmon and a local socket: rule parse, GPU ok / hot / lost / count drop, CPU temp, internet up / down, grace 3 / cooldown / stop after 2 cycle, conf merge adds the new keys; `bash -n`, py_compile, `node --check`; the SYSTEM_RULES / script regex round trip in node. NOT run: any browser rendering of the new tab, real workers or GPUs, the watchdog service, Windows. The GPU count baseline resets when the watchdog restarts. Rerun `tools\make-sha256sums.bat` before pushing.

## Scheduler checks every 10 seconds

**What:** the worker scheduler's check interval default is 10 seconds ( was 20 ), so a start / stop time or a saved schedule change is acted on within about 10 seconds. The unit file has no `--interval`, so the new default applies after the next agent update and a scheduler service restart.

**Verified:** py compile of the extracted script, not run on a worker.

## Scheduler reads its schedule file only when it changed

**What:** the worker scheduler no longer parses `rigcontrol-scheduler.json` on every 20 second check, it compares the file's modified time and size and only re-reads it when they changed ( logs "schedule file changed, reloaded" ). The checks themselves still run every 20 seconds, they have to, to notice a start / stop time passing, they just reuse the parsed schedule.

**Verified:** the extracted script: 5 checks with an unchanged file parse it once, an edit is picked up on the next check; the earlier simulated clock cases ( start, overnight, stop restore, edits mid-window ) still give the same results. NOT run as a service on a real worker, the installer was not re-run.

## Scheduler leaves an already running flightsheet alone

**What:** when a schedule starts and the slot's service is running with exactly that flightsheet already in `rig-<slot>.json`, nothing is written or restarted, it just keeps running. At the stop time the slot is stopped ( there is no different previous flightsheet to put back ). A different flightsheet, or the same one saved but not running, behaves as before ( written and restarted at the start ).

**Verified:** the worker script run with a simulated clock and stub service calls: same flightsheet already running ( no restart at the start, stop at the end ), same flightsheet saved but stopped ( restart, stop ), plus the earlier cases ( stopped / running / nothing before ). NOT run as a service on a real worker.

## Scheduler only restarts what was running, stops the rest at the end

**What:** before this the stop time wrote back the previous `rig-<slot>.json` and restarted the slot service even when the slot was only saved, not running ( a CPU flightsheet that was saved but stopped started mining after the night window ), and with no previous file nothing happened at the stop time so the scheduled flightsheet kept running. Now the scheduler remembers at the start whether the slot's service was active. At the stop time the previous file is put back ( if there was one ) and the service is restarted only when it was running before, otherwise it is stopped ( also when there was no previous flightsheet ). A scheduled flightsheet with no previous file stays in `rig-<slot>.json` but the service is stopped. The start still restarts the service ( so it starts if it was stopped ).

**Verified:** the worker script run with a simulated clock and stub service calls over a night window: saved but stopped ( restart at start, stop at the end, old file restored ), running before ( restart, restart ), nothing before ( restart, stop ). NOT run as a service on a real worker, the installer was not re-run. The state file of a window that is already running when this is updated has no active flag and is treated as "was running" ( restart at the stop ).

## Scheduler row remove button same size as the other tabs

**What:** the row x in the Scheduler is the same small x button as in Overclocking / Fan ( 24px ), it was a full size button.

**Verified:** node syntax check, not run in a browser.

## Scheduler and Fan rows highlight the active row

**What:** the row you click or type in gets the selected row background ( the same color as the selected Watchdog row ) in the Scheduler and Fan tables. Overlap red rows in the Scheduler keep their red.

**Verified:** node syntax check, not run in a browser. If you meant a different background ( for example every row tinted ), tell me.

## Watchdog log terms show an empty first row

**What:** opening the Watchdog tab with no log term rows adds an empty one ( like the algorithm table above it ). Only when the table is empty, loaded profiles are not touched.

**Verified:** node syntax check, not run in a browser.

## Scheduler shows an empty first row

**What:** opening the Scheduler tab with no rows adds an empty schedule row ( like + Add Schedule ), the way the Fan tab does. It only happens when the editor has no rows, so loaded schedules are not touched.

**Verified:** node syntax check, not run in a browser.

## Fan Service Settings back to one row that wraps

**What:** the 8 fields are on a single row and wrap onto the next line only when there is not enough room ( was a fixed 4 per row ). Widths and spinners are unchanged.

**Verified:** node syntax check, CSS only, not run in a browser.

## Fan Service Settings spinner arrows visible again

**What:** the arrows were collapsing in the tall boxes ( their height was 100% of an auto height ), they now have a fixed 2.8em height / 16px width inside the 3.2em box, always visible, and the box padding is smaller so the number and arrows fit in the longest-title width. Firefox uses its own native spinner.

**Verified:** CSS only, not run in a browser ( I can't see the spinner rendering here ), tell me if they are still missing and in which browser.

## Fan % or Curve boxes share one width

**What:** all the Fan % or Curve boxes are the same width, at least the longest of the column title and the longest value in any row ( plus 28px ), so they stay aligned and a short value never shrinks below the longest one. The Algorithm boxes still size individually.

**Verified:** node syntax check, not run in a browser.

## Fan Service Settings boxes taller for the spinners

**What:** the 8 boxes are taller ( 3.2em ) and the up / down arrows fill the full height, the width is exactly the longest title ( no extra padding ).

**Verified:** CSS / node syntax check, not run in a browser.

## Empty Fan % or Curve boxes have no placeholder text

**What:** removed the "e.g. 75 or 30:30,40:45,..." placeholder from the Fan % or Curve boxes ( default row too ), an empty box is now blank and as wide as its column title.

**Verified:** node syntax check.

## Fan Service Settings fields are number boxes with up / down spinners

**What:** the 8 Fan Service Settings fields are number inputs with spinners ( interval steps 0.5 from 0.5, the others step 1 from 0, max backoff from 1 ). Blank still means leave the value on the worker as it is, the saved values and the command are unchanged.

**Verified:** markup only, not run in a browser.

## Fan Service Settings spacing

**What:** the 4-per-row grid now sets its column and field widths directly from the measured longest title ( not only through a CSS variable ) and has a 22px gap between columns, 12px between rows, so the fields no longer pack together.

**Verified:** node syntax check only, not run in a browser, I could not reproduce what you saw, tell me if it still looks packed.

## Fan saved list: Service Settings column

**What:** a **Service Settings** column after Default shows true / false for the profile's Apply service settings on send checkbox ( true = Send it ! writes its Fan Service Settings into fan-curve.service ). Sized to its content like the first four columns.

**Verified:** node syntax check, not run in a browser.

## Fan load header reads as one sentence

**What:** after Load from worker the Fan header reads "( 1 ) worker selected - loaded from: NAME the fan service settings and curve ( as the default )" ( header note "- loaded from: NAME", status "the fan service settings and curve ( as the default )" ).

**Verified:** node syntax check, not run in a browser.

## Fan load status note shortened

**What:** the status after Load from worker reads "Loaded the fan service settings and curve ( as the default )", the worker name is already in the header.

**Verified:** node syntax check.

## Fan Service Settings: 4 per row

**What:** the Fan Service Settings fields are laid out 4 per row ( 2 rows of 4 ).

**Verified:** CSS only, not run in a browser.

## Fan Service Settings fields shrink to the longest title

**What:** every Fan Service Settings field is as wide as the longest title ( measured with the label font ) plus 24px, all the same width, instead of the fixed 110-120px.

**Verified:** node syntax check, not run in a browser.

## Fan Algorithm box sizes to its content too

**What:** the Algorithm boxes size to their text ( or placeholder ) plus 28px, same as Fan % or Curve, and neither box is ever narrower than its column title plus the padding. The two columns shrink to their widest box.

**Verified:** node syntax check, not run in a browser.

## Fan % or Curve field sizes to its content

**What:** the Fan % or Curve boxes in the Fan table are as wide as their text ( or their placeholder when empty ) plus 28px padding, and grow / shrink while typing, loading a profile or applying from the plot. The column shrinks to the widest box.

**Verified:** node syntax check, not run in a browser.

## Fan plot buttons right justified

**What:** Apply, Reset and Close are all right justified together in the plot module ( was Close alone on the right ).

**Verified:** CSS only, not run in a browser.

## Settings Docs: Open on GitHub link left justified

**What:** the Open on GitHub link in the Docs viewer bar now sits right after Reload with the other controls instead of being pushed to the right edge.

**Verified:** CSS only, not run in a browser.

## Fan list column widths no longer smaller than their headers

**What:** the measured widths of the first four columns now use the header's own font ( weight, letter spacing, uppercase ) and 14px extra, so a column is never narrower than its header title.

**Verified:** node syntax check, not run in a browser.

## Fan plot buttons: Apply, Reset, Close

**What:** the plot module's buttons are Apply ( green ), Reset ( Clear colors ) and a Close button right justified. The colors were missing because the module moved out of the Fan tab, their rules were scoped to it, they now apply to the module itself.

**Verified:** CSS / markup / node syntax check, not run in a browser.

## Fan plot module opens centered

**What:** the plot module opens in the middle of the screen like Send Cmd / Logs instead of next to the field.

**Verified:** node syntax check, not run in a browser.

## Fan plot module resizable

**What:** the plot module can be stretched from its bottom right corner ( min 360 x 300 ), the plot scales with it ( it keeps its proportions inside the module ). Default size 660 x 400.

**Verified:** CSS only, not run in a browser.

## Fan plot popup is a full module

**What:** the plot popup is now a real floating module like Send Cmd / Logs ( same frame, header with the title and a close x ) and is moved to the page body when the Fan tab starts, so it is no longer clipped or stacked behind the tabs. It still opens next to the gear button's field. Its CSS reuses the Logs module rules ( copies of the `#logs-modal` frame / header / theme selectors for `#fan-plot-wrap` ).

**Verified:** node syntax check, not run in a browser ( stacking order, the frame / theme styling and positioning need a look ).

## Popups default to 80% of the screen width

**What:** the big popups now default to 80% of the window width: Send Cmd ( was 75% ), Logs ( was 70% ), Raw content ( was 720px ), Quick actions ( was the tab row width ), the known miner / coin templates editors ( was 760px ), the miner configuration popup ( was 480px ) and the color scheme JSON popup ( was 560px ). The small dialogs ( unlock, pools, wallet save, custom URL, GPU clocks / reset, update agent / server, color scheme ) are unchanged. A size you dragged and saved still wins.

**Verified:** CSS only plus a node syntax check, not run in a browser, the wider miner configuration and color scheme JSON popups may need a touch.

## Fan plot is a popup, opened with a gear button

**What:** the plot moved out of the page into a popup window with the Apply and Reset buttons and a close button. It opens from a gear button after each Fan % or Curve box ( the default row too ), not on focus. Clicking the gear again, the x, Esc, or a click outside closes it ( unapplied plot changes are dropped ). It sits under the field ( flips above when there is no room ) and follows it on scroll / resize. Clicking the curve example / Load from worker buttons keeps it open. Dragging, adding / removing points, the draft behavior and typing in the field redrawing the plot are unchanged.

**Verified:** node syntax check, not run in a browser ( positioning, the gear button layout and the click-outside handling especially ).

## Fan saved list columns

**What:** the first four columns ( Fan Name, Apply To, Apply Algo, Default ) are as wide as their longest entry or header, so header and rows still line up, and Algo(s) and Fan % or Curve share the remaining width.

**Verified:** node syntax check, not run in a browser ( the widths are measured with a canvas using the list font ).

## Fan header note: loaded from worker

**What:** after a Load from worker the Fan header reads "( 1 ) worker selected - loaded from worker: NAME". It is cleared by Clear and by loading a saved profile.

**Verified:** node syntax check, not run in a browser.

## Fan tab loads from the worker when opened

**What:** opening the Fan tab with exactly one worker selected ( or one in Apply to ) runs Load from worker automatically. It is skipped when the editor already holds work ( a profile selected, a name typed or an algo row filled ), so switching tabs never wipes edits.

**Verified:** node syntax check, not run in a browser or on a worker.

## Fan: Load from worker clears, loads the service settings and the default curve

**What:** **Load from worker** ( one Apply to worker ) now clears the editor, reads `fan-curve.service` and fills the Fan Service Settings with the flags found in it ( interval, hysteresis, ... ), and puts the service's `--curve` into the **default** row ( a service with only a curve just loads the default ). Algo rows are left empty, profile name cleared. A worker without the service shows a status message.

**Verified:** the parsing run in node on the sample unit ( all 8 flags + curve ) and on a curve-only unit ( curve as default, no service values ); node syntax check. NOT run on a worker or in a browser.

## IMPORTANT-UPDATES note for the Scheduler

**What:** added an update note for the Scheduler tab ( what it does, that the agent update writes the service but doesn't enable or start it, how to start it ).

**Verified:** text only.

## IMPORTANT-UPDATES note for the Fan tab

**What:** added an update note for the new Fan tab ( what moved, the one-time migration on first open, send the fan profiles and the overclock profiles again ).

**Verified:** text only.

## Fan plot Apply tooltip

**What:** removed "( nothing is sent to the workers )" from the plot Apply button's tooltip.

**Verified:** text only.

## Fan Service Settings ( daemon options ) per profile

**What:** a Fan Service Settings box in the Fan tab with the fan_curve.py options ( interval, hysteresis, cooldown delta / seconds, resume delay, max backoff, reinit after, ignore after ), blank = leave as is, the service default shown as placeholder. They are saved in the fan profile ( `service`, `service_apply` on both servers ). A **Apply service settings on send** checkbox ( off by default, saved with the profile ) decides whether Send it ! writes them: the flags are rewritten in fan-curve.service with sed, and daemon-reload + restart only run when the unit actually changed ( before an Apply Algo ). A worker without the unit prints a note. With several checked profiles per worker, conflicting values for the same option refuse to send. Install does not use them ( the installer only takes --curve ), use Send it ! after installing. Numbers are validated ( whole numbers for reinit / ignore after ).

**Verified:** the generated command run in bash with stub systemctl on a copy of the unit ( flags rewritten, daemon-reload + restart; second run unchanged, no restart ); node syntax check, py_compile of both servers. NOT run on a worker or in a browser, new server fields not curl tested.

## New fan profile starts with the install default curve

**What:** a new ( or cleared ) Fan profile fills the default row with `30:30,40:45,50:65,55:90,65:100`, the curve `install_fan-curve.sh` puts in fan-curve.service ( the same as the curve example button ). Loaded profiles keep their own default, profiles saved before the default existed stay blank. Clear it to leave the fans alone for unknown algos.

**Verified:** node syntax check, not run in a browser.

## Fan: "default" in Apply Algo, Restart service checkbox removed

**What:** the Apply Algo dropdown has a **- Default -** entry ( selected by default, also after Clear, internal value `__default__` so it can't clash with an algo name ) that runs `gpu_apply_fans.sh` with no algo at all ( the script no longer needs an algo argument: no algo falls to the default row, `__default__` is only the dropdown's internal value ), which has no row so it falls to the default row: a curve is written into fan-curve.service and the service restarts if it changed ( or starts if it was stopped ), a percent stops the service and sets the fixed speed, a blank default does nothing. **- save only -** is still there, a loaded profile keeps its saved choice. The Restart service checkbox and its code are gone.

**Verified:** node syntax check. The script path is the one tested for unknown algos earlier. NOT run in a browser or on a worker.

## Restart service tooltip shortened

**What:** the tooltip is now "Restart service with default curve applied, when no Apply Algo chosen". Behavior unchanged.

**Verified:** text only.

## Fan Restart service applies a curve default

**What:** with Restart service checked and the default row set to a curve, Send it ! writes that curve into `fan-curve.service` ( sed on `--curve`, daemon-reload ) before restarting it, so the default is live immediately. A percent or blank default only restarts. The checkbox tooltip says the default curve will be applied.

**Verified:** the generated restart command run in bash with stub systemctl against a copy of the unit ( curve rewritten, daemon-reload, restart ); node syntax check. NOT run on a worker or in a browser.

## Fan default: unknown algos go back to the default

**What:** the first row of the Fan table is now a fixed **default ( no algo matches )** row with its own Fan % or Curve field ( it plots like the others ). In the generated `gpu_apply_fans.sh` the `*)` case uses it: a curve updates fan-curve.service ( restart only if changed ), a percent stops the service and sets the fixed speed. Blank default keeps the old behavior ( fans left alone, exit 0 ), and a row with an empty Fan field still leaves the fans alone. The default is saved in the profile ( `default_fan`, both servers ), shown as a Default column in the saved list, and with several checked profiles per worker different defaults refuse to send. Install passes `--curve` with the default when it is a curve.

**Verified:** generated fan script run with stub py-nvtool / systemctl: unknown algo with a curve default ( rewrites `--curve` ), percent default ( stops service, setfan 60 ), blank default ( nothing, exit 0 ), a blank row with a default set ( nothing ); Install command text with the curve; node syntax check, py_compile of both servers. NOT run in a browser or on a worker, and the new server field was not curl tested ( same pattern as the other fields ).

## Fan Send it ! option: Restart service

**What:** a **Restart service** checkbox next to Confirm in the Fan toolbar. When checked, Send it ! ( single or checked profiles ) restarts `fan-curve.service` right after the script is written and before Apply Algo runs, so a percent algo can still stop the service afterwards. A worker without the service prints a note and nothing is restarted. Off by default, not stored in the profile.

**Verified:** node syntax check, command text checked, not run on a worker or in a browser.

## Fan plot hint wording

**What:** the plot hint now says "( the plot is a draft until Applied )".

**Verified:** text only.

## Default tab width 80% of the screen

**What:** the tabs whose default width followed the width of the tab row ( Stats, Wallets, Flight Sheets, Scheduler, Overclocking, Fan, Watchdog, Settings, Status Log, Worker detail ) now default to 80% of the window width. Overview / GPU's / CPU's keep their content based width. A width you dragged and saved is kept.

**Verified:** node syntax check only, not run in a browser.

## Fan plot buttons: Apply / Reset

**What:** the buttons under the plot are just Apply ( green, like the Install buttons ) and Reset ( the Clear button colors ). Same actions as before.

**Verified:** CSS / markup only, not run in a browser.

## Wallets tab moved to the first place of the second tab row

**What:** Wallets is now the first tab of the second row ( before Flight Sheets ), out of the main row.

**Verified:** tab markup checked, not run in a browser.

## Fan plot is a draft: Apply to Fan % or Curve / Reset to Fan % or Curve

**What:** dragging, adding and removing points now only change the plot ( the title says when it has unapplied changes ). **Apply to Fan % or Curve** writes the plot's curve into the active row's Fan % or Curve field, **Reset to Fan % or Curve** throws the plot changes away and draws the field's value again. Typing in the field, or clicking another row's field, also drops the draft. Nothing is sent to workers by these buttons ( Send it ! does that ). Double-click on a % / empty row starts a draft from the example curve.

**Verified:** node syntax check only, not run in a browser.

## Fan curve plot in the Fan tab

**What:** above + Add Algorithm there is an SVG plot ( temp on x, fan % on y ) of the row whose Fan field was clicked last ( first row by default ). Drag a point to move it ( whole degrees / percents, kept between its neighbours, live "55C 90%" readout while dragging ), double-click empty space to add a point, double-click or right-click a point to remove it ( minimum 2 ), double-click on an empty or % row to start from the example curve. Changes stay a draft in the plot until Apply to Fan % or Curve ( see the entry above ), and typing in the field redraws the plot. A plain % shows as a dashed flat line ( not draggable ). The x axis is 20-100 C and widens if a curve has points outside it.

**Verified:** node syntax check only. NOT run in a browser, so dragging, the pointer capture and the plot's look are untested.

## Second tab row: Flight Sheets, Scheduler, Overclocking, Fan, Watchdog

**What:** those five tabs moved out of the main tab row into a second row directly under it ( `#view-tabs-sub`, same tab styling, top and side layouts both follow the main row, the worker detail bar goes below it ). Clicking, active highlight, icons ( Settings icon fields ), view-only disabling and default widths work as before. Fan was not in the request, it moved with its siblings, say if it should go back to the main row.

**Verified:** node syntax check, tab markup checked. NOT run in a browser, so the second row's spacing / divider in the top and side layouts may need a touch.

## Fan settings moved from Overclocking into a new Fan tab

**What:** the "Fan % or Curve" column left the Overclocking tab ( row, header, curve-example button, raw hint, and the FAN_MODE / FAN_VALUE lines and the fan-curve.service handling in the generated `gpu_apply_ocs.sh` ). The new **Fan** tab has the same layout as Overclocking / Scheduler: a row per algo ( algorithm with suggestions, Fan % or Curve, delete ), curve example button, Fan Name, Apply to, Apply Algo ( save only, or also run the script for that algo ), Confirm, Send it !, Save, Delete, Clear, and a saved list with multi select ( Send it ! sends the checked ones each to its own Apply To, combined per worker, the same algo in two checked profiles for one worker refuses ). Send it ! writes `/usr/local/bin/gpu_apply_fans.sh <algo>` ( percent: stops fan-curve.service and sets py-nvtool --setfan, curve: updates `--curve` in fan-curve.service and restarts only when it changed, an unknown algo or blank value does nothing and exits 0 ). The generated `gpu_apply_ocs.sh` calls it at its end when it is executable, so OC works the same without it. The top row has its own workers selector with a green Install ( verified `Fan-control/py-nvtool/install_fan-curve.sh`, which enables and starts the service ) and a red Disable and remove: ( stops and removes fan-curve.service and fan_curve.py, asks first ). Fan profiles are stored on the dashboard server ( `fan_profiles` and `fan_migrated` in `rigcontrol_config.json`, `GET /api/fan-profiles`, `PUT` / `DELETE /api/fan-profiles/{id}`, `POST /api/fan-profiles-migrated`, in both servers and both shipped configs ). The first time the Fan tab is opened, fan values found in the saved overclock profiles ( old scripts still parse ) are copied into Fan profiles of the same name with the overclock's Apply To, then the migrated flag is set. The overclock profiles themselves are not touched until saved again. New tab icon field in Settings. Fan-control README, Overclocks README and FEATURES updated.

**Verified:** the generated fan script run in bash with stub py-nvtool / systemctl: percent ( stops the service, setfan ), curve changed ( rewrites `--curve`, daemon-reload, restart ), curve unchanged and service stopped ( starts it ), blank row and unknown algo ( no change, exit 0 ); the generated `gpu_apply_ocs.sh` has no fan lines, passes `bash -n` and calls the fan script; `parseOcScriptRows` reads old scripts ( fan kept ) and new ones; Pi server run locally with curl on the new endpoints ( list, save, migrated flag persisted, delete, 400 on empty name ); node syntax check; py_compile of both servers. NOT run: anything in a browser ( the Fan tab layout and CSS, the migration from existing overclock profiles ), real workers / GPUs, `install_fan-curve.sh` through the new button, the Windows server.

## Closed Apply to boxes size to the longest worker name

**What:** every closed Apply to box ( the 'Workers' toggle in Send Cmd, Flight Sheets, Overclocking, Watchdog, Stats, Agent conf, Scheduler, the install / remove rows, and the per-worker ones ) is as wide as the longest of 'Workers', 'N workers' and the worker names plus its padding, and its group no longer stretches with the toolbar. `sizeWorkerToggles()` measures the text with a canvas in the box's own font, and runs after each render and on a tab switch ( only does the work when the worker names or the number of boxes changed ).

**Verified:** node syntax check only, not loaded in a browser, the toolbar layout around the boxes may need a touch.

## Worker dropdowns size to their longest item

**What:** the Apply to worker dropdowns ( Send Cmd, Flight Sheets, Overclocking, Watchdog, Stats, Agent conf, Scheduler, the install / remove rows and the per-worker ones ) are as wide as their longest item ( a worker name, or -Clear Selected- ) plus a little padding, not a fixed 220 px / the width of the box that opens them. `positionFloatingList` got an `autoWidth` option, used by `positionApplyToDropdown` and the install / remove rows. A list wider than the window is cut to the window width.

**Verified:** node syntax check only, not loaded in a browser.

## Install / remove rows: workers box at the far left

**What:** the "Apply to:" text in front of the row's workers dropdown is removed, the Workers box is the first thing at the far left of the row ( its tooltip explains it ).

**Verified:** html edit only, not loaded in a browser.

## Install / remove rows: own workers selector

**What:** the install / remove service row of the Flight Sheets, Scheduler and Watchdog tabs starts with its own **Apply to** workers dropdown ( Workers = the workers selected in the main list, Select All, Clear Selected, or ticked workers ), separate for each tab and separate from the tab's own Apply to. The Install / Remove buttons of that row act on it, a Confirm copy to Send Cmd gets the `# APPLY_TO=` line from it.

**Verified:** node syntax check only, not loaded in a browser.

## Scheduler: row delete is an X

**What:** the row Delete button is a red X ( tooltip "Delete this row" ), the column is narrower.

**Verified:** node syntax check only, not loaded in a browser.

## Scheduler: days list opens over the panel

**What:** the days checklist was clipped by the table / panel ( no room to choose the days ). It is now a fixed position list placed under ( or above, when there is no room ) the Days box with the same helper as the Apply to dropdowns, above everything else, and it closes when another one opens or the page scrolls / resizes.

**Verified:** node syntax check only, not loaded in a browser.

## Remove row label shortened

**What:** the remove labels in the Flight Sheets, Scheduler and Watchdog install / remove rows are now just "Disable and remove:".

**Verified:** text edit only.

## Install / remove service rows: divider below

**What:** the install / remove service row of the Flight Sheets, Scheduler and Watchdog tabs has a thin grey divider ( `--border-modal` ) below it, with a little space above and below.

**Verified:** css only, not loaded in a browser.

## Watchdog tab: install / remove service buttons

**What:** a row above the Mining / Logs tabs: **Install** ( green, runs the sha256 verified `watchdog/rigcontrol_watchdog.sh` command: program, venv, an empty config if there is none, `rigcontrol_watchdog.service`, existing config kept, the service is not started ) and **Remove** ( asks first, stops, disables and removes `rigcontrol_watchdog.service` and `/usr/local/bin/rigcontrol_watchdog.py`, the config is kept ). Both go to the Watchdog tab's Apply to workers ( the selected workers when it is on Workers ), the tab's Confirm checkbox copies the command to Send Cmd first.

**Verified:** node syntax check, both commands syntax checked with dash. NOT run on a worker or in a browser.

## Scheduler: service install / remove row at the top

**What:** **Install** ( green ) and **Remove** moved out of the Add Schedule button row into a row at the top of the Scheduler panel, same look as the Flight Sheets row: "Install a missing scheduler service:" and "Disable and remove the scheduler service:". The ids and the commands are unchanged.

**Verified:** html move only, not loaded in a browser.

## Flight Sheets: service install / remove row at the top

**What:** the "Install a missing service:" / "Disable and remove a service:" row is now the first row of the Flight Sheets editor, above the GPU / CPU / AUX tabs and the Apply to slot row.

**Verified:** html move only, not loaded in a browser.

## Flight Sheets: service buttons on one line, green install buttons

**What:** "Disable and remove a service:" CPU / GPU / AUX now follows the install buttons on the same line ( it wraps on a narrow panel ), and the install buttons ( GPU, CPU, AUX ) are green ( success color border and text, light green background, hover ).

**Verified:** css / html only, not loaded in a browser.

## Scheduler tab: Remove service button

**What:** **Remove service** next to Install service: asks first, then stops, disables and removes `rigcontrol_scheduler.service` and `/usr/local/bin/rigcontrol_scheduler.py` on the Apply to workers ( the selected workers when it is on Workers ). The schedule file and the state file are kept, a flightsheet a schedule applied stays as it is. It is a local command ( no download ), Confirm copies it to Send Cmd as well. Note the agent install / update writes the service again.

**Verified:** node syntax check and the command syntax checked with dash. NOT run on a worker or in a browser.

## Flight Sheets: Disable and remove a service per slot

**What:** a second row after "Install a missing service:": "Disable and remove a service:" with **CPU**, **GPU**, **AUX** buttons. Each asks first ( lists the workers ), then runs `systemctl disable --now`, deletes `/etc/systemd/system/miner-control_<slot>.service`, `daemon-reload` and `reset-failed` on the Apply to workers ( the selected workers when it is on Workers ). It always uses the default `miner-control_<slot>.service` name, not `CPU_SERVICE_NAME` / `GPU_SERVICE_NAME` / `AUX_SERVICE_NAME`, so a custom service such as `keryxd.service` is never deleted. `rig-<slot>.json` is kept. Confirm copies the command to Send Cmd as well.

**Verified:** node syntax check, the generated command syntax checked with dash. NOT run on a worker or in a browser.

## Flight Sheets: Install service label

**What:** the label of the per-slot install buttons is now "Install a missing service:".

**Verified:** text edit only.

## Scheduler tab: hint wording

**What:** the Schedules hint ( and `scheduler/README.md` ) now says "A flightsheet is copied to the worker when you Send it !, send again to update saved flightsheets." ( there is no Apply button any more ).

**Verified:** text edit only.

## Scheduler tab: multi select in the saved schedules list

**What:** the saved schedules list has a check box per entry and a select all in the header ( same as the Flight Sheets list ). With entries checked, **Delete** deletes all of them ( asks first, lists the names ) and **Send it !** sends the checked ones instead of the editor: each schedule goes to its own Apply To workers ( the selected workers when it has none ), the rows of schedules that go to the same worker are combined into one schedule file for it, and any overlap in the same slot on a worker refuses the whole send with the names of the two schedules. Confirm can only be used when every worker gets the same command ( otherwise it asks to untick it ). The mode dropdown applies to all. Clicking an entry still loads it into the editor.

**Verified:** node syntax check only, not loaded in a browser, the multi send was not tried on workers.

## Scheduler tab: text field background

**What:** the Scheduler Name box was grey: the Flight Sheets tab styles `.fs-field-input` ( background, border, focus ) under `#fs-modal` only, so `#scheduler-modal .fs-field-input` and its `:focus` are added to those rules. The flightsheet dropdown and the time fields in the rows use the same class and get the same look.

**Verified:** css only, not loaded in a browser.

## Scheduler tab: Save, Delete and Clear button styling

**What:** the Save button had no styling: the Flight Sheets tab styles its buttons by id ( `#btn-save-fs`, `#btn-delete-fs`, `#btn-clear-fs` ), so the Scheduler's `#btn-sched-save`, `#btn-sched-delete` and `#btn-sched-clear` are added to those same rules ( save colors, danger colors, clear colors, with hover ).

**Verified:** css only, not loaded in a browser.

## Scheduler tab: filter row order

**What:** the filter row is now algo, miner, then the search box last ( the search takes the free width ).

**Verified:** text edit only, not loaded in a browser.

## Scheduler tab: Scheduler Name, saved schedules list

**What:** a **Scheduler Name** field left of Apply to, **Save** and **Delete** buttons and a list under the toolbar in the Flight Sheets list style ( columns Scheduler Name, Apply To, On, Flightsheet, Slot, Start, Stop, Days, rows joined with | ). An entry is a named schedule set: the name, the Apply to workers and all rows. Click an entry to load it, Save with the same name overwrites, Delete asks first. Saving is refused for overlapping rows, same as Send it !. Stored on the dashboard server: new `GET /api/schedules`, `PUT` / `DELETE /api/schedules/{id}` in both server programs, kept in `rigcontrol_config.json` under `scheduler_profiles` ( added as `{}` to both shipped configs, an existing config gets it on the first save, `--update --all` adds it ). Not part of the server's backup / restore list.

**Verified:** py_compile of both servers, the Pi server started locally and GET / PUT / DELETE / empty-name 400 tried with curl ( the entry was written to and removed from `rigcontrol_config.json` ), node syntax check. NOT run: the list, Save / Delete / load in a browser, the Windows server.

## Scheduler tab: flightsheet search, algo and miner filters

**What:** a filter row under Add Schedule ( search by name or pool, algo, miner, the same filters as the Flight Sheets list ) narrows the flightsheet dropdown of every row. A row's selected flightsheet always stays in its dropdown so a filter never blanks a row. The algo and miner lists are built from the flightsheets that can be scheduled.

**Verified:** node syntax check only, not loaded in a browser.

## Scheduler tab: flat dark panel, grey border, width sizer

**What:** the Scheduler panel now gets the same flat dark background, grey border and header label styles as the other tabs ( the `#fs-modal` rules it was missing, including the `body[data-info-label-*] ... .cmd-header` ones, are shared with `#scheduler-modal` ), and the right edge sizer works: the tab is in the resizable tab list ( width saved in `rigcontrol_scheduler_modal_width` ) and in the expand-all list.

**Verified:** css selectors listed and the JS syntax checked, not loaded in a browser. The earlier zip had only part of these rules, if the panel still looks different tell me what.

## Scheduler tab: same styling as the Flight Sheets tab

**What:** the Scheduler panel uses the Flight Sheets tab's markup for its bottom toolbar ( `fs-list-toolbar` / `fs-toolbar-row`: "Apply to" with its label above the Workers box, an "On send" dropdown with its label above, then Confirm, Send it !, Clear on the right ). The panel's dialog, header, body, toolbar and button styles are shared by adding `#scheduler-modal` to the existing `#fs-modal` rules ( 41 selectors in `app.css` ), the custom bottom-row css is gone.

**Verified:** HTML div balance of the panel checked, css selectors listed, not loaded in a browser, so the spacing may still need a touch.

## Scheduler tab: layout fixes, no enabled checkbox

**What:** the red empty box under the table was the overlap warning, `.hidden` has no global rule so it showed empty: `.sched-warning.hidden` now hides it. The bottom bar ( Apply to, Confirm, mode, Send it !, Clear ) was stacked full width because `.field-group` and `.cmd-btn-row` stretch: it is one wrapping row now ( Apply to takes the free width ). The "Scheduler enabled" checkbox is removed, a send always writes `enabled: true`, what happens on send is chosen with Save only / Save and start scheduler.

**Verified:** node syntax check, CSS read against the screenshot, not loaded in a browser.

## Scheduler service installed by the agent install / update ( not enabled or started )

**What:** the scheduler installer moved to `rigcontrol_agent/ubuntu/rigcontrol_scheduler.sh` ( `scheduler/rigcontrol_scheduler.sh` is gone, delete it from your repo if you already pushed it ) and is part of `rigcontrol_agent/install.sh` ( new install and update, also the per-file update choice ), `compare-agent-files.sh` and `generate-copy-paste-update.bat` ( `copy-paste-update.sh` itself is NOT regenerated, run the bat ). It writes `/usr/local/bin/rigcontrol_scheduler.py`, `rigcontrol_scheduler.service` and a disabled default `/etc/rigcontrol/rigcontrol-scheduler.json` ( an existing one is kept ), runs `daemon-reload`, and does not enable or start the service; a service that is already running is restarted to load the new program. **Save and start scheduler** ( Scheduler tab ) enables and starts it. **Install service** in the tab now sends this script's verified command.

**Verified:** bash syntax of both scripts; the installer run with paths pointed at a temp tree and a stub `systemctl`: first run writes the files, calls only `daemon-reload` and `is-active` ( no enable / start ), a second run with an active service restarts it, an edited schedule file is kept. NOT run: `rigcontrol_agent/install.sh` itself with the new file, a real worker. Rerun `tools\make-sha256sums.bat` before pushing ( the new file is in `rigcontrol_agent/ubuntu/` and the agent installer downloads and checks it ).

## Flight Sheets: Install service per slot

**What:** a row under "Apply to slot" with **GPU**, **CPU** and **AUX** buttons that install that slot's miner-control service ( `miner-control_<slot>.service` ) on the Apply to workers ( the selected workers when it is on Workers ), with the sha256 verified `Miner-scripts/Miner-control/install.sh --service <slot>` command. The service is installed, not enabled ( no `--enable` ), sending a flightsheet to the slot restarts it, which starts it. Confirm copies the command to Send Cmd first, same as Send it.

**Verified:** node syntax check, the generated command parsed by dash. NOT run in a browser or on a worker. Needs `Miner-scripts/Miner-control/install.sh` in `SHA256SUMS` ( already there, rerun `tools\make-sha256sums.bat` before pushing anyway ).

## Scheduler tab and worker scheduler service

**What:** new top-level **Scheduler** tab ( next to Flight Sheets ) and a worker service. Each row: on / off, flightsheet, start, stop, days of the week ( checklist dropdown ), slot ( from the flightsheet ). A stop earlier than the start runs overnight. Rows that overlap in the same slot are marked and a warning is shown, **Send it !** refuses to send while any overlap exists. Bottom bar: Apply to ( worker selector, same as the Watchdog ), Confirm, a mode ( **Save only** / **Save and start scheduler** ), Send it !, Clear; top buttons: Add Schedule, Load from worker, Install service. The schedule is written to `/etc/rigcontrol/rigcontrol-scheduler.json` with the flightsheet json embedded. New `scheduler/rigcontrol_scheduler.sh` installs `rigcontrol_scheduler.py` and `rigcontrol_scheduler.service` ( `--remove` removes them ): every 20 s it applies the active row's flightsheet to `rig-<slot>.json`, restarts the slot's miner service, and puts the previous flightsheet back when the row ends ( state in `/var/lib/rigcontrol/scheduler-state.json` ). The service is not installed by default, Install service sends the sha256 verified command. Docs: `scheduler/README.md`, linked in the agent README contents.

**Verified:** worker logic ( start, overnight, stop restore, cpu with no previous, repeated ticks do nothing ) run with a simulated clock and temp files, python and bash syntax checked, the tab's overlap check, flightsheet parsing and generated command run in node. NOT run: the tab in a browser, the installer / systemd service on a real worker, Send it on real workers. Rerun `tools\make-sha256sums.bat` before pushing ( new files, and Install service needs `scheduler/rigcontrol_scheduler.sh` in `SHA256SUMS` ).

## GPU's / CPU's tabs: container image tooltip split

**What:** with no active flightsheet the Miner tooltip listed the docker images of both GPU and CPU containers. The GPU's tab now lists only non-CPU images, the CPU's tab only CPU images ( image or container name contains `xmrig` or `rabid-miner-cpu`, the same patterns the agent uses for CPU miners ). Overview is unchanged.

**Verified:** node syntax check only, not loaded in a browser. The split is by name; the telemetry has no cpu / gpu tag per container.

## GPU's / CPU's tabs: Miner tooltip shows only its own flightsheet id

**What:** the GPU's tab Miner tooltip shows the active GPU flightsheet id only, the CPU's tab the active CPU flightsheet id only ( not `cpu | gpu | aux` ). Overview is unchanged. With no active service the docker image fallback is as before.

**Verified:** node syntax check only, not loaded in a browser.

## Send Cmd: Output tab hides the toolbar

**What:** on the Output tab of the Send Cmd window the toolbar ( search, Name, Apply to, Clear & Send / Send / Save / Delete / Clear All ) is hidden along with the saved command list, so only the output shows. Switching back to Send or History shows it again.

**Verified:** css edit only, not loaded in a browser.

## GPU's and CPU's tabs: Miner column tooltip

**What:** the Miner column in the GPU's and CPU's tabs shows the same tooltip as the Overview Miner column ( active flightsheet ids `cpu | gpu | aux`, or the docker image names ordered like the miners when no service is active ).

**Verified:** node syntax check only, not loaded in a browser. The CPU's tab Miner column has the same tooltip.

## Quick action defaults removed

**What:** quick action C no longer ships a default command ( the miner versions updater ); A, B and C are all empty by default in `app.js`, both server programs and both `rigcontrol_config.json`. Saved quick actions on an existing server are kept.

**Verified:** py_compile on both server programs, node syntax check on `app.js`, json parse of both configs. Not tried in a browser.

## Flightsheet examples: rabid-miner-cpu template

**What:** the `rabid-miner-cpu` entry from `known_miners` in `templates.json` is shown above the first example.

**Verified:** copied from `templates.json` by script, text only.

## Flightsheet examples

**What:** new `Miner-scripts/flightsheet-examples.md` with two CPU template miner ( `rabid-miner-cpu`, ZMR ) Send-Cmd flightsheets ( no thread settings, and with `-t %CPU_THREADS% %CPU_AFFINITY%` ), wallet / pools / workers masked, linked in the agent README contents. Last section: copy an example into the raw content of an empty flightsheet and add your pools, wallet, etc.

**Verified:** text only, not run on a worker. JSON body not re-validated after masking.

## Templates tab: up arrow first in the bottom bar

**What:** the up arrow is the first button of the bottom bar, before "Reload and Apply".

**Verified:** text edit only, not loaded in a browser.

## Templates tab: up arrow moved to the bottom bar

**What:** the up arrow is now in the bottom bar next to "Reload and Apply" ( not in the top row, you are already at the top there ), the down arrow stays first in the top row.

**Verified:** text edit only, not loaded in a browser.

## Templates tab: up and down buttons scroll the page, not the text box

**What:** the scroll buttons ( up arrow added before the down arrow, both first in the top row ) and the scroll to top after Reload and Apply / Apply now only scroll the page and the panels around the box ( the box autosizes, so its own scroll is left alone ). One `scrollTemplatesPage(toBottom)`.

**Verified:** `node --check`; not run in a browser.

## Templates tab: scroll to bottom button moved to the top row

**What:** the down arrow button is now the first button of the top row, before "Add/Edit miner template", not in the bottom bar.

**Verified:** text edit only, not loaded in a browser.

## Templates tab: scroll to bottom button

**What:** a down arrow button ( SVG icon, tooltip "Scroll to the bottom of templates.json" ) next to "Reload and Apply" in the bottom bar scrolls the box and the page to the bottom ( `scrollTemplatesConfigBottom()` ). The scroll to top after Reload and Apply / Apply is unchanged.

**Verified:** `node --check`; not run in a browser ( the button position / size in the footer and the scrolling are untested ).

## Docs: "Reload from Server" renamed in COMMANDS.md and TEMPLATES.md

**What:** both docs now say "Reload and Apply" like the button.

**Verified:** text only.

## Templates tab: scroll to the top after Reload and Apply / Apply

**What:** after "Reload and Apply" loads templates.json, and after Apply saved it, the box and the page scroll back to the top ( the status text is at the top ). New `scrollTemplatesConfigTop()`.

**Verified:** `node --check`; not run in a browser.

## Templates tab: "Reload from Server" is now "Reload and Apply"

**What:** the button label is "⟳ Reload and Apply" ( it reloads templates.json from the server into the box and now also applies it to this dashboard, the update buttons and templates ), tooltip updated. The right hand "Apply" ( validate and save to the server ) is unchanged.

**Verified:** text edit in `static/index.html` only, not loaded in a browser.

## Update server window: flags go before the end of the verified command; Reload from Server refreshes the buttons

**What:** two fixes found while checking why the update button output had no `: OK` line. ( 1 ) the Update server window added `--all` / `--themes` / `--caddy` / `--mos` to the **end** of the `server_update` command, with the new verified form that ends in `; rc=$?; rm -f "$f"; (exit $rc)` that is a shell syntax error ( `(exit $rc) --all`, checked with dash ), so every update that ticked a flag would have failed; the flags are now inserted right after `--update`, an old style command without that tail still gets them appended. ( 2 ) Templates tab "⟳ Reload from Server" reloaded only the text box, the update buttons keep the commands loaded when the page opened ( Apply reloads them ), it now also reloads them into the dashboard.

**Verified:** `node --check`; the flag insertion run on the real `server_update` command and the result parsed by dash ( ok ), the old append form gives `Syntax error: word unexpected`. NOT run in a browser.

## IMPORTANT-UPDATES.md: "how to update" is the first Dec 16 note

**What:** the "replace the old `updates` commands" block ( remove the `updates` block, then `--update --all` ) is now the first note of Dec 16 ( top level, titled "IMPORTANT, how to update" ) with a line that the workers are then updated as usual, the sha256 notes follow it.

**Verified:** text only.

## IMPORTANT-UPDATES.md: replace the old updates commands in an existing server

**What:** Dec 16 note: an existing server's `templates.json` keeps its old `updates` commands ( the merge only adds missing keys ), so the update buttons still run the unverified `curl | bash`. Two code blocks: remove the `updates` block ( backup `.bak-updates` ), then `--update --all` ( verified form ) to add the new ones back.

**Verified:** text only. The python line was not run ( the same one given in chat ); the update command is the generated verified form.

## READMEs: download check notes for the server update, Windows server, main README

**What:** a "download check" paragraph ( reworded: every update verifies each downloaded file, the plain update and the zip options differ only in what they download ) in the Pi server step-by-step ( update section ) and `guides/server-reference.md` ( update server ): what a plain `--update` downloads and compares, what the zip options compare, the fallbacks and `RIGCONTROL_SKIP_VERIFY`. The Windows server `step-by-step.md` Update section says its zip download is not checked yet. The main README links `SHA256SUMS` under the update notes. Nothing about how to regenerate `SHA256SUMS` ( not wanted ).

**Verified:** text only.

## remove-extra-files.bat: delete three files from the repo folder

**What:** self-deleting `remove-extra-files.bat` ( repo root ) deletes `Miner-scripts\write-api.conf`, `images\wildrig-ng-worker-name.png` and `themes\Alien (Nostromo)-icons.json` ( the three files only your folder had, you asked for them to be removed ), then runs `tools\make-sha256sums.ps1` so `SHA256SUMS` no longer lists them, waits 10 seconds and deletes itself. Permanent delete ( no recycle bin ).

**Verified:** file written ( CRLF ), not run ( no Windows ). Two docs still point at removed files: `Miner-scripts/Container-images/wildrig-ng/README.md` line 102 shows `/images/wildrig-ng-worker-name.png`, `Miner-scripts/archived/Docker-Events/README.md` line 25 links `write-api.conf`. Not edited.

## SHA256SUMS for every file, whole-zip verification, download-verify-run commands

**What:**
- `tools/make-sha256sums.ps1` hashes **every file in the repo**: the list comes from git ( `ls-files --cached --others --exclude-standard`, so `.gitignore` is respected and nothing local / secret is listed ), git is found on the PATH or in GitHub Desktop's install, `SHA256SUMS` itself is not listed. Text files are hashed with CRLF read as LF ( I checked your repo with `git ls-files --eol`: every text file is committed LF, 29 are binary, so this matches what GitHub serves ), binary files raw ( a NUL byte in the first 8000 bytes, git's own test ). 350 files in my copy.
- server `install.sh` ( zip paths: `--all`, `--themes`, `--caddy`, `--mos`, new install ) and `compare-server-files.sh`: the unpacked zip is compared with `SHA256SUMS` before anything is used: every listed file must be there with the same sha256 and the zip must have no unlisted file, otherwise refused ( nothing copied / compared ). File names with spaces are handled.
- every `curl ... | bash` code block in the docs ( COMMANDS.md, the READMEs, step-by-steps and guides ), the dashboard update buttons ( `templates.json` `updates`, the matching defaults in `app.js` ) and quick action C ( `app.js`, both server `.py`, both `rigcontrol_config.json` ) now download the script to a temp file, compare its sha256 with its `SHA256SUMS` line and only then run it: `f=$(mktemp) && curl -fsSL URL -o "$f" && echo "$(curl -fsSL .../SHA256SUMS | awk ...)  $f" | sha256sum -c - && sudo bash "$f" ARGS; rc=$?; rm -f "$f"; (exit $rc)`. POSIX sh safe ( the agent runs buttons with sh ), the exit code of the script is kept, a mismatch or a missing / unlisted entry stops it. Commands the scripts print ( command-signing-keys, enroll code, mosquitto-acl back out, the compare scripts' update line ) are the same form.
- the six prose mentions of the abbreviated `... | sudo bash -s -- --flag` form now say to run the same command with the flag after `bash "$f"`. IMPORTANT-UPDATES Dec 16, FEATURES and the agent README "download check" paragraph updated, a short note at the top of COMMANDS.md.
- NOT changed: the usage comments at the top of the scripts and the `--help` text of Miner-control `install.sh` still show the old pipe form; the old IMPORTANT-UPDATES history; PowerShell `irm | iex` lines; py-nvtool direct `curl -o` downloads; the Windows server `install.ps1` ( zip ).

**Verified:** against local web servers: the generated one-liner in dash and bash ( good, script exit code 3 kept, tampered file `FAILED` rc 1, `SHA256SUMS` 404 = stops, temp file removed ), the real `agent_update` button command from `templates.json` ( verified install.sh ran; a changed install.sh refused ), the zip check in `install.sh` and `compare-server-files.sh` ( 350 files ok, changed / missing / unlisted file refused ), plain `--update` file list, compare-agent, `bash -n`, `node --check`, `py_compile`, `templates.json` parses. The hash list was reproduced in Python from the same rules ( `SHA256SUMS-reference.txt`, 350 files, taken from a git-less copy of my tree ). NOT run: the PowerShell script ( no PowerShell here, including finding GitHub Desktop's git ), the Windows `update.bat`, any command on a real worker or Pi. Until `SHA256SUMS` with the new entries is pushed, every one-line command stops ( fails closed ), so run `tools\make-sha256sums.bat` and push it together with these files.

## Miner column tooltip: image names follow the miner column order

**What:** when the tooltip lists docker image names ( no service active ), they are ordered like the miners in the Miner column ( cpu miners first ): an image goes next to the miner whose name shares a word of 3 or more letters / digits with it ( `xmrig-rabid` goes with `XMRig` ), images that match no miner come last in the reported order. New helper `orderImagesByMiners`.

**Verified:** `node --check static/js/app.js`; the helper run in node on sample names ( xmrig image first for miners XMRig, SRBMiner, WildRig, then wildrig, then the unmatched one ). NOT run in a browser; the match is by name words only.

## Miner column tooltip: docker image names when no flightsheet service is active

**What:** the Miner column tooltip lists the active flightsheet ids; when no service is active ( a container miner, where the flightsheet is saved but the service is not the one running it ) it lists the running docker image names with ` | ` instead. A row with neither has no tooltip. The docker-only row ( no miner stats ) keeps its own "Docker image, no miner stats" tooltip.

**Verified:** `node --check static/js/app.js`; NOT run in a browser.

## Flightsheet ids in the details header and Miner tooltip: active services only

**What:** the flightsheet id after the miner name ( Overview details ) and the Miner column tooltip only list the id of a service that is `active` ( `cpu_service` / `gpu_service` / `aux_service` state ). A flightsheet that is applied / saved for a service that is not running ( for example a container miner while the service is stopped ) is no longer shown. New helper `activeFlightsheetId(d, svc)`. The worker config "Applied flightsheets" list is unchanged ( it shows what is saved ).

**Verified:** `node --check static/js/app.js`; NOT run in a browser. Assumes the service state is reported as `active`.

## Overview Miner column tooltip: active flightsheet ids

**What:** hovering the Miner column of a worker row shows `<cpu id> | <gpu id> | <aux id>` ( no prefix ), the applied flightsheet ids the worker reports, in cpu, gpu, aux order, duplicates and unset services left out. No applied flightsheet = no tooltip. The docker-only row ( no miner stats ) keeps its own container / image tooltip.

**Verified:** `node --check static/js/app.js`. NOT run in a browser.

## Overview details: flightsheet id after the miner name

**What:** in the Overview "Show details" ( the miner rows ) the miner header is now `miner version ( flightsheet id )`, for example `xmrig 6.22.0 ( my-flightsheet-id )`. The id is the applied flightsheet the worker reports: the `cpu` service's id for a miner whose algos are all CPU, the `gpu` service's id for every other miner ( an `aux` service flightsheet is not shown there, it is still in the worker config > Applied flightsheets ). No id reported = the header is as before.

**Verified:** `node --check static/js/app.js`. NOT run in a browser; the cpu / gpu pick is a guess from the miner's algos ( a miner has no service field ), a mixed miner such as SRBMiner on both cpu and gpu shows the gpu id.

## Agent README: one section for a new or an outdated worker

**What:** the separate upgrade section is removed. "New worker: certificates and signed commands" is now "New or outdated worker: certificates and signed commands": step 1 shows the `install.sh --update -y` command for an installed worker ( settings kept, agent updated first ) next to the new-worker install, steps 2 to 5 are the same for both. The anchor changed to `#new-or-outdated-worker-certificates-and-signed-commands`, the links in the Pi README, the agent README Contents and the Docs page picker option in `static/index.html` were updated.

**Verified:** text only, links not clicked; `static/index.html` only the option value changed ( not loaded in a browser ).

## Agent README: protected mode upgrade is worker only

**What:** the section is now "Upgrade an existing worker to fully protected mode ( certificates, signed commands )": only the per-worker steps ( update the agent, enroll for a certificate with the one-time code from the server log, print and set the signing key with `command-signing-keys.sh --show`, `--require`, check ), assuming the server already has certificates and signing set up. The server steps ( enrollment service install, dashboard certificate, require certificates, topic rules ) are gone from it; Contents link changed.

**Verified:** text only. NOT checked: that `command-signing-keys.sh --show` prints the worker command as the signing guide says; `install-certs.sh` on an already installed worker.

## Protected mode upgrade section moved to the agent README

**What:** the "Upgrade an existing setup to fully protected mode" section moved from `rigcontrol_dashboard_server_pi/README.md` to `rigcontrol_agent/README.md` ( after "New worker: certificates and signed commands" ), its Contents link moved with it ( now under "full install" in the agent README ). Links inside it were changed to the agent README anchors and `../rigcontrol_dashboard_server_pi/guides/...` paths. The Pi README no longer has it.

**Verified:** text only, links not clicked.

## Pi server README: protected mode upgrade, server update is optional

**What:** step 1 ( server `--update --all` ) is marked optional, the section assumes the server is already up to date.

**Verified:** text only.

## Pi server README: upgrade an existing setup to fully protected mode

**What:** new section after "Full install" ( contents link added ): the ordered steps for a server and workers in test mode: server `--update --all`, update the workers first, enrollment service, signing key, worker certificates and public key ( not enforcing ), dashboard server certificate, require certificates, enforce signing, optional topic rules, and how to roll back each step. The commands are the existing ones from the step-by-step, full install and agent README sections, regrouped for an upgrade.

**Verified:** text only, not run. The sed line in step 7 was copied from the existing section ( escaping checked ); the anchor links were not clicked.

## tools/make-sha256sums.bat: closes after a 10 second timeout

**What:** the last line is `timeout /t 10` ( any key closes it sooner ) instead of `pause`.

**Verified:** file edit only, not run ( no Windows ).

## compare-agent-files.sh / compare-server-files.sh: check the downloaded copies against SHA256SUMS

**What:** both compare scripts download `SHA256SUMS` ( raw, repo root ) and check the files they downloaded before comparing: the agent one checks the 8 scripts it downloads, the server one checks the unpacked zip files under `static/` and `rigcontrol_dashboard_server_pi/`. A file that differs = `REFUSED`, nothing is compared, exit 2. `SHA256SUMS` not available / a file not listed = "not verified" and it goes on. `RIGCONTROL_SKIP_VERIFY=1` skips, `RIGCONTROL_SUMS_URL` ( and `RIGCONTROL_RAW_ROOT` for the server one ) point elsewhere. The compare itself is unchanged ( the agent one compares the files its downloaded scripts write, so a hash of the repo script can not show what is installed; the server one still needs the zip for the settings, Caddyfile / mosquitto.conf, guides, themes and `--diff` checks ).

**Verified:** both run against a local web server: good ( agent 8 files, server 29 files match ), a changed hash refused with exit 2 and nothing compared, no `SHA256SUMS` = not verified and the compare runs; `bash -n`. NOT run on a worker or a Pi with real installed files.

## Server install.sh: zip downloads ( --all, --themes, --caddy, --mos, new install ) are sha256 checked after unpacking

**What:** after the repo zip is unpacked, `verify_tree` downloads `SHA256SUMS` from raw ( not from the zip ) and compares every file of the unpacked tree that it lists under `static/` and `rigcontrol_dashboard_server_pi/`, before anything is copied. Differs = refused, nothing copied. `SHA256SUMS` not available / no sha256sum = "not verified" and it goes on. `tools/make-sha256sums.ps1` now also hashes the server `rigcontrol-ws` `*.py` / `*.sh` / `Dockerfile` / `requirements.txt` / `rigcontrol_config.json`, `docker-compose.yml`, `.env.example`, `scripts/*.py`, `caddy/Caddyfile`, `mosquitto/config/mosquitto.conf` ( 76 files in my copy ). Themes, guides / docs and the `.db` files are not hashed. IMPORTANT-UPDATES Dec 16 and FEATURES updated. Windows server update still unchecked.

**Verified:** the new function run on a zip built from my tree, served locally: good ( 29 files ok ), a changed `docker-compose.yml` hash refused with an error before any copy, no `SHA256SUMS` = not verified and continues, `RIGCONTROL_SKIP_VERIFY=1`; `bash -n`. NOT run: a full `--all` update on a Pi, the PowerShell script ( hashes reproduced in Python ), real GitHub zip vs raw timing ( a push can briefly make them differ: rerun ).

## ha-docker README: access from the internet ( Tailscale )

**What:** new section: `tailscale serve --bg --https=8443 http://127.0.0.1:8123`, status, off command, tailnet-IP option, the `http:` trusted proxy block as the fix for a 400, no funnel.

**Verified:** the serve command and opening HA over it were run by you on your Pi ( HA login page loaded with no config change ). The 400 fix block was not tested ( not needed there ).

## FEATURES.md: sha256 verified updates

**What:** new uncategorised bullet under "update from github": agent, miner-control, watchdog and plain server updates are checked against `SHA256SUMS`, a mismatch is refused.

**Verified:** text only.

## IMPORTANT-UPDATES.md: plain server update sha256 verified

**What:** the Dec 16 server bullet now says plain `--update` is sha256 verified ( 8 files, refused on a mismatch, falls back to the zip if `SHA256SUMS` is missing ), lists what is still unchecked ( `--all`, `--themes`, `--caddy`, `--mos`, new install, Windows server ) and the two env switches.

**Verified:** text only. The behaviour itself ran on a Pi server ( all 8 files `sha256 ok`, rebuilt and restarted ).

## Server install.sh: plain --update downloads only the needed files, sha256 checked

**What:** `rigcontrol_dashboard_server_pi/install.sh --update` ( no `--all` / `--themes` / `--caddy` / `--mos` ) no longer downloads the repo zip: it fetches `SHA256SUMS`, downloads the 7 `static/` files and `rigcontrol_dashboard_server.py` from raw ( list taken from `SHA256SUMS` ), compares each sha256, and only then copies ( refuse + nothing copied on a mismatch ). `SHA256SUMS` missing / without the web files / a download fails = falls back to the zip ( says it is not checked ). Everything else ( new install, `--all`, `--themes`, `--caddy`, `--mos` ) still uses the zip. `RIGCONTROL_FULL_DOWNLOAD=1` forces the zip, `RIGCONTROL_SKIP_VERIFY=1` skips the compare, `RIGCONTROL_RAW_ROOT` points to another raw root. The file tree is built under the temp folder in the same layout as the unpacked zip, so the copy / restart code is unchanged. `tools/make-sha256sums.ps1` now also hashes `static/`, `static/config`, `static/css`, `static/js` and `rigcontrol_dashboard_server.py` ( binary files like `favicon.ico` are hashed as they are, text with CRLF as LF ). IMPORTANT-UPDATES Dec 16 note updated.

**Verified:** the new download block extracted and run against a local web server: good ( 8 files ok ), a changed hash refused with nothing copied, no `SHA256SUMS` falls back to the zip, `RIGCONTROL_SKIP_VERIFY=1`, `--all` takes the zip path; `bash -n` on install.sh. NOT run: a full `--update` on a Pi ( docker rebuild / restart ), the PowerShell script ( the hashes were reproduced in Python ), the Windows server updater ( unchanged, still a zip ).

## IMPORTANT-UPDATES.md: Dec 16 note, sha256 checked agent updates

**What:** new Dec 16 entry: agent / Windows `update.bat` / miner-control / watchdog service script updates are checked against `SHA256SUMS`, server updates are stated as NOT checked yet ( zip download ), BROKER_PASS no longer printed.

**Verified:** text only, nothing run.

## agent install.sh: confirm details no longer prints BROKER_PASS

**What:** the "confirm details" block printed `BROKER_PASS=<the password>` ( it showed in the dashboard's raw output ), it now prints `BROKER_PASS=(set)`. The password written to the config is unchanged.

**Verified:** `bash -n`, and the grep / sed line run on a sample file ( password replaced, other lines unchanged ). NOT run on a worker. Passwords already printed in earlier outputs should be rotated.

## Installers check downloads against SHA256SUMS ( no more downloading twice )

**What:** `rigcontrol_agent/install.sh`, `Miner-scripts/Miner-control/install.sh`, `rebuild-agent-conf.sh`, the watchdog service script ( in `rigcontrol_watchdog.sh` ) and `windows/update.bat` download `SHA256SUMS` once and compare each downloaded file with its line ( Linux `sha256sum`, Windows `certutil -hashfile` ). Differs = refused, nothing installed ( rebuild-conf keeps the file's descriptions ). `SHA256SUMS` missing / file not listed / no sha256sum / certutil failed = "not verified" and it goes on. `RIGCONTROL_SKIP_VERIFY=1` skips ( Linux ), `RIGCONTROL_SUMS_URL` / `MINER_CONTROL_SUMS_URL` point to another list. `update.bat` skips the downloaded `SHA256SUMS` when it copies the update folder. `tools/make-sha256sums.ps1` now also hashes `rigcontrol_agent/windows` `*.txt` / `*.conf` ( 56 files in my copy, `.bat` / `.ps1` are not hashed because their repo line endings are not known, so those stay "not verified" ). READMEs updated. `SHA256SUMS` itself is NOT in the zip: run `tools\make-sha256sums.bat` after the last edit and before every push, a stale list refuses good files.

**Verified:** local web server, root-mapped `unshare -r`: agent install.sh ( good = all "sha256 ok", tampered list = REFUSED + nothing installed, no list = "not verified", skip ), Miner-control `verify_github` + repo path derivation ( ok / changed file refused ), rebuild-agent-conf ( ok / tampered keeps descriptions ), watchdog block ( ok / tampered stops / no list continues ). `bash -n` on all. NOT run: `update.bat` ( no Windows, so `certutil` parsing / the `:verify` routine are untested ), the PowerShell script, real GitHub raw caching.

## tools/make-sha256sums.bat: one-click SHA256SUMS ( not wired in yet )

**What:** `tools/make-sha256sums.bat` ( double-click ) runs `tools/make-sha256sums.ps1` ( Windows PowerShell 5.1 and later, no Python ) which writes `SHA256SUMS` in the repo root: the sha256 of 53 scripts ( `*.sh` / `*.py` in the agent, agent `ubuntu` / `rasp` / `windows`, the Pi server and its `scripts`, `Miner-scripts` and its `Miner-control`, `service-files` and `lib`, `watchdog`, `py-nvtool`, `Fan-control/py-nvtool` ), CRLF read as LF like GitHub's copy, `<hash>  <path>` per line, ordinal order, LF endings, no BOM. It lists `added` / `changed` / `removed` files against the old `SHA256SUMS` and prints "up to date" when nothing differs. `-Check` ( `make-sha256sums.bat -Check` ) only reports and exits 1 when out of date. Windows `.bat` / `.ps1` and docs are not hashed ( their line endings in the repo are not known ). Nothing uses `SHA256SUMS` yet: the installers do not read it and the file is not generated into the repo, this is the tool only.

**Verified:** NOT run in PowerShell ( none here ). The script text was only checked for balanced brackets / quotes, and its file list and hashing rule ( Latin-1 round trip with CRLF to LF, SHA-256, ordinal sort ) were reimplemented in Python reading the same `$sources` list from the script: 53 files, the result is `SHA256SUMS-reference.txt` next to the zip. To test on Windows: run the bat, then `fc /b SHA256SUMS SHA256SUMS-reference.txt` must say no differences ( the repo folder must hold the same files as the zip ).

## Overview: row tooltip "> Show / Hide details <"

**What:** the tooltip of an Overview worker row ( `main.title` in the row renderer ) reads "> Show / Hide details <", was "Show details".

**Verified:** line read back, `node --check`. NOT run: a browser.

## Overview, GPU's and CPU's rows: no mouse-over outline

**What:** the 1px blue outline that showed when the mouse was over a worker row on the Overview ( `.rig-row:not(.selected):hover` ) and on the GPU's / CPU's tabs ( `.wd-gpus-worker[data-rig-name]:hover`, two rules ) is removed. The outline of a selected row stays, and the worker name still changes colour when the mouse is over the name on the Overview.

**Verified:** the three rules gone, `grep` finds no `:hover` outline left for these rows, braces balanced. NOT run: a browser.

## GPU's tab: select each GPU, GPU reset resets the ticked GPUs

**What:** on the GPU's tab a worker with more than one GPU has a checkbox on each GPU line ( `wd-gpu-select`, in a column of its own between the worker checkbox and the name ). The worker checkbox still selects the worker with all its GPUs; unticking a GPU of a selected worker leaves the other GPUs ticked, ticking every GPU is the same as the worker checkbox, unticking the last one deselects the worker. A worker with one GPU has only its worker checkbox ( that is its GPU ). The other toolbar buttons ( start, stop, restart, ... ) still act on whole workers: a worker counts as selected when any of its GPUs is ticked. The GPU reset dialog lists the GPUs ( `r1 ( GPU 1 ), r2` ) and sends one command per group: workers with all GPUs get `nvidia-smi -r`, a worker with ticked GPUs gets `for GPU_I in 1 3; do nvidia-smi -r -i "$GPU_I"; done` ( one reset per GPU, the exit code is the last failure ). The GPU index is the GPU's `index` from the telemetry ( the nvidia-smi index ). Selecting by GPU only exists on the GPU's tab: a selection made there and then reset from the Overview still resets only the ticked GPUs ( the dialog shows them ). The select-all checkbox in the header selects whole workers. Layout: all rows on the GPU's tab and the header get 24px more left padding ( 34 to 58px, header 46 to 70px ) so the columns stay lined up, single-GPU rows have an empty gap there; the CPU's tab is unchanged.

**Verified:** `node --check`; jsdom, app code and test in one script: only the 2-GPU worker gets GPU checkboxes, ticking GPU 1 selects the worker with only that GPU, ticking both clears the per-GPU entry ( whole worker ), unticking one leaves the other, unticking the last deselects the worker, the worker checkbox ticks both, then unticking GPU 0 leaves GPU 1, the dialog text, two commands sent ( `r2` plain, `r1` with `-i 1` ), select-all clears the per-GPU entries. The per-GPU command run with stubbed `nvidia-smi` under `dash`: GPUs 0 and 1 each reset, a failing GPU 1 gives exit 255 and the hint while the services still start again. NOT run: a browser, so the checkbox position, the 24px shift and the header alignment are not seen; real GPUs.

## Overview and GPU's tabs: GPU reset button
**What:** a new toolbar button after Disable ( `btn-action-gpureset` ), shown only on the Overview and GPU's tabs ( not CPU's ) while at least one worker is selected. Icon: a red graphics card ( card outline, fan circle, two lines, `GPU_RESET_ICON_DATA_URI`, same stroke style and red as the Reboot / Power icons ), editable in the toolbar icon settings ( new "GPU reset" row ). Clicking it opens a Yes / No / Cancel dialog ( new `#gpu-reset-modal`, the Update Agent dialog's look, its CSS rules duplicated for the new ids ): **Yes** = reset, then start the GPU miner and fan services again, **No** = just reset, the GPU miner and fan services stay stopped, **Cancel** / X = nothing. The command sent to each selected worker: remember which of the GPU miner service ( `GPU_SERVICE_NAME`, default `miner-control_gpu.service` ), `fan-curve.service` and `nvidia-persistenced.service` are active, stop those, wait 3 s, `sudo nvidia-smi -r` ( resets every GPU on the worker ), print its exit code, start `nvidia-persistenced` again ( both Yes and No, it is not a service to leave off ), with Yes start the miner and fan services again, with No print which ones were left stopped, and print a hint when the reset failed ( a GPU still in use by a docker container / desktop, or one the driver can not reset: reboot ). Only services that were running are stopped or started. The command exits with the reset's code, so a failed reset shows as a non-zero return code. A reset clears the GPU clocks, offsets and power limit, the miner service applies the overclock again when it starts. Disabled in view-only mode like the other action buttons.

**Verified:** `node --check`; jsdom, app code and test in one script: button hidden at start, with none selected ( Overview and GPU's ) and on the CPU's tab with a worker selected; shown on the Overview and on the GPU's tab with a worker selected, hidden again when cleared; the dialog opens ( worker name in the text ), Cancel and X send nothing, Yes sends the restart command, No the just-reset one. Both commands run against stubbed `systemctl` / `nvidia-smi` / `sudo` under `dash` ( the agent runs commands with `sh` ) and bash: Yes stops and starts all three in order, No starts only `nvidia-persistenced`, a failing reset gives exit 255 and the hint, nothing running only runs the reset. NOT run: on a real GPU worker, so whether `nvidia-smi -r` works on your cards ( consumer GeForce cards, RTX 50 series, a card in an Xid error state, docker containers holding the GPUs ) is not known, nor the dashboard in a browser ( button position, dialog look ).

## Worker List Header Text default 12

**What:** the default of `--font-size-worker-header` ( the "Worker List Header Text" size box in the theme list ) is 12px, was 10px. Themes that set `size-worker-header` keep their value.

**Verified:** CSS read back. NOT run: a browser, the header row at 12px is not seen ( a 12px header over 10px rows may want the column widths checked ).

## Installer downloads are compared with a second download from GitHub

**What:** every script that downloads single files from GitHub now downloads each file twice and compares the sha256 of the two, the same check as `sha256sum file; curl -fsSL <raw url> | sha256sum`, no `SHA256SUMS` file to keep up to date. A file that differs is refused and nothing is installed / run ( run it again, GitHub can serve two copies for a moment after a push ). A second download that fails shows "not verified" and the install goes on. `RIGCONTROL_SKIP_VERIFY=1` skips it. Where: `rigcontrol_agent/install.sh` ( each agent file, the result is on its line ), `Miner-scripts/Miner-control/install.sh` ( `fetch_run`: miner-control.sh, the service scripts ), `rigcontrol_agent/rebuild-agent-conf.sh` ( the template, on a mismatch the descriptions already in the file are kept ), `watchdog/rigcontrol_watchdog.sh` ( the service script was `curl | bash`, it is now downloaded, compared, then run ), `rigcontrol_agent/windows/update.bat` ( second `curl.exe` to `<file>.verify`, compared with `fc /b`, the `.verify` copy deleted, an update folder with `LOCAL=1` is not downloaded so not checked ).

**Not covered:** the `install.sh` that is piped into bash ( nothing to check it with ), the Pi dashboard server install and the Windows server `install.ps1` ( they download the repo zip, GitHub does not promise the same bytes twice, and `install.ps1` also downloads from other hosts ), the dashboard servers' update from GitHub, the other piped one-line scripts ( command signing, certs, service names ). The check catches a cut off or changed-between-downloads file, not a changed repo.

**Verified:** `bash -n` on the four scripts; against a local web server: agent download loop ( match: `matches GitHub`, a server that answers differently every time: all refused, exit 1, `RIGCONTROL_SKIP_VERIFY=1`, a 404 ), Miner-control `fetch_run` ( match runs the script, differing copy exits 1 before running ), rebuild-agent-conf ( match uses the template, differing keeps the file's descriptions ), the watchdog download block ( match runs the script, differing exits 1 with the existing error ). NOT run: `update.bat` ( no Windows here, read back only ), the full installs on a worker, real GitHub.

## SHA256SUMS download check removed

**What:** the installer sha256 check ( `SHA256SUMS`, `tools/make-sha256sums.py`, the checks in `rigcontrol_agent/install.sh` and `Miner-scripts/Miner-control/install.sh`, the README notes ) added earlier today is removed again: it made `python tools/make-sha256sums.py` a required step before every push for no more protection than comparing the installed file with the one on GitHub by hand ( `sha256sum <file>; curl -fsSL <raw url> | sha256sum` ). Both install scripts are back to the versions in the 12-15 zip. If the files were already copied into your repo folder, `remove-sha256sums.bat` deletes `SHA256SUMS` and `tools\make-sha256sums.py` ( and deletes itself ).

**Verified:** `bash -n` on both scripts, the agent `install.sh` is identical to the one in your 12-15 zip, `grep` finds no `SHA256SUMS` left. NOT run: the `.bat`.

## py-nvtool: update command for workers that have it

**What:** an "Update py-nvtool on a worker that has it" code block in `COMMANDS.md` ( after Install py-nvtool ) and in the Fan-control README ( Install section, replacing the "replace the file and restart" sentence ): downloads the repo copy to `/usr/sbin/py-nvtool.new`, `chmod +x`, `mv -f` over `/usr/sbin/py-nvtool` ( a failed download keeps the old one ), then restarts `fan-curve.service` only when it is active.

**Verified:** the two files read back. NOT run: the command on a worker ( it needs the repo pushed ).

## py-nvtool: the install uses the RigControl copy

**What:** the default py-nvtool install is now the repo copy ( `py-nvtool/py-nvtool.py`, upstream v0.2.0 with the offsets applied first when a call resets the locked clocks ) instead of the upstream download. `sudo curl -fsSL .../main/py-nvtool/py-nvtool.py -o /usr/sbin/py-nvtool && sudo chmod +x /usr/sbin/py-nvtool` replaces the `wget` steps in `COMMANDS.md` ( Install py-nvtool ), `Fan-control/README.md` ( Install step 1 ), `rigcontrol_agent/README.md` ( Overclocking / Extras ) and `py-nvtool/py-nvtool-install-usage.txt`; the upstream `wget` is kept as a one-line "original, old offset order" alternative. All of them explain the reorder ( unlocking the mem clock changes the power profile, with a very high core offset still on the GPU can need a reset ). `py-nvtool/NOTICE.md` is rewritten for a modified copy ( what changed, why, the upstream link ), the py-nvtool.py header has a modification notice ( GPL ), and the install comments in `fan_curve.sh` / `install_fan-curve.sh` point at the repo copy. The fan daemon does not use the offsets, so it works with either copy.

**Verified:** `py_compile` on `py-nvtool.py`, `bash -n` on the two fan scripts. NOT run: the curl line ( the repo is not pushed, it only works after the push ), a worker install, or a GPU reset.

## py-nvtool: offsets first when the locked clocks are reset

**What:** in one `py-nvtool` call the order was power limit, fan, locked core clock, locked mem clock, core offset, mem offset. A call that resets the locked clocks ( `--setcore 0` / `--setmem 0` ) unlocked them while the old, possibly very high, core offset was still applied; unlocking the mem clock also changes the GPU's power profile ( performance state ), so the GPU ran the new profile with the high offset and could end up needing a reset. Now, when `--setcore 0` or `--setmem 0` is in the call, the core and mem offsets are applied first ( `--setcoreoffset 0` lowers the offset before anything is unlocked ), then the clocks are reset. A call that sets locked clocks to a value, or only offsets, keeps the old order ( lock, then offset ). The offsets code moved into an `apply_offsets()` helper inside `set1`, nothing else changed.

**Verified:** `py_compile`; `set1` run with stubbed NVML calls and the order recorded: reset all gives core offset, mem offset, reset core clocks, reset mem clocks; apply OC gives lock core, lock mem, core offset, mem offset ( as before ); offsets only unchanged. NOT run: on a GPU, so that this removes the needs-reset error is not confirmed. A reset that does not include an offset ( `--setcore 0 --setmem 0` alone ) still unlocks with whatever offset is applied, add `--setcoreoffset 0` to it. `Overclocks/gpu_reset-Nvidia(py-nvtool).sh` already lowers the offset first ( separate calls ), so it was not changed.

## Windows agent: no CPU temperature instead of 0

**What:** `collect_full_stats()` in `rigcontrol_telemetry.py` ( Windows ) sent a hard-coded `"cpu_temp": 0`, the dashboard showed `0`. It now sends `None` ( JSON null ), the dashboard shows `--` ( Overview and CPU's tab already treat null as `--`, the Ubuntu agent sends null the same way when the group is off ). `collect_cpu_temp()` ( ACPI, OpenHardwareMonitor, LibreHardwareMonitor, wmic, PowerShell ) stays in the file, unused: Windows does not expose a Ryzen CPU temperature to those methods without a sensor tool running, so it is not called ( the only diff to the previous file is `0` to `None` ).

**Verified:** `py_compile`; diff against the file in the 12-15 zip is the one line. Checked in `app.js` that null gives `--`. NOT run: on Windows or in the dashboard.

## CPU's tab: inactive service is grey

**What:** the CPU's tab had a rule making `.service-bad` red; it is now `var(--text-dim)` ( grey ), the same as the GPU's tab ( which had no override and uses the base grey ). Active stays green. The Overview rows keep their own red rule.

**Verified:** CSS read back. NOT run: a browser, the colour is not seen.

## CPU's / GPU's Service column: time only, green when active

**What:** the Service column on the CPU's and GPU's tabs shows only how long the service has been active ( `2h 1m` ), no "active -" in front. An active service with no time reported shows `active`, any other state shows its state ( `inactive`, ... ). The CPU's column was always red: it passed the raw service data to the colour helper, which looks for `isActive`, so it never matched; it now uses the same service status as the GPU's column, green when active, red otherwise.

**Verified:** `node --check`; jsdom, app code and test in one script: CPU's tab renders `2h 1m` green, `active` green ( no time ) and `inactive` red; GPU row renders `1m` green and `inactive` red. NOT run: a browser or real worker data.

## GPU's / CPU's tabs: "GPU service" / "CPU service" columns titled "Service"

**What:** the column title ( and the row label ) of the GPU service and CPU service columns reads "Service" on both tabs, with the tooltip "GPU service" / "CPU service". The internal column ids are unchanged ( a hidden column stays hidden ), the column picker shows "Service" on each tab.

**Verified:** `node --check`; jsdom: the tab header renders two `Service` titles with the tooltips and no "GPU service" / "CPU service" label, the GPU row renders the `Service` label. NOT run: a browser, and the CPU's row render.

## GPU's tab: GPU service column

**What:** the GPU's tab has a "GPU service" column ( before Algo ) like the CPU service column on the CPU's tab: the state and, when active, the time the service has been active ( `active - 2h 1m` ), green when active, red otherwise. It is in the column picker and can be hidden like the others. It repeats on each GPU line of a worker, like Algo / Pool. Uptime was not added to the GPU's tab ( only the service column was asked for ).

**Verified:** `node --check`; jsdom: `buildGpuSectionsHtml` renders `active - 2h 1m` with `service-ok` and `inactive` with `service-bad`. NOT run: a browser ( column width, header alignment with the new column ) or real worker data.

## GPU's / CPU's: "Accepted / Rejected" column titled "Shares"

**What:** on the GPU's and CPU's tabs the column title ( and the row field label, and the entry in the column picker ) reads "Shares", with the tooltip "Accepted / Rejected". The internal column id is still "Accepted / Rejected", so a column someone hid stays hidden. The Overview has no such column, so nothing changed there.

**Verified:** `node --check`; jsdom: `wdTabHeaderHtml` with the column "Accepted / Rejected" renders `Shares` with the tooltip and no "Accepted / Rejected" text ( called with a hand-written column list, the real `TAB_COLS_*` lists and the row / column picker changes are not run, only syntax checked ). NOT run: a browser, the column width / look is not seen.

## GPU's / CPU's row select box centred vertically

**What:** the per-worker select checkbox on the GPU's and CPU's tabs ( `.wd-tab-select` ) was a fixed 12px from the top of the row, so it sat high once the rows got shorter. It is now `top: 50%` with `translateY(-50%)`, centred on the worker block ( for a worker with several GPU lines, the middle of the block ).

**Verified:** CSS read back. NOT run: a browser, the position is not seen.

## GPU's / CPU's rows as tight as Overview

**What:** GPU's / CPU's worker rows no longer add 6px to the Worker Row Padding ( the extra I added with the setting, on top of the 6px `margin-top` between workers ), and the 6px gap between workers on those tabs is 0, so one padding number gives the same spacing as Overview. Default look of the GPU's / CPU's rows is tighter ( padding 2px, was 10px ). The Worker Row Padding tooltip no longer mentions the extra 6px.

**Verified:** CSS read back, `grep` for the old text. NOT run: a browser, the result is not seen.

## Row minimum height 26px

**What:** `--tab-row-min-h` ( the shared minimum height of Overview and GPU's / CPU's rows ) is 26px, was 36px. With the Worker Row Padding default of 2px the Overview minimum is now 22px and a row is as tall as its content needs if that is more ( GPU's / CPU's rows with several GPUs are taller anyway ).

**Verified:** value read back. NOT run: a browser, the new row height is not seen.

## Worker Row Padding: default 2px

**What:** the default of `--worker-row-pad-y` is 2px ( was 4px ). Overview rows are 4px shorter ( minimum height 32px instead of 36px ) and GPU's / CPU's rows 4px shorter ( 8px padding instead of 10px ) until the box is changed. The formulas are unchanged ( minimum height moves by twice the difference from 4px, GPU's / CPU's keep +6px ).

**Verified:** value read back in the CSS. NOT run: a browser, the new default look is not seen.

## Feature highlights: offline ping note

**What:** a note at the top of `FEATURES.md`: the offline ping is intentionally just a ping for minimal worker / network traffic, the watchdog runs on the actual workers.

**Verified:** file read back. Not run: GitHub rendering.

## Themes: Worker Row Padding setting

**What:** a "Worker Row Padding" number box ( px, 0-30 ) in the theme colour / size list, under Worker List Text. It sets the top and bottom padding of the worker rows on the Overview, GPU's and CPU's tabs through a new `--worker-row-pad-y` ( default 4px, the old Overview value ), saved with the theme like the other size boxes ( `size-row-pad` ) and cleared by Reset. GPU's / CPU's rows keep 6px more than Overview ( their old 10px ), and the shared row minimum height ( `--tab-row-min-h`, 36px ) grows / shrinks by twice the change, so a smaller value really makes the rows shorter. Default look is unchanged.

**Verified:** `node --check`; jsdom: typing 9 sets `--worker-row-pad-y: 9px` on the page and saves `{"size-row-pad":9}` in the theme overrides, no errors. NOT run: a browser, so how the rows look at other values ( and whether rows with several GPUs look right at 0 ) is not seen, and existing theme JSON files are unchanged ( no `size-row-pad` in them, so they use the default ).

## Server READMEs: api flags note says "from the server templates"

**What:** the miner api settings note in the Pi and Windows server READMEs now reads "known miners get api flags added automatically from the server templates ( Settings > Server > Templates )".

**Verified:** lines read back. Not run: GitHub rendering.

## Feature highlights: flightsheet troubleshooting note

**What:** the troubleshooting note in `FEATURES.md` also says to click `> Raw Content <` in a flightsheet and look at `miner_command`, the same as a miner batch file command.

**Verified:** file read back. Not run: GitHub rendering.

## Feature highlights: date title removed

**What:** the "Dec 12, 2026" line under the title in `FEATURES.md` is removed.

**Verified:** file read back. Not run: GitHub rendering.

## Feature highlights: notes at the top

**What:** in `FEATURES.md` the miner-control note and troubleshooting tip moved out of the Agent group to the top under the date, with a new "description" note ( the cpu / gpu / aux services line, now a note instead of a bullet ) first.

**Verified:** file read back. Not run: GitHub rendering.

## Feature highlights split into general, agent and server

**What:** `FEATURES.md` now lists the bullets that apply to both ( or neither ) first with no heading ( cpu / gpu / aux services, TLS, signed messages, update from github ), then **Agent ( worker )** ( rental platform details, OctaSpace node stats, sha256 verification, latest miner versions, shared telemetry collection, flightsheet OC / custom scripts only, plus the miner-control notes ) and **Server ( dashboard )** ( known miner templates, email / sms, Tailscale, MQTT topic rules, boot safety, re-send offline command ). Bullet text unchanged, only moved.

**Verified:** each bullet is in exactly one group, none lost ( script asserts ). The server READMEs' own short lists are unchanged. Not run: GitHub rendering.

## 2026-12-15 - step-by-step steps moved into their own step-by-step.md ( Pi server, Windows server, agent )

**What:** the numbered install steps of each README moved into a `step-by-step.md` in the same folder, with their own contents list at the top: `rigcontrol_dashboard_server_pi/step-by-step.md` ( steps 1-9 incl. update the server from github ), `rigcontrol_dashboard_server_windows/step-by-step.md` ( steps 1-8 and Update ), `rigcontrol_agent/step-by-step.md` ( steps 1-8 ). Each README Contents has a single "step-by-step" link to it. Description, full install, miner templates, miner api settings, Windows worker sections, notes and the other parts stay in the READMEs. Every link to a moved section was updated: inside the READMEs and step-by-step files ( links to the other file get `README.md#` / `step-by-step.md#` ), `manual-setup.md` files, the Pi guides, `FEATURES.md`, `IMPORTANT-UPDATES.md` ( old entries too ). Two links that were already broken were fixed on the way ( `#7-miner-api-ports--apiconf-`, the Windows server "share the data" link ). The Docs tab list has the three new files, the Pi `install.sh` copies `step-by-step.md` next to the README and `compare-server-files.sh` compares it.

**Verified:** a link check over every `.md` ( file and `#anchor` exists ): before 13 broken links, after 10, none new ( the rest are older and unrelated, for example images and a COMMANDS.md anchor ); `bash -n` on the two scripts. NOT run: the pages on GitHub, the Docs tab in a browser, `install.sh` copying the new file on a server. The `install.sh` change needs the server update to take effect.

## 2026-12-15 - Server READMEs: rabid-miner-cpu template example

**What:** the Pi and Windows server READMEs have a new section "rabid-miner-cpu template example", linked in the Contents as its own "miner templates" group above the step-by-step list ( Pi ) / the server install steps ( Windows ), with the `known_miners` entry as a code block ( the one in `templates.json`, with `install_sha256_url` ) and how to add it in Settings > Templates. `TEMPLATES.md` documents the new `install_sha256_url` field and the algo coin / pool coin hint popup.

**Verified:** text only; the JSON block is generated from `static/config/templates.json`.

## 2026-12-15 - sha256 check says why it is UNVERIFIED

**What:** with a template miner the install log only said `UNVERIFIED: none listed`. Now it first says which case it is: `checksum file <url> could not be downloaded or has no sha256 in it` ( the flightsheet has the link but the file could not be read ), or `no checksum link in the flightsheet ( template install_sha256_url, save the flightsheet again )` ( no `install_sha256_url` in the flightsheet and not a GitHub release ). `01-miner_install.sh` and its copy in `write-script-files.sh`.

**Verified:** `bash -n`; local server run for the two messages ( unreadable checksum file, no link ). NOT run: a real worker.

## 2026-12-15 - MINER_SHA256_REQUIRE takes custom / template miner names

**What:** a custom or template miner install was always checked as `custom`, so `MINER_SHA256_REQUIRE` could only require all of them or none. The installer now checks it under the miner's own name ( the binary name in the flightsheet, for example `rabid-miner-cpu` ) and still under `custom`, so `MINER_SHA256_REQUIRE=rabid-miner-cpu` requires only that one ( case does not matter ). Any name is accepted in the list now ( only a name with odd characters gets the "unknown miner" warning ). The agent conf comment text ( `copy-paste-update.sh`, `rigcontrol-agent-local.sh` ), the Miner-scripts README and the Dec 15 note say so. Needs the miner scripts update on the worker ( `01-miner_install.sh`, `write-script-files.sh` ) and the agent conf comment only on a new agent install.

**Verified:** `bash -n`; `verify_sha256` with a local server and a missing checksum file: `none` and `xmrig` = not required, `custom`, `rabid-miner-cpu` and `Rabid-Miner-CPU` = required ( refused ), `other-miner` = not required, a name with a `!` warns. NOT run: a real install on a worker.

## 2026-12-15 - sha256 check for template miner downloads ( install_sha256_url )

**What:** the sha256 check only knew GitHub release links ( digest from the GitHub API ), so a GitLab download like rabid-miner-cpu was always `UNVERIFIED` ( and refused with `MINER_SHA256_REQUIRE=custom` ). A template can now have `install_sha256_url`, the link to the checksum file the miner publishes ( rabid-miner-cpu: `%INSTALL_URL%.sha256`, `%INSTALL_URL%` and `%VERSION%` are replaced ). The dashboard saves it in the flightsheet item as `miner_config.install_sha256_url` ( only while the install link is the template's own, not for an overridden URL ), miner-control's installer reads it ( `CUSTOM_MINER_SHA256_URL` ) and checks the download against the first 64 hex characters in that file ( `sha256sum` output or a bare hash ). Log: `sha256 OK, matches the published checksum file`, mismatch `>> FAILED SHA <<` ( refused when `custom` is in `MINER_SHA256_REQUIRE` ), no file `UNVERIFIED`. The checksum file is from the same host as the download: it catches a broken or changed download, not a compromised host. Also: changing the Miner version box now updates the Installation URL box of a template miner ( unless you typed your own URL ).

**Verified:** `node --check`; `bash -n`; jsdom: rabid flightsheet gets `install_sha256_url` ( resolved ), none with an overridden URL, version change follows, template validation accepts the field; bash: `verify_sha256` against a local http server ( matching file OK, missing file UNVERIFIED, missing file with `custom` required refused, wrong hash refused and the download removed ). NOT run: a real install from GitLab ( the `.sha256` URL could not be fetched here, so its exact format is not checked, the parser takes the first 64 hex characters ), a worker.

## 2026-12-15 - IMPORTANT-UPDATES: template miners load like regular miners

**What:** new Dec 15 note at the top of `IMPORTANT-UPDATES.md`: template miners load as regular miners in flightsheets ( same pool, wallet, pass, args fields ), what is saved, update the miner scripts / miner-control before sending the new format, server, existing flightsheets, agent ( rabid-miner-cpu own miner, container conf keys ), plus the Output tab and slot tick boxes.

**Verified:** text only. The two README anchors in it ( `#update-the-miner-scripts`, `#install--update` ) match existing headings.

## 2026-12-15 - xmrig-rabid README: agent conf keys for the container

**What:** The container README said the agent reads the container like an xmrig and to set `XMRIG_CPU_API_PORT`. It now says the container is reported as `rabid-miner-cpu` and the agent conf needs `RABID_MINER_CPU_API_HOST` / `RABID_MINER_CPU_API_PORT`.

**Verified:** text only.

## 2026-12-15 - agent: the container name decides first, before the process scan

**What:** Miner detection now looks at the running containers first. The docker miner map is walked in order ( `xmrig-rabid` and `rabid-miner-cpu` first, then `xmrig` and the rest ) and each pattern is looked for in the IMAGE name and in the CONTAINER name ( new helper `_docker_miner_for`, used by the published-port scan and the container list ), so `xmrig-rabid` in either one wins over a plain `xmrig` in the other. A miner process that runs inside one of those matched containers ( found through `/proc/<pid>/cgroup` ) is skipped by the process scan, so the container name is the only match for it ( an `xmrig` process in an `xmrig-rabid` container is no longer reported as xmrig ). Containers without published ports ( host network ) are now added from the container list too, since their process is no longer used. Processes outside matched containers are detected as before. The earlier rule ( an `xmrig` process with `rabid` in its path is rabid-miner-cpu ) stays as the fallback for a container the name filter ignores. Ubuntu telemetry, exclude variant, `copy-paste-update.sh`. Needs the agent update.

**Verified:** the 3 embedded scripts parse; the cgroup id regex and the family-to-miner-key step on sample data; `_docker_miner_for` with 6 image / name pairs ( xmrig-rabid image or container name -> rabid_miner_cpu even when the image is xmrig/xmrig, rabid-miner-cpu image -> rabid_miner_cpu, plain xmrig image or name -> xmrig, nothing -> none ). NOT run: the agent with a real container ( cgroup layout differs between docker / podman and cgroup v1 / v2, a container whose cgroup path has no 64 hex id is not recognised and falls back to the process path rule ).

## 2026-12-15 - xmrig-rabid container reports as rabid-miner-cpu

**What:** A container whose image / name contains `xmrig-rabid` ( e.g. `crossedwires/xmrig-rabid:latest` ) matched the plain `xmrig` word first, so the agent reported it as xmrig. `xmrig-rabid` is now in the agent's docker miner map before `xmrig` ( Ubuntu telemetry, exclude variant, `copy-paste-update.sh` ), so it is detected and reported as `miner_rabid_miner_cpu` / `rabid-miner-cpu` like the native binary. The api for a container comes from `rigcontrol-agent.conf` first: `RABID_MINER_CPU_API_HOST` / `RABID_MINER_CPU_API_PORT`.

**Verified:** the 3 embedded scripts parse; the map order with the three image names ( xmrig-rabid -> rabid_miner_cpu, xmrig/xmrig -> xmrig, a container named rabid-miner-cpu -> rabid_miner_cpu ). NOT run: the agent with a real container. Needs the agent update.

## 2026-12-15 - rabid-miner-cpu is its own miner in the agent ( no longer grouped with xmrig )

**What:** rabid-miner-cpu is no longer an alias of xmrig in the agent. It has its own process / docker mapping ( `rabid_miner_cpu` ), its own collector `collect_rabid_miner_cpu_stats()` and its own stats key `miner_rabid_miner_cpu` ( `miner: "rabid-miner-cpu"` ). The collector re-uses the xmrig api call and reply parsing ( `collect_xmrig_stats` now takes the miner name, the api host / port keys and a with-GPU flag ) but only reads `RABID_MINER_CPU_API_HOST/PORT` ( also `RABID_CPU_*` / `RABID_*` keys, from the flightsheet or `rigcontrol-agent.conf` ); xmrig no longer falls back to the `RABID_MINER_CPU_API_*` keys. `resolve_active_miner_api` has its own rabid branch. Applies to the Ubuntu telemetry, the exclude variant, `copy-paste-update.sh` and the Windows agent ( Windows defaults 127.0.0.1 / 18080 ). Dashboard: the name "rabid-miner-cpu", and the key is treated as a CPU miner ( `DataHelper.isCpuMinerKey` ). Needs the dashboard server update AND the agent update ( an old agent still reports it as xmrig ).

**Verified:** `node --check`; the 3 embedded Ubuntu python scripts parse; Windows module run with a stubbed urlopen: rabid collector reads `RABID_MINER_CPU_API_PORT` ( 18099 ), key `miner_rabid_miner_cpu`; plain xmrig collector unchanged ( 18080 + 18081 ). NOT run: the Ubuntu agent itself ( syntax check only ), a real worker, the dashboard in a browser. Stats the server saved under `miner_xmrig` for this worker earlier are not renamed.

## 2026-12-15 - Template miners: user_config = extra args only, miner-control runs miner_command

**What:** For a template miner (e.g. rabid-miner-cpu) the saved `user_config` is now only the extra args from the ARGS box (e.g. `-t %CPU_THREADS% %CPU_AFFINITY%`), not the whole command. `miner_command` is the full command (algo, pool, wallet, extra args, api flags) and `miner_config.tpl_miner` marks it as a template miner (`tpl_args` is no longer written, flightsheets saved with it still load). The old `tpl_args` copy of the args is gone. On the worker, miner-control, `manual_start_gpu*.sh` and `lib/02-load_configs.sh` / `write-script-files.sh` now start a template miner (item has `miner_config.tpl_miner`, read as `TPL_MINER`) with `miner_command`; a real custom miner still uses only `ARGS` ( `user_config` ) to build its command line, as before, and fill `%CPU_THREADS%`, `%CPU_AFFINITY%`, `%WARTHOG_TARGET%` and `%WORKER_NAME%` in `miner_command` like they already did in `ARGS`.

**IMPORTANT:** a flightsheet saved with the new format on a worker that still has the OLD miner-control would start the miner with only the extra args. Update the worker scripts (push to GitHub / reinstall) before sending such a flightsheet. Plain custom flightsheets are not affected (they still use only `user_config`).

**Verified:** `node --check`; `bash -n` on the 5 edited scripts; jsdom: builder output (user_config = extra args, miner_command full, reload, old format reload); bash: `get_start_cmd` uses miner_command for a template miner (TPL_MINER set) and ARGS for a plain custom miner. NOT run: a real worker / miner-control start.

## 2026-12-15 - Send Cmd: output moved to its own Output tab

**What:** The Send Cmd window now has three tabs, Send, History, Output (third). The output box moved from under the command box to the Output tab and fills the whole window height (no resize bar); the saved commands list is hidden while Output is open, the Search / Name / Apply to / Send buttons row stays. Sending from the Send or History tab switches to Output.

**Verified:** `node --check`; jsdom: tab order, output box lives in the Output panel, send switches to Output. NOT run: browser layout/resizing.

## 2026-12-15 - Flightsheet: "reset to template" button under Installation URL

**What:** Template miners get a "reset to template" button under the Installation URL box. It fills the binary name and Installation URL with the template values (version applied). Hidden for regular and custom miners.

**Verified:** `node --check`; jsdom: hidden for xmrig/custom, shown for a template miner, click fills both boxes with the template binary and url. NOT run: browser.

## 2026-12-15 - Flightsheet: template miners show an editable binary name / install URL override

**What:** For a template miner, Miner Config now shows the binary name and Installation URL boxes. The boxes are filled with the template binary and URL (version applied) when a template miner is picked or a flightsheet is loaded; edit them to override for this flightsheet only; the override is saved in the item (`miner_alt`/`miner_config.miner` = binary, `install_url`) and shows again on reopen. Saved items also carry `miner_config.tpl_miner` (the template name) so a binary override still loads as the template miner. The worker still sees a normal custom item. Re-selecting the same miner on a loaded template flightsheet keeps the override.

**Verified:** `node --check`; jsdom: placeholders show template values, no override uses template bin/url, override saved and reloaded (MINER = template name, override fields filled). NOT run: browser, a worker.

## 2026-12-15 - Flightsheet: old custom flightsheet -> template miner, and list shows the custom miner name

**What:** Typing / picking a template miner name in MINER while the old custom fields are filled now clears the custom name and install URL and strips the template-added flags from the old full-command ARGS, so the flightsheet saves as a template miner (reopens with the template name) instead of staying custom. The Flight Sheets list Miner column shows the custom miner name instead of the word "custom".

**Verified:** `node --check`; jsdom: old custom item loaded, MINER changed to rabid-miner-cpu, custom fields cleared, rebuilt item has `tpl_args`, reload shows MINER = rabid-miner-cpu. NOT run: browser. ARGS are not cleared: the flags the template adds itself (algo flag, pool/wallet/pass flags from pool_template, api flags) are stripped from the old full command with their values, the remaining extra args are kept. Tested with `-a -o -u -p --http-host --http-port=` plus `--randomx-1gb-pages --cpu-priority 3 --no-color`: only the last three remain. A flag the template does not know stays, so check ARGS after switching.

## 2026-12-15 - Flightsheet: template-added miners keep their name in the MINER box

**What:** Picking a miner added in Settings > Templates no longer converts the form to "custom". MINER stays the template name (e.g. rabid-miner-cpu), the custom name / URL fields stay empty, and the ARGS box holds only the extra args. The saved item is still a custom item for the worker (`miner: custom`, `miner_alt`, `install_url`, full `user_config`) plus a new `miner_config.tpl_args` holding the extra args, so reopening the flightsheet shows the template name again. Older flightsheets saved by the previous conversion (no `tpl_args`) still open as custom.

**Verified:** `node --check`; jsdom: select template, build item, reload fields (MINER = rabid-miner-cpu, ARGS restored, custom fields empty). NOT run: browser, a worker with the new `tpl_args` key (should be ignored by miner-control/agent, not tested). Raw content still shows the custom-miner fields because that is what workers read.

## 2026-12-15 - Flightsheet: MINER tooltip

**What:** The MINER label and input show the tooltip "see templates in settings to add more miners".

**Verified:** not run (HTML title attribute only).

## 2026-12-15 - Settings: Templates tab moved to the main row after Docs

**What:** Templates is now a main Settings tab (Docs, Templates, Browser, Agent, Server). The Server sub row keeps Settings and Backups.

**Verified:** `node --check`; jsdom tab switch check below. NOT run: browser.

## 2026-12-15 - Settings > Server > Templates: add/edit/delete for algo_to_coin and pool_coin_hints

**What:** Two new buttons in the Templates toolbar, "Add/Edit algo coin" and "Add/Edit pool coin hint". Both open one shared dialog styled like the miner template one: entry picker, JSON box (`{"algo": "COIN"}` or `[["word", "COIN"]]`), Test, Apply, Reset (repo default from GitHub), Delete, Close. Changes go into the templates.json text; press Apply in the tab to save on the server. Keys are lower-cased, coins upper-cased; an existing key is replaced (pool hints in place, new ones at the end since the first match wins).

**Verified:** `node --check`; jsdom: add/load/delete an algo, add + replace pool hints, bad format message. NOT run: Reset (needs GitHub), browser rendering.

## 2026-12-15 - Flightsheet: slot hint wording

**What:** Hint now ends with "( each slot is its own config and service )".

**Verified:** `node --check`. NOT run: browser.

## 2026-12-15 - Flightsheet: slot hint always shown

**What:** The "choose which type(s) of miners this fs applies..." hint is always visible, not only while the slot is locked.

**Verified:** `node --check`. NOT run: browser.

## 2026-12-15 - Flightsheet: slot hint text

**What:** Locked-slot hint now reads "choose which type(s) of miners this fs applies, un-checked slots will not replace current fs".

**Verified:** `node --check`. NOT run: browser.

## 2026-12-15 - Flightsheet: re-sync slot ticks/tabs when Miner Config closes

**What:** Closing Miner Config now re-syncs the slot checkboxes, tab disabled state and locked panel. Could NOT reproduce the slot being disabled on close in jsdom (tick, open, switch tab, clear, cancel, apply, close all kept the slot ticked), so this is a defensive fix, not a confirmed root-cause fix.

**Verified:** `node --check`, jsdom runs above. NOT run: browser.

## 2026-12-15 - Flightsheet: Miner Config and Raw Content tabs follow the slot ticks

**What:** The GPU/CPU/AUX tabs in the Miner Config dialog and the Raw Content popup are disabled for unticked slots, same as the main flightsheet tabs.

**Verified:** `node --check`. NOT run: browser.

## 2026-12-15 - Flightsheet: removed the old "no miner" gating

**What:** With the slot checkboxes deciding what is written, the older missing-miner logic is gone: `fsSlotHasAdvancedContent`, the raw preview skipping slots without a miner/advanced values, and Enable/Disable/Restart checkboxes being disabled when no miner is set. The preview now follows the ticked state. The no-miner confirm on Save/Send stays (per the slot-checkbox change). The miner Version field still disables with no miner.

**Verified:** `node --check`; earlier jsdom slot test re-run. NOT run: browser.

## 2026-12-15 - Flightsheet: "Apply to slot" checkboxes (GPU / CPU / AUX)

**What:** Checkboxes by the service tabs choose which slots the flightsheet writes. All unticked for a new flightsheet; the slot's tab and its settings stay disabled until it is ticked. A ticked slot is written even with no miner; on Save/Send a ticked slot with no miner (and MINER_START_STOP not false) asks to write it or cancel. Nothing ticked blocks Save/Send with a message. Loading a saved flightsheet ticks the slots it contains (that is how it is saved). Clear unticks all. Clipboard JSON unchanged.

**Verified:** `node --check`; jsdom: tabs disabled and panel locked at start, ticking GPU enables its tab and unlocks. NOT run: Save/Send flow with the confirm, loading saved multi-slot sheets, any browser rendering.

## Flightsheets: TEMPLATE filled with %WAL%.%WORKER_NAME% for a new flightsheet

**What:** the miner config TEMPLATE ( wallet and worker template ) showed `%WAL%.%WORKER_NAME%` only as a grey hint. A new flightsheet now has it filled in as a real value: at page load, after Clear, and for a new empty service slot ( gpu / cpu / aux ). Loading a saved flightsheet is unchanged ( its own template, or empty if it had none ). A TEMPLATE that is only this default does not count as content, so an empty flightsheet is still empty ( no raw preview, no "no miner" prompt change ).

**Verified:** `node --check`; not run in a browser.

## Container image READMEs: %WORKER_NAME% in the intro

**What:** the first intro paragraph of the wildrig-ng, bzminer and xmrig-rabid READMEs now says that `%WORKER_NAME%` in the Command is replaced with the node's hostname ( or the `WORKER_NAME` variable ), so the same job works on every node. The detailed paragraph ( where to check the name in the log ) stays in the idle job section.

**Verified:** markdown only.

## Container image READMEs: Ubuntu, sudo in the docker commands

**What:** the "Create the image on Docker Hub" step of the bzminer, wildrig-ng and xmrig-rabid READMEs now assumes an Ubuntu machine with Docker installed ( no more "Docker Desktop / Windows cmd" ) and the `docker login`, `docker build`, `docker push` lines, the `docker pull` / `docker run` / `docker logs` mentions start with `sudo`. The wildrig-ng "inspect any Docker Hub image" section already had sudo and its Windows cmd note is unchanged.

**Verified:** markdown only.

## Container image READMEs: a Command example first

**What:** the idle job section of each container README now shows an example Command line before anything else after the field table: xmrig-rabid ( `-a rx/zecnero2 -o host:port -u WALLET.%WORKER_NAME% -p x -t 23 --http-host=127.0.0.1 --http-port=18080`, the environment variables moved below it as the alternative ) and bzminer ( `-a pearl -o stratum+tcp://pool:port -w WALLET.%WORKER_NAME%`, the example already in its table ). wildrig-ng already started with its example Command, unchanged. The xmrig-rabid start log example now says `[xmrig-rabid] %WORKER_NAME% = <name>` like the real log.

**Verified:** markdown only. The bzminer example is the generic one from its table ( pool and wallet are placeholders ), not a tested job.

## xmrig-rabid README: link to the Rabid releases

**What:** the README links to the Rabid Mining xmrig-rabid releases page on GitLab ( https://gitlab.com/rabidmining/xmrig-rabid/-/releases ) in the first paragraph and in "Another miner version".

**Verified:** markdown only, the link was not opened from here.

## xmrig-rabid image: same logging as the wildrig-ng image, API_PORT

**What:** the entrypoint log lines use the `[xmrig-rabid]` prefix like the wildrig-ng image ( warnings and errors go to stderr with `WARN:` / `ERROR:` ) and show each step: checking the installed miner, up to date, downloading, SHA-256, extracting, installed, and the full launch line with the arguments. `API_PORT` ( and `API_HOST`, default 127.0.0.1 ) adds `--http-host` / `--http-port` to the miner, with a Command or without, and nothing is added when the arguments already contain `--http-port`. This is the same idea as `API_PORT` in the wildrig-ng image and replaces setting the API flags through `FLAGS` in the README example. README: the new variables and an example of the start log.

**Verified:** `bash -n`; the entrypoint run with a fake miner: env settings with `API_PORT`, Command arguments with `--http-port` already set ( not added twice ), and a fresh download from a local tar.gz ( file url ): checking, downloading, SHA-256, warning, extracting, installed, launching. The image was not rebuilt, push it again to use it on a node. The launch line prints the arguments including the wallet, like the miner's own log does.

## xmrig-rabid image: %WORKER_NAME% substitution

**What:** `entrypoint.sh` replaces `%WORKER_NAME%` in the Command ( the container arguments ) and in the `WALLET`, `WORKER` and `FLAGS` environment variables with the `WORKER_NAME` variable, or the container's hostname when it is not set, like the wildrig-ng image. The start log prints `[INFO] %WORKER_NAME% = <name>` when a replacement was made. README: the behaviour and the `WORKER_NAME` variable.

**Verified:** `bash -n`; the entrypoint run with a fake miner binary: env path ( `WORKER` and `FLAGS` ), `WORKER_NAME` set with Command arguments, and no token ( unchanged ). The image was not rebuilt, push it again to use this on a node.

## Container image: xmrig-rabid

**What:** new `Miner-scripts/Container-images/xmrig-rabid/` ( `Dockerfile` and `entrypoint.sh` from the uploaded xmrig-rabid zip, unchanged, and a `README.md` in the format of the wildrig-ng image: create the image on Docker Hub with `YOUR_DOCKERHUB_USER`, the idle job fields, the environment variables, pinning the download with `MINER_SHA256`, another miner version, a local test ). It runs the Rabid CPU miner ( xmrig fork ) downloaded at start. The README points to the huge pages step of the agent README and shows the `FLAGS` for the miner API ( `--http-host` / `--http-port` ) so the agent can read it as xmrig.

**Verified:** files copied, line endings are LF, the README links point at paths that exist in the repo. The image was not built and no idle job was run here. The API flags / port publishing part is written from how the agent reads xmrig, not tried on a node.

## Agent README: huge pages command in "Recommended"

**What:** new "3. Huge pages for cpu mining" step in the Recommended section of the agent README: the command that removes other `vm.nr_hugepages` lines, writes `/etc/sysctl.d/99-hugepages.conf` with 1280 pages, applies it and prints `HugePages_`, with a short explanation of what it does and how to check it. The contents line for the section mentions it.

**Verified:** the command is the one given, copied as is. It was not run ( no worker here ). The "not enough free memory in one block" note and the 2 MB page size are the usual Linux behaviour, not checked on a worker.

## Windows agent: rabid-miner-cpu api settings

**What:** the Windows agent already detected `rabid-miner-cpu.exe` / `rabid-miner-cpu` as xmrig ( process map ), it read the api from `XMRIG_CPU_API_HOST` / `XMRIG_API_HOST` and port 18080 by default. `RABID_MINER_CPU_API_HOST` / `RABID_MINER_CPU_API_PORT` ( in `rigcontrol_agent.conf` / the environment ) are now accepted as the last fallback, like on the Ubuntu agent. The Windows agent has no flightsheet, so a port other than 18080 needs one of those settings.

**Verified:** compiles; `collect_xmrig_stats()` run with a stubbed http call: with `RABID_MINER_CPU_API_PORT=18099` it requests port 18099 and reports ok. Not run on a real Windows worker.

## Miner command copy button: no miner name for any miner

**What:** the copy button copies only the command arguments ( `miner_command`, with the pool url, algo, pass and wallet filled in; `user_config` if there is no `miner_command` ), never the miner name, for built-in, custom and template-only miners. This replaces the two previous changes that put the miner name in front.

**Verified:** `node --check`; not clicked in a browser.

## Miner command copy button: miner name in front for built-in miners

**What:** for built-in known miners ( xmrig, wildrig, srbminer, ... ) the copy button copied only the arguments ( `miner_command` ); the miner name is now put in front, like for custom miners. It is the miner name of the flightsheet ( `miner_alt` or `miner` ), which is not always the exact file name of the binary ( for example the srbminer variants ), so check it before running the copy in a console.

**Verified:** `node --check`; not clicked in a browser.

## Miner command copy button: copies the substituted command for custom miners

**What:** for a custom miner ( or a template-only miner like rabid-miner-cpu ) the copy button used the raw `user_config`, with `%URL%`, `%ALGO%` and the other tokens still in it. It now copies the miner name plus the flightsheet's `miner_command`, which has the pool url, algo, pass and wallet filled in ( `%WORKER_NAME%` stays ). Built-in miners were already copied from `miner_command`.

**Verified:** `node --check`; the substitution itself was tested earlier in jsdom, the button was not clicked in a browser.

## Flightsheets and overclocks: a new name saves a new item

**What:** same as the wallets: Save with a changed name now creates a new flightsheet / overclock ( new ID ) and leaves the selected one untouched. Save with the same name still updates the selected one, Save New still always creates one. The status line says when a new one was created because the name changed. The Save buttons' tooltips say so.

**Verified:** `node --check`; not run in a browser. Whitespace around the name is ignored, the comparison is case sensitive. A new flightsheet gets its own `flightsheetID` in the saved content, as Save New does.

## Wallets: a new name saves a new wallet

**What:** Save in the Wallets tab updated the selected wallet even when the Name field was changed, which renamed it. Now a changed name creates a new wallet ( new ID ) and leaves the selected one untouched; Save with the same name still updates the selected wallet, Save New still always creates one. The status line says when a new wallet was created because of a new name. Flightsheets and overclocks were not changed.

**Verified:** `node --check`; not run in a browser. Whitespace around the name is ignored, the comparison is case sensitive ( a case-only change creates a new wallet ).

## Apply to workers list above the main tabs

**What:** the Apply to / Workers list in the tab panels ( Flight Sheets, Overclocking, Watchdog, Stats, Wallets, Status Log, Settings ) opened partly behind the main tabs ( the side navigation, z-index 60 ). The tab panel is its own stacking context, so the list's own z-index only counted inside it. While a list is open, the panel now gets z-index 100, above the navigation.

**Verified:** CSS only ( `:has()` ), not viewed in a browser. If the list is still behind the tabs in another tab, tell me which one.

## miner-control: %CPU_AFFINITY% token ( xmrig, rabid-miner-cpu ), no algo restriction

**What:** the cpu affinity is its own token now. `%CPU_AFFINITY%` in the args becomes `--cpu-affinity=<mask>` ( every core but core 1, on 24 and 32 thread CPUs ) when the miner is `xmrig` or `rabid-miner-cpu` ( as the miner or the custom miner name ), whatever the algo, and nothing for other miners or CPU sizes. `%CPU_THREADS%` is only the thread count ( threads - 1 ) again, it no longer adds the affinity. Changed in `lib/03-cpu_threads.sh` and its copy in `write-script-files.sh`, `miner-control.sh` and the two manual start scripts. The token is in the miner config's click-to-insert row.

**Behaviour change:** xmrig on `rx/0` got the affinity automatically through `%CPU_THREADS%`. It now needs `%CPU_AFFINITY%` in the args ( for example `-t %CPU_THREADS% %CPU_AFFINITY%` ). Flightsheets that already use `%CPU_THREADS%` keep working, without the affinity.

**Verified:** `bash -n` on the edited scripts, the lib sourced with a faked 32 / 24 / 16 thread CPU and different miner names ( see below ), `node --check`. Not run on a real worker. The token is typed `%CPU_AFFINITY%` ( upper case, underscore, like the other tokens ).

## miner-control: thread affinity also for rabid-miner-cpu

**What:** the thread count + `--cpu-affinity` mask in `lib/03-cpu_threads.sh` ( and its copy in `write-script-files.sh` ) is now also built for `rabid-miner-cpu` ( as the miner or as the custom miner name ) with the algo `rx/zecnero2`, on 24 and 32 thread CPUs, like for xmrig `rx/0`. `%CPU_THREADS%` in the args is replaced by it. Other combinations are unchanged.

**Verified:** `bash -n`; the script sourced with a faked 32 thread CPU: xmrig + rx/0 and rabid-miner-cpu + rx/zecnero2 get `31 --cpu-affinity=0xFFFFFFFD`, rabid with rx/0 or another custom miner get nothing. Not run on a real worker. Whether the rabid miner accepts `--cpu-affinity` was not checked: `rabid-miner-cpu --help | grep -i affin`.

## GPU's tab: no supported-clocks link on the name

**What:** the GPU name in the GPU's tab is plain text again, clicking it no longer opens the supported clocks window ( the click also opened the worker config on the row ). The Worker details GPU view keeps its supported clocks link.

**Verified:** `node --check`; not run in a browser.

## Overview rows: same row height as GPU's / CPU's

**What:** the Overview rows looked tighter than the GPU's / CPU's rows. Both now have the same minimum row height ( `--tab-row-min-h`, 36px ), content centred vertically, so the Overview rows are never shorter than the GPU's rows.

**Verified:** CSS only, not measured in a browser. 36px is an estimate of the GPU's row height; if the two still differ, send a screenshot of both and I will set the real number ( one value in the `:root` rule at the end of app.css ).

## Action output hidden when empty

**What:** the action output bar ( the box with the "Action output..." placeholder and its clear button ) is hidden while it has no text, and shows when an action writes to it. Clearing it with the x button hides it again.

**Verified:** CSS only ( `:has()` + `:empty` ), not viewed in a browser. The bar is hidden at page load until the first action output.

## GPU's / CPU's tabs: row height like the Overview

**What:** the worker rows in GPU's / CPU's used the page text size, the Overview rows use the Main list font size ( 10px by default ), so the rows were taller. The rows now use the same font size, 10px 12px padding ( 34px on the left for the checkbox ), normal line height, no extra margin or padding on the inner item, centred grid. Multi-GPU workers keep one row per GPU with a 4px gap.

**Verified:** CSS only, not measured in a browser. If the heights still differ, send a screenshot with both tabs and I will compare the numbers.

## GPU's / CPU's tabs: no worker name label, one colour per worker

**What:** the small worker-name label above the first value of each worker is removed ( all labels are gone from the rows, the header bar has the titles ), so the rows are one line each. Each worker block has one colour for all of its rows, alternating A / B from worker to worker ( set with classes `wd-w-a` / `wd-w-b` by position, not by CSS child order, the header no longer shifts it ). Colours are the same two as before ( `surface-row-alt` / `surface-row` ). The worker is still named in the row tooltip ( "Open config for ... " ) and clicking the row opens it.

**Verified:** `node --check`; not viewed in a browser. The worker name is no longer shown in the tab itself.

## GPU's / CPU's tabs: column titles in the header bar

**What:** the titles ( Power / limit, Core / Mem, Usage / Fan, ..., for CPU's Cores / Threads, Usage / Temp, ... ) were drawn above the values of the first row of every worker. They are now one row in the header bar of the tab ( with Name for the first column ), following the hidden-column choices, and the rows show only the values. The worker name stays as the small label above the first value of each worker ( the other titles in that row are hidden but keep their space so the values line up ).

**Verified:** `node --check`; CSS and the header layout not viewed in a browser ( column alignment between the header and the rows is the thing to check, including with hidden columns and a narrow window ).

## templates.json: ZMR coin for rx/zecnero2

**What:** `flightsheet_derivation.algo_to_coin` has `"rx/zecnero2": "ZMR"`, so a flightsheet with that algo gets the coin `ZMR` when the coin field is left empty.

**Verified:** the file still parses as JSON. Not run in the dashboard. A server that already has its own `templates.json` needs the line added in Settings > Server > Templates ( `--update --all` adds new options ).

## Custom miner with a template: api flag added to the args

**What:** a `custom` flightsheet whose miner name matches a `known_miners` template ( for example `rabid-miner-cpu` ) now gets the template's `api_args` ( `--http-host=127.0.0.1 --http-port=18080` ) added to its `user_config`, next to the `api_host` / `api_port` it already got. Skipped when the args already contain one of the flags, so saving again does not add it twice. A custom miner with no template is unchanged.

**Verified:** `node --check`; builder run in jsdom with the chat flightsheet ( flags added, not added twice on a second save ). Not run in a browser.

## Docker server: templates.json saved from the dashboard survives a container rebuild

**What:** the Templates tab ( Settings > Server > Templates ) saves `static/config/templates.json` inside the `rigcontrol-ws` container, but `static` is copied into the image and only `themes`, the config and the databases were mounted. A saved template ( for example `rabid-miner-cpu` ) was lost whenever the container was recreated or rebuilt ( `docker compose up --build`, `--force-recreate`, an update, `down` + `up` ); a plain `docker restart` keeps it. `docker-compose.yml` now mounts `./rigcontrol-ws/static/config/templates.json` into the container, so the file on the server's disk is the one the dashboard edits, and the installer's update already keeps that file.

**Verified:** the compose file was only edited, not run ( no docker here ). On an existing server the new line needs the updated `docker-compose.yml` ( `install.sh --update --all` merges it, or add the line by hand ) and `docker compose up -d --force-recreate rigcontrol-ws`. The templates saved so far live only in the old container, so add `rabid-miner-cpu` once more after that. If the host file does not exist docker creates a folder in its place, the installer always copies it.

## Custom flightsheet: miner_command kept / added when a flightsheet is loaded

**What:** loading a flightsheet ran every item through a step that removed `miner_command` from custom miner items ( it only knew how to compute it for built-in miners ), so a saved custom flightsheet showed no `miner_command` when opened again, and showed none even if it was saved before. That step now computes it for custom items the same way the builder does ( `user_config` with the pool url, algo, pass and wallet filled in, `%WORKER_NAME%` left ), so it is there after loading and after reopening.

**Verified:** `node --check`; builder and load path run in jsdom with the flightsheet from the chat ( custom `rabid-miner-cpu`, with and without the template ): `miner_command` is present after load. api_host / api_port are only written on save, from the template in the loaded templates.json - if the template is not in the templates.json the server serves ( Settings > Server > Templates ), the port stays empty.

## Custom miner named like a template: api_host / api_port from the template

**What:** a flightsheet using the `custom` miner whose name matches a `known_miners` template ( for example `rabid-miner-cpu` typed as the custom miner, made before the template existed ) kept whatever `api_host` / `api_port` it had, an empty port included. On save it now gets `api_host` / `api_port` from that template ( CPU / GPU port by service ), like template miners do. A custom miner with no template is untouched, its command and args are not changed.

**Verified:** `node --check`; not run in a browser. Re-save the flightsheet to get the fields.

## Miner config: %WALLET% click-to-insert token

**What:** the "Click to insert into the active field" row in the miner config had `%WAL%`, `%WORKER_NAME%` and the others, but no `%WALLET%`. It is now the first token in the row, before `%WAL%`; it inserts at the cursor like the others. Tooltip: resolves to the wallet string ( the TEMPLATE with `%WAL%` / `%WORKER_NAME%` filled in ).

**Verified:** `node --check`; not run in a browser.

## Custom and template-only flightsheets: miner_command in Raw Content

**What:** a flightsheet with a custom miner, or a miner that only exists as a template ( for example rabid-miner-cpu ), had no `miner_command` in its raw content. It now has one: its `user_config` ( the arguments without the miner name ) with `%URL%` / `%URL%[n]` ( the flightsheet's pool urls ), `%ALGO%`, `%PASS%`, `%WAL%` and `%WALLET%` ( the wallet, `%WALLET%` through the template ) filled in; `%WORKER_NAME%` stays as the token the worker substitutes. miner-control does not read `miner_command` for custom miners ( it runs the custom binary with the args ), so nothing changes on the worker. The Miner command copy button still copies the miner name plus the args for these.

**Verified:** `node --check`; not run in a browser. the saved `user_config` itself is unchanged ( tokens stay in it ). Tokens that can not be filled ( no pool url, no wallet ) stay as they are.

## templates.json: rabid-miner-cpu

**What:** new `known_miners` entry `rabid-miner-cpu` ( xmrig fork ): xmrig command layout and api flags ( CPU port 18080 ), `bin` `rabid-miner-cpu`, `install_url` on GitLab with `%VERSION%`, version `6.27.3-rabid`.

**Verified:** the file still parses as JSON. Not tested: the download, the binary name inside the tarball, or a flightsheet using it. The Miner version update button only checks GitHub, so this version is updated by hand.

## Agent: rabid-miner-cpu is an alias of xmrig

**What:** the `rabid-miner-cpu` process ( an xmrig fork ) is detected as xmrig and read with the xmrig stats collector ( `/2/summary` ), on the 3 Ubuntu agents ( `rigcontrol_telemetry.sh`, `-exclude.sh`, the copy in `copy-paste-update.sh` ) and the Windows agent ( process map ). It takes priority over a custom miner of the same name. Host / port come from the flightsheet or `XMRIG_CPU_API_HOST/PORT`, `XMRIG_API_HOST/PORT`, with `RABID_MINER_CPU_API_HOST/PORT` in `rigcontrol-agent.conf` as the last fallback ( also used by the Send Cmd api check ).

**Verified:** the embedded Python compiles ( ast ). Not run against a real rabid-miner-cpu or worker. Windows reads `XMRIG_*` env settings only, no `RABID_*` fallback there.

## Send Cmd saved list: side gaps

**What:** the saved list panel and toolbar had 14px side padding inside the scrolling body, which left a wide gap between the list and the scroll bar. Now 4px on both, toolbar and list stay aligned, 4px at the bottom.

**Verified:** CSS only, not viewed in a browser.

## Send Cmd / Logs: extra edge spacing removed

**What:** the 3px dialog padding added for the grey ring was stacked on the 4px body padding, so Send Cmd ( saved list included ), Logs, Update Agent / Server and Color Scheme had 3px too much spacing at the edges. Their body padding is now 1px, the total is back to what it was.

**Verified:** CSS only, not viewed in a browser. If the saved list still looks off, send a screenshot.

## All-dark popups: content kept inside the grey ring

**What:** Send Cmd, Logs, GPU clocks, raw content and the other all-dark popups drew the grey ring as an inset shadow under the content, so full-width text areas covered it. The dialogs now have 3px padding, so the content sits inside the ring.

**Verified:** CSS only, not viewed in a browser.

## Flight Sheets tab: Miner Config default width 70% of the tab

**What:** with no saved size the Miner Config dialog now opens at 70% of the Flight Sheets tab width ( falls back to the old width if the tab is not measurable ). A dragged width is still saved and restored.

**Verified:** `node --check`; not run in a browser.

## Flight Sheets tab: Manage Pools default width 70% of the tab

**What:** same as the Wallets tab: with no saved size the Manage Pools dialog opened from Flight Sheets now opens at 70% of the Flight Sheets tab width ( falls back to the old width if the tab is not measurable ). A dragged size is still saved and restored.

**Verified:** `node --check`; not run in a browser.

## Wallets tab: pool edit module default width 70% of the tab

**What:** the Manage Pools dialog opened from the Wallets tab had a 92vw default. With no saved size it now opens at 70% of the Wallets tab width ( falls back to the old width if the tab is not measurable ). A size you set by dragging is still saved and restored; the flight sheet version is unchanged.

**Verified:** `node --check`; not run in a browser.

## All popups: all dark like Send Cmd / Logs

**What:** Unlock, pools / wallet-save / custom URL / miner config, Templates miner, Update Agent / Server and Color Scheme ( + JSON ) now use the same all-dark look as Send Cmd, Logs and Quick Actions: flat dark dialog, transparent title bar / body / button bar, 3px Tab Frame Background ring inside the thin Tab Frame Border line. The earlier ring-only rule for these popups is removed.

**Verified:** CSS only, not viewed in a browser. Inner panels, lists and inputs keep their own backgrounds, tell me which popup still has a grey area.

## Quick Actions: all dark like Send Cmd / Logs

**What:** Quick Actions was a grey dialog with a dark body. It is now a flat dark dialog ( title bar, body and button bar transparent over it ) with the 3px Tab Frame Background ring and the thin Tab Frame Border line, the same as Send Cmd / Logs.

**Verified:** CSS only, not viewed in a browser.

## Tab Frame Background: ring only, dialog styling like the other modules

**What:** colouring the dialog background changed the title / button bar shade. The dialog, title bar and button bar are back to the normal Module Backgrounds look, Tab Frame Background is drawn only as the 3px ring beside and under the dark body ( box-shadow ) in Unlock, Quick Actions, the pools / wallet / custom URL / miner config popups and Templates miner.

**Verified:** CSS only, not viewed in a browser.

## Tab Frame Background no longer fills title bar and footer

**What:** in Unlock, Quick Actions, the pools / wallet / custom URL / miner config popups and Templates miner the transparent title bar and button bar showed Tab Frame Background. They now use Module Backgrounds, the frame colour only fills the ring around the body.

**Verified:** CSS only, not viewed in a browser.

## Quick Actions: flat dark body in the grey frame

**What:** the Quick Actions body was transparent ( a later shared rule overrode the flat one ), so the whole dialog was grey. It now has the flat dark body with the 3px grey ring, like the pools / wallet / unlock popups.

**Verified:** CSS only, not viewed in a browser.

## Tab Frame Background: Update Server / Update Agent keep Module Backgrounds

**What:** the Update Server and Update Agent modals took their panel background from Tab Frame Background; removed from that rule, they use Module Backgrounds again.

**Verified:** CSS only, not viewed in a browser.

## Tab Frame Background: Color Scheme module keeps its own background

**What:** the Themes module ( Color Scheme and its JSON view ) took its panel background from Tab Frame Background. It is removed from that rule and uses Module Backgrounds again; the shared floating-modal rule is back on Module Backgrounds, the frame colour is applied by a separate rule to the other floating modules.

**Verified:** CSS only, not viewed in a browser.

## Theme: Tab Frame Background ( the grey band of the frame )

**What:** Tab Frame Border only coloured the thin line. New Themes > Colors item **Tab Frame Background** ( `--frame-fill`, follows Module Backgrounds until changed ) colours the grey band around the dark area: Overview, GPU's / CPU's, Worker details, the 2px ring of the tab panels, the grey dialog of the floating modules and the ring of Send Cmd / Logs.

**Verified:** `node --check`; CSS and the colour row are unviewed in a browser.

## Send Cmd / Logs: border drawn by the floating panel

**What:** the dialog border was still hidden on the right edge. The 0.5px line is now the border of the resizable panel (`#cmd-modal` / `#logs-modal`), the dialog inside has no border and keeps the 3px grey inset ring. GPU clocks and raw content keep the previous rule.

**Verified:** CSS only, not viewed in a browser.

## Send Cmd / Logs / GPU clocks / raw content: right border visible

**What:** the 0.5px outline added in the previous change was clipped on the right edge by the resizable floating panel (`overflow: hidden`). Replaced with a real `0.5px` border in the Tab Frame Border colour plus an inset 3px grey ring ( box-shadow ), nothing is drawn outside the dialog box.

**Verified:** CSS only, not viewed in a browser.

## Floating modules: same frame width as the Overview

**What:** the floating modules had a 1px border ( Overview: 0.5px ) and the all-dark ones ( Send Cmd, Logs / Configs, GPU clocks, raw content ) had no grey ring at all. Modules with a grey dialog and a dark body ( Unlock, Quick Actions, Update Agent / Server, Color Scheme and JSON, the pools / wallet / custom URL / miner config popups, Templates miner ): `border-width: 0.5px`, their 3px body margin stays the grey ring. The all-dark four: `3px solid --surface-modal` border ( the grey ring ) plus a `0.5px` `--border-frame` outline on the outer edge, so they look like the other modules, the dialog gets 6px smaller inside. The line colour is the Tab Frame Border colour.

**Verified:** CSS only, written against the existing modal rules. Not viewed in a browser; the all-dark modules ( Send Cmd, Logs ) are the ones to check, tell me if the ring is too wide or the content is clipped.

## Theme item: Tab Frame Border ( color-border-frame )

**What:** the grey frame line of the tab panels is now its own theme colour. New CSS variable `--border-frame` ( default `var(--border-modal)`, so nothing changes until it is set ), new Themes > Colors row **Tab Frame Border** ( `color-border-frame` in `COLOR_SCHEME_MAP`, so it is saved, exported / imported in theme JSON and reset like the other colours ). It colours the frame of the Overview, GPU's, CPU's and Worker details dialogs and of the Stats, Wallets, Flight Sheets, Overclocking, Watchdog, Status Log and Settings panels ( the dialog border, the `::before` panel line and the 3px ring around the body ). It also colours the border of the floating modules ( Send Cmd, Logs / Configs, Quick Actions, Update Agent / Server, Unlock, Color Scheme and its JSON popup, raw content, the pools / wallet / custom URL / miner config popups, GPU clocks and the Templates miner popup ), `border-color` only. Only the colour is taken from it, the widths ( 0.5px / 1px / ring ) are not touched. Existing themes need no change: without the key it follows Popout Border ( `color-border-modal` ).

**Verified:** `node --check`; jsdom: the colour input exists, changing it sets `--border-frame` on the root and saves `color-border-frame` in the overrides. Not viewed in a browser.

## Overview frame left as it was

**What:** the last two CSS changes also matched `#overview-dialog`, the Overview looked thicker. `#overview-dialog` is removed from them again, the Overview uses only its original rules. The GPU's / CPU's change stays ( they match the Overview, not the other way round ).

**Verified:** CSS only. Not viewed in a browser.

## Worker details frame back to the thin original, GPU's / CPU's grey border

**What:** the Worker details body had a 12px margin ( grey frame way too wide ). The `#worker-detail .cmd-body` rule of the last change is removed, the original rule is active again: flat dark body, 3px margin, 4px padding, 3px corners. The dark `.wd-info` boxes inside keep the Overview panel style. The Overview, GPU's and CPU's dialogs had a `0.5px` border ( `border-width: 0.5px` rule ) in `--console-line-strong` ( `#30363d`, about the colour of the dark background ), so it was hardly visible. They now have the Overview frame: dialog background `--surface-modal` ( the GPU's / CPU's dialogs were the dark `--surface-flat`, so there was no grey frame around the panel, the grey ring is the `0.5px` border plus the `2px` body padding, about 3px ) with the flat dark panel inside ( `#gpus-tab-info`, `#cpus-tab-info`: `--surface-flat`, `1px --console-line-strong`, 6px corners, like `.wd-overview-info` ), the list opacity setting ( `--worker-list-mix` ) still applies. And a `0.5px solid --border-modal` ( grey ) border, only the colour changed, the width stays the thin 0.5px of the other tabs ( a first try used 1px, too thick ), set with `!important` and an extra `body` in the selector so no earlier layout rule can lower it ( `body #overview-dialog`, `body #gpus-modal .cmd-dialog`, `body #cpus-modal .cmd-dialog` ).

**Verified:** CSS only, rules read in `app.css`. Not viewed in a browser.

## Worker details: same frame and panel as the Overview

**What:** the Overview is a grey frame ( `#overview-dialog`, `--surface-modal`, `--border-modal`, 5px corners ) with `.cmd-body` padding / gap 12px and an inner flat dark panel ( `.wd-overview-info`: `--surface-flat`, `1px --console-line-strong`, 6px corners, padding 10px 12px ). The Worker details now use the same: `#worker-detail .cmd-body` is the one flat dark panel ( `--surface-flat`, `1px --console-line-strong`, 6px corners, padding 10px 12px ) inside the grey frame with a 12px margin, like `.wd-overview-info` wraps the whole Overview, so the tab row, the panels and the toolbar are all inside the dark panel ( the first try only made the inner `.wd-info` boxes dark and everything around them grey ). The `.wd-info` boxes inside keep the flat dark with a `--console-line` border ( no mono font, 6px corners ). Tabs keep the muted / light colours, section dividers `--console-line`.

**Verified:** CSS compared with the Overview rules in `app.css`, same variables. Not viewed in a browser.

## Worker details dialog: grey frame kept ( outer border )

**What:** the Worker details dialog is designed as a grey frame ( `#worker-detail .cmd-dialog`, `--surface-modal` with a `--border-modal` border ) around a flat dark body ( `.cmd-body`, 3px inset ), see "Worker detail: same frame + dark flat body as the tab panels". The two earlier flat dark blocks turned the frame itself dark and the body transparent, so the grey outer border disappeared. The dialog, title row, `.cmd-body` and bar rules of the last block are removed, the frame and body are as before again. What stays from the flat dark work: the `.wd-info` panels ( dark, `--console-line` section dividers, mono font ), muted tab labels with a light active tab, transparent tab panels, flat toolbar / Configs panel / active-flightsheet box.

**Verified:** CSS only, read against the existing rules at the end of `app.css` ( the dialog rule that sets the grey frame is untouched ). Not viewed in a browser.

## Worker details dialog: flat dark on every tab ( GPU / CPU / AUX, Overclocking, GPU's, System, Configs )

**What:** the grey came from the dialog itself, `#worker-detail .cmd-dialog` used `--surface-modal` ( `#2c2f38` ) and the title row `--surface-modal-panel`, so the service tabs ( GPU / CPU / AUX ), Overclocking and Configs were grey, only the panels of the previous change were flat. A second CSS block at the end of `app.css` makes the dialog, title row, tab row ( muted tabs, light active tab, a running service tab stays green ), `.worker-detail-panel`s, `.cmd-body`, the toolbar, Configs panel and the active-flightsheet box use `--surface-flat` / `--console-line`, square corners. Buttons, inputs and selects are not changed.

**Verified:** the selectors exist in `index.html` ( `#worker-detail`, `.cmd-dialog`, `.worker-detail-tabs`, `.worker-detail-panel`, `.wd-configs-panel` ) and the variables in `:root`. Not viewed in a browser, so some inner boxes of the service and Overclocking tabs may still have their own grey, tell me which.

## Worker details tabs: dark console scheme

**What:** the Worker details panels ( `#worker-detail .wd-info`: Info, System, GPU's and the other tabs ) used the rounded modal style with a transparent wallpaper mix, unlike the flat dark console look of the worker row popout, the Overview and the GPU's / CPU's tabs. New CSS block at the end of `app.css` gives them the same scheme: `--surface-flat` background, `--console-line` border and dividers, square corners, the mono font, `--console-muted` section titles ( uppercase ) and labels, `--console-text` values, `--console-link` flightsheet name. Scoped to `#worker-detail`, the other panels are unchanged. Colours come from the existing variables, so themes still apply.

**Verified:** the variables exist in `:root` ( `--surface-flat`, `--console-line`, `--console-muted`, `--console-text`, `--console-link` ). Not viewed in a browser; a wallpaper theme will no longer show through these panels.

## Windows agent: Windows 11 shown as Windows 10

**What:** `platform.release()` returns `10` on Windows 11 too, so the worker details said "Windows 10". `collect_host_info` now uses `sys.getwindowsversion().build`: 22000 or higher is `Windows 11`.

**Verified:** compiles; the build rule is the standard one ( Windows 11 starts at build 22000 ). Not run on a Windows worker.

## nvidia-smi header: CUDA UMD Version

**What:** the newest `nvidia-smi` ( 621.14 ) prints `KMD Version: 621.14 CUDA UMD Version: 13.5` in its header, the agents looked for `CUDA Version:` and found nothing, so the Windows details had no CUDA line. The regex is now `CUDA (?:UMD )?Version:` in the Windows `rigcontrol_telemetry.py` and in the 3 Ubuntu copies ( the Ubuntu fallback when `libcuda.so.1` can not be read ), both header formats are read.

**Verified:** the regex on the header line from the 7950x3d-4080 ( gives 13.5 ) and on an old style header ( `CUDA Version: 13.2` ); the Python compiles. Not run on a worker.

## Windows agent: sends host_info ( CUDA version, os, arch )

**What:** the Windows agent sent no `host_info`, so the worker details had no CUDA line. `rigcontrol_telemetry.py` now sends `host_info` ( `collect_host_info` ): `os` ( `Windows 10` / `Windows 11`, Python reports `10` for both, build 22000 or higher is 11 ), `arch`, and with an NVIDIA card `cuda` and `gpu_vendor` read from the `CUDA Version:` field in the `nvidia-smi` header ( same call guard / timeout as the other nvidia-smi calls, read until found, at most 3 tries per agent start, then cached ). The dashboard shows them in the worker details ( CUDA, GPU vendor, OS, Arch ) next to the NVIDIA driver, no dashboard change needed. No `virt` and no OctaSpace node info on Windows.

**Verified:** the real module with `nvidia-smi` stubbed: a failed call gives os / arch only, a header with `CUDA Version: 13.2` gives `cuda` 13.2 and `gpu_vendor` nvidia, cached afterwards, a failing smi is tried 3 times in 6 collections. Not run on a Windows worker; the OS string is `Windows <platform.release()>` ( for example `Windows 11` ).

## Dashboard: a two part driver version ( Windows ) is no longer shown as CUDA

**What:** `getFormattedDriver` turned any `NNN.NN` value into `CUDA NNN.NN`. The Windows NVIDIA driver version has two parts ( `621.14` ), so the worker details showed "NVIDIA driver: CUDA 621.14". It now only adds the `CUDA` prefix when the first number is below 100 ( a CUDA version such as `12.8` or `13.2` ), a driver like `621.14` or `595.112.07` is shown as it is. The worker really has driver 621.14, the agent value was right, only the label was wrong.

**Verified:** `node --check`; the rule on `621.14` ( driver ), `472.12` ( driver ), `13.2` / `12.8.0` ( CUDA ), `595.112.07` ( driver, three parts, as before ). Not viewed in a browser.

## wildrig-ng: the miner name comes from the api ( "kind" ), Windows and Ubuntu

**What:** the WildRig api answers with `"kind":"wildrig-ng"` ( seen on a Windows worker, `ua` is `WildRig/1.0.11` ), so the agent no longer has to guess from the process name. In `_collect_wildrig_family` ( both Windows `rigcontrol_telemetry.py` and the 3 Ubuntu telemetry copies ) a `kind` containing `wildrig-ng` makes the result `miner: wildrig-ng`, and the collector loop stores it under `miner_wildrig_ng` even when the process was detected as `wildrig` ( a Windows `wildrig.exe` that is really the ng build ). The detected miners list follows ( `detect_running_miners` returns `wildrig_ng` after the api told, the first poll can still list `wildrig` ), so the Windows console line shows `wildrig-ng detected - hashrate ...`. A `kind` without `-ng` never downgrades an ng collector. Process / image names still choose the collector and the api port, the `WILDRIG_NG_` / `WILDRIG_` settings are unchanged.

**Verified:** the real Windows `rigcontrol_telemetry.py` imported with `urlopen` returning the api JSON from the worker: `collect_wildrig_stats` gives `ok`, miner `wildrig-ng`, version 1.0.11; `collect_miner_stats_based_on_processes` with a detected `wildrig` gives only `miner_wildrig_ng`, `detect_running_miners` then returns `wildrig_ng`. Ubuntu: embedded Python compiles in the 3 copies, the same logic, not run. Not run on a worker.

## Windows agent: wildrig-ng as its own miner

**What:** `rigcontrol_agent/windows/rigcontrol_telemetry.py`: `wildrig-ng.exe` / `wildrig-ng` map to `wildrig_ng` ( listed before `wildrig`, the first match wins ), new `collect_wildrig_ng_stats` ( stats key `miner_wildrig_ng`, name `wildrig-ng`, shown as WildRig-NG ) next to `collect_wildrig_stats` through `_collect_wildrig_family`. It reads `WILDRIG_NG_API_HOST` / `WILDRIG_NG_API_PORT` from `rigcontrol_agent.conf` ( environment ), falling back to `WILDRIG_API_HOST` / `WILDRIG_API_PORT`, default 127.0.0.1:4000. Before this the Windows agent had no `wildrig-ng` process name at all. Same as the Ubuntu change of the previous entry; the Windows agent has no flightsheet api values, container detection or name filter, so those are not part of it. Update with `update.bat` ( settings are kept ), the dashboard needs Ctrl+F5 ( earlier change ).

**Verified:** Python compiles; process map order ( `wildrig-ng.exe` gives `wildrig_ng`, `wildrig.exe` and `wildrig-multi.exe` give `wildrig` ); the collector with a stubbed `urlopen`: fallback to the `WILDRIG_` port, own `WILDRIG_NG_` host / port used when set, error result carries the miner name. Not run on a Windows worker.

## wildrig-ng is its own miner entry ( WildRig-NG )

**What:** `wildrig-ng` is no longer a variant of `wildrig`. The 3 Ubuntu telemetry copies: new collector `collect_wildrig_ng_stats` ( stats key `miner_wildrig_ng`, miner name `wildrig-ng` ) next to `collect_wildrig_stats`, both through `_collect_wildrig_family`. The process and docker maps send `wildrig-ng` to `wildrig_ng` ( listed before `wildrig`, the first match wins ). Api settings: `WILDRIG_NG_API_HOST` / `WILDRIG_NG_API_PORT`, falling back to `WILDRIG_API_HOST` / `WILDRIG_API_PORT`, so an existing `WILDRIG_` conf line still works for it; a wildrig-ng flightsheet already wrote the `WILDRIG_NG_` keys. The container checks ( conf first, "stop asking" memory, name filter ) match the key family exactly ( `WILDRIG` does not cover `WILDRIG_NG`, `_CPU` / `_GPU` / `_AUX` / `_MULTI` still belong to their miner ). `cpu.api` / `gpu.api` / `aux.api` know `wildrig-ng` too. Dashboard: `miner_wildrig_ng` is shown as **WildRig-NG** ( `MINER_NAMES`, also in the watchdog miner list ), the earlier special case on `miner_wildrig` is removed. Copy api cmd writes `WILDRIG_NG_` for the wildrig-ng template and `WILDRIG_` for the other wildrig templates. Watchdog rows with the miner "WildRig" no longer match wildrig-ng, use "WildRig-NG". Not changed: the Windows agent and the Pi limited agent ( `rasp-telemetry.sh` ), README section 8 and TEMPLATES.md mention the keys. A worker needs the agent update and a refresh, the dashboard Ctrl+F5.

**Verified:** `node --check`; embedded Python compiles in the 3 files; the map order ( `wildrig-ng` gives `wildrig_ng`, `wildrig` gives `wildrig`, process and docker ); the api key lookup with stubs: ng container with only `WILDRIG_` lines in the conf finds 4000, with `WILDRIG_NG_` lines conf first ( 4100 ), native ng flightsheet first ( 4200 ), a wildrig container does not make the ng keys conf-first, xmrig `_CPU` key still conf-first for an xmrig container. Not run on a worker or in a browser.

## Agent: container name filter logged on every collection

**What:** the filter line is no longer logged only when the containers change. At each miner detection ( every telemetry collection ) the agent logs `[Telemetry] container name filter ( <key>=<words> | none, every container counts ): mining container: <names>; ignored: <names>` while a known miner container is running, `no known miner container running` when a filter is set and none is, and nothing with no filter and no container. The list itself is still read from `docker ps` at most every 10 s ( cached ), the line is printed from the cached result. It is printed once per collection from `collect_miner_stats_based_on_processes` ( first version printed from `detect_running_miners`, which a collection calls twice, so the line came out twice ). In the 3 Ubuntu telemetry copies, README section 8 updated. Replaces the "logs only on change" behaviour of the previous entry.

**Verified:** embedded Python compiles in the 3 files; stubbed `docker ps`: no filter with containers, filter with a used and an ignored container, cached repeat, filter with no container, no filter with no container ( silent ). Not run on a worker; this logs a line per collection while a container miner runs.

## Agent: logs the container name filter

**What:** with `MINER_CONTAINER_CONTAINS` / `MINER_CONTAINER_STARTS_WITH` set the agent logs one `[Telemetry] container name filter ( <key>=<words> ): mining container: <names>; ignored: <names>` line ( or `mining container: none, no miner is looked for in docker` ) whenever the set of used / ignored miner containers or the filter changes, not at every poll. Only containers whose image / name matches a known miner are listed. Nothing is logged with no filter. The check runs when the filter is set at each miner detection ( the container list is cached 10 s ), so a filter with no matching container also logs. In the 3 Ubuntu telemetry copies, README section 8 describes it.

**Verified:** embedded Python compiles in the 3 files; stubbed `docker ps`: no filter silent, filter with a matching and a non matching container logs once ( same state twice = one line ), only non matching logs "none ... ignored", no container logs "none", removing the filter is silent. Not run on a worker.

## Agent conf template: default MINER_CONTAINER_STARTS_WITH=octa_idle_job, commented out

**What:** the conf templates ( `rigcontrol-agent-local.sh`, `copy-paste-update.sh` ) now have `#MINER_CONTAINER_STARTS_WITH=octa_idle_job` ( and an empty `#MINER_CONTAINER_CONTAINS=` ), both commented out, so the filter is off until the `#` is removed. Agent README section 8 shows the same line.

**Verified:** `bash -n` on the two templates. Not run on a worker.

## Agent README: new section 8, idle mining in a container

**What:** `rigcontrol_agent/README.md` has a new section "8. Idle mining in a container" ( in the contents list ): how the agent finds a container miner, the api port in the agent conf ( and the Copy api cmd button ), **idle mining container name filtering** with `MINER_CONTAINER_CONTAINS` / `MINER_CONTAINER_STARTS_WITH` ( an example, what each does, ignored containers, host miners not affected ), and the "stop asking until the container changes" behaviour. The two paragraphs about it in step 7 moved there, step 7 links to it.

**Verified:** docs only, headings / anchors checked in the Docs viewer renderer below.

## Agent conf: MINER_CONTAINER_CONTAINS / MINER_CONTAINER_STARTS_WITH

**What:** two optional keys in `rigcontrol-agent.conf` ( comma separated words, no case, read live, empty = every container as before ). When set, only a running container whose name contains / starts with one of the words counts as a mining container: `_miner_container_name_ok` is applied in `_docker_published_miners` ( container miner detection ), `_docker_known_miner_running` and `_container_miner_families` ( the api calls, conf-first port rule and the "stop asking" memory ). A container that does not match is ignored, with no matching container the agent does not look for a miner in docker, so no api calls are made for it. Native / flightsheet miners are not affected. In the 3 Ubuntu telemetry copies, described in the conf template flag descriptions ( `rigcontrol-agent-local.sh`, `copy-paste-update.sh`, as commented lines `#MINER_CONTAINER_CONTAINS=` and `#MINER_CONTAINER_STARTS_WITH=octa_idle_job`, so an update does not turn it on ( remove the `#` to use it ) ) and in README step 7. The key is the agent's, not miner-control's: miner-control.conf keeps its own watch / ignore lists for starting and stopping the miner. The Windows agent is not changed.

**Verified:** embedded Python compiles in the 3 files; with stubbed `docker ps` ( wildrig-ng in `octa_idle_job_286`, gminer in `rental_gminer` ): no flag finds both, `Octa_Idle` contains and `octa_idle_job, other` starts-with find only wildrig, a non matching word finds none. Not run on a worker.

## Agent: no repeated api calls for a container miner that does not answer

**What:** in the 3 Ubuntu telemetry copies the miner collector loop remembers a container miner whose api call keeps failing ( status not ok ). It is retried every poll for 120 s ( `_CONTAINER_API_GRACE_SECONDS`, the api needs time to start after the container starts ), then the agent stops calling it and returns the last error ( with "not asking again until the container changes, restarts or rigcontrol-agent.conf is edited" added ) and logs one `[Telemetry] <miner>: api in the container failed ...` line. It asks again when the container changes: a new container id, or the same container restarted ( its `State.StartedAt` from `docker inspect` changes, so its uptime starts again ), or when `rigcontrol-agent.conf` is edited ( new port ). A successful call clears it. Only for miners found in a container ( same check as the conf-first rule ), flightsheet miners and custom log miners are asked every poll as before. No timer or thread: `docker ps` runs on a telemetry collection ( refresh, watchdog, stats db ), cached 10 s, and `docker inspect` only when that finds a known miner container. README step 7 has a note.

**Verified:** embedded Python compiles in the 3 files; dispatcher run with stubbed `docker` and a failing collector: retried at t+0 / t+30, given up at t+130, not called at t+160 / t+200, called again after a restart ( same id, new start time ) and for a new container id, success clears it and a later failure starts the grace again. Not run on a worker with a real container.

## Agent: api settings from the conf first only for container miners

**What:** `_api_setting` in the 3 Ubuntu telemetry copies ( `rigcontrol_telemetry.sh`, `-exclude.sh`, the copy in `copy-paste-update.sh` ) used `rigcontrol-agent.conf` before the flightsheet for every miner. Now a miner that runs in a docker container ( `docker ps` image / name matches a known miner, family `WILDRIG`, `TREX`, ... ; cached 10 s ) uses the conf first and the flightsheet second, any other miner uses the flightsheet first and the conf only when the flightsheet has no value. So a container miner and a flightsheet miner can use different api ports on the same worker. The Windows agent is not changed. Limits: the check is per miner family ( key prefix ), a flightsheet miner and a container of the same family at the same time both use the conf first; a miner with no docker CLI is never "container". README step 7 / api table, TEMPLATES.md and the Copy api cmd tooltip are updated.

**Verified:** embedded Python of the 3 files compiles; the new functions run with stubs: wildrig container with conf 4000 and flightsheet 4001 gives 4000, gminer ( not a container ) with conf 10050 and flightsheet 10051 gives 10051, trex only in the conf gives 4067. Not run on a worker, `docker ps` was stubbed.

## Templates tab: "Copy api cmd" button ( api settings for container mining )

**What:** new button in the Templates toolbar. It copies a shell command to the clipboard that writes the `api_host` / `api_port` of every known miner template in the text box ( saved or not ) into `/etc/rigcontrol/rigcontrol-agent.conf` as the keys the agent reads ( `XMRIG_CPU_` / `XMRIG_GPU_` from `api_port_cpu` / `api_port_gpu`, `SRBMINER_`, `SRBMINER_CPU_`, `WILDRIG_` for wildrig-multi / wildrig-ng, `TREX_`, other miners `<NAME>_`; a key is written once ). For a worker where the miner runs in a container ( OctaSpace idle job ) and no flightsheet gives the agent a port. The command adds a missing final newline, updates an existing line of the same key in place ( `sed s|` ), adds a missing key at the end, leaves every other line alone, and shows the api lines at the end. The agent uses these conf lines first only for container miners ( see the next entry ). The container must expose the api to the host. The server and the agent are unchanged.

**Verified:** jsdom: button copies the command ( 14 miners ) and the status line says how many; the copied script run on a throwaway conf ( no final newline, an old `WILDRIG_API_PORT`, a comment, a custom `GMINER_API_HOST` ): old values updated in place, other lines kept, no duplicates when run twice, `node --check`. Not run on a worker, and the key for keryx-miner ( `KERYX_MINER_` ) was not checked against what the agent reads.

## Flightsheet builder: api flags in user_config for all known miners

**What:** the template api flag is now also written into `user_config` ( the args ) of built-in known miners, with or without Args only, next to the args you typed ( template-only miners already had it ). The command ( `miner_command` ) is now built from that `user_config`, the builder no longer appends the api flag to the command itself for these miners ( the command text is the same ). Miners with a JSON user_config ( below ) still get the flag appended to the command. Opening a saved flightsheet shows the args with the api flag in the Args box, saving again does not add it twice ( skipped when the args already have one of the flags ), so the flag stays as it was saved: after changing a template api port, delete the old flag from the args and save to get the new one. Miners whose user_config holds a JSON config ( bzminer / xmrig oc json, srbminer original config ) are left as they were.

**Verified:** jsdom: gminer, xmrig, rigel, bzminer, with and without Args only, empty args, args that already have the flag ( kept ): `user_config` has the flag, the command is the same as before, saving the saved args again gives the same user_config and command. Not run on a worker.

## Flightsheet builder: Args only also adds the template api flag

**What:** with Args only on, the command was just the typed args. It now also gets the miner template's `api_args` ( same rule as the normal build: not added when the args already have one of the api flags, port from the template / service ), so the raw content command has it. Template-only miners already had it in `user_config`. Open, Save and apply an older Args only flightsheet to get it.

**Verified:** jsdom: gminer `--foo` gives `--foo --api 10050`, `--foo --api 9999` is left alone, xmrig, rigel and keryx-miner get their flag. Not run on a worker.

## miner-control: api wait commented out

**What:** in `Miner-scripts/Miner-control/miner-control.sh` `check_api_health` always returned ok ( it was only a stub since the api flags and port discovery moved out ), so "Waiting for API to start", "API is up and running" and the 30 s wait loop in both start functions ( plain and screen ) did nothing but log. The function and both wait blocks are commented out ( kept as `#` lines, not deleted ), the start now goes straight to the `ARGS/OCS` line. `API_HOST` / `API_PORT` are still logged in the start header. `manual_start_gpu.sh` and `manual_start_gpu--no-screen.sh` have a real port check ( TCP connect ), they are unchanged.

**Verified:** `bash -n`. Not run on a worker. miner-control is updated separately from the miner scripts ( its installer ).

## New TEMPLATES.md, added to the Docs tab

**What:** `TEMPLATES.md` explains the Templates tab: what `templates.json` holds, the `known_miners` fields, the Add/Edit miner template popup ( Test, Apply, Reset, Delete, Close ), Miner version update, Reload from Server and Apply, the version as the fallback ( and to re-save flightsheets ), and `--update` vs `--update --all`. Picker entry "Miner templates" in Settings > Docs ( after Agent README ( Ubuntu worker ) ).

**Verified:** docs / html only; the page renders in the Docs viewer through the same renderer as the other pages ( jsdom check below ).

## Miner-scripts README: rental power limit note, image removed

**What:** the "set power limit for rentals" line in `Miner-scripts/README.md` now says to use `RESET_POWER_LIMIT` in `miner-control.conf` or in the flightsheet, and the screenshot below it is removed, the note has the heading **set power limit for rentals**. `images/set-power-limit.png` is no longer used by any page, the file itself is still in the repo.

**Verified:** docs only. The "flightsheet value wins" wording follows the field help text ( Empty = the miner-control.conf value ), not a run on a worker.

## IMPORTANT-UPDATES: load and re-save the flightsheets after the update

**What:** the Dec 14 entry now has a bullet saying to load and re-save every flightsheet after the update ( template api flags, host / port, install links and the fallback version are only written into a flightsheet when it is saved ), and again after Miner version update or any template change.

**Verified:** docs only.

## FEATURES: known miner templates

**What:** new highlight in `FEATURES.md` saying where the miner templates are ( Settings > Server > Templates ), what they hold, the Add/Edit miner template and Miner version update buttons, and that Apply saves on the server.

**Verified:** docs only.

## Templates tab: "Miner version update" button

**What:** new button in the Templates toolbar. It asks GitHub ( from the browser, `api.github.com`, no token, so the 60 requests per hour limit applies ) for the latest release of each known miner ( built-in miners, and templates whose `install_url` is a GitHub release link, same rules as `Miner-scripts/update_template_versions.py` ) and sets `version` in the templates.json text below. Nothing is saved until the Templates Apply. The tooltip explains that the template version is the fallback: a worker only uses it when the latest lookup ( `MINER_LATEST_VERSIONS` ) is off, or GitHub is not reachable for a miner that is not installed yet, and the flightsheet Miner version is empty; flightsheets get the new value when saved again. A popup lists the changes and any repo that failed ( rate limit ).

**Verified:** `node --check`; jsdom with a stubbed `fetch`: versions updated ( `v` dropped for xmrig / keryx, kept for bzminer ), srbminer family shared lookup, 404 on `latest` falls back to the release list, a 403 is reported and that miner is left unchanged, button re-enabled. Not run against the real GitHub API or in a browser.

## New script: update_template_versions.py ( template version tags from GitHub )

**What:** `Miner-scripts/update_template_versions.py` ( python3, no packages ) reads the server `templates.json`, asks GitHub for the latest release of each known miner and sets its `version`. Repo for the built-in miners comes from a list in the script ( same repos as `update_miner_versions.sh`; a leading `v` is dropped for xmrig, onezerominer, teamredminer like the installer does ), for other templates from a `https://github.com/<owner>/<repo>/releases/download/...` `install_url` ( `v` dropped when the link has `v%VERSION%`, so `keryx-miner` and `keryx-miner-supr` work ), templates with neither are skipped. Dry run by default, `--write` saves ( same 4 space JSON, only `version` lines change ), `-m name` limits it, `GITHUB_TOKEN` is used when set. Uses `releases/latest`, falling back to the newest non-draft release when a repo has no "latest". Exit 2 when nothing could be checked. COMMANDS.md and the Miner-scripts README describe it. `update_miner_versions.sh` is untouched.

**Verified:** `latest_tag` stubbed ( this sandbox cannot reach GitHub ): xmrig `v6.30.0` to `6.30.0`, bzminer keeps `v`, keryx `v0.7.0-PoM` to `0.7.0-PoM`, srbminer family shares one lookup, only the `version` lines differ in the written file, unknown `-m` name errors. Not run against the real GitHub API.

## Templates tab Apply: JSON test before saving

**What:** Apply on the Templates tab checks the text before saving: it must be valid JSON ( the error is shown in the status line and a popup, nothing is saved ), the top level must be an object, and every `known_miners` entry goes through the same check as the popup Test. A failing miner entry shows its message and asks "Save anyway?", so an older server file with a field the check does not know is not locked out.

**Verified:** `node --check`; jsdom below. Not viewed in a browser.

## Templates Add/Edit popup: Apply keeps the popup open

**What:** Apply no longer closes the popup. The Template select is refreshed ( the applied miner is selected ) and the popup status shows `Applied: <name> ( not saved on the server yet )`, so several templates can be tweaked in a row. The Templates tab still needs its Apply to save on the server. Close closes the popup.

**Verified:** jsdom: popup stays open, select 19 to 20 options with the new one selected, template added to the templates.json text, no errors. Not viewed in a browser.

## Miner versions: the template version is the fallback, no miner.conf on the workers

**What:** the dashboard writes the template `version` of a built-in miner into the flightsheet as `version_fallback` ( `knownMinerDef`, so `wildrig` follows `wildrig-multi` ). On the worker `01-miner_install.sh` no longer reads `/etc/rigcontrol/miner.conf`: the order is the flightsheet Miner version, then the latest release ( `MINER_LATEST_VERSIONS`, on by default ), then the flightsheet `version_fallback` ( lookup off, or GitHub not reachable for a miner that is not installed yet ). `00-get_rig_conf.sh` reads the new field, the embedded copies in `write-script-files.sh` are regenerated, the `MINER_CONF` lines are gone from miner-control, the `manual_*` scripts and the miner-control installer, `write-miner_conf.sh` is removed ( `remove-write-miner-conf.bat`, it deletes itself ). Opening an older flightsheet adds `version_fallback` ( with the api fields ), Save keeps it. The Miner version box tooltip, Miner-scripts README, agent README and FEATURES are updated. Still there: `update_miner_versions.sh` and quick action C, they print a `miner.conf` command that nothing reads, the README says to use the versions for the template `version` fields instead.

**Verified:** `bash -n` on the lib, `write-script-files.sh`, miner-control, installer and `manual_*`; the version order ( lookup off with fallback, flightsheet version wins, other miner no fallback, GitHub down with fallback ) run with the real `resolve_version`; `node --check`. jsdom: `version_fallback` is written from the template ( xmrig, wildrig, t-rex ), not for template-only miners, and a typed Miner version is kept next to it. Not run: a real install on a worker.

## Known miner templates: version tags for the built-in miners

**What:** `version` added to the built-in miner templates ( from the miner.conf versions: xmrig 6.27.0, bzminer v100.96, wildrig-multi 0.52.3, wildrig-ng 1.0.12, srbminer family 3.9.5 ( gpu and cpu ), rigel 1.23.2, lolminer 1.98a, onezerominer 1.8.7, gminer 3.44, teamredminer 0.10.21, t-rex / trex 0.26.8 ). For these miners the value is only a record in the template: the worker still takes the miner version from the flightsheet Miner version, then the latest release, then its own `/etc/rigcontrol/miner.conf`, nothing reads the template `version` for them yet ( it is used for template-only miners with `%VERSION%` in `install_url` ). `--update --all` adds the new `version` fields to an existing `templates.json`.

**Verified:** JSON valid. Not run.

## Known miner templates: version tag ( fallback ) for the install link

**What:** a template can hold `version` and use `%VERSION%` in `install_url`. When a template miner is picked, the Installation URL is filled with the flightsheet Miner version if that box is filled in, otherwise with the template `version` ( the fallback ), so a new release is one value to change, or a version can be tried per flightsheet. `keryx-miner` ( `0.6.4-PoM` ) and `keryx-miner-supr` ( `0.18.4` ) use it. Template Test checks `version` and that `%VERSION%` has a version to use. The resolved link is what is saved in the flightsheet ( custom miner ), it is not re-resolved later. An existing server keeps its own `install_url` / `version`: `--update --all` adds `version` but does not change the links you have, use Add/Edit > Reset ( once pushed ).

**Verified:** jsdom: link resolved from the template version, from a typed Miner version, Test message for `%VERSION%` without a version. Not run on a worker.

## keryx-miner-supr template: install link v0.18.4

**What:** the `keryx-miner-supr` template `install_url` is now the v0.18.4 modern build ( was v0.12.2 ). An existing server keeps its own value, change it in Settings > Server > Templates ( Add/Edit, Reset once this is pushed ) and Apply. Saved flightsheets keep their old link.

**Verified:** JSON valid; not installed on a worker.

## keryx-miner template: install link v0.6.4-PoM

**What:** the `keryx-miner` template `install_url` is now the v0.6.4-PoM release ( was v0.5.3-PoM ). An existing server keeps its own value: change `install_url` in Settings > Server > Templates ( Add/Edit, pick keryx-miner, Reset loads this one from the repo once it is pushed ), then Apply. Flightsheets already saved keep the link they were saved with.

**Verified:** JSON valid; not installed on a worker.

## Fix: switching between template miners ( keryx-miner / keryx-miner-supr ) kept the first one

**What:** with a template miner already loaded as custom, picking another template miner built the item from the custom fields still in the form, so it came back as the first miner ( name, URL and args ). Switching now clears the custom name, URL and args ( the old full command is not meant as extra args ) and the old api / log fields before loading the new template, so the new miner's own name, install link and command are filled in. Extra args you typed are lost on the switch, add them again.

**Verified:** jsdom: keryx-miner-supr, then keryx-miner, then keryx-miner-supr again, each loads its own name, URL and args. Not viewed in a browser.

## Fix: keryx-miner-supr was loading as keryx-miner

**What:** two causes. Picking a template miner by typing switched to the custom miner as soon as the typed text matched a shorter template name ( `keryx-miner` on the way to `keryx-miner-supr` ), so the switch now only happens when a suggestion is picked or the miner field is left ( change ), not on every key. And guessing the miner name from text took the first template whose name was contained in the text ( `keryx-miner` inside `keryx-miner-supr` ), it now takes the longest match.

**Verified:** jsdom: typing keryx-miner-supr character by character stays as typed, then loads as custom keryx-miner-supr with its `-s ... -a ...` args. Not viewed in a browser.

## Templates tab button text

**What:** the Add/Edit button now reads Add/Edit miner template.

**Verified:** label only; not viewed in a browser.

## Templates popup: Reset and Delete buttons

**What:** Reset sets the picked template back to the default shipped in the repo: it fetches `templates.json` from GitHub ( `main` ) and loads that entry into the box ( press Apply to use it ); a template that is not in the repo ( one you added ) reloads as it is, with New picked it loads the example. Delete removes the picked template from `known_miners` in the templates.json text after a confirm ( Apply in the tab saves it on the server ); with New picked it only says to pick a template.

**Verified:** jsdom ( GitHub fetch mocked, a real fetch was not run ): Reset loads the repo entry, a custom template reloads as it is, Delete removes gminer from the text and the list, Delete with New picked does nothing. Not viewed in a browser.

## Templates tab: Add/Edit button with a template picker

**What:** the Add known miner template button is now Add/Edit. The popup has a Template dropdown: New template ( example ) or any current known miner, picking one loads its entry into the box to edit; Test and Apply work as before ( Apply asks before replacing an existing template ). The list comes from the templates.json text in the tab, so unsaved edits show too.

**Verified:** jsdom: button label, dropdown with all templates ( 18 + New ), loading gminer, Test, Apply replacing the entry in the text. Not viewed in a browser.

## keryx-miner template: url_mode full

**What:** the `keryx-miner` template used `url_mode` `bare`, which strips `stratum+tcp://` / `stratum+ssl://` from the pool address. keryx-miner can mine to your own node ( `ip:port` ) or to a mining site, and a site address may need its scheme, so it is now `full` ( the address is used as typed, an `ip:port` stays as it is ). An existing server keeps its own `templates.json` value: change `url_mode` of `keryx-miner` to `full` in Settings > Server > Templates ( `--update --all` does not replace values you already have ).

**Verified:** JSON valid; not rebuilt on a worker.

## Picking a template miner with an install URL loads it as a custom miner

**What:** choosing a miner from the known miner templates that is not a built-in one and has an `install_url` ( keryx-miner, keryx-miner-supr, or one you added ) now switches the flightsheet to a custom miner right away: the miner name ( `bin` ), the Installation URL and the whole command ( pool args, your ARGS, api flags ) are filled into the custom fields, so the URL or args can be edited and the flightsheet saved with Save New. The api host / port and log fields of the template are kept in the flightsheet ( also for custom miners now, they were dropped before ). A saved flightsheet of such a miner already opened as custom.

**Verified:** jsdom: typing keryx-miner as the miner fills the custom name, URL and args, shows the custom fields, and the built item keeps api 127.0.0.1:3338. Not run in a browser.

## Known miner template: keryx-miner-supr

**What:** new `keryx-miner-supr` template from the rig-conf example: pool part `-s %POOL% -a %WALLET%` ( pool address as typed ), api `127.0.0.1:3338` with `--api-bind %API_HOST%:%API_PORT%`, `bin` `keryx-miner-supr`, install link of the v0.12.2 modern build ( edit it for another version or the non-modern build ). Extra flags like `--high`, `--resident-tree`, `--model-dir` go in ARGS. `--update --all` adds it to an existing `templates.json`.

**Verified:** jsdom: a keryx-miner-supr flightsheet item builds with the install link, api 3338 and the full args. Not run on a worker. Note the supr build uses `--model-dir` ( singular ), keryx-miner `--models-dir`.

## Known miner templates: plain wildrig removed, keryx-miner added, algo flag may be empty

**What:** the `wildrig` template was only a copy of `wildrig-multi` ( the old name ), so it is gone from `templates.json` and the built-in defaults; the name `wildrig` ( old flightsheets ) still works, the dashboard maps it to `wildrig-multi`. New `keryx-miner` template from the old agent conf example: pool part `--mining-address %WALLET% --keryxd-address %POOL%` ( node address without scheme ), api `127.0.0.1:3338` with `--api-bind %API_HOST%:%API_PORT%`, `bin` `keryx-miner`, install link of the v0.5.3-PoM release ( edit it for another version ). To allow it, `algo_flag` may now be empty ( the miner has no algo flag, the algo is left out of the command ). A server that already has `wildrig` in its `templates.json` keeps it, harmless; `--update --all` adds `keryx-miner`. keryx-miner-supr and the keryxd node log ( aux, `KERYXD_LOG_*` ) are not templates yet.

**Verified:** jsdom: `wildrig` builds through `wildrig-multi`, a keryx-miner flightsheet item ( custom-style, install link, api 3338, full args ) and the template Test on the new entry. Not run on a worker.

## Opening a flightsheet adds the miner api flags / host / port to its raw content

**What:** the flightsheet raw content shows the saved text as it is, so a flightsheet saved before the api change had no `api_host` / `api_port` and no api flag in the raw view. Now, when a flightsheet of a known miner whose template has an api is opened and its raw content has no `api_port`, the raw content is rebuilt from the fields ( the same as after changing a field ), and the status line says it is not saved yet. Press Save to keep it. Sending / applying already rebuilt the raw content, this only makes it visible and lets Save store it.

**Verified:** jsdom: an old wildrig-ng flightsheet block gets `api_host`, `api_port` and `--api-port 4000` in the command when opened, and is not refreshed a second time. Not run in a browser.

## Known miner templates are the master list: any miner can be added ( install, api or log scraping )

**What:** a known miner template can now also hold `bin` ( binary name, default the miner name ), `install_url` ( download link, tar / zip / plain binary ), and for miners with no api `log_path` ( `%SLOT%` = gpu / cpu / aux, for example `/run/rigcontrol/%SLOT%_miner.log` ) and `log_style` ( `generic` or `blocks`, the two styles the agent already had for custom miners ). A miner name in `known_miners` that is not one of the built-in installable miners ( xmrig, wildrig, bzminer, srbminer, rigel, lolminer, onezerominer, gminer, teamredminer, t-rex ) is used like a custom miner: the flightsheet builder saves it as `miner: custom`, `miner_alt` = bin, `install_url`, and the whole command ( algo flag, pools, wallet, your ARGS, api flags ) as the args, plus `api_host` / `api_port` / `log_path` / `log_style`, so the existing custom-miner install and start code runs it, no change to the install scripts. The agent ( 3 Ubuntu copies ) takes `log_path` / `log_style` of the flightsheet when `<NAME>_LOG_PATH / _LOG_STYLE` is not set in `rigcontrol-agent.conf`. Every name in `known_miners` is in the flightsheet miner list, and the Add known miner template popup ( example and Test ) knows the new fields. Limits: a flightsheet saved this way opens again as a custom miner with the full command in ARGS ( not as the template miner ); the built-in miners keep their own install code; nothing was run on a worker.

**Verified:** `node --check`; jsdom: a template-only miner builds the custom-style item ( install link, args with the api flag, api and log fields ) and a built-in miner is unchanged; the embedded Python of the three telemetry files compiles. Not run: a worker install / start of a template miner, log scraping from the flightsheet fields, the popup in a browser.

## Miner api host / port / flags come from the templates.json known miner templates, api.conf is gone

**What:** each known miner template ( `known_miners` in `templates.json` ) now also holds the miner api: `api_host`, `api_port` ( optional `api_port_cpu` / `api_port_gpu` / `api_port_aux` per service, used for xmrig 18080 cpu / 18081 gpu ), and `api_args`, the api command line with `%API_HOST%` / `%API_PORT%` ( the same flags `add_api_flags` added before ). The flightsheet builder adds `api_args` to the generated miner command ( not when the ARGS already set one of its flags ) and writes `api_host` / `api_port` into the flightsheet item ( `rig-<gpu|cpu|aux>.json` ). The agent telemetry ( the 3 Ubuntu copies ) takes the miner api host / port from those files: `rigcontrol-agent.conf` `<MINER>_API_HOST / _PORT` still overrides, `/etc/rigcontrol/api.conf` is no longer read, and API discovery no longer saves what it finds. `miner-control.sh` and the `manual_*` scripts no longer read `api.conf` or run `add_api_flags` ( the host / port shown in their logs come from the flightsheet ), the `API_CONF` / `AGENT_CONF` path lines are gone from the miner-control conf. `Miner-scripts/write-api.conf` and its Commands page section are removed ( `remove-write-api-conf.bat`, it deletes itself when done ), agent / server READMEs updated. The Windows agent is not touched. New in the Settings Templates tab: the Add known miner template button ( editable JSON with an example, Test checks the format, Apply adds it to `known_miners` in the text, Apply below saves it ), and new miner names show up in the flightsheet miner list. Custom miners are not covered: add their api flags to the args and set `<NAME>_API_HOST / _PORT` in `rigcontrol-agent.conf`.

**Needs:** `--update --all` on the server ( a plain `--update` keeps your `templates.json`, so the api fields are not added ), then flightsheets applied again ( an older flightsheet has no api flags / values ), the agent updated on each worker, miner scripts / miner-control updated.

**Verified:** `node --check`; jsdom: generated commands with and without api flags, the xmrig cpu / gpu ports, the template Test checks; the agent api lookup from `rig-*.json` ( xmrig cpu + gpu + t-rex ) and compile of the embedded Python of the three telemetry files; `bash -n` on miner-control, install.sh, the conf and the `manual_*` scripts; the `--update --all` merge of an old `templates.json` adds the new fields and keeps edited values. Not run: on real workers, a real miner start with the new flags, the template popup in a browser, the `.bat`.

## Settings: Stats tab renamed Agent

**What:** the label of the Settings Stats tab is now Agent ( it holds the worker agent settings, saved to each worker ). Only the label changed; the Stats view tab is not touched.

**Verified:** label only; not viewed in a browser.

## Settings: General tab renamed Browser

**What:** the label of the Settings General tab is now Browser ( it holds the browser settings ). Only the label changed.

**Verified:** label only; not viewed in a browser.

## Settings: Templates and Backups are sub tabs of Server

**What:** the Settings main tabs are now Docs, General, Stats, Server. Under Server a sub tab row shows Settings ( the previous Server content ), Templates and Backups; the row is only shown while one of the three is open and Server stays highlighted in the main row. Nothing inside the three panels changed, and code that jumps to Backups ( for example after a restore ) still lands on the same panel.

**Verified:** jsdom: main / sub highlight, visible panel and the sub row show / hide when switching between General, Server, Templates, Backups and Stats. Not viewed in a browser ( sub-tab styling follows the existing tab styles ).

## Stats database default interval is 30 s ( was 10 s ), 7 days kept

**What:** the default time between local stats samples is now 30 s instead of 10 s: the Stats Database Interval box in the dashboard settings, the agent code defaults ( Ubuntu, Windows ), the conf templates ( `rigcontrol-agent.conf` default text in the dashboard, `rigcontrol-agent-local.sh`, `copy-paste-update.sh`, Windows `rigcontrol_agent.conf` ) and their comments. Max days was already 7 everywhere. An existing worker keeps the value in its own conf ( an update never changes values you have ), so existing workers stay on 10 s until set again, for example with the dashboard Apply or by editing `STATS_DB_INTERVAL_SECONDS`. The 5 s minimum is unchanged.

**Verified:** `node --check`, Python compile of the Windows and Ubuntu agents; a grep shows no 10 s default left. Not run on a real worker.

## Settings Docs tab is a live viewer of the GitHub docs

**What:** the Docs tab no longer holds a link list and copy-paste command boxes. It has a page picker ( Commands, Add a new worker, Add a Windows worker, agent / server / miner-scripts READMEs, Important update notes, Features, Main README ), Back, Reload and Open on GitHub. The page is fetched from `raw.githubusercontent.com` ( branch `main` ) when the tab is opened, so it is always what is on GitHub, nothing to update in the dashboard when the docs change. A small built-in markdown renderer shows headings, lists, tables, code blocks ( each with a copy button ), images and links. Links to other pages of this repo ( relative, or absolute github.com links to it ) and `#anchor` links load inside the tab; external sites and non-markdown files ( scripts ) open in a new tab. The command boxes moved to the new `COMMANDS.md` ( same text, generated from the old boxes, first page in the picker ). Only `.md` files of this repo can be fetched ( no `..` paths ) and images only load from the repo; links to other sites open in a new tab. Needs internet access in the browser; if the fetch fails the tab says so with a link to GitHub. Not a GitHub Pages site.

**Verified:** `node --check`; jsdom: markdown render of all the listed pages ( code fence counts match, no leftover markup ), in-tab links, external links in a new tab, Back, picker and Open on GitHub link follow the page. Not run: a real fetch from GitHub, layout / look in a browser.

## Save New buttons use the Save button colours

**What:** the new Save New buttons ( flightsheets, overclocks, wallets ) share the Save button colours and hover.

**Verified:** CSS only; not viewed in a browser.

## Flightsheets, overclocks and wallets are stored by ID, name is a separate field

**What:** the database key is now a unique ID and the typed name is saved as its own `NAME` entry, so duplicate names no longer collide. Flightsheets keep their inner `flightsheetID` and overclocks their `# overclockingID` line (the agent still uses them to check what is applied) and those are reused as the key; wallets get a generated id (`name-NNNNNN`). Save overwrites the selected item (rename just changes NAME); the new Save New buttons ( flightsheets, overclocks, wallets ) create another item even with the same name. The wallet Algo field can hold a comma separated list ( `pearl,pearlhash` ): the algo filter, flightsheet wallet/pool/algo suggestions, watchdog algo suggestions and the "same wallet" match all treat each listed algo separately. Wallet names are saved exactly as typed - the algo is no longer appended - and the same name can exist any number of times. Saving a wallet from a flightsheet reuses a wallet with the same name and algo (pool merge as before), otherwise creates a new one. Both servers migrate existing data once at start: each DB file is backed up as `<db>.pre-ids-<time>.bak`, key becomes the inner id (or a generated one when missing or duplicate) and NAME is the old name; it is a no-op on later starts. Existing wallet names that already contain "(COIN)" keep it until renamed. `put_*` keeps the existing NAME when a client sends none. The AWS/Dynamo path is not migrated.


An entry for this is in `IMPORTANT-UPDATES.md` ( server update + browser refresh together, backup files, how to go back ).

**Verified:** `node --check`, `py_compile` on both servers; migration run on throwaway sqlite DBs ( migrated, backed up, idempotent ); jsdom check of wallet load, Save and Save New requests. Not run: flightsheet/overclock save flows in a browser, a real server start on real data, AWS path, Windows server.

## Themes Collapse / Expand button: highlight colours in both states

**What:** corrected the previous change: the button now uses the highlighted ( active tab ) colours in both states, Collapse and Expand, instead of only while it said Expand.

**Verified:** CSS only; not viewed in a browser.

## Themes Collapse / Expand button keeps the same colours

**What:** the button used the highlighted "active" tab colours while it said Expand ( collapsed ) and the normal button colours while it said Collapse. The highlight rule is removed so it looks the same in both states.

**Verified:** CSS only; not viewed in a browser.

## Tooltips: action output and the Themes Collapse / Expand button

**What:** the Action output box now has the tooltip "Click to expand" while collapsed and "Click outside to collapse" while expanded. The Themes popup Collapse / Expand button changed its text but kept the "Collapse this panel ..." tooltip; the tooltip now follows the text ( "Expand this panel back to full size" when the button says Expand ), also when the popup opens collapsed, closes, or "Expand all" resets it.

**Verified:** `node --check`; jsdom: action output tooltip on load / focus / blur, and the Themes button text + tooltip after open, collapse, expand and close. Not viewed in a browser.

## GPU's list: docker container in the Efficiency and Miner columns like Overview

**What:** a worker that runs docker containers and has no active miner stats shows the first container name and its uptime ( "octa_compute ( 6h 58m ) +1" ) in the GPU's tab Efficiency column and the container image ( "ubuntu:24.04 +1" ) in the Miner column, with a tooltip listing all of them, the same as Overview. Workers with miner stats, workers excluded from totals, and the worker detail GPU's tab are unchanged.

**Verified:** `node --check`; jsdom: container and image shown with docker and no miner, nothing extra without docker, detail view unchanged. Not viewed in a browser. The "no miner stats" test here is "no active miner reporting"; Overview uses its own per-miner summary, so a few edge cases ( a miner that is running but has no hashrate yet ) could differ.

## GPU's list: board brand after the GPU name

**What:** in the GPU's tab list the GPU name is followed by the board brand ( ASUS, MSI, PNY, ... , from the agent's `board_partner` ) when the name does not already contain it, for example "NVIDIA GeForce RTX 5070 Ti ASUS". The clickable supported clocks name includes it too. The worker detail GPU's tab is unchanged.

**Verified:** `node --check`; jsdom: the brand is added after the name, not added when the name already has it or when there is no brand, and the detail view is unchanged. Not viewed in a browser.

## [Style] Grey: toolbar and panel button colours

**What:** `[Style] Grey` now sets the toolbar and panel button theme colours ( `color-bar-btn-bg` / `-border`, `color-panel-btn-bg` / `-border` ) to its button colours ( `#3a3a3a` / `#4a4a4a` ), same as `[Style] Dark`.

**Verified:** JSON parses; not viewed in a browser.

## Module backgrounds are not affected by the worker list transparency

**What:** the dark module backgrounds I added ( tab panel boxes, popups, Send Cmd, the dark inset, footers, the Status Log search row, the Themes popup, ... ) followed the worker-list opacity setting, so a theme with a low worker list opacity ( `[Style] Dark` uses 0.2 ) made all modules mostly transparent. Modules are now always fully opaque; the worker list opacity only affects the Overview / GPU's / CPU's lists, rows and headers again.

**Verified:** CSS only; not viewed in a browser.

## [Style] Dark: toolbar and panel button colours

**What:** `[Style] Dark` now sets the new toolbar and panel button theme colours ( `color-bar-btn-bg` / `-border`, `color-panel-btn-bg` / `-border` ) to its button colours ( `#0f0f0f` / `#2a2a2a` ), so the toolbar buttons follow the theme like the other buttons.

**Verified:** JSON parses; not viewed in a browser. `[Style] Grey` and the older themes do not set these keys yet, so their toolbar buttons keep the default dark grey.

## Light theme: darker worker list status text

**What:** the worker list values coloured by status ( good / warm / hot, uptime, CPU | GPU | AUX services, shares ) use `--text-success`, `--text-warning`, `--text-orange`, `--text-danger` and `--text-dim`, which have light colours made for the dark theme ( `#90ee90`, `#ffcc00`, ... ) and were not theme keys. They are now theme keys ( `color-text-success`, `color-text-warning`, `color-text-orange`, `color-text-danger`, `color-text-dim`, no pickers yet ) and `[Style] Light` sets darker green / amber / orange / red / grey ( plus a darker uptime green ). Defaults and other themes are unchanged.

**Verified:** `node --check`; JSON parses; not viewed in a browser, so the contrast is a judgement; tell me which values still look too light.

## Light theme: toolbar buttons and info panel values

**What:** the toolbar buttons ( Logs / Config, Send Cmd, the filter buttons, ... ) and the buttons inside the tab panels and worker detail kept fixed dark button colours in the CSS ( `#2e2e2e` / `#1c1c1c` ), so a theme's button colours never applied there and the light theme's dark button text was unreadable on them. They now use the theme variables `--bar-btn-bg` / `--bar-btn-border` ( toolbar, same defaults ) and `--panel-btn-bg` / `--panel-btn-border` ( panels, same defaults ). The info panel value colour ( `--stat-panel-value-text`, fixed light grey ) is a theme key too. New theme keys `color-bar-btn-bg`, `color-bar-btn-border`, `color-panel-btn-bg`, `color-panel-btn-border`, `color-stat-panel-value-text` ( no pickers yet ); `[Style] Light` sets them to greys. Dark default look and existing themes are unchanged.

**Verified:** `node --check`; jsdom: the light theme sets the new variables. Not viewed in a browser. More fixed dark colours may remain; send a screenshot of what still looks wrong.

## Server update --themes on its own only copies the theme files

**What:** `install.sh --update --themes` ( the "--themes" box in Update Server, or the `server_update_themes` template ) alone now copies only the theme files into `rigcontrol-ws/themes` and stops: no rebuild, no stop / restart of rigcontrol-ws, no web or server program update. Your own themes stay ( same-name files are replaced ). The server reads the themes folder each time the theme list is requested ( `GET /api/color-schemes` ), and the folder is a mounted volume, so new themes show up without a restart. With `--all`, `--caddy` or `--mos` the themes are still copied as part of that update, as before. Help text, README, server reference and the popup tooltip updated.

**Verified:** `bash -n install.sh`; the merge-copy behaviour ( new file added, own file kept ) was checked with a throwaway folder. The full script was not run ( needs a real install and the download ). To also update the web files, run a plain `--update`.

## New theme "[Style] Light" ( shades of grey ), console colours themeable

**What:** added `themes/[Style] Light.json`: light greys for the page, header, tabs, panels, modals, buttons, inputs, worker rows ( A / B ) and the Flat Panel Background, dark grey text, and darker green / amber / red status colours so they stay readable. To make Overview, GPU's and CPU's usable on a light theme the fixed dark-console colours in their CSS ( text `#c9d1d9`, header text `#7d8590`, worker name `#58a6ff`, lines `#2a2f36` / `#30363d`, bar `#1c2128`, menu `#161b22` ) are now the CSS variables `--console-text`, `--console-muted`, `--console-link`, `--console-line`, `--console-line-strong`, `--console-bar`, `--console-menu` with the same defaults ( the dark look is unchanged ). They are theme keys ( `color-console-*` ) that can be set in a theme file; there are no colour pickers for them yet.

**Verified:** `node --check`; jsdom: applying the Light theme sets the row, flat and console variables without errors. Not viewed in a browser, so contrast is unchecked. Known not changed: the coloured action buttons ( Send, Apply, ... ) keep their own colours, the GPU's / CPU's tab buttons keep their fixed dark `--button-bg`, and a few other hard-coded dark spots may remain; tell me what looks wrong.

## New theme "[Style] default" ( same as Reset )

**What:** added `themes/[Style] default.json`. It has no colours, wallpaper or images, only the default values of the style settings ( info panel shape / size / layout / title, toolbar button shape / size, tab layout, sub-tab style, Tab Info Label, alignments, action output indicator, all info panels shown ). Loading a theme first resets every theme customisation and all colour overrides ( same as Reset ) and then applies the file, so loading this theme gives the default look.

**Verified:** the JSON parses and the key names match what the theme loader reads. Not loaded in a browser. Differences from the Reset button: loading a theme keeps the Toolbar icon lock if it is on, and Reset also forgets the active theme name ( loading this theme sets it to "[Style] default" ). The server reads the file from its themes folder, so it shows in the list after the next server update / restart.

## List header bars follow worker row colour A

**What:** the Overview header bar and the select-all header bar in GPU's / CPU's now use the Worker Rows A colour ( `--surface-row` ), the colour that alternates with the first row ( B ), instead of a fixed `#1c2128`. They follow the worker-list transparency like the rows.

**Verified:** CSS only; not viewed in a browser.

## Worker row A defaults to the Flat Panel Background

**What:** the darker of the two default row colours ( A, `--surface-row`, was `#15171c` ) now defaults to the Flat Panel Background ( `#16191d` ), so it follows that colour until a theme or the Worker Rows A picker sets its own. B ( `--surface-row-alt` ) keeps its default `#1e2027`. Other places that use `--surface-row` ( some borders ) shift by the same tiny amount.

**Verified:** CSS only; not viewed in a browser.

## Worker rows A / B colours apply in Overview, GPU's and CPU's

**What:** the Overview, GPU's and CPU's rows had hard-coded dark backgrounds ( `#16191d` / `#1c2128` ) that overrode the theme's Worker Rows A / B colours. They now use them: first / odd row = B ( `--surface-row-alt` ), second / even row = A ( `--surface-row` ), still following the worker-list transparency. The defaults of A / B are already dark greys, so the default look changes only slightly; the Flat Panel Background still colours the list container and the headers.

**Verified:** CSS only; not viewed in a browser. Selected / hover rows are unchanged.

## Overview header: no pointer cursor

**What:** the header grid has the same `rig-main` class as the worker rows, which gave it the pointer ( hand ) cursor over the whole header, a leftover from the old click-to-hide columns. It now uses the normal cursor; the select-all checkbox keeps its pointer.

**Verified:** CSS only; not viewed in a browser. The click-to-hide JS is already gone ( the header only has the select-all handler ).

## Overview: header is a separate bar like GPU's / CPU's

**What:** the Overview column header is now a separate bar above the list ( `#1c2128` background, thin divider below, flush with the list edges ) like the select-all header in GPU's and CPU's, instead of sitting inside the list on the same background.

**Verified:** CSS only; not viewed in a browser ( column alignment between the header and the rows is unverified ). I found no click handler on the whole Overview header ( only the select-all checkbox, which has its own handler ) so I could not reproduce "the entire header is clickable"; nothing about clicks was changed.

## GPU's / CPU's: no lighter band around the list

**What:** the GPU's and CPU's list container ( `.wd-info` ) kept its older lighter row-header background, which showed as a band between the dark rows and the outer border. It now uses the same dark Flat Panel Background, border and padding as Overview's list container.

**Verified:** CSS only; not viewed in a browser. If a gap is still visible it is the 10px / 12px padding that Overview also has; tell me if you want it reduced on all three.

## Themes: Tab Info Label below Toolbar Button Style

**What:** the Tab Info Label group sits under the Toolbar Button Style group ( one stacked column ) instead of beside it.

**Verified:** jsdom: the two groups are in one stack, Toolbar Button Style first, and the Tab Info Label controls are still found; not viewed in a browser ( column width / wrapping unverified ).

## Themes popup: dark flat ( header and toolbar )

**What:** the Themes popup and its JSON popup kept the grey frame behind the title row and the footer toolbar ( theme list, Save, Reset, ... ). The whole dialog now uses the Flat Panel Background with transparent header, body and footer, like Send Cmd and the update popups.

**Verified:** CSS only; not viewed in a browser. Group boxes and inputs inside the Themes popup keep their own backgrounds.

## Themes: Flat Panel Background colour

**What:** the dark `#16191d` used inside the tab panels, popups, Overview, GPU's and CPU's is now a theme colour, "Flat Panel Background" ( `color-surface-flat`, CSS `--surface-flat` ), in the Themes colours list right after Module Backgrounds. It is saved with themes and overrides like the other colours; default `#16191d`. All 28 places that had the colour hard coded use it.

**Verified:** `node --check`; jsdom: the picker exists and setting it sets `--surface-flat`. Not viewed in a browser. Existing theme files in `themes/` do not define it, so they keep the default.

## Raw content popup: dark flat

**What:** the raw content popup ( flightsheet / config raw JSON ) kept a grey frame around a dark inset; the whole dialog is now the dark flat area like Send Cmd and the update popups, with transparent header, body, footer and slot.

**Verified:** CSS only; not viewed in a browser. The other small popups ( unlock, quick actions, flightsheet pools / wallet save / custom URL / miner config, theme colours ) still use the grey frame + dark inset.

## Supported clocks: stale empty cache no longer hides the GPU name link

**What:** the first agent version saved an empty `{"memory": []}` entry for 5070 Ti cards ( the card answered "requires reset" ) into `/var/lib/rigcontrol/gpu_supported_clocks.json`; the newer agent loaded it as valid data, never read the card again, and the dashboard had nothing to show, so the name was not clickable. Entries are now only accepted when they hold real clock data, invalid saved entries are dropped on load, and any GPU without valid data is read again ( at most every 10 minutes ). A 50-series card therefore picks up its max clocks on the next agent start.

**Verified:** the three embedded Python bodies compile; with a fake `nvidia-smi` and a saved empty cache for a 5070 Ti, the agent replaced it with the max clocks and attached them. Not run on a real worker. A worker that is still in "GPU requires reset" cannot report clocks until it is rebooted.

## Supported clocks: on by default, 50-series report max clocks only

**What:** `GPU_SUPPORTED_CLOCKS` is on by default again ( set `GPU_SUPPORTED_CLOCKS=0` to turn it off ). Other NVIDIA cards and AMD report the full supported clocks as before. 50-series ( Blackwell ) cards never get the supported clocks query; they report only `max_graphics_mhz` / `max_memory_mhz` from one `nvidia-smi --query-gpu=index,clocks.max.sm,clocks.max.mem` call ( once, cached like the rest ). The GPU name popup shows "Max clocks only ..." for those.

**Verified:** the three embedded Python bodies compile, `node --check` passes; with a fake `nvidia-smi` a 4070 Ti got the full list via `-i 0 -q -d SUPPORTED_CLOCKS` and a 5070 Ti got only the max clocks, with default-on confirmed. NOT verified on a real 50-series card: the `clocks.max.*` query is a normal per-GPU query field but has not been run on the 5070 Ti workers that faulted - update ONE worker first and check `nvidia-smi` stays healthy before updating the rest.

## Supported clocks: never asked of 50-series ( Blackwell ) GPUs

**What:** querying `nvidia-smi -q -d SUPPORTED_CLOCKS` put RTX 5070 Ti cards into `GPU requires reset` ( driver 615.71.09, only a reboot clears it ). The agent now detects Blackwell GPUs ( RTX 50xx, RTX PRO, "Blackwell", B100/B200/B300, GB1xx/GB2xx in the name or architecture ) and never queries or reports them. The query is also made per GPU ( `nvidia-smi -i N -q -d SUPPORTED_CLOCKS` ) so one card cannot affect the others, and a GPU that answers N/A or "requires reset" is left out instead of being saved as empty. Still opt-in ( `GPU_SUPPORTED_CLOCKS=1`, default off ).

**Verified:** the three embedded Python bodies compile; with a fake `nvidia-smi` only the non-50-series indexes were queried, the "requires reset" answer was skipped, and the name check classified 5090 / RTX PRO 6000 Blackwell / B200 as Blackwell and 4090 / A6000 / 3080 Ti as not. Not run on a real GPU.

## Supported clocks: off by default, never run while osn is primary

**What:** after a report that the supported clocks read broke GPU telemetry on 50-series workers, it is now opt-in: `GPU_SUPPORTED_CLOCKS=1` in `rigcontrol-agent.conf` ( default 0 ). When on, the `nvidia-smi -q -d SUPPORTED_CLOCKS` call is never made while `OSN_PRIMARY=1` or while GPU stats are blocked ( only an already saved cache file is used then ), and its timeout is at least 10s ( `GPU_TOOL_TIMEOUT_SECONDS` otherwise ). Documented in the agent README and the flag list in the telemetry script.

**Verified:** the three embedded Python bodies compile. NOT verified: the actual cause of the 50-series failure ( no real GPU / agent log available ); this is a mitigation. Please send the agent log from an affected worker with the flag on if it still breaks.

## GPU name opens a supported clocks popup

**What:** in the worker detail GPU's tab and the GPU's tab, a GPU name that has `supported_clocks` in its telemetry is now a link; clicking it ( without opening the worker ) opens a popup with a read-only text area listing the supported clocks ( NVIDIA: each memory clock with its graphics clocks; AMD: sclk / mclk states ), with Copy and Close buttons. GPUs without the data keep the plain name. Needs the updated agent to send the data.

**Verified:** `node --check`; jsdom: the clocks text formatting, the link click opens the popup with the right title/text without triggering the worker row click, Close hides it, and the GPU section renders one link for a GPU with clocks and plain text for one without. Not viewed in a browser ( popup look unverified ); not tested with real telemetry.

## Agent telemetry: per-GPU supported clocks ( one-off, cached, sent with every refresh )

**What:** each GPU in the telemetry now carries `supported_clocks`. NVIDIA: `{"memory": [{"mhz": N, "graphics": [mhz, ...]}, ...]}` from one `nvidia-smi -q -d SUPPORTED_CLOCKS` call. AMD: `{"sclk": [mhz, ...], "mclk": [mhz, ...]}` from the `pp_dpm_sclk` / `pp_dpm_mclk` lists in sysfs. It is read once, saved to `/var/lib/rigcontrol/gpu_supported_clocks.json` and reused after agent restarts; it is read again only when the GPU set, uuid or driver version changes. A failed read is retried every 10 minutes. The nvidia-smi call respects the GPU tool guard and is skipped for passthrough / blocked GPUs. Agent only: the dashboard does not show it yet. Raspberry Pi agent unchanged.

**Verified:** all three embedded Python bodies compile ( `rigcontrol_telemetry.sh`, `-exclude.sh`, `copy-paste-update.sh` ); the nvidia-smi parser, file save, and reload-from-file were run against fake output. Not run on a real GPU worker ( real nvidia-smi / AMD sysfs output, payload size with many clocks ).

## Update Agent / Update Server popups: dark flat

**What:** these two popups kept a grey frame around a dark inset; the whole dialog is now the dark flat area ( like Send Cmd ) with a transparent header, body and footer.

**Verified:** CSS only; not viewed in a browser. Other small popups ( unlock, quick actions, raw content, flightsheet popups, theme colours ) still use the grey frame + dark inset; say if you want them flat too.

## Secondary tab rows: left edge spacing

**What:** the secondary tab rows ( worker detail, Settings, Watchdog, Flightsheets service / miner config, theme colours, Send Cmd ) got 10px left padding so the first tab no longer touches the edge.

**Verified:** CSS only; not viewed in a browser.

## Status Log: search row dark like the body

**What:** the row with the severity filter and the two search boxes sits between the body and the footer, so it showed the grey frame. It is now a dark inset with the same frame as the body and footer.

**Verified:** CSS only; not viewed in a browser.

## Status Log / Settings footer: dark like the body

**What:** the footer bar ( Prev / Next / Refresh / Delete / Clear ) kept the old grey `--surface-modal-panel`; it is now a dark inset with the same frame as the body.

**Verified:** CSS only; not viewed in a browser. Other grey spots in the Status Log ( if any ) need a screenshot or the area name.

## Send Cmd, Logs and worker detail: flat dark styling like the tabs

**What:** Send Cmd and Logs / Config have no `.cmd-body`, so my earlier popup rule left them with the old grey; their whole dialog is now the dark `#16191d` flat area with the theme border. The worker detail page now has the grey frame with an inset dark body (3px margin, 4px padding) like the tab panels, and a transparent title row.

**Verified:** CSS only; not viewed in a browser. Inputs and inner boxes with their own backgrounds ( e.g. the Logs output, worker detail tables ) are unchanged.

## Tab panels: frame drawn on the body (top border on Stats / Settings)

**What:** Stats and Settings showed no top border. I could not find the cause in the CSS ( no layout engine available here ), so the grey frame and thin border are now also drawn directly around the dark content area ( box-shadow ) on all 7 tab panels, independent of where the box behind it starts.

**Verified:** not viewed in a browser; this is a workaround, not a confirmed root-cause fix.

## Wallets: Notes / links box defaults to about 2 lines

**What:** the Notes / links text area is now about two lines high ( was 180px ); it can still be dragged taller with the resize handle.

**Verified:** CSS only; not viewed in a browser.

## Tab panels: grey frame also along the top edge

**What:** the dark content area had 0 top margin because I assumed the header sits inside the box; in the tab panels the box starts below the label row, so the dark area touched the top border and no grey frame showed there. The 7 tab panels now have a 3px margin on all sides. Popups unchanged (their header is inside the frame).

**Verified:** CSS only; not viewed in a browser.

## Send Cmd input uses the output background

**What:** the Send Cmd text input now uses `--surface-app`, the same background as the output box below it ( was `--cmd-input-bg` ). The History tab's text area is unchanged.

**Verified:** CSS only; not viewed in a browser.

## Tab panels / popups: grey frame around a dark content area (Overview look)

**What:** the "grey border" on Overview is really the lighter modal-surface frame around the dark content area. Tab panels and popups now do the same: box in the modal surface colour with a 1px theme border, and the body as a dark `#16191d` area inset 3px with rounded corners. Replaces the all-dark box.

**Verified:** CSS only; not viewed in a browser. Footers/headers sit on the grey frame; inner boxes with their own backgrounds may still differ.

## Tab panel / popup border uses the theme border colour

**What:** the thin border added to the tab panels and popups used a fixed `#30363d`, nearly invisible on the dark `#16191d` box. Overview actually takes its border colour from the theme (`--border-modal`), so the tabs and popups now do the same and the grey border shows.

**Verified:** CSS only; not viewed in a browser.

## Popup modules: Overview colour + flat treatment

**What:** Send Cmd, Logs / Config and the other popups (unlock, flightsheet pools / wallet save / custom URL / miner config, raw content, quick actions, agent / server update, theme colours and its JSON popup) now use the same dark `#16191d` box with a 0.5px `#30363d` border, a transparent header/footer with thin dividers, 4px body padding, and no own background/border on the inner list/editor panels. Send Cmd's tab strip, saved-command toolbar and list headers and the Logs toolbar and backup lists are transparent too.

**Verified:** CSS only; not viewed in a browser. Not changed: inputs, the command output / history text areas and the Status Log style boxes, so some inner boxes may remain.

## Tab panels flattened like Overview

**What:** on the 7 tab panels the body padding/gap is now 4px (was 12px, Settings 14px/16px, gap 24px) and the inner list container (`fs-list`) and the list/editor panels have no own background or border any more, so the rows/fields sit directly on the dark box like Overview. Containers used for layout, lists and scrolling are kept.

**Verified:** CSS only; not viewed in a browser. Not changed: input/select/textarea styling, list header rows, sub-tab content boxes with their own rules ( e.g. Status Log details box, Settings sections ), so some tabs may still show an inner box. Tell me which and I'll remove it.

## Tab panels: containers styled like Overview

**What:** the box border on the 7 tab panels is now 0.5px like Overview, and the list containers, list headers, the Settings footer and the pause note inside them use the Overview dark `#16191d` / `#30363d` colours (following the worker-list transparency). The Info panels list in Themes got the same colours.

**Verified:** CSS only; not viewed in a browser. Not changed: form inputs, textareas, the status log details box, sub-tab content boxes and anything not in the selector list above.

## Tab panels: body no longer hides the dark box

**What:** the previous change had no visible effect because each tab's `.cmd-body` painted its own opaque grey over the box. The body is now transparent in the 7 tab panels so the Overview-style dark background and grey border show.

**Verified:** CSS only; not viewed in a browser. Inner panels (lists, sub-tab content, inputs) that have their own backgrounds still show them.

## Wallets status text has no time stamp

**What:** removed `wallet-status` from the list of status texts that get the time appended, so the Wallets label row shows e.g. "2 wallets" or "Saved" without the time.

**Verified:** `node --check`; not run in a browser.

## Tab panels use the Overview / GPUs / CPUs box colours

**What:** the box under the label row on Watchdog, Stats, Wallets, Flightsheets, Overclocking, Status Log and Settings now uses the same dark background (`#16191d`, follows the worker-list transparency) and grey border (`#30363d`) as Overview, GPUs and CPUs.

**Verified:** CSS only; not viewed in a browser. Inner panels that have their own backgrounds were not changed.

## Wallets, Stats and Status Log: the label row always shows, with a default text

**What:** instead of hiding the empty label row ( entry replaced ), the Wallets, Stats and Status Log tabs always show it and put a default text in it when they have no status message: Wallets "N wallets", Stats "Choose a worker and press Load" ( "N entries" once loaded ), Status Log "No entries loaded" ( the entry count / page text once loaded ). Status messages ( "Loaded ...", "Loading...", "120 entries ( ... )" ) replace it as before and the default comes back when the message is cleared; the wallet count updates when the wallets are loaded. The box does not move any more.

**Verified:** `node --check app.js`; the default text logic was not run in jsdom or a browser ( the observer that puts the default back when the status is cleared is untested ).

## Theme group "Tab Info Label": one setting for the label row above every tab's contents

**What:** the label row above the tab boxes ( "( N ) workers selected - status text" on Stats, Wallets, Flightsheets, Overclocking, Watchdog, Status Log and Settings ) has its own theme group, **Tab Info Label**, in the theme window's Style tab right after Toolbar Button Style: **Text size** ( px, default 14 ), **Text style** ( Default = the workers selected text bold and the status text lighter as before, Normal, Bold, Italic ), **Border** ( None, Line below, Box, Rounded box ), **Background** ( colour with the ✕ button = transparent, default transparent ) and **Border color** ( default the modal border colour ). The row is 34 px high with a 6 px gap to the box. Size and the two colours are saved like the other theme sizes / colours; text style and border are saved with the theme as `infoLabelStyle` / `infoLabelBorder` and set back to Default / None when a theme without them is loaded or the theme is reset.

**Also fixed:** the theme window's "Reset all" button did not clear the Sub-tab Style setting ( it stayed after the reload ); it clears it now, and the new label style.

**Verified:** jsdom: the group's controls exist, changing the selects sets `data-info-label-style` / `data-info-label-border` on the body and saves them, the size input sets `--font-size-info-label`, the ✕ sets the background to transparent, loading theme data applies them, the load-theme reset puts them back to Default / None; `node --check app.js`. Not looked at in a browser ( the group layout in the theme window, how the row looks with each border, the 34 px row height ).

## Tabs: no title bar, the status text is a label row above the box

**What:** the Stats, Wallets, Flightsheets, Overclocking, Watchdog, Status Log and Settings tabs lose the "module" title bar. What was in it is a small label row **above the tab's box** ( 40 px high, outside the border ), plain text on a transparent background, no bubble, left aligned, in the style of the title line at the top of a worker's page ( 14 px, "( N ) workers selected" bold in the main text colour, the status text after it lighter ): "( N ) workers selected" on the tabs that have it ( the tab's status text follows it after a " - " ), and the tab's status text ( "120 entries", "Loaded config from ..." ) as its own label, only shown when it has text. The tab name label ( Stats / Wallets / Status Log ) is not shown any more. The box border / background are now drawn by the dialog's `::before` starting below the label row, so the box, its width and the right edge sizer ( `dialog-resize-handle-right`, the same as the Workers list ) work as before. The "( N ) workers selected" text had no spaces ( "(1workerselected)" ) because its box was a flex row: it is a normal inline box again, and the number is in brackets: `(1) workers selected` ( HTML of the 4 tabs that have it ). Workers, GPU's and CPU's are not touched.

**Verified:** CSS / HTML reviewed against the old rules, the 4 count texts changed ( the ids the code sets are unchanged ); not looked at in a browser ( label row, the drawn box, the corners, the resize handle over the label row and the Settings tab with three status labels are not seen ).

## Stats controls: one row, Algorithm and Hashrate Scale after Load, hidden without hashrate stats

**What:** back to one row: Worker, Time Range ( DD:HH ), Start Date, Load, then a vertical divider and Algorithm and Hashrate Scale. Those two ( and the divider ) are hidden until a load returns an algorithm, so they do not show for a worker without hashrate stats ( or before the first load ). Replaces the two-row layout of the entry below.

**Verified:** jsdom: the group is hidden by default, stays hidden for a load without algorithms, shows with algorithms in the data; `node --check app.js`. Not looked at in a browser ( divider height, the one row on a narrow window ).

## Stats controls: same box style as the Logs tab selectors / filter

**What:** the Worker, Algorithm, Hashrate Scale, Time Range and Start Date boxes in the Stats tab use the style of the Logs tab worker selector and filter box: `--input-bg` / `--input-border` ( were the `--select-*` colours ), 4 px corners, 26 px high, the same padding, and the accent border on focus. The Time Range spinner buttons sit inside the same box.

**Verified:** CSS compared with `.logs-toolbar select` / `.logs-filter-input`; not looked at in a browser ( the 26 px height with the labels above and the Load button height not seen ).

## Stats controls: two rows, the boxes are as wide as their content

**What:** the Stats tab controls are in two rows: **Worker, Time Range ( DD:HH ), Start Date, Load** on the first row and **Algorithm, Hashrate Scale** on the row below. The Worker, Algorithm and Hashrate Scale boxes and the Start Date are no longer fixed widths ( 260 / 150 / 110 / 150 px ): they are as wide as their longest entry ( a select is as wide as its longest option, also when the algorithm list is filled after a load ). The divider between the two groups is gone.

**Verified:** jsdom: the two rows hold the right controls; `node --check app.js`. Not looked at in a browser ( the auto widths, the row spacing and the wrap on a narrow window are not seen ).

## Stats: the time range is one DD:HH spinner

**What:** the Stats tab's "Time Range (days)" and "+ Hours" boxes are replaced by one **Time Range (DD:HH)** box ( default `00:06` = the same 6 hours as before ). Up / Down arrow keys and the mouse wheel ( while the box has focus ) change the part the cursor is in: days or hours; the small ▲ ▼ buttons change the hours. Hours roll over into days ( `01:23` + 1 hour = `02:00` ), the minimum is 1 hour. Typing is allowed ( `3:5` becomes `03:05` when you leave the box, a single number is read as hours ), Enter loads, and the Start Date follows the range as before.

**Verified:** jsdom: default 00:06 = 0.25 days, arrows with the cursor in hours / days, roll-over, the 1 hour minimum, typed values normalized, ▲ button, start date updated; `node --check app.js`. Not looked at in a browser ( the button look and the mouse wheel were not tried ).

## Info panels: title at the bottom ( default ) or the top

**What:** new **Title** setting in the theme window's info panel style ( next to Shape / Size / Layout ): **Bottom** ( how it was, the title under the value ) or **Top** ( the title above the value; before it when the Layout is Horizontal ). Saved with the theme ( `infoPanelTitle` ), themes without it keep Bottom. CSS `order: -1` on the title, class `stat-panels-title-top` on the info panel bar.

**Verified:** jsdom: the select exists ( default Bottom ), changing it toggles the class on `#action-stats-bar` and saves it; `node --check app.js`. Not looked at in a browser ( panel look / height with the title on top not seen ).

## Tabs inside the main tabs: two styles, set in the theme ( Page Layout > Sub-tab Style: Underline / Side tab )

**What:** the tabs inside a main tab ( Settings, Watchdog, worker detail ( GPU / CPU / ... ), flightsheet service and miner config tabs, and now the theme window tabs ) have two styles, chosen with **Sub-tab Style** in the theme window's Page Layout group: **Underline** ( default ) = plain muted text, 22 px apart, brighter on hover, the active one underlined, like the main tabs at the top, with the text a little smaller and the divider line under the row kept; **Side tab** ( stored value `pill` ) = the side panel tab look: rounded with the accent tint and a small accent bar on the active one. The setting is saved with the theme ( `subTabStyle` ) and set back to Underline when a theme without it is loaded. The green tabs ( `service-on` / `restart-on` ) keep their green. The action bar buttons ( ALL / CPU / GPU / AUX / WD ) are not changed. It no longer depends on the tab layout ( top / side ), Underline is the default in both. CSS appended at the end of `app.css` ( classes `body.subtabs-pill` ). The Send Cmd window tabs ( Send / History ) were missed at first and are covered too.

**Verified:** jsdom: the select exists in the theme window ( default Underline ), changing it toggles `subtabs-pill` on the body and saves the setting, loading theme data with `subTabStyle` sets it; `node --check app.js`. CSS reviewed only, not looked at in a browser ( spacing, underline, divider and the theme window tabs are not seen ).

## Action output width follows the worker list after every refresh, not only after a window resize

**What:** the action output width is the width of the worker list ( first header cell to the end of the list ), measured when the header grid changes size. Changing the column widths ( auto size, hidden columns, the badge slot at the row end ) does not change the header grid's own size, so the width stayed old until the window was resized by hand. It is now measured again at the end of every render ( after the columns are sized ), and it includes the circle slot at the end of the row when there is one.

**Verified:** `node --check app.js`. Not tried in a browser ( jsdom has no layout, so the measured width could not be tested ).

## Action output links: clicking one no longer expands the box under the mouse ( links "went nowhere" with several rows )

**What:** the action output is a collapsed box that expands when it gets focus. Pressing the mouse on a link focused the box, the rows moved ( expanded ), and the mouse was released on another row, so no click happened on the link ( seen after an agent update, which has several rows ( one per worker + the summary ); a quick action with a single row did not move ). The links now cancel the focus on mouse down ( same as the Clear button ), so the box does not expand and the click lands on the link. Plain clicks on the text of the box still expand it.

**Verified:** `node --check app.js`. Not reproduced or tried in a browser ( jsdom has no layout, so the expanding box could not be tested ); this is my reading of the cause from the code and from "the right row is a link but nothing happens with more than one row".

## Quick actions: only the linked reply in the action output, errors from the link are shown

**What:** a quick action ( A / B / C ) no longer writes the "Sending quick action ..." line or the "Done: ... OK" summary; the action output only gets the reply row of each worker ( linked to its Status Log entry ). New send option `quiet` ( used by quick actions only ), other commands are unchanged. The Status Log link also stops the click from bubbling and, if opening the Status Log throws, writes the error to the browser console and shows it in an alert, so a click that "does nothing" shows why.

**Not fixed / not reproduced:** "link shows, click does nothing" for quick actions. In jsdom the same flow works ( quick action -> reply -> click the link -> Status Log tab opens with the entry selected ), so the cause on the real dashboard is not known; if it still does nothing, the console message ( F12 ) after the click is needed.

**Verified:** jsdom: quick action A sends one POST, the action output has only the reply row ( link ), clicking it opens the Status Log with 1 entry selected; `node --check app.js`.

## Quick actions, compare, agent update and agent restart use the action output + Status Log, not the Send Cmd window

**What:** these commands used to open the Send Cmd window ( Quick action A / B / C, the compare commands, Update agent ( Ubuntu and Pi ), Update server, Restart agent in the agent conf editor ). **Update server is not changed: it keeps the Send Cmd window**, because the dashboard restarts during the update and its reply may not arrive or may not be saved to the Status Log and sent through its pane so the command was saved in the Send Cmd history. They are now sent like the other toolbar buttons: the progress and the per-worker replies go to the action output, each reply is saved in the Status Log ( `[HISTORY]` ) with the command and the full reply in its details, and the row links to it. The Send Cmd window is not opened any more, the "Open Send Cmd to see the detailed reply" note of the agent update is gone. **These commands are no longer added to the Send Cmd history list** ( the Status Log entry has the command ); typing a command in Send Cmd works as before.

**Verified:** jsdom: Quick action A and Update agent each send one POST to `/command` with the right worker and command, the Send Cmd window stays closed and the action output shows the labels; `node --check app.js`. Not run against real workers; the compare / agent restart paths were only checked by reading the code, and the server update was put back to its previous code. 

## Docker popout: the scroll position is kept when the dashboard refreshes

**What:** every refresh rebuilds the worker rows, so a scrolled docker popout ( the container list / miners / GPU panes ) jumped back to the top. Before the rebuild the scroll position of each open popout ( the popout and every scrolled part inside it ) is saved and put back after the rows are created. A closed popout is not tracked. Matching is by position in the popout, so if the number of containers or miners changes between refreshes the restored part may be a different element.

**Verified:** jsdom test of the save / restore functions with fake scroll values ( 137 restored on the same pane ); `node --check app.js`. Not looked at in a real browser ( real scrolling / layout not seen ).

## IMPORTANT-UPDATES.md: note for the per-container docker stats ( Dec 13, 2026 )

**What:** second bullet in the Dec 13, 2026 entry: the docker popout shows CPU %, memory, network I/O and disk read / write per container, what block I/O means, `DOCKER_STATS` / `DOCKER_STATS_SECONDS`, and that the agent ( Ubuntu and Pi ) needs the update.

**Verified:** text only.

## IMPORTANT-UPDATES.md: note for the new Restart: Docker watchdog action ( Dec 13, 2026 )

**What:** a Dec 13, 2026 entry at the top: new action, marked testing, update steps ( watchdog installer without `--clean`, server update + Ctrl+F5 ), and that Restart CPU / GPU / AUX do not restart the container.

**Verified:** text only.

## Watchdog log: enabled actions after the "[docker] watching" line, every check

**What:** in docker mode each check now logs `[docker] actions on fail [docker=octa_idle_job:wildrig:pearlhash]: EMAIL_NOTIFY, RESTART_DOCKER` right after `[docker] watching ...`, one line per active docker row, so the journal shows which actions will run if the row fails ( the `[config]` line only shows them when the config is loaded or changes ). Watchdog only, restart it after the update.

**Verified:** one docker-mode cycle with a fake `docker` and a test conf: the line is logged with the row's ticked actions; `.py` / `.sh` bodies identical. Not run on a real worker.

## Watchdog: "Docker" action restarts the container of a docker row

**What:** new action `ACTION_RESTART_DOCKER` ( checkbox **Docker** next to Restart CPU / GPU / AUX / Fan in the Watchdog Config, off by default ). When a `[docker=keyword:...]` row fails its checks for the grace count ( and is out of cooldown ) the watchdog runs `docker restart` on every running container whose name contains the row's keyword ( e.g. `octa_idle_job` matches `octa_idle_job_286` ), and logs `[docker-restart] ...`. On a row without a docker keyword it logs that there is nothing to restart. Log watcher terms do not have it ( they have no container to pick ).

**Update:** watchdog on the workers ( restart it ) and the dashboard ( clear the browser cache ), then tick Docker on the docker row and Apply. Un-tick Restart CPU / GPU / AUX on that row if only the container should be restarted. After the restart the hashrate is 0 for a while: the row's grace checks and cooldown decide whether it fires again, so set the cooldown longer than the container's start-up time.

**Verified:** watchdog with a fake `docker`: matching container restarted by the keyword ( name with suffix ), no match = nothing, non-docker row = nothing, `trigger_actions` runs it; `ACTION_RESTART_DOCKER "1"` parsed from a block; `.py` / `.sh` bodies identical; `node --check app.js`. Not run: real docker, a real hashrate drop, the dashboard checkbox in a browser ( apply / load of the saved config not tried ).

## "wd" circle and Status Log bubble moved to the end of the worker row ( not in a column )

**What:** both circles are now in their own slot after the Miner column ( `rig-row-badges`, as wide as the widest row's circles ( measured after each render, 0 px when no worker shows one ), right aligned, "wd" first then the Status Log bubble ), so they no longer belong to the Eff column and are not hidden with it, and they do not change the width of any column text. The header row has an empty slot of the same width so the columns stay aligned. Click, colours, tooltips unchanged.

**Verified:** `node --check app.js`. Not looked at in a browser ( slot width / alignment with the header not seen ).

## Status Log bubble moved next to the wd circle ( right end of the Eff column )

**What:** the Status Log counter bubble is no longer in front of the worker name; it is at the right end of the Eff column cell, after the "wd" circle, so both sit against the right edge. Click, count, colours ( warn / critical ) and tooltip are unchanged. If the Eff column is hidden the bubble is hidden with it.

**Verified:** `node --check app.js`. Not looked at in a browser.

## Action output: each reply row is placed when the reply arrives, the Status Log link fills in later

**What:** a reply's row used to be added only after its Status Log save finished, so a slow save ( 1 of 10 agent replies ) put its row above the "Done: ... 10 OK" summary. Now the row ( `rig: OK - first line` ) is added the moment the reply arrives, in order and before the summary, and turns into the Status Log link when the save finishes ( or into the old full reply row if the save fails ). This replaces the earlier "summary waits up to 5 s" change, which a slower save could still miss.

**Verified:** jsdom run, 3 replies with saves of 0.1 s, 3 s and a failing one: all rows below the summary at once, the slow one became a link after 3 s, the failed one became the full reply row; `node --check app.js`. Not run against real workers.

## "wd" circle moved from the Miner column to the Eff column ( right side )

**What:** the circle is now at the right end of the Eff column cell ( after the efficiency text ) instead of the start of the Miner column. Colours, click ( stop + disable ) and tooltip are unchanged. Earlier entries below that say "Miner column" mean this circle, now in Eff. Rows with the circle have their Eff text shifted left by the circle's width.

**Verified:** `node --check app.js`. Not looked at in a browser.

## "wd" circle shows what the watchdog is really doing ( watchdog state file )

**What:** the watchdog writes `/run/rigcontrol/watchdog_state.json` ( `mode`, `note`, `ts`, `interval` ) every mining check: `monitoring`, `docker` ( docker rows checked ), `settling` ( waiting after a miner service start / restart ), `paused` ( docker container gone, waiting for a miner restart or a container ), `idle` ( no miner service active ), `no_match` ( container running that no docker row matches ), `disabled` ( `MINING_WATCHDOG_ENABLED` off ). The agent adds `wd_mode` / `wd_note` to `watchdog_service` in telemetry ( ignored when the file is older than 3 x the check interval, min 90 s, so a stale file after a crash is not shown; Ubuntu agent and the Pi limited agent ). The dashboard circle uses it: `monitoring` / `docker` = active colour, every other mode = Backing off colour, and the tooltip says which mode and why. Workers whose watchdog / agent is not updated yet keep the old guess ( services + containers ).

**Update:** watchdog ( `rigcontrol_watchdog.py` / `.sh` ) and agent ( + `rasp-telemetry.sh` for a Pi ) on the workers, then restart the watchdog and agent; no server change, clear the browser cache.

**Verified:** watchdog and the agent function run in a sandbox against a temp state file ( fresh = `wd_mode` / `wd_note` added, stale or missing = left out ); embedded python of the 3 telemetry files and rasp-telemetry compiles, `bash -n` rasp, `node --check app.js`, watchdog `.py` and `.sh` bodies identical. Not run: a real watchdog cycle through each mode, a real worker, the dashboard in a browser.

## "wd" circle: docker containers no longer count as backing off

**What:** the circle used the Backing off colour whenever any docker container was present, but the watchdog watches docker rows ( log: `[docker mode] on ... only the docker rows are checked` ). Now it is Backing off only when the watchdog service runs and there is no miner service ( cpu / gpu / aux ) and no docker container running; with a container running it shows as active.

**Verified:** `node --check app.js`. Not looked at in a browser. The dashboard does not get the watchdog's own state ( e.g. `[docker mode] container gone - monitoring paused` ), so a worker with a container that no docker row matches still shows as active.

## Worker row: "wd" circle in the Miner column when the watchdog is running

**What:** a small yellow "wd" circle ( same colors as the WD toggle when enabled, `--wd-toggle-*` ) is shown at the start of the Miner column for workers whose watchdog service is active. When the watchdog is standing down ( docker containers present, or no cpu/gpu/aux service active ) the circle uses the Backing off colour. The worker name is no longer coloured for the watchdog ( the `rig-name-watchdog-active` / `-standby` classes and CSS are removed ); the circle has its own colour pickers instead: Settings > Colors > "WD Circle" with Active ( default follows the WD toggle text colour, has a reset button ) and Backing off ( default muted grey ), ids `color-wd-dot-active` / `color-wd-dot-standby`. The old "WD Text" pickers ( `color-wd-active-text` / `-paused-text` ) are gone, so a saved colour scheme that set them no longer applies to anything. Clicking the circle opens the Logs window for that worker with the "Watchdog log" type ( `watchdog.svclog` ) selected and loads it ( the other Logs settings, lines / auto refresh / filter, are kept ). Ctrl+click ( Cmd+click on a Mac ) asks for confirmation and then stops and disables the watchdog on that worker only ( `sudo systemctl disable --now "${WATCHDOG_SERVICE_NAME:-rigcontrol_watchdog.service}"`, it does not start again on boot; enable / start it again with the WD toggle ).

**Verified:** `node --check app.js`; no leftover references to the removed ids / classes. Not looked at in a browser ( pickers, scheme save / load and the circle colours not tried ).

## Status Log: [HISTORY] entries are not counted in the worker's bubble

**What:** the counter bubble next to a worker name ( and the total ) no longer counts the `[HISTORY]` command replies: `count_by_rig` ignores titles with `[HISTORY]` in both servers, and a live `status_log_event` with `[HISTORY]` in its title does not raise the count in the dashboard. The same for the worker's warn / critical severity marker ( `severity_flags_by_rig` ): a failed reply `[HISTORY] [WARN]` does not mark the worker. The entries are still in the Status Log list ( and the History filter ) as before. The counts in the entry above are about the replies, not the bubble.

**Verified:** the two count queries on a sqlite table with watchdog and history titles ( history left out ); python compile of both servers, `node --check`. Not run on a real server or in a browser.

## Command replies are kept in the Status Log ( [HISTORY] ), the action output shows a link

**What:** a worker's reply to a command ( Send Cmd, service buttons, flightsheet / OC applies, anything whose reply was printed in the action output ) is now saved as a Status Log entry for that worker ( `POST /api/status-log`, new in both servers ): title `<rig>: [HISTORY] [WARN] cmd failed ( exit N ) - <first output line>` ( no `[WARN]` when the command succeeded ), details = the command, the return code and the full reply ( up to 20000 characters ). In the action output the reply is a one-line link to that entry ( the same kind of link the watchdog alerts use ) instead of the reply text; the Send Cmd pane still gets the full text as before. A failed reply also counts as `[WARN]` for the worker's severity marker. The Status Log severity filter has a new **History** row ( show / hide ), `[HISTORY]` is just a tag in the title, so the filter works like the others. The entry is added for the other open dashboards as well ( counts, list refresh ) but only the dashboard that got the reply adds the link. When the entry cannot be saved the reply is shown as before. Replies the dashboard uses itself ( logs, config reads and the like ) are not logged.

**Verified:** jsdom run of the real page with a stub fetch: a reply = one POST + a link row `r1: OK - hello world`, a failed reply = `failed (exit 3) - boom happened`, a down server = the old text row, a Send Cmd reply = the link row + the text in the Send Cmd pane with the command in the details; the new endpoint run against a stub database ( titles `[HISTORY]` / `[HISTORY] [WARN]` ). Not run on a real server or in a browser. The Status Log keeps at most 2000 entries in total ( oldest removed ), so many replies push older watchdog entries out sooner; `MAX_EVENTS` is in `StatusLogDB.insert_event` if that should be raised.

## Docker details: shorter Net I/O / Block I/O labels

**What:** the labels "Net I/O ( in / out )" and "Block I/O ( read / write )" wrapped in the docker details. They are now "Net I/O" and "Block I/O"; the value still reads `in / out` and `read / write`, the tooltips of the labels say what they are ( Block I/O = disk traffic since the container started, not disk space used ).

**Verified:** `node --check` on `app.js`; not seen in a browser.

## Docker container stats also in the Pi limited telemetry

**What:** the docker container stats ( entry below ) were only added to the full telemetry file. The Pi limited agent ( `--pi`, `rasp/rasp-telemetry.sh` ) has its own `collect_docker_containers`, so a Pi worker showed no CPU / Memory / Net I/O / Block I/O rows. `rasp-telemetry.sh` now has the same `collect_docker_stats` ( same `DOCKER_STATS` on by default, `DOCKER_STATS_SECONDS` 30 ) plus a small `_read_agent_conf_val` for the agent conf, and adds the values to its containers.

**Verified:** `bash -n` and the embedded python compiles; `collect_docker_containers` run with stubbed `docker ps` / `inspect` / `stats` output: the container comes out with the cpu, memory, net and block values. Not run on a real Pi. Needs an agent update with `--pi` ( the dashboard's Pi update ) and an agent restart.

## Pi agent update from the dashboard: the reply was lost, the agent restarted too early

**What:** updating the Pi limited agent from the dashboard ( `install.sh --update --pi -y` through Send Cmd ) showed no ok / fail reply. Cause, seen in the Pi's journal: the Pi telemetry file `rasp/rasp-telemetry.sh` is run by `install.sh` like the other agent files, and its last lines ran `sudo systemctl restart rigcontrol-agent` at once ( it ignored `RIGCONTROL_SKIP_AGENT_RESTART` ), so the agent that was running the update command was restarted before it could publish the result; the new agent does not resend it. The normal agent files do not restart it, `install.sh` schedules the restart 15 s after its last line when it runs without a terminal, so the reply goes out first. Fixed: `rasp-telemetry.sh` skips its restart when `RIGCONTROL_SKIP_AGENT_RESTART` is set, and `install.sh` sets it for the file scripts whenever the agent service script is part of the run ( the restart then happens at the end, delayed when run from the dashboard ). A run that selects only the Pi telemetry file still restarts the agent as before.

**Verified:** `bash -n` on both files; the restart lines of `rasp-telemetry.sh` with a stub `sudo`: variable set = no restart, unset = restarts. Not run as a real Pi update from the dashboard. The Pi has to get this install.sh / rasp file from GitHub first ( one update that is still run with the old behaviour restarts the agent early again if the old rasp file is the one run, the new files are downloaded by that same run, so the next update is the first to show the reply ).

## Docker container stats in the telemetry ( DOCKER_STATS, on by default )

**What:** new agent conf settings `DOCKER_STATS` ( default 1 = on, 0 = off ) and `DOCKER_STATS_SECONDS` ( default 30, 0 = every collection ). Unless `DOCKER_STATS=0` the telemetry adds, per docker container, `cpu_percent`, `mem_bytes`, `mem_limit_bytes`, `net_rx_bytes`, `net_tx_bytes`, `block_read_bytes` and `block_write_bytes` ( bytes, from one `docker stats --no-stream` for all containers, reused for `DOCKER_STATS_SECONDS` = 30 s by default since the read takes 1-2 s, 20 s timeout ). On by default: a worker with the new telemetry file reads it every 30 s even when its conf has no `DOCKER_STATS` line ( the conf template now has `DOCKER_STATS=1` and `DOCKER_STATS_SECONDS=30` as active lines ). Block I/O is the disk traffic since the container started, not disk space used; net I/O the same for the network. The docker details popout shows CPU, Memory ( used / limit ), Net I/O ( in / out ) and Block I/O ( read / write ) per container when the values are there. Podman containers inside the `podman` docker container have no stats. Changed: the three telemetry files ( identical code ), the agent conf template ( `rigcontrol-agent-local.sh`, `copy-paste-update.sh`, the template in `app.js`, the section list in `rebuild-agent-conf.sh` ), `app.js` ( `fmtBytesIec` + the popout ).

**Verified:** the parser run on your `docker stats` output ( off = nothing, on = bytes for each container, second call within 30 s reused, 0 s reads again ); `bash -n` and python compile on the telemetry files; `node --check` and `fmtBytesIec` on sample sizes. Not run with a real `docker stats` on a worker, nor the popout in a browser.

## Removed the OctaSpace "busy today" counting

**What:** the "busy today" box in the OctaSpace node details and the code behind it are removed: the dashboard no longer shows it, and the three telemetry files ( `rigcontrol_telemetry.sh`, `rigcontrol_telemetry-exclude.sh`, `copy-paste-update.sh` ) no longer track it ( the `_osn_busy_track` function, the `/var/lib/rigcontrol/osn_busy_today.json` file, the `[Telemetry] osn busy: started / ended` log lines and the `osn_busy_seconds`, `osn_busy_today_seconds`, `osn_busy_count_today` values ). The elapsed busy time next to `osn_activity` and in the worker name tooltip is gone with it, it came from the same tracker. `osn_activity` ( 0 / 1 ) and the highlight of the worker name while it is 1 stay. An old `osn_busy_today.json` on a worker is no longer used, it can be deleted. The entries below about busy today ( label, tracking ) describe what was removed.

**Verified:** `node --check` on `app.js`; the embedded python of the three telemetry files compiles, the shared-cache wrapper region is the same in all three. Not run on a worker with osn.

## Worker details: "busy today ( approx )"

**What:** the OctaSpace node box label "busy today ( +/- refresh timings )" is shortened to "busy today ( approx )" ( approx = approximate, the time is counted between telemetry samples ). The older entry below keeps its old wording as history.

**Verified:** `node --check` on `app.js`; text change only, not seen in a browser.

## Flightsheets: no extra space below the Advanced separator

**What:** the row under the Advanced group holds only checkboxes that are moved out of the panel ( `fs-mc-portal-hidden`: SSL, TLS, APPLY_OC, RESET_OC, DISABLE, ENABLE, RESTART ). It was an empty row of zero height, but the panel's 14px gap was still added around it, which showed as extra space below Advanced ( both when the group is hidden and when it is open ). A `.fs-fields-row` whose children are all `fs-mc-portal-hidden` is now `display: none`.

**Verified:** CSS reasoning only ( the empty row + the 14px gap of `.fs-fields-panel` ); not checked in a real browser, so look at the space under the Advanced line after Ctrl+F5. If the space is still there, it comes from something else.

## Miner-control: one call limit per part ( miner, OC, scripts ) and direction

**What:** `STOP_CALL_LIMIT` and `START_CALL_LIMIT` ( whole call ) are replaced by six limits, each counted from the last opposite call ( start-side counts reset by a stop call, stop-side counts reset by a start call ): `MINER_START_CALL_LIMIT` ( default 1, the miner start itself ), `MINER_STOP_CALL_LIMIT` ( default 2, the miner process stop, the second call is the retry ), `OC_START_CALL_LIMIT` ( 1, the OC profile apply ), `OC_STOP_CALL_LIMIT` ( 1, the OC reset ), `SCRIPT_START_CALL_LIMIT` ( 1, `START_SCRIPT` ), `SCRIPT_STOP_CALL_LIMIT` ( 1, `STOP_SCRIPT` ). Flags `--miner-start-call-limit` ... `--script-stop-call-limit`; 0 = no limit; a skipped part is logged with its own message. The service stop is never limited. The restart of a miner that exited on its own ( no container watching ) resets the miner and OC start counts, not the script count. The hard-coded once-per-spell checks of the scripts are gone, only these limits decide. Installer ( flags, whole-number check, defaults ), conf ( settings + descriptions in the same order ), README table and dashboard Docs tab updated. The entries below that mention `STOP_CALL_LIMIT` / `START_CALL_LIMIT` describe the earlier steps of this change.

**Verified:** start_miner / stop_miner run on their own with stubbed parts: defaults = start script, OC apply and miner start once, a second start call skips all three; stop 1 = miner stop, OC reset, stop script, stop 2 = miner stop only ( retry ), stop 3 = nothing; all limits 0 = every call does everything. Installer with stub sudo ( written, `z` rejected, order the same ). Sandbox container-event run ( fake `docker`, watch mode ) with start / stop scripts still runs each once. Not run with a real miner, docker or podman.

## Miner-control: MINER_STOP_CALL_LIMIT ( miner process stop, default 2 )

**What:** new `MINER_STOP_CALL_LIMIT` ( `--miner-stop-call-limit N`, default 2, 0 = no limit ): the most times the miner process itself is stopped until the next miner start. `STOP_CALL_LIMIT` ( default 1 ) now limits only the rest of a stop: the OC reset and `STOP_SCRIPT`. So the second stop call of a container stop still goes to the miner stop ( it returns at once with `nothing to stop` when no miner runs, and is the retry when the first one did not get the miner stopped ) while the OC reset / stop script are skipped and logged; with both limits reached the call is skipped as before. Counted in state files, reset by each start, the service stop is never limited. Installer ( flag, whole-number check, default 2 ), conf ( setting + description, same order ), README and dashboard Docs tab updated, the `STOP_CALL_LIMIT` descriptions say what it limits now. No flightsheet field.

The OC reset ( `RESET_OC_ON_IDLE` ) and the `STOP_SCRIPT` are governed only by `STOP_CALL_LIMIT` ( default 1 = once per stop, 0 = on every stop call ); the separate "stop script once per spell" check is gone for the stop side. The start side is the same: the `START_SCRIPT` and the OC-only profile apply have no once-per-start check of their own either, only `START_CALL_LIMIT` ( default 1, 0 = every start call ) limits them. The OC-only reset still needs the profile to have been applied since the service started.

**Verified ( start side ):** real miner-control run in the sandbox ( fake `docker`, watch mode, start + restart events ): `START_CALL_LIMIT=1` = start script once, second start call skipped; `0` = the start script runs on both calls.

**Verified:** stop_miner run on its own with stubbed miner stop / script: limits 1 / 2 ( OC reset and script once ) = call 1 stops + script, call 2 stops only, call 3 skipped; 1 / 1 = call 1 only; 0 / 0 = every call stops, resets the OC and runs the script. Installer with stub sudo ( written, `q` rejected, order the same ); the sandbox container-event run with a stop script still runs the script once. Not run with a real miner ( the real miner stop path ), docker or podman.

## Miner-control: call event names shown in the conf, separate idle / watch lists

**What:** the default event names were only in the script ( empty = built-in ). The conf now holds them: 8 settings, `{DOCKER,PODMAN}_{IDLE,WATCH}_{STOP,START}_CALL_EVENTS` ( flags `--docker-idle-stop-call-events` ... `--podman-watch-start-call-events` ), each written with its default names: idle mining stop `init,start,create,unpause,restart` / start `kill,destroy,remove,stop,die,died,pause`; watch lists stop `kill,destroy,remove,stop,die,died,pause` / start `start,unpause,restart`. They replace the four per-engine settings of the entry below ( not pushed ). The same defaults stay in `miner-control.sh` and the installer so a missing conf or an empty value still works ( empty = the default ). `process_docker_event` picks the list by engine and mode. Installer ( flags, character check, defaults, kept on update ), conf ( settings + descriptions in the same order ), README table and dashboard Docs tab updated.

**Verified:** installer with stub sudo ( default names written, a custom value kept, a bad value rejected, order of settings / descriptions the same in the generated and the static conf ); real miner-control run in the sandbox with a fake `docker`: idle with no lists = the old behaviour, idle with custom lists = only those events act, watch with an idle list set = the watch lists are used. Not run on real docker / podman, nor for podman in a real run with these names.

## Miner-control: the call event lists are per engine ( docker / podman )

**What:** `STOP_CALL_EVENTS` / `START_CALL_EVENTS` ( entry below ) are replaced by `DOCKER_STOP_CALL_EVENTS`, `DOCKER_START_CALL_EVENTS`, `PODMAN_STOP_CALL_EVENTS` and `PODMAN_START_CALL_EVENTS` ( flags `--docker-stop-call-events`, `--docker-start-call-events`, `--podman-stop-call-events`, `--podman-start-call-events` ), the same naming as the watch lists. `process_docker_event` gets the engine of the event stream and reads that engine's two lists. Empty = the built-in lists, the same for both engines ( see the entry below ). The old names were new and not pushed, so there is no fallback for them. Installer ( flags, character check ), conf ( settings + descriptions in the same order ), README table and the dashboard Docs tab updated.

**Verified:** installer with stub sudo ( four values written, a bad value rejected, order of settings / descriptions the same ); real miner-control run in the sandbox with fake `docker` and `podman` emitting the same events and different lists per engine: each engine acted only on the events of its own lists. Not run on real docker / podman.

## Miner-control: START_CALL_LIMIT flag

**What:** new `START_CALL_LIMIT` ( `--start-call-limit N`, default 1, 0 = no limit ), the same as `STOP_CALL_LIMIT` for the start: the most times the miner start ( `START_SCRIPT`, OC profile, miner start ) may be called until the next miner stop. More calls are skipped with `Start call limit ( N ) reached - no start call until the next miner stop`. The count is kept in a state file, reset when a stop actually runs. The restart of a miner that exited on its own ( no container watching ) resets it first, so that recovery is not blocked. Installer ( flag, whole-number check ), conf ( setting + description in the same order, after `STOP_CALL_LIMIT` ), README table and dashboard Docs tab updated. No flightsheet field.

**Verified:** installer with stub sudo ( written, `x` rejected, order the same ); real miner-control run in the sandbox with a fake `docker` in watch mode ( start, restart, kill ): limit 1 = the second start call skipped, start script once, stop once; limit 0 = both start calls go through; no-container mode starts and stops as before. Not run on real docker / podman or with a miner that exits on its own.

## Miner-control: STOP_CALL_EVENTS and START_CALL_EVENTS lists

**What:** two comma separated lists in `miner-control.conf`: `STOP_CALL_EVENTS` ( `--stop-call-events` ) = the docker / podman event names ( the event Action ) that call the miner stop, `START_CALL_EVENTS` ( `--start-call-events` ) = the names that call the miner start. Empty ( default ) = the built-in list of the mode, as before: idle mining stop `init,start,create,unpause,restart` ( at once ), start `kill,destroy,remove,stop,die,died,pause` ( after the idle checks ); watch lists stop `kill,destroy,remove,stop,die,died,pause` ( after the idle checks ), start `start,unpause,restart` ( at once ). A filled list replaces the built-in one of both modes; an event in neither list is ignored ( idle mining logs `Unhandled Docker action` ). Case is ignored, spaces are removed. Added to `miner-control.sh` ( `process_docker_event` rewritten around the two lists ), the installer ( flags, character check: letters, digits, `_`, `-`, commas ), the conf ( setting + description in the same order ), the README flag table and the dashboard Docs tab table. `LOG_EVENTS` true shows the event names. No flightsheet field.

**Verified:** installer with stub sudo ( written, kept on update, `a;b` rejected, order of settings / descriptions the same ); real miner-control run in the sandbox with a fake `docker` ( create, start, die, stop, destroy ): custom lists = only `create` stops, only `die` starts, the others `Unhandled`; empty lists = the same logs as before. Not run on real docker / podman, nor in watch mode with custom lists.

## Miner-control: STOP_CALL_LIMIT flag

**What:** new `STOP_CALL_LIMIT` ( `--stop-call-limit N`, default 1, 0 = no limit ): the most times the miner stop ( miner stop, OC reset, `STOP_SCRIPT` ) may be called until the next miner start. More calls are skipped with `Stop call limit ( N ) reached - no stop call until the next miner start`. The count is kept in a state file and reset by each `start_miner`. The service stop ( TERM / final cleanup ) is never limited. Added to `miner-control.sh`, the installer ( flag, whole-number check, written after `STOP_EVENT_DELAY`, kept on update ), `miner-control.conf.sh` ( setting + description in the same order ), the README flag table and the dashboard Docs tab table. The `STOP_EVENT_DELAY` description now says watch lists also run the idle checks. No flightsheet field. Default 1 means the miner stop is no longer called twice in a row ( for example two start events of one container ); `--stop-call-limit 0` keeps the old repeat calls.

**Verified:** installer with stub sudo ( value written, kept, `x` rejected, settings / descriptions in the same order in the generated and the static conf ); real miner-control run in the sandbox with a fake `docker`: limit 1 = second stop call skipped, stop script once, service stop still runs it; limit 0 = both calls go through ( the script still runs once per spell ). Not run on real docker / podman or with a miner.

## Miner-control: a stop event starts one stop counter, the stop script runs once

**What:** a container stop makes docker / podman send several events ( kill, die, stop, destroy ). Each one started its own check, and the "already started / stopped" state ( `CUSTOM_STATE`, `OC_ONLY_APPLIED` ) was a plain variable set inside the backgrounded event watcher subshell, so it was not shared between watchers and was lost when a watcher restarted ( the stop / start script could run again ). Now: the state is kept in files ( `/run/rigcontrol/<type>_mc_custom`, `_mc_oc_only`, reset at service start ); in watch mode a stop event runs the same idle counter as idle mining ( `STOP_EVENT_DELAY`, then `IDLE_CONFIRM_LOOPS` checks `IDLE_CHECK_INTERVAL` apart ) before `stop_miner` ( before it was a single check ); the further stop events of the same container log `already stopped, no counter`, and in idle mining stop events after the miner was started log `already started, no counter`.

**Verified:** real miner-control run in the sandbox ( fake `docker` emitting events ): watch mode: start -> START_SCRIPT once; kill -> one counter -> STOP_SCRIPT once; die / stop / destroy skipped. Idle mining: start events -> stop once, die -> one counter -> start once, stop / destroy skipped. Not run on real docker / podman, nor with a container that comes back during the counter.

## FEATURES.md: note about LOG_EVENTS for troubleshooting

**What:** a second paragraph in the note at the top of `FEATURES.md` ( the notes have a date heading, `Dec 12, 2026` ): use `LOG_EVENTS` true to log every docker / podman event for troubleshooting.

**Verified:** docs only, nothing run.

## Miner-control: LOG_EVENTS flag ( off by default )

**What:** new `LOG_EVENTS` ( `--log-events true|false`, default false ). true = every docker / podman event miner-control receives is logged as `event [docker]: type=container action=start name=... image=...`, including events of other types and containers that are ignored, which are otherwise dropped silently. false = the logs are as before. Added to `miner-control.sh`, the installer ( flag, true / false check, written to the conf after `ALWAYS_LOGS`, kept on update ), `miner-control.conf.sh` ( setting + description in the same order ), the Miner-control README flag table and the dashboard Docs tab table. No flightsheet field for it.

**Verified:** `bash -n`; installer test with stub sudo ( value written, kept on update, `maybe` rejected, settings and descriptions in the same order, also in the static conf ); real miner-control run in the sandbox with a fake `docker` that emits a network event and a container event: true logs both, false logs neither. Not run against a real docker / podman.

## Miner-control: runs without the miner scripts when MINER_START_STOP is false

**What:** miner-control needed `/usr/local/bin/lib/00-get_rig_conf.sh` and `02-load_configs.sh` ( the miner scripts ) and exited with `Missing include` without them. With `MINER_START_STOP=false` in `miner-control.conf` and no `lib/00-get_rig_conf.sh` it now runs standalone ( `get_rig_conf` returns empty, the miner variables are empty, no includes are sourced ): the conf settings only, so no flightsheet values. With `MINER_START_STOP` true and no miner scripts the exit message adds `set MINER_START_STOP false to run miner-control without the miner scripts`. Overclock profiles still need `gpu_apply_ocs.sh`, `RESET_OC_ON_IDLE` needs `gpu_reset_poststop.sh`; custom scripts need nothing. Miner-control README updated.

**Verified:** real miner-control run in the sandbox ( stub sudo ) with no lib folder and no rig config: false = starts, START_SCRIPT and STOP_SCRIPT ran; true = exits with the rig config message. Not run: container watching in this mode, `OC_ALGO`, a real service on a fresh install.

## Miner-control: MINER_START_STOP false skips the miner checks

**What:** with `MINER_START_STOP` false ( in `miner-control.conf` or set by the flightsheet ) miner-control now skips everything that is about a miner: `01-miner_install.sh` ( install, versions banner ), `03-cpu_threads.sh`, `04-algo_config.sh`, the api.conf / agent conf API lookup ( `API_PORT=0` ) and the miner binary check in `02-load_configs.sh` ( also when the flightsheet does have a miner, it is not started ). It logs one line: `MINER_START_STOP=false - skipping the miner install, miner versions, cpu threads, algo and api checks`. A fresh rig needs only `miner-control.conf`. `02-load_configs.sh` ( and its copy in `write-script-files.sh` ) changed for the binary check. The Miner-control README says so.

**Verified:** real miner-control run in the sandbox ( stub sudo ): false with no rig config, false with a flightsheet that has a miner, false set by the flightsheet only ( conf true ): short log, no install / api lines, start and stop scripts ran. true with a miner still goes the old path ( install block ). Not run on a worker, with real miners, GPUs or OC.

## FEATURES.md: note at the top about running services without a flightsheet

**What:** a note at the top of `FEATURES.md`: miner-control can be installed and used on its own ( no miner scripts, no flightsheet ): with `MINER_START_STOP` false the gpu / cpu / aux services run the `miner-control.conf` settings only ( overclocks, start / stop scripts ), for easy custom setups.

**Verified:** docs only, nothing run.

## Miner-control: no flightsheet needed when MINER_START_STOP is false in the conf

**What:** a service ( gpu / cpu / aux ) with no rig config at all ( neither `rig-<type>.json` nor the old `.conf` ) used to exit with `Missing rig config`. With `MINER_START_STOP=false` in `miner-control.conf` it now logs `No rig config ... running with the miner-control.conf settings only` and runs: OC profile and / or the custom start / stop scripts from the conf, no miner. With `MINER_START_STOP` true the missing config is still an error and the exit message now adds `set MINER_START_STOP false to run the miner-control.conf settings without a flightsheet`. The Miner-control README says so under "Run oc control only".

**Verified:** real miner-control run in the sandbox ( stub sudo ) with no rig config: false = starts, START_SCRIPT ran, STOP_SCRIPT ran at the TERM shutdown; true = `Missing rig config` and exit. Not run on a worker with a real service, GPUs or `OC_ALGO` ( `gpu_apply_ocs.sh` ).

## Flightsheets: container / image tooltips follow the engine

**What:** the 8 container / image boxes in the Advanced group ( ignore / target, and the starts-with ones ) showed docker wording and the `DOCKER_*` list names whatever the ENGINE select said. The tooltips now name the selected engine and its conf list ( `PODMAN_WATCH_IMAGES`, `PODMAN_IGNORED_CONTAINERS_STARTS_WITH`, ... ) and are updated when the engine changes or a flightsheet is loaded. With ENGINE `( conf )` they show the docker names.

**Verified:** jsdom run of the real page: tooltips switch podman <-> docker on change. Not checked in a real browser.

## Feature highlights moved to FEATURES.md

**What:** the Feature highlights list ( it was the same list in the main README and the Pi server README ) now lives in `FEATURES.md` in the repo root; both READMEs keep a "Feature highlights" heading with a link to it, so new highlights are added in one place. Links in the list are relative to the repo root. The Windows server README keeps its own shorter list ( a different, smaller set of highlights ).

**Verified:** docs only; checked that the heading and link are in place, links not clicked.

## Feature highlights: flightsheet OC / custom scripts only

**What:** a "flightsheet OC / custom scripts only" bullet in the Feature highlights of the main README and the Pi server README: with `MINER_START_STOP` false a flightsheet runs only the overclock, only the custom start / stop scripts, or both; can be applied with a flightsheet or set in `miner-control.conf` as a global default.

**Verified:** docs only, nothing run.

## Feature highlights: shared telemetry collection

**What:** a "shared telemetry collection" bullet in the Feature highlights of the main README and the Pi server README: refresh, watchdog and stats db share one collection through a lock file, a call within 5 s ( `TELEMETRY_SHARE_SECONDS` ) with the same groups reuses the last result, a call during a collection waits. Not added to the Windows server README ( the telemetry is the Ubuntu agent's ).

**Verified:** docs only, nothing run.

## Agent telemetry: shared-cache lock retries once a second

**What:** a process waiting for the shared telemetry lock (`/run/rigcontrol/telemetry_share.lock`) now retries every 1 s (`TELEMETRY_SHARE_LOCK_RETRY_SECONDS = 1.0`) instead of every 0.1 s. The total wait limit stays `TELEMETRY_SHARE_LOCK_WAIT_SECONDS = 15`. Changed in `rigcontrol_telemetry.sh`, `rigcontrol_telemetry-exclude.sh` and `copy-paste-update.sh` ( identical wrapper in all three ).

**Why:** 10 attempts a second from each waiting process was needless polling. A waiter can now take up to ~1 s longer to notice the lock is free, which is fine for the refresh intervals in use.

**Verified:** `bash -n` on the three files, embedded python compiles in each, wrapper region identical in all three. Not run with real concurrent agent / watchdog / stats processes. Needs the agent update plus an agent / watchdog restart.

## Flightsheets: copy miner command button in the toolbar

**What:** the `Miner command` copy button moved from the raw content window to the flightsheet toolbar, right after the "Edit selected custom miner url(s)/name(s)" button: an icon button ( the Flight Sheets tab icon, kept in sync when the tab icon is changed ) with the tooltip "copy miner command to clipboard for console or batch file". It copies the miner command of the current GPU / CPU / AUX tab ( the flightsheet's `miner_command`; for a custom miner the miner name plus its user config ) with `%WALLET%` replaced by the wallet string ( the TEMPLATE with `%WALLET%` / `%WAL%` replaced by the wallet address; `%WORKER_NAME%` and other tokens stay ) and shows a check mark; with no miner it shows a message. The raw content window is back to its original header.

**Why:** requested.

**Verified:** headless DOM ( jsdom ): the button sits right after the custom miner url button, the raw content window has no such button, the copied text has the wallet substituted, the check mark shows; `node --check`. Not run in a real browser ( position, icon size ).

## Flightsheets: To clipboard leaves out the miner-control and RigControl-only fields

**What:** the `To clipboard` ( HiveOS compatible JSON ) copy no longer includes the RigControl miner-control fields: `target_image`, `target_container` ( old `target_name` ), `ignore_image`, `ignore_container`, the four `*_starts_with` lists, `podman_docker` and every `mc_*` key. It also leaves out `apply_oc`, `reset_oc`, `enable`, `disable`, `restart` and `miner_command` ( the flightsheet id was never in the clipboard body, a `flightsheetID` key is also removed if present ). Save and Send are unchanged ( they keep all of them ).

**Why:** requested - those items do not belong in the HiveOS JSON.

**Verified:** headless DOM ( jsdom ): with all the advanced fields filled the saved raw content has them and the clipboard JSON has none ( items keep only coin, pool_ssl, miner, pool, pool_urls, miner_config ); `node --check`. Not run in a real browser.

## Worker details: "busy today" label

**What:** the OctaSpace node box in the worker details shows the label "busy today ( +/- refresh timings )" ( was "busy today" ), since the time is counted between telemetry samples.

**Why:** requested.

**Verified:** `node --check`; the label appears once. Not seen in a browser.

## Agent: osn busy tracking no longer needs OSN_PRIMARY, and logs when the node goes busy / idle

**What:** the OctaSpace node busy tracking ( `osn_activity`, busy seconds, busy today seconds / count ) only ran with `OSN_PRIMARY=1`; with the default `OSN_PRIMARY=0` the agent never reported `osn_activity`, so the dashboard showed no busy time. It now runs whenever the osn metrics endpoint answers, independent of `OSN_PRIMARY` ( that setting still only decides where the GPU / CPU / memory stats come from ). New log lines `[Telemetry] osn busy: started ( N time(s) today, S s busy so far )` / `... ended ...`, and the folder of the busy file ( `/var/lib/rigcontrol` ) is created if missing before it is written. Changed in `rigcontrol_telemetry.sh`, `rigcontrol_telemetry-exclude.sh` and `copy-paste-update.sh`.

**Why:** reported - no busy today time shown.

**Verified:** the busy tracker run with a simulated sample sequence ( idle, 3 busy samples, idle, 1 busy sample, idle: busy seconds and count as expected, the start / end lines printed, the file written ); embedded python compiles in all three files, `bash -n`. Not run against a real osn: a busy spell that is seen in only one telemetry sample counts as 1 time with 0 s ( the busy seconds are the time between busy samples ), so spells shorter than the telemetry interval show a count but little or no time. Needs the agent update ( regular agent update ) and an agent restart; the watchdog needs a restart too to use the new telemetry.

## Worker list: container uptime in brackets after the name ( Efficiency column )

**What:** when the Efficiency column shows the docker container name ( containers running, no miner stats ) the container's uptime follows in brackets after a space, for example `ubuntu_24 (2h 5m) +1`; no brackets when the uptime is not known. The hover text lists every container the same way. Uses the same uptime format as the container details.

**Why:** requested.

**Verified:** `node --check`; the format function checked with values ( 90 s -> `1m`, 7500 s -> `2h 5m`, 200000 s -> `2d 7h`, missing -> no brackets ). Not seen in a browser.

## Flightsheets: Advanced group note reworded

**What:** the note at the bottom of the Advanced group now reads "* MINER_START_STOP false - no miner start, stops for this flightsheet" ( was "* MINER_START_STOP false to use oc control only for this fs" ).

**Why:** requested.

**Verified:** text only. Not seen in a browser.

## Miner-control README: "run oc control only" described

**What:** the Miner-control README intro now describes the three parts ( miner, oc, custom scripts; each alone or combined ) and the "run oc control only" option, set in the conf ( `--miner-start-stop false --oc-algo NAME`, optional `--reset-oc true` ) or per flightsheet ( Advanced group: `MINER_START_STOP` false + `OC_ALGO`, no miner needed ), with an example command.

**Why:** requested.

**Verified:** text only; the example command was accepted by `install.sh --dry-run`. Not run on a worker.

## Flightsheets: warning when saving / sending without a miner and without MINER_START_STOP false

**What:** Save and Send ( the flightsheet window ) show a confirm popup when no miner is selected, `MINER_START_STOP` is not `false` and the flightsheet has other settings ( for example Advanced ones ): "No miner is selected and MINER_START_STOP is not set to false ... Continue anyway?". Cancel stops the save / send, OK goes on. No popup with a miner selected or with `MINER_START_STOP` false; an entirely empty flightsheet still gets the existing empty message. Sending several saved flightsheets from the list is not checked.

**Why:** requested - without a miner the worker's miner-control stops with "MINER not set" unless `MINER_START_STOP` is false.

**Verified:** headless DOM ( jsdom ): popup on Save and on Send with no miner and start / stop on ( conf ); Cancel does not save, OK proceeds to the save request; no popup with start / stop false or with a miner set; `node --check`. Not run in a real browser.

## Flightsheets / miner-control: no miner needed when MINER_START_STOP is false

**What:** a flightsheet with the `MINER_START_STOP` dropdown on `false` counts as real content without a miner: it is included when saving / sending ( the raw content is built, the Restart / Enable / Disable boxes are enabled ). On the rig `lib/02-load_configs.sh` ( and its copy in `write-script-files.sh` ) no longer stops with "MINER not set" when no miner is selected and `MC_MINER_START_STOP` ( or the conf `MINER_START_STOP` ) is `false`; `miner-control.sh` skips building the miner start command then. With `true` ( or `( conf )` = true ) and no miner the behavior is as before.

**Why:** requested - oc-only / custom-script-only flightsheets.

**Verified:** headless DOM ( jsdom, real index.html + app.js ): no miner + `MINER_START_STOP` false: the finalized raw content and the save entries include the advanced settings, the Restart / Enable / Disable boxes are enabled; with ( conf ) they stay disabled; per service tab ( GPU / CPU / AUX ) the advanced values are kept separately and restored when switching back. Rig side: the real `miner-control.sh` ran in the sandbox ( stub sudo, temp folder ) with a flightsheet without a miner and `mc_miner_start_stop` "false" plus start / stop scripts: no error, the start script ran, no miner start, the stop script ran at service stop. Not run in a real browser, not with real containers or GPUs. Needs the server update + Ctrl+F5, the rig scripts updated on the worker ( `write-script-files.sh` ) and the miner-control update.

## Flightsheets: Apply in the miner config window no longer wipes the raw content without a miner

**What:** with no miner selected, `Apply` in the miner configuration window ( and the other places that rebuild the raw content from the fields ) emptied the raw content, even though the fields still held values ( for example the Advanced group ). The raw content is now rebuilt when a miner is selected or any other field has a value ( Advanced boxes / dropdowns, algo, pool, wallet, template, pass, args, coin, version ); it is only emptied when everything is empty ( as before ). Save / send still skip a slot without a miner.

**Why:** reported - miner start / stop may not be used, so a missing miner must not drop the Advanced settings.

**Verified:** reproduced and checked in a headless DOM ( jsdom, the real index.html + app.js, stubbed network ): no miner + advanced values, Apply: before the fix raw emptied, after the fix kept; with a miner selected nothing changed ( edit fields in the window, tick APPLY_OC / RESET_OC, switch tabs, Apply, Cancel, paste raw content ); everything empty: raw empty as before; `node --check`. Not run in a real browser.

## Flightsheets: ENGINE first on the top line

**What:** the `ENGINE` dropdown is now the first box of the Advanced group's top line ( `ENGINE`, `ALWAYS_LOGS`, `SCREEN_SESSION` ); the next line starts with `MINER_START_STOP`.

**Why:** requested.

**Verified:** `node --check`; the ids appear once, in that order. Not seen in a browser.

## Flightsheets: START_SCRIPT and STOP_SCRIPT boxes

**What:** a new line in the Advanced group, below the container / image boxes ( and the starts-with line ), with `START_SCRIPT` and `STOP_SCRIPT` boxes. Saved as `mc_start_script`, `mc_stop_script`; rig keys `MC_START_SCRIPT`, `MC_STOP_SCRIPT`. `miner-control.sh` replaces the conf `START_SCRIPT` / `STOP_SCRIPT` when filled ( absolute path, letters digits . _ @ : + - / only, else logged and skipped ). The watchdog flightsheet view lists them.

**Why:** requested.

**Verified:** `node --check`, `bash -n`, embedded rig script copies identical, `get_rig_conf` returns the keys, the override code with stub values ( good path set, relative path skipped, empty keeps the conf value ). Not run: the dashboard in a browser ( new line not seen ), a real apply on a worker. Same updates as the previous flightsheet entries ( server + Ctrl+F5, rig scripts, miner-control update + restart ).

## Miner-control: custom start / stop scripts ( START_SCRIPT, STOP_SCRIPT )

**What:** two new settings in `miner-control.sh`, `install.sh` ( `--start-script PATH`, `--stop-script PATH`, absolute paths, default empty = off ), the conf template ( after `RESET_POWER_LIMIT`, with descriptions ), the README and the Docs tab table. `START_SCRIPT` runs ( with bash, `MINER_CONTROL_EVENT=start` ) when the miner would start, before the OC profile and the miner start, once per start spell; `STOP_SCRIPT` runs after the miner stop and the OC reset, once per stop spell, also once when miner-control starts with nothing to start yet and at service stop. Both also run with `MINER_START_STOP=false` and without `OC_ALGO` ( scripts only ). 60 s limit ( `timeout` ), a missing script, an error or a timeout is logged and miner-control carries on. Flightsheet boxes: see the next entry up.

**Why:** requested.

**Verified:** the start / stop wrappers with stub scripts: miner on ( start script, then miner start; repeated start does not rerun it; stop script after miner stop; once per spell ), scripts only ( no miner, no OC ), missing script ( skipped ), both empty ( unchanged ), timeout ( shortened to 2 s ); `install.sh` ( values written, kept by a later update, relative path / bad characters refused, empty resets, conf loads, setting and description order equal ); `bash -n`. Not run on a worker with real containers. Update with the Miner-control `install.sh`, then restart the service.

## Flightsheets: OC_ALGO box before RESET_OC_ON_IDLE

**What:** in the Advanced group the order is now `ENGINE`, `MINER_START_STOP`, `OC_ALGO`, `RESET_OC_ON_IDLE`, `RESET_POWER_LIMIT` ( the key order and the watchdog view follow ).

**Why:** requested.

**Verified:** `node --check`; the ids appear once, in that order. Not seen in a browser.

## Flightsheets: note at the bottom of the Advanced group

**What:** a note at the bottom of the Advanced group: "* MINER_START_STOP false to use oc control only for this fs".

**Why:** requested.

**Verified:** markup only ( the note is the last line inside the group ). Not seen in a browser.

## Flightsheets: Advanced group title

**What:** the group title is now "Advanced - applies only for this flightsheet, (conf) use current miner-control.conf values" ( was "Advanced - over rides miner-control.conf" ).

**Why:** requested.

**Verified:** text only. Not seen in a browser.

## Flightsheets: ALWAYS_LOGS, SCREEN_SESSION and the starts-with lists

**What:** the Advanced group got a new first line with `ALWAYS_LOGS` and `SCREEN_SESSION` dropdowns ( `( conf )` / true / false ) and a new line below the container / image boxes with `IGNORE_CONTAINER_STARTS_WITH`, `IGNORE_IMAGE_STARTS_WITH`, `TARGET_CONTAINER_STARTS_WITH`, `TARGET_IMAGE_STARTS_WITH` ( the starts-with lists of the chosen ENGINE ). Saved as `mc_always_logs`, `mc_screen_session`, `ignore_container_starts_with`, `ignore_image_starts_with`, `target_container_starts_with`, `target_image_starts_with`; rig keys `MC_ALWAYS_LOGS`, `MC_SCREEN_SESSION` and the four uppercase names. `miner-control.sh` applies them like the other overrides ( bad values logged and skipped ).

**Why:** requested.

**Verified:** `node --check`, `bash -n`, embedded rig script copies identical, `get_rig_conf` returns the new keys, the override code with stub values ( lists replaced, true / false accepted, wrong value skipped ). Not run: the dashboard in a browser ( new lines not seen ), a real apply on a worker. Still not in the flightsheet: the timing / log settings ( `IDLE_CONFIRM_LOOPS`, `IDLE_CHECK_INTERVAL`, `STOP_EVENT_DELAY`, `MAX_LOG_BYTES`, `LOG_CHECK_INTERVAL` ) and the other engine's lists. Same updates as the previous entries.

## Flightsheets: To clipboard and COIN moved into the Advanced group

**What:** the `To clipboard` button and the `COIN` box moved from the first fields row to a new last row of the Advanced group ( below the container / image boxes ). Same elements, same ids and handlers; the SSL / TLS / OC / service checkboxes stay where they were.

**Why:** requested.

**Verified:** each id appears once, inside the group; `node --check`. Not seen in a browser. Note: the group is hidden by default, so COIN and To clipboard are only visible while it is open.

## Flightsheets: custom miner url button moved after Apply to

**What:** the "Edit selected custom miner url(s)/name(s)" button ( link icon ) moved from the coin row to the toolbar row, right after the Apply to dropdown. Same button, same click handler.

**Why:** requested.

**Verified:** the button id appears once, in the toolbar row after the Apply to group; its click handler is bound by id. Not seen in a browser ( position / alignment ).

## Flightsheets: Advanced group note removed

**What:** removed the note "Un-set settings use the current miner-control.conf settings." from the top of the Advanced group.

**Why:** requested.

**Verified:** markup only ( the line is gone ). Not seen in a browser.

## Flightsheets: one ENGINE dropdown ( conf / docker / podman ) instead of DOCKER, PODMAN and LISTS: PODMAN

**What:** the `DOCKER` and `PODMAN` dropdowns and the `LISTS: PODMAN` checkbox are replaced by one `ENGINE` dropdown: `( conf )`, `docker` or `podman`. Saved as `mc_engine` ( `target_podman`, `mc_docker`, `mc_podman` are gone, they were never released ); rig key `MC_ENGINE`. In `miner-control.sh`: `docker` = `DOCKER=true`, `PODMAN=false`; `podman` the other way round; `( conf )` keeps the conf values. The four container / image boxes set the lists of the chosen engine ( with `( conf )`: podman only when just PODMAN is on in the conf, otherwise docker ). The `PODMAN_DOCKER` box shows while `podman` is selected ( applied when the engine is podman ).

**Why:** requested.

**Verified:** `node --check`, `bash -n`, embedded rig script copies identical, the engine logic with stub values ( ( conf ) with docker, podman, only podman on; docker; podman + PODMAN_DOCKER; wrong value ignored ). Not run: the dashboard in a browser ( the `:has()` show / hide of the PODMAN_DOCKER box not seen ), a real apply on a worker. Same updates as the previous entries.

## Flightsheets: miner-control true / false and OC settings on the first line of the Advanced group

**What:** a new first line in the Advanced group: dropdowns `DOCKER`, `PODMAN`, `MINER_START_STOP`, `RESET_OC_ON_IDLE` ( `( conf )` / true / false ) and boxes `OC_ALGO`, `RESET_POWER_LIMIT`. Saved as `mc_docker`, `mc_podman`, `mc_miner_start_stop`, `mc_reset_oc_on_idle`, `mc_oc_algo`, `mc_reset_power_limit` ( only when set ); rig keys `MC_*`. `miner-control.sh` replaces the setting of the same name when filled ( true / false only, `OC_ALGO` letters digits . _ -, `RESET_POWER_LIMIT` a whole number; wrong values logged and skipped ). The container watching list ( `CTRS` ) is now built after the flightsheet is read, so `DOCKER` / `PODMAN` take effect. The old checkbox is now `LISTS: PODMAN` ( which engine's lists the four container / image boxes set ).

**Why:** requested.

**Verified:** `node --check`, `bash -n`, embedded rig script copies identical, `get_rig_conf` returns the `MC_*` keys, the override code with stub values ( set, wrong value skipped, empty keeps the conf value, `CTRS` follows DOCKER / PODMAN ). Not run: the dashboard in a browser ( layout / dropdown widths not seen ), a real apply and restart on a worker. Same updates as the previous entries.

## Flightsheets: the container / image boxes in a collapsible "Advanced" group

**What:** the PODMAN checkbox, PODMAN_DOCKER and the four container / image boxes are inside a titled group "Advanced - over rides miner-control.conf", hidden by default. A separator line with "Advanced" in the middle and a down arrow on each side of it ( above the group ) shows it; both arrows turn into up arrows and a click hides it again. Also works with Enter / Space. Values in the hidden boxes are still saved and applied; the group stays as the user left it while the page is open.

**Why:** requested.

**Verified:** `node --check`, the markup structure ( group wraps the row, toggle before it ). Not run: the dashboard in a browser ( styling, arrow, show / hide not seen ).

## Flightsheets: container box before image box

**What:** the four boxes are now ordered `IGNORE_CONTAINER`, `IGNORE_IMAGE`, `TARGET_CONTAINER`, `TARGET_IMAGE` ( container first for each pair ); the watchdog flightsheet view and the README follow.

**Why:** requested.

**Verified:** `node --check`; the order of the ids in the HTML row checked. Not seen in a browser.

## Flightsheets: PODMAN_DOCKER box, even box widths

**What:** with `PODMAN` checked a `PODMAN_DOCKER` box shows right of the checkbox ( the docker container that runs podman inside, saved as `podman_docker`, rig key `PODMAN_DOCKER` ); `miner-control.sh` then sets `PODMAN_IN_DOCKER_CONTAINER` from it ( empty = the conf value, bad characters logged and skipped ). The boxes on that line share the width evenly ( the PODMAN_DOCKER box is hidden with CSS `:has()` while unchecked ). In `miner-control.sh` the "podman / docker installed" check and the init echo lines moved below the flightsheet override so they use the flightsheet's name.

**Why:** requested.

**Verified:** `node --check`, `bash -n`, embedded rig script copies identical, `get_rig_conf` returns `PODMAN_DOCKER`; the override snippet with stub values ( podman checked + name: set; unchecked: conf value kept; bad name: skipped; empty: conf value ). Not run: the dashboard in a browser ( widths / show-hide not seen ), a real apply on a worker. The podman engine must still be on in the miner-control conf. Same updates as the previous entries.

## Flightsheets: container boxes on their own line, PODMAN toggle

**What:** the four boxes ( `IGNORE_IMAGE`, `IGNORE_CONTAINER`, `TARGET_IMAGE`, `TARGET_CONTAINER` ) moved to their own line above `To clipboard`, with a `PODMAN` checkbox in front ( unchecked = docker lists, default ). Saved as `target_podman: "true"` ( key removed when unchecked ); the rig scripts read it as `TARGET_PODMAN` and `miner-control.sh` then replaces the `PODMAN_*` lists instead of the `DOCKER_*` ones. The watchdog flightsheet view lists "Podman lists" among the options.

**Why:** requested.

**Verified:** `node --check`, `bash -n`, embedded rig script copies identical, `get_rig_conf` returns `TARGET_PODMAN` ( true / empty ), the override function picks `PODMAN_WATCH_IMAGES` with `TARGET_PODMAN=true` and leaves the docker list. Not run: the dashboard in a browser ( layout of the new line not seen ), a real apply on a worker. Same updates as the previous entry ( server + Ctrl+F5, rig scripts, miner-control ).

## Flightsheets: TARGET_CONTAINER, IGNORE_IMAGE, IGNORE_CONTAINER ( override the miner-control lists )

**What:** the flightsheet window has `IGNORE_IMAGE`, `IGNORE_CONTAINER` ( left of `TARGET_IMAGE` ), `TARGET_IMAGE` and `TARGET_CONTAINER` ( renamed from `TARGET_NAME` ). Saved as `ignore_image`, `ignore_container`, `target_image`, `target_container`; an old `target_name` is read as `target_container` and dropped on the next save, a cleared box now removes its key. The rig scripts ( `lib/00-get_rig_conf.sh`, `lib/02-load_configs.sh` and their copies in `write-script-files.sh`, the conf converters, `migrate_flightsheets_to_json.py` ) read the new keys ( `TARGET_NAME` fallback ). `miner-control.sh` replaces `DOCKER_WATCH_IMAGES`, `DOCKER_WATCH_CONTAINERS`, `DOCKER_IGNORED_IMAGES`, `DOCKER_IGNORED_CONTAINERS` with the filled boxes ( comma lists, same characters as the flags, a bad value is logged and skipped ), docker only. Worker list / watchdog flightsheet view shows the new fields.

**Why:** requested, to match the miner-control names and let a flightsheet change the lists. Done by reading the flightsheet when miner-control starts instead of a systemd drop-in; it needs no extra files, and nothing is restarted automatically ( restart stays the flightsheet's Restart option ).

**Verified:** `node --check`, `bash -n`, `py_compile`; rig side `get_rig_conf` on a test flightsheet file ( new keys; old `target_name` read as `TARGET_CONTAINER` ); the override function with stub lists ( replace when filled, keep when empty, bad value skipped ); embedded copies in `write-script-files.sh` identical to the lib files. Not run: the dashboard in a browser, a real apply / restart on a worker. Needs the server update + Ctrl+F5, the rig scripts updated on the worker, and the miner-control update.

## Miner-control README: list values

**What:** new "List values" section in the Miner-control README: comma separated names without spaces, quotes on the command line and in the conf, allowed characters, one matching name per list is enough, container list + image list must both match.

**Why:** requested.

**Verified:** text only, checked against `install.sh` ( the character check and the conf writer ) and the watch matching tested earlier.

## Miner-control: conf file sorted ( settings on top, descriptions at the bottom )

**What:** `miner-control.conf` ( written by `install.sh`, and the static `miner-control.conf.sh` template ) now lists all settings together at the top, in the same order as the flag table ( README / Docs tab ), and all descriptions at the bottom in that same order, each with its flag name. Only comments and the order changed, no setting changed. An update ( `install.sh` ) rewrites the existing conf in the new order and keeps its values.

**Why:** requested.

**Verified:** an old-format conf with custom values ( `OC_ALGO`, `IDLE_CONFIRM_LOOPS`, a watch image ) updated with stub `sudo`: rewritten in the new order, values kept, the conf loads in a shell, the description order equals the setting order ( 30 each ); same order check on the static template; `bash -n`. Not run on a worker.

## Miner-control: Clore idle job ( watch container + image ) example

**What:** new example install command in the Miner-control README and the Docs tab ( Settings ): `--docker-watch-containers ubuntu_24 --docker-watch-images clore_idle_job` ( both lists ).

**Behavior change:** in watch mode, when a container list and an image list are both supplied ( contains or starts-with ), a container is watched only when its name **and** its image match; with only one kind supplied that one decides ( as before ). Before, either match was enough. Tested the matching function with stub names ( both lists: only name + image match; containers only; images only ). Not run with real containers.

**Why:** requested. The container / image names are only examples ( `ubuntu_24`, `clore_idle_job` ), not confirmed on a real Clore rig.

**Verified:** the command is the installer's existing watch flag; `--dry-run` accepted it. Not run on a Clore host; Docs tab block not seen in a browser.

## Miner-control: reset the overclock when nothing is applied ( RESET_OC_ON_IDLE )

**What:** new setting `RESET_OC_ON_IDLE` ( `install.sh --reset-oc true|false`, default `false` ) in `miner-control.sh`, `install.sh`, the conf template, the README and the Docs tab table. When `true`, `/usr/local/bin/gpu_reset_poststop.sh` runs when the miner is stopped ( also when the miner's own `RESET_OC` is off, never twice ) and, with `MINER_START_STOP=false`, when the overclock profile ( `OC_ALGO` ) ends. `false` = only the miner's own `RESET_OC` decides, as before.

Also `RESET_POWER_LIMIT` ( `--reset-power-limit WATTS`, whole number, default empty = the miner's own `POWER_LIMIT` ): the power limit sent with the reset ( `gpu_reset_poststop.sh <watts>` ), used whenever `RESET_OC_ON_IDLE` is `true` ( also for the miner's own `RESET_OC` reset ). Verified: the choice of value for all flag / value combinations, installer dry-run ( set, default, non-number refused ), `bash -n`.

**Why:** requested - a miner-control flag to reset the clocks when nothing is mining / no overclock is applied.

**Verified:** the stop wrapper for all 16 combinations of start / stop, `RESET_OC`, the new flag and "profile applied" ( one reset at most, none when nothing was applied in OC-only mode ); `install.sh --dry-run` output ( default false, `--reset-oc true` written ), bad value refused; `bash -n` on the three scripts. Not run on a worker with a real GPU or containers.

## Miner-control: overclock profile without starting the miner ( OC_ALGO, MINER_START_STOP )

**What:** two new settings in `miner-control.sh`, `install.sh` ( `--miner-start-stop true|false`, `--oc-algo NAME` ), the conf template, the Miner-control README and the Docs tab table.
* `MINER_START_STOP` ( default `true` ): `true` = the miner is started / stopped with the containers, as before. `false` = miner-control never starts or stops the miner ( something else runs it ).
* `OC_ALGO` ( default empty = off ): when set, `gpu_apply_ocs.sh <OC_ALGO>` runs whenever the miner would start ( idle mining: no container left, watch lists: a watched container ), with or without miner start / stop. With the miner on and the flightsheet's Apply OC on, the miner start applies this algo instead of the miner's own algo ( both start paths ); with Apply OC off it is applied just before the miner start. With `MINER_START_STOP=false` it is applied once per start spell and, when `RESET_OC` is on, `gpu_reset_poststop.sh` runs once when it would stop. The container events, watch lists and idle checks work the same, only the miner start / stop is skipped; the no-container restart loop does not restart a miner that is not managed.

**Why:** requested - containers ( OctaSpace idle jobs and the like ) may bring their own miner, the rig then only needs its overclock applied.

**Verified:** the new start / stop wrappers run in bash with stub scripts: default ( nothing changes ), OC_ALGO with Apply OC off ( apply, then start ), with Apply OC on ( start only, it applies it itself ), `MINER_START_STOP=false` ( apply once, no repeat, reset once with RESET_OC, nothing without OC_ALGO ), and the real apply / reset calls with the paths pointed to a temp folder ( `apply-script: pearlhash`, `reset-script: 150`, never a miner start ); `install.sh`: defaults written ( true / empty ), values written, kept by a later update, bad values refused, empty value = default again, the conf loads in a shell. Not run on a worker with real containers. The worker needs the miner-control update ( `install.sh`, keeps its conf values ) and a service restart.

## Miner-control: container and image lists match by keyword, or by start of the name

**What:** the four container / image lists per engine ( `DOCKER_` / `PODMAN_` `IGNORED_IMAGES`, `IGNORED_CONTAINERS`, `WATCH_CONTAINERS`, `WATCH_IMAGES` ) in `miner-control.sh` are now **contains** lists: a keyword anywhere in the image or container name, without case ( before: image and ignored-container lists were prefixes, the watch container list an exact name ). Each has a **starts with** twin with the suffix `_STARTS_WITH` ( `DOCKER_WATCH_IMAGES_STARTS_WITH` ... ), flags `--docker-watch-images-starts-with` and so on ( 8 new flags ), also without case. Both kinds can be used together, a match in either counts. New helpers `_kw_match` and `_sw_match`, an empty value never matches; the new lists exist as empty arrays when a conf does not have them, and they count for the watch mode ( any list filled = watch mode ). `install.sh` ( flags, conf template, keeps the values of an existing conf ), `miner-control.conf.sh`, the Miner-control README ( both kinds explained ) and the Docs tab table were updated. The archived Docker-Events scripts are not changed.

**Why:** requested - keyword matching to cover every naming ( registry paths, tags, numbered job names ), and a starts-with list for peace of mind.

**Verified:** the match functions run in bash with `set -u` and empty lists ( contains mid-name matches, starts-with mid-name does not, container and image, watch mode and ignored ); `install.sh --dry-run` writes the new lists, a second run with another option keeps them, and the written conf loads in a shell; `bash -n` on the three scripts. Not run against real containers. A short contains keyword matches more than the old prefix did ( a watch container `app` also matches `myapp-2` ). The worker needs the miner-control update ( `install.sh`, which keeps its conf values ) and a service restart.

## Logs / Config: list order

**What:** the type dropdown of the Logs / Config window now starts with Agent conf and Agent log, then Miner-control conf, then Watchdog conf and Watchdog log; the other entries follow in their old order ( CPU / GPU / AUX logs and confs, fan curve, overclock script ... ).

**Why:** requested - the agent, miner-control and watchdog entries are the ones used most.

**Verified:** option list compared before and after ( same 25 entries ), the default ( GPU log ) and the saved choice code do not depend on the order. Not seen in a browser.

## WD Text Active follows the worker name hover colour, with a reset

**What:** the default of the WD Text "Active" colour ( the worker name while the watchdog is active ) is now the theme's worker name mouse over colour ( `--rig-row-not-selected-has-rig-name-hover-rig-name-text` ) instead of a fixed yellow, until it is changed with the picker. A new ✕ button next to the Active picker removes the changed colour again ( same reset as the other colour overrides ) so it follows the theme's mouse over colour again. The button sits inside a `color-picker-input-wrap` like the other ✕ buttons, outside it the css had nothing to place it against and it was not shown. The watchdog toggle button text keeps its own default ( yellow, its own picker ), it no longer follows this colour.

**Why:** requested - the default should come from the theme instead of a fixed colour.

**Verified:** `node --check` passes, the css variable chain and the existing clear / reset code read through. Not seen in a browser. A theme that was saved with a WD Text Active colour keeps that colour, press ✕ to drop it. Because of the hover rule the name already used this colour while hovered.

## Fix: WD Text colours ( Active / Paused ) did not apply to the worker name

**What:** the worker-name colours for a running watchdog ( Active ) and a paused / standing down one ( Paused ) are now set with the selector `.rig-row .rig-name.rig-name-watchdog-active` / `-standby`, so they win over `.rig-row .rig-name { color: #c9d1d9 }`.

**Why:** that general rule is later in the stylesheet and has the same weight as the old selector `.rig-name.rig-name-watchdog-active`, so on a row that is not selected the grey-white colour won and the chosen WD Text colour never showed ( selected rows were not affected ).

**Verified:** selector weights compared by reading the css ( 0,3,0 against 0,2,0 ). Not seen in a browser.

## Agent and watchdog share one telemetry collection

**What:** `collect_full_stats()` ( in `rigcontrol_telemetry.sh`, `-exclude.sh` and `copy-paste-update.sh` ) now takes a file lock ( `/run/rigcontrol/telemetry_share.lock` ) and reuses the last collection ( `/run/rigcontrol/telemetry_share.json` ) when it is newer than `TELEMETRY_SHARE_SECONDS` ( agent conf, default 5, 0 = off ) and was collected for the same telemetry groups. Otherwise it collects, writes the file ( atomically ) and releases the lock. The agent and the watchdog are separate processes that both collect, so only one of them runs `nvidia-smi`, docker and the miner API reads at a time, and the second one waits for the lock and takes the result. If the lock cannot be taken within 15 s, or `/run/rigcontrol` can not be used, it collects on its own as before. Each call logs one line, in the agent and in the watchdog journal: `[Telemetry] share: using the shared collection ( 1.2s old, collected by pid N, nothing collected here )`, `[Telemetry] share: collected here and wrote the shared collection ( pid N, reused for 5s )`, or `share: lock busy for 15s - collecting without it, not shared`.

**Why:** two services running the GPU tools at the same moment can make a call slow enough to hit the 5 s timeout, which blocks that tool for that process until restart.

**Verified:** wrapper tested in the sandbox with a stub collector: reuse inside the window, a different group set collects again, expiry after 5 s, 0 = off, and two processes started together made one collection ( the second took its result ); `bash -n` and compile of the embedded python pass in all three files, the wrapper is identical in all three. Not run on a worker. When the dashboard hides columns the agent asks for fewer groups than the watchdog, those two do not share, each collects ( still one at a time ). A reused result carries the timestamp of the collection. The conf key is in the agent conf templates ( `rigcontrol-agent-local.sh`, the dashboard's example conf, `rebuild-agent-conf.sh` ); an existing conf without it uses 5. Needs the agent update, then restart the agent and the watchdog.

## Worker list: docker container and image when there are no miner stats

**What:** when a worker has docker containers running but no miner reports stats ( no hashrate entry in the Miner column ), the Efficiency column shows the container name and the Miner column its image name ( `name +N` when there are more, the full list in the tooltip ). With miner stats the columns are as before, and workers marked "Excluded from totals" always show them as before.

**Why:** a miner inside a container ( OctaSpace idle jobs ) with no readable stats left both cells empty.

**Verified:** `node --check` passes, condition read against the row code ( `rowMinerSummary` empty and a container list ). Not seen in a browser. The first container in the list is shown first, a rig with other running containers ( such as the osn ones ) shows those as well when no miner reports.

## update-service-names.sh: no watchdog restart

**What:** with `--restart` the script restarts only the agent now, it no longer restarts the watchdog service when it is active.

**Why:** the watchdog is not assumed to be running or to need a restart. It reads the service names from the agent conf on every check, so it picks up the renamed values by itself.

**Verified:** `bash -n` passes; the other lines of the script are unchanged. Not run on a worker.

## Important update note: no restart line

**What:** the `sudo systemctl restart rigcontrol_watchdog.service` line is removed from the watchdog code block in the Dec 11 entry of `IMPORTANT-UPDATES.md`, and "then restart it" from the sentence above it. The inline mention in `watchdog/README.md` ( "After an update restart it ..." ) is removed as well, and the restart hint in the message the service script prints: the watchdog is not assumed to be running.

**Why:** the installer already reloads the service, the block only needs the `--clean` command.

**Verified:** text only.

## Send Cmd: sending from History switches to the Send tab

**What:** sending a command from the History tab of the Send Cmd window ( Send / Clear & Send ) now switches to the Send tab, where the reply output is.

**Why:** the output box is on the Send tab, a history send showed nothing.

**Verified:** `node --check` passes; one added line in `submitCmd`, which every send button goes through. Not tried in a browser.

## Watchdog Mining tab: pause note updated

**What:** the note at the top of the Mining tab now says: checks pause when no miner-control service is active or when a docker container runs that no Docker row matches, only the Docker rows are checked while a matching container runs, and after that container is gone checks stay paused until a miner-control service is restarted, then resume after the settle wait.

**Why:** the old text said any running container pauses the checks, which is no longer true with Docker rows and the pause on a gone container.

**Verified:** text only, compared with `run_one_cycle`. Not seen in a browser.

## Watchdog tabs: Mining first

**What:** the Mining tab is now the first tab and the one shown when the Watchdog tab opens ( Logs second ), and in the enable / check interval row the Mining Watchdog group comes before the Log Watcher group ( back to the original order ).

**Why:** the mining watchdog is the one used most.

**Verified:** markup order and the active / hidden classes compared by reading; the tab switch code is by `data-tab-panel`, unchanged. Not seen in a browser.

## Log watcher: warning when a watched log is not written to

**What:** new global `LOG_WATCHER_STALE_SECONDS "300"` ( 0 = off, missing = 300 ) in the watchdog conf, with a "Stale Log (s)" field in a Global Settings box at the top of the Logs tab. When a watched slot's log file has not been written to for that long while the slot's miner service ( cpu / gpu / aux ) is active, the watchdog logs `[log-watcher] <slot>: <path> not written to for Ns ( limit Ls ) - warning only` and sends a red Action output line. Warning only: no restart, email or other action, and not a Status Log event. Once per stale spell, `... is being written to again` when it recovers. Works with the log watcher enabled and a slot selected, also when there are no terms. The installer merge adds the line to existing confs and the sample conf lists it.

**Why:** a miner that stopped writing its log ( hung ) was not noticed by the log terms, there is nothing to match.

**Verified:** simulated ( fresh, stale, no repeat, written again, service off, limit 0 ); `.sh` copy identical, compile / `bash -n` / `node --check` pass. Not run on a real worker or in a browser. The default of 300 s is a guess, a miner that logs rarely needs a larger value.

## Watchdog Mining tab: Global Settings box

**What:** a "Global Settings" group box ( title style of the theme groups ) above When Triggered on the Mining tab, with number fields for No Stats Checks, Miner Settle ( s ) and Docker Settle ( s ) ( `NO_STATS_CHECKS`, `MINER_RESUME_DELAY_SECONDS`, `DOCKER_RESUME_DELAY_SECONDS` ). They are read from the conf when it is loaded, reset to 10 / 30 / 30 by the reset actions, and written into the conf on every change. The hidden values the dashboard kept before are gone.

**Why:** the three new global options had no field, they could only be edited by hand.

**Verified:** `node --check` passes, the conf line regex and the field list checked in node. Not seen in a browser.

## Watchdog: no stats for N checks in a row counts as a fail

**What:** new global `NO_STATS_CHECKS "10"` ( 0 = off, missing = 10 ) in the watchdog conf. A config block that was reporting stats and then has none for that many checks in a row ( the miner API failing, timing out or the miner hung ) gets a FAIL with the reason `no miner stats for N checks in a row`, and then goes through that block's own grace checks, cooldown and actions. It works for plain / `[miner:algo]` rows and for docker rows ( each mode has its own list of blocks that were seen ). Until the limit each missed check logs `[reading] <block>: no stats from the miner (n/N checks)`. A block that never reported since the watchdog started ( or since the last pause, stop or settle delay ) is never failed this way, so a miner without an API is not restarted over and over. The counters start fresh after any skipped cycle ( services stopped, paused, settling, docker without a row ). The installer merge adds the line to existing confs, the sample conf lists it, the Watchdog Mining tab has a field for it in the Global Settings box.

**Why:** a dead miner API made the miner invisible, so no hashrate check could fail and nothing was restarted.

**Verified:** simulated: native ( stats vanish: counted 1 and 2, FAIL at 3, action after the grace checks, cleared when stats come back ) and docker ( same, action at the limit ); `.sh` copy identical, compile / `bash -n` / `node --check` pass. Not run on a real worker. The default of 10 checks is about 5 minutes at the 30 s check interval.

## Settings Docs tab: watchdog clean install

**What:** a "Install the watchdog, clean ( fresh config )" code block with copy button right under "[ FOR EXPERIMENTAL USE, TESTING ]": the installer with `--clean` ( the installer already runs `daemon-reload`, nothing else needed ).

**Why:** the Dec 11 update note tells to run `--clean`, the command is now one click away.

**Verified:** the copy button uses the existing generic `.docs-copy-btn` handler, markup compared with the neighbouring blocks. Not seen in a browser.

## Send Cmd: output is no longer cleared automatically

**What:** the Send Cmd output box is no longer cleared when the window opens ( replies are added below what is there, Clear / Clear All / Clear & Send still clear it ). Every send whose reply goes to Send Cmd ( the Send button, agent update, server update, compare commands, watchdog / flightsheet / overclock copies ) clears it once, when the send starts, after the worker check; the replies of each worker are then added one after the other.

**Why:** opening Send Cmd wiped the detailed reply that "Open Send Cmd to see the detailed reply" points to.

**Verified:** `node --check` passes, no other code clears the box. Not tried in a browser.

## Watchdog saved list: column order

**What:** the saved profile list columns are now Watchdog Profile Name, Apply To, Logs, Slots, Mining, Miner, Algo ( header, rows, width sync and grid in the same order ).

**Why:** Logs and its Slots belong together, then the mining columns.

**Verified:** `node --check` passes, header / row / grid column order compared in the code. Not seen in a browser.

## Watchdog tab warning text

**What:** the popup shown when the Watchdog tab opens now reads "warning still in development !", "testing octaspace container miners (idle jobs) email notify only" and "wd pauses when container no longer exists / rental starts" ( separate lines ).

**Why:** the old text said only "still in development, still very un-tested", the container rows are being tested.

**Verified:** `node --check` passes. Not seen in a browser.

## Important update note: watchdog docker rows

**What:** a Dec 11 entry in `IMPORTANT-UPDATES.md`: watchdog docker / miner rows ( OctaSpace idle jobs, testing ), run the installer with `--clean`, update the server ( Ctrl+F5 ) and the agent, restart the watchdog.

**Why:** the new config columns and options need fresh workers' configs, and the live fail lines need the server.

**Verified:** text only, the two server README anchors and the agent README anchor checked to exist.

## Watchdog: failing checks shown live in Action output

**What:** each failing mining check below the grace limit ( `FAIL (1/3)`, `(2/3)` ... ) is published by the watchdog on `rigcontrol/<rig>/watchdog_log` and both servers push it to the dashboards as an Action output row ( `<rig>: [watchdog] <algo> FAIL (n/m): reasons` ). The server ignores a message whose rig does not match the topic rig. The check that reaches the limit is not sent this way: it already creates a Status Log event ( link row in Action output ), as does every log watcher hit. The send runs in its own thread, so a slow broker never delays a check. These rows flash the Action output border red ( `has-new-fail`, the same 10 s indicator, still off with the existing "indicator off" option ) instead of the accent color; the server marks them with `fail: true` in the notice message.

**Why:** fails before the limit were only in the watchdog journal.

**Verified:** simulated 3 failing cycles ( 2 lines sent, the third left to the alert path ), both servers compile, `.sh` copy identical. Not run against a live broker or dashboard. The broker ACL ( `rigcontrol/%u/#` ) already allows the topic. Needs the watchdog installer + restart, a server update and Ctrl+F5 ( dashboard code and css changed for the red border ). The red border is not checked in a browser.

## Watchdog: resume delay after a miner service restart ( non-docker )

**What:** new global `MINER_RESUME_DELAY_SECONDS "30"` in the watchdog conf ( missing = 30, 0 = no wait ). When a miner-control service ( cpu / gpu / aux ) is started or restarted while the watchdog runs, nothing is checked for that long (`[paused] ... waiting 30s`, then `[check] miner settled - monitoring resumed`). The first cycle after the watchdog starts has no delay, and docker mode is unaffected. Added to existing confs by the installer merge, listed in the sample conf, editable in the Global Settings box of the Mining tab.

**Why:** a freshly started miner reads 0 hashrate for a while, which counted as fails.

**Verified:** simulated cycles ( start -> service restart -> settling -> after delay ): paused, then resumed; `.sh` copy identical, compile / `bash -n` / `node --check` pass. Not run on a real worker.

## Watchdog: pause when the docker container is gone

**What:** when a container that a docker row was watching disappears, the watchdog logs `[docker mode] container gone - monitoring paused ...`, clears the fail counters and checks nothing (`[paused]` line each cycle) until a miner-control service is restarted ( its start time changes ) or a docker row container starts again. After the restart it waits for the miner to settle ( global `DOCKER_RESUME_DELAY_SECONDS "30"` in the watchdog conf, 0 = no wait; added to existing confs by the installer merge; editable in the Global Settings box of the Mining tab ); missing from the conf = 30 s; the sample `watchdog/rigcontrol-watchdog.conf` now lists it with the other global options, then logs `monitoring resumed` and the normal rows apply.

**Why:** without a pause the normal rows were checked right after the container ended, against stale or zero hashrate, which could count fails and restart miners.

**Verified:** simulated cycles ( docker on -> container gone -> still gone -> service restarted ): paused with no fail or trigger, resumed on the restart; `.sh` embedded copy identical to `.py`, `bash -n` and compile pass. Not run on a real worker.

## Agent README contents: link to the watchdog

**What:** a "watchdog" group in the contents of `rigcontrol_agent/README.md` linking to `watchdog/README.md`, which now starts with the install / update command, the start and restart commands, and the `--clean` command ( the old notes about the venv follow ).

**Why:** the watchdog install was not documented or linked anywhere.

**Verified:** the link path ( `../watchdog/README.md` ) checked against the folder layout; text only.

## Watchdog fix: CPU_SERVICE_DEFAULT is not defined

**What:** `CPU_SERVICE_DEFAULT`, `GPU_SERVICE_DEFAULT`, `AUX_SERVICE_DEFAULT` and `FAN_SERVICE` are back in `watchdog/rigcontrol_watchdog.py` ( and its copy in the `.sh` ). The docker row change cut them out together with the old `split_miner_key` function, because they sat between that function and the next `def`. Every mining check ended with `Unexpected error during mining check: name 'CPU_SERVICE_DEFAULT' is not defined`.

**Why:** a mistake in the docker rows change: the lines were removed by an edit that replaced everything up to the next `def`.

**Verified:** the file compared with the previous version of the watchdog, nothing else is missing; pyflakes shows no undefined names; `run_one_cycle` run in the sandbox with a stub for the telemetry module and a config with a docker row and a plain row, in three cases: no container ( plain row checked ), `octa_idle_job_286` running ( only the docker row checked, `[docker] watching ...` logged ), an unrelated container ( skipped, `[docker] running: nginx - no docker row matches them` ). Not run on a worker.

## Watchdog installer: --clean

**What:** `watchdog/rigcontrol_watchdog.sh --clean` starts fresh and overwrites everything, with no backup: the existing `rigcontrol-watchdog.conf` is removed so a new empty config is written ( nothing monitored until a profile is applied from the dashboard ), the saved action counts in `/run/rigcontrol` ( `mining_watchdog_algo_counts.json`, `log_watcher_term_counts.json` ) are removed, and the program and the service file are written new as on every run. The config merge is skipped. Run it with `curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/watchdog/rigcontrol_watchdog.sh | bash -s -- --clean`. Any other option is reported and ignored.

**Why:** a way to throw the old config away without deleting files by hand.

**Verified:** the new block run against a temporary directory with a stub `sudo`: with `--clean` the old config is gone and a new empty one is written, the counts file is gone, no backup file is made; `bash -n`; the python part of the `.sh` is unchanged. Not run on a worker. The venv shared with the agent is not touched, and the service is not restarted: `sudo systemctl restart rigcontrol_watchdog.service` if it is running.

## Watchdog log: current readings every check

**What:** in `rigcontrol_watchdog.py` ( and its copy in the `.sh` ) every mining check now logs the readings: `[reading] GPU 215.3W | wildrig pearlhash 100.20 MH/s | bzminer pearlhash 50.00 MH/s` ( every miner + algo the agent reports, or `no miner stats from the agent` ), and per checked row `[reading] docker=octa_idle_job_:wildrig-ng:pearlhash: 100.20 MH/s (min 1 H/s), GPU 215.3W (min 20W, max off) - ok` ( or `FAIL` ), so the hashrate and watts are visible with their limits for healthy and failing rows alike. `[docker mode] on - container(s) running: ...` and `... off ...` are logged when docker mode starts and ends. Every check in docker mode also logs `[docker] watching octa_idle_job_286 (word 'octa_idle_job_') | other running, not watched: nginx`, and when containers run but no docker row matches them `[docker] running: ... - no docker row matches them, nothing is checked`. The existing `[check] OK` and `[check] ... FAIL` lines are unchanged.

**Why:** a failing check only showed the failed value, and nothing showed the other readings or which row and miner were used.

**Verified:** `format_hashrate` and `_limit_text` run on sample values; the new log lines built from sample data; the `.py` compiles, the `.sh` copy is identical and passes `bash -n`. Not run on a worker. It adds two log lines per check, per row one more, at the mining check interval.

## Watchdog: docker rows matched by container name, with a miner

**What:** the Mining tab table has a Docker column after Miner: a word that is in the name of the container the miner runs in, for example `octa_idle_job_` ( matched anywhere in the name, no case ), blank = not a docker row. The row is written as `[docker=word:algo]`, or `[docker=word:miner:algo]` when the Miner column is filled in as well ( the container can run any miner, so the row can be for one miner in it ). In `rigcontrol_watchdog.py` ( and its copy in the `.sh` ): the running container names come from `docker ps --format {{.Names}}`. While a container whose name has the word of a docker row is running, only the docker rows are checked: the row with a miner first, the row without one for the rest ( the hashrates of that algo are added up, the miner stats are the ones the agent reads from the miner's published API port ), and the "no miner-control service is active" skip is not applied. When no container matches a docker row nothing changes: containers running still means the checks are skipped and the fail counters reset, and the docker rows are ignored while no matching container runs. The saved profile list shows `docker: word miner` in its Miner column and the algorithm alone in Algo.

**Why:** a watchdog for the docker workload ( for example the OctaSpace idle job containers `octa_idle_job_<number>`, which can run any miner ) instead of skipping it.

**Verified:** `split_conf_key`, `active_docker_rows` and `monitored_items` run on sample data ( no container: native rows; `octa_idle_job_286` running: the docker row of the miner takes its algo, the docker row without a miner takes the other miners, hashrates added up; an unrelated container: no docker rows active, so the checks are skipped as before ); the `.py` compiles, the `.sh` copy is identical and passes `bash -n`; `node --check`; the header write / read logic of the dashboard run in node. Not run on a worker or with a real container. The miner's API port has to be published and set for the agent ( api.conf ), GPU watts are 0 when the agent skips GPU stats for containers, so set Min Watts to 0 on docker rows in that case.

## Watchdog install: service in its own script, missing config options added

**What:** `watchdog/rigcontrol_watchdog-service.sh` is new, a `sudo tee` script that writes `rigcontrol_watchdog.service` ( same unit as before ) and runs `daemon-reload`. `watchdog/rigcontrol_watchdog.sh` no longer writes the unit: after the program, the config and the venv it runs the service script, the one next to it when run from a file, otherwise the one on GitHub ( `RIGCONTROL_WATCHDOG_RAW_BASE` changes the location ). When `/etc/rigcontrol/rigcontrol-watchdog.conf` already exists, the installer runs `rigcontrol_watchdog.py --merge-conf`, which adds the options the file does not have yet and keeps every existing line: the global ones ( `MINING_WATCHDOG_ENABLED`, `MINING_INTERVAL_SECONDS`, `LOG_WATCHER_ENABLED`, `LOG_WATCHER_INTERVAL_SECONDS`, `LOG_WATCHER_SLOTS`, `LOG_WATCHER_TERMS` ) and in every `[algo]` / `[miner:algo]` block `MIN_HASHRATE_HS`, `MIN_WATTS_TOTAL`, `MAX_WATTS_TOTAL`, `GRACE_CHECKS`, `COOLDOWN_SECONDS`, `STOP_AFTER_FAILS` and the `ACTION_*` keys, before the block's custom script. The added values are the watchdog's built-in defaults, so how it behaves does not change. The old file is kept as `rigcontrol-watchdog.conf.bak-<time>`.

**Why:** the service file and the install were one script, and an older config never got the options added later ( for example `STOP_AFTER_FAILS`, `ACTION_RESTART_AUX` ).

**Verified:** `merge_conf_text` run on a sample config ( old keys kept, custom scripts with `[ -f ... ]` lines not mistaken for blocks, a second run adds nothing, empty file untouched ); the `.py` compiles, its copy in the `.sh` is identical, both new scripts pass `bash -n`; the service script run with a stub `sudo` ( unit text as before ); the installer end run both from a file and piped ( stub `curl` used for the service script ). Not run on a worker, not run under systemd. The service is still not started or restarted by the install, restart it after an update: `sudo systemctl restart rigcontrol_watchdog.service`.

## Watchdog saved profile list: Miner column

**What:** the saved watchdog profile list has a Miner column before Algo. It shows the miners of the `[miner:algo]` rows of each profile ( `-` when none ). The Algo column and the algo filter now show the algorithm names only, without the `miner:` part. Column width follows the content like the other columns ( `--wd-col-miner` in `static/css/app.css`, header in `static/index.html`, rows and `syncWdListColumnWidths` in `static/js/app.js` ).

**Why:** a profile can have rows for one miner, and the list should show which.

**Verified:** `node --check static/js/app.js`; the header split logic follows the one used for the table and was run in node earlier. Not looked at in a browser.

## Watchdog: Log Watcher before Mining Watchdog in the enable / interval row

**What:** in `static/index.html` the row under the Mining / Logs tabs now reads Enable Log Watcher, its Check Interval, Enable Mining Watchdog, its Check Interval ( was mining first ). Element ids are unchanged.

**Why:** the Logs tab is the first tab, so its settings come first.

**Verified:** the two groups checked in the file, each id appears once; not looked at in a browser.

## Watchdog Mining tab: Miner column before Algorithm

**What:** the per-algorithm table has an optional Miner column ( with a list of the dashboard's miner names ) before Algorithm. A row with a miner is written as `[miner:algo]` in `rigcontrol-watchdog.conf`, a row without one stays `[algo]` as before. On the worker ( `watchdog/rigcontrol_watchdog.py` and its copy in `rigcontrol_watchdog.sh` ), a running miner + algo uses its own `[miner:algo]` block when there is one, and the other hashrates of that algo are added up under the plain `[algo]` block, so nothing is monitored twice. The miner is matched without case, dashes or spaces against the miner stats name, and a longer name matches the shorter stats name ( `wildrig-ng` matches `wildrig`, `T-Rex` matches `trex` ). The Taken count of a miner row is kept under `miner:algo`. The three `wdconfig` number columns in `static/css/app.css` moved one column over. Existing configs and workers without the change keep working: they only see rows without a miner.

**Also:** the Restart checkboxes ( When Triggered and the log watcher term row ) are now ordered CPU, GPU, AUX, Fan.

**Why:** to give a miner its own hashrate / watts thresholds for the same algorithm.

**Verified:** `monitored_items` run on sample data ( specific miner row, plain algo row summing the other miners, no config ); the watchdog `.py` compiles and its copy in the `.sh` is identical and passes `bash -n`; `node --check static/js/app.js`; the header write / read logic run in node. Not run on a worker or in a browser. The miner is the telemetry stats name, so wildrig-multi and wildrig-ng both show as `wildrig` and cannot be told apart. Workers need the new watchdog script to use a miner row, an older watchdog reads `[miner:algo]` as an algorithm name that never matches.

## Miner scripts: worker name no longer upper-cased

**What:** the three lines that turned `x`, `t` and `s` in the host name into `X`, `T` and `S` are commented out in `Miner-scripts/lib/02-load_configs.sh` and in its copy inside `Miner-scripts/write-script-files.sh`. `WORKER_NAME` is now the host name as it is ( `5900x-3-4070tis` stays `5900x-3-4070tis` ). The archived scripts and the description in `rig-confs/README.md` are not changed.

**Why:** the worker name sent to the pool should match the host name, the same as the container images ( `%WORKER_NAME%` = host name ).

**Verified:** `bash -n` on both scripts; the lines checked in the files. Not run on a worker. Rigs have to re-run the install / update of the miner scripts to get the new `/usr/local/bin` copies, and a pool worker name that was upper-cased before shows up as a new worker name.

## bzminer image README: not tested note

**What:** a note at the top of `Miner-scripts/Container-images/bzminer/README.md`: not tested, built from the wildrig-multi example.

**Why:** the bzminer image has not been run as an OctaSpace idle job, unlike the wildrig-ng one.

**Verified:** text only.

## wildrig-ng image README: miner log example

**What:** `Miner-scripts/Container-images/wildrig-ng/README.md` ends with a "Miner log example" section that shows `images/wildrig-ng-worker-name.png`.

**Why:** shows the `%WORKER_NAME%` replacement in a real miner log.

**Verified:** the link path checked against the `/images/...` style used in `Miner-scripts/README.md`. The png itself is not in my copy, it is the file you added to `images/` in your repo, so the image shows only once it is in the repo.

## osn busy timer, daily total and busy count next to osn_activity

**What:** with `OSN_PRIMARY=1` the agent notes when `osn_activity` turns 1 and sends `osn_busy_seconds` ( seconds since then, reset when it goes back to 0 or osn is not reachable ), `osn_busy_today_seconds` ( busy time added up over the worker's local day ) and `osn_busy_count_today` ( how many times it went busy today ). Day, total and count are kept in `/var/lib/rigcontrol/osn_busy_today.json` and reset at the worker's local midnight; a busy flag in the file stops an agent restart during a busy period from counting it twice. The popout's OctaSpace node entry shows `1 - verification / benchmark running hh:mm:ss` and a "busy today" tile `hh:mm:ss (count)`; the worker name tooltip shows the running time. In `rigcontrol_telemetry.sh`, `rigcontrol_telemetry-exclude.sh`, `copy-paste-update.sh` and `static/js/app.js` ( `fmtHms` ).

**Why:** to see how long a verification / benchmark has been running, how much of the day the node was busy and how often.

**Verified:** `fmtHms` run in node; the tracker run with a fake clock ( counts only while busy, count goes up on each 0 to 1, file written, values reloaded after a simulated restart, a restart while busy does not add a count ); embedded python compiles; `bash -n` on the three scripts; `node --check`. Time between two reports is added when the node was busy at both, up to 300 s, so a gap in reports is not counted. Updates on each telemetry report, not every second. Not run on a worker or in a browser.

## Worker panel GPUs tab: driver and CUDA

**What:** the GPU details in the worker panel show "Driver / CUDA" ( was "Driver" ). The driver is the GPU's own `driver_version`, or the host driver ( `host_info` / `osn_info` ) when the GPU stats have none, and the CUDA version comes from the same host details. `rigHostDetails(d)` in `static/js/app.js` also returns `hostInfo` for this.

**Why:** when GPU stats are skipped or osn is the source, the Driver field was empty even though the driver and CUDA are known.

**Verified:** `node --check static/js/app.js`. Not looked at in a browser.

## Worker panel System tab: driver and host details

**What:** the worker panel's System tab has a "Driver / system" section ( "Driver / OctaSpace node" when the worker reports osn ) with NVIDIA driver, CUDA, GPU vendor, OctaSpace node, OS, Arch and Virtualization. The popout and the panel now build these from one function, `rigHostDetails(d)` in `static/js/app.js`, so they always show the same values.

**Why:** the details were only in the worker list popout.

**Verified:** `node --check static/js/app.js`; `rigHostDetails` run in node with sample data ( no osn, with osn, empty ). Not looked at in a browser.

## Local host details for the popout when osn is not used

**What:** the agent sends `host_info` with values read on the worker, once per agent start: `os` ( /etc/os-release ), `arch`, `virt` ( systemd-detect-virt ), `gpu_vendor` ( PCI display devices in sysfs ), `gpu_driver` ( the version in the `NVRM version:` line of /proc/driver/nvidia/version ) and `cuda` ( `cuDriverGetVersion` from libcuda through ctypes, `nvidia-smi` only as a fallback when osn is not the primary source and GPU tools are allowed ). The popout column uses `host_info` and lets `osn_info` values replace them when osn reports them. "OctaSpace node" still needs osn. In `rigcontrol_telemetry.sh`, `rigcontrol_telemetry-exclude.sh`, `copy-paste-update.sh` and `static/js/app.js`.

**Why:** workers without osn showed nothing in the Driver column except the NVIDIA driver. A first version missed the driver and CUDA on a real worker: the driver pattern did not match the `NVRM version:` line and `nvidia-smi` gave no CUDA value there.

**Verified:** `collect_host_info` run in the sandbox ( os, arch, virt ); the driver pattern checked on a `Open Kernel Module for x86_64  595.58.03` line and an older `Kernel Module  550.120` line; embedded python compiles; `node --check static/js/app.js`. Not run on a worker with a GPU, so the libcuda read is untested, and not in a browser.

## IMPORTANT-UPDATES: standing warning above the dated sections

**What:** a note above the dated sections: stop the workers ( miner services ) before making any changes to the mining script files, or a reboot may be necessary to clear an orphaned running miner.

**Why:** changing the scripts while a miner runs can leave it orphaned, and only a reboot clears it. The note is not tied to a date, so it stays when old dated sections are removed.

**Verified:** the file read back; text only.

## Worker list popout: docker and driver tiles and headers match the miner details

**What:** in the popout's dark console scheme (`.docker-popover`) the tiles (`.docker-detail-item`) use `#1c2128` with the `#2a2f36` border and square corners, and the section headers (`.docker-header`) use the popout background `#16191d`. The general `.docker-detail-item` rule is unchanged.

**Why:** the docker and driver / OctaSpace node tiles and the three section headers were a lighter grey than the miner details next to them.

**Verified:** the rules checked in the file; not looked at in a browser.

## Agent update: the agent restarts after the result is sent

**What:** `rigcontrol_agent/install.sh` now restarts the agent itself, at the end, with the pattern `install-certs.sh` already has: from a non terminal ( an update sent from the dashboard ) with `systemd-run` available and the agent already running, `systemd-run --on-active=15 --unit=rigcontrol-agent-restart-$$ systemctl restart rigcontrol-agent.service` schedules the restart 15 seconds later and logs `agent restart scheduled in 15 seconds ...`; from a terminal, on a first install ( service not running ) or without `systemd-run` it restarts at once. To let it, `install.sh` runs `rigcontrol_agent-service.sh` with `RIGCONTROL_SKIP_AGENT_RESTART=1`; the service script ( and its copy in `copy-paste-update.sh` ) skips its own restart when that is set and restarts as before otherwise.

**Why:** the update command runs inside the agent, and the restart at the end of the install killed the agent ( and the install script ) before it could send the result, so on 10 workers the action output showed only the `Updating the agent on 10 workers` line and one or no replies. Now each worker's result ( the per worker `OK` / `failed` line and the `Done` summary ) is sent first and the restart follows.

**Verified:** `bash -n` on the three scripts; the new end block of `install.sh` run with stub `systemctl` / `systemd-run` ( scheduled when not a terminal and running, immediate restart when not running ). Not run under systemd or from the dashboard. The update runs `install.sh` from GitHub, so it takes effect once these files are pushed there.

## Worker list popout: driver and OctaSpace node details in a middle column

**What:** `static/js/app.js`, `static/css/app.css` - the popout has a new middle column ( `pop-driver` ) between Docker and Miners. It holds the NVIDIA driver version ( from the GPU stats, shown also when nothing is mining, falling back to `osn_info.gpu_driver` as `GPU driver` ) and, when the worker sends `osn_info`, `CUDA`, `GPU vendor`, `OctaSpace node` ( version ), `OS`, `Arch` and `Virtualization`; the header says `Driver / OctaSpace node` then. Values are escaped, missing ones are left out and the column is not drawn when there is nothing to show. The `Miners - NVIDIA DRIVER x` header and the `No miners running` text from the previous popout change are gone: the Miners side is `Miners` and only appears when a miner runs.

**Why:** requested.

**Verified:** `node --check`; read back. Not looked at in a browser; the column width ( min 220px ) and the three-column layout on a narrow window are unchecked.

## osn_info values in the telemetry

**What:** whenever osn is reachable ( not only with `OSN_PRIMARY=1` ) the agent sends `osn_info` in the stats: `version`, `os`, `arch`, `virt`, `gpu_vendor`, `gpu_driver` and `cuda`, the labels of osn's `osn_info` metric ( e.g. `1.0.16`, `Ubuntu 24.04.5 LTS`, `x86_64`, `none`, `nvidia`, `595.112.07`, `13.2` ). `collect_osn()` now also reads `os`, `arch` and `virt`. In `rigcontrol_telemetry.sh`, `rigcontrol_telemetry-exclude.sh`, `copy-paste-update.sh` and the standalone `osn_collector.py`.

**Why:** requested.

**Verified:** the embedded python of both telemetry scripts compiles, `bash -n` on `copy-paste-update.sh`, `osn_collector.py` compiles; the label parser run on your `osn_info` line gives all seven values. Not run on a worker. The dashboard does not show `osn_info` yet.

## Worker name darker while osn_activity is 1

**What:** `static/js/app.js`, `static/css/app.css` - when a worker sends `osn_activity` = 1 ( OctaSpace verification or benchmark running, needs `OSN_PRIMARY=1` on the agent ) the worker name text in the list gets the class `rig-name-osn-busy`, `filter: brightness(0.5)`, so it is a darker shade of whatever its colour is ( normal, selected, watchdog colours ). The name's hover title also says `OctaSpace verification / benchmark running`. The status log badge next to the name is not dimmed.

**Why:** requested - to see at a glance which workers are busy.

**Verified:** `node --check`; read back. Not looked at in a browser, the 0.5 brightness is a first guess and is one number in `app.css` to change. On a light theme the text gets darker too, which may be less visible than on a dark one.

## Worker list popout: NVIDIA driver shown when not mining

**What:** `static/js/app.js` - the popout's Miners side showed `Miners - NVIDIA DRIVER <version>` only while a miner was running. With a driver version in the worker's GPU stats and no miner, it now shows the same header with `No miners running` below it. Workers without a driver version, and without miners, show nothing there as before.

**Why:** requested.

**Verified:** `node --check`. Not looked at in a browser. The version is the GPU stats `driver_version`, so it needs GPU stats to be collected ( not skipped by passthrough or a block list ).

## Dashboard: difficulty shown with a unit

**What:** `static/js/app.js` - the `Diff:` value in the worker list miner panel uses `fmtDifficulty()`: from 1,000,000 up it shows 4 significant digits and the unit M / G / T / P / E ( `4,503,599,627,370,496` becomes `4.504P`, the same as the miner's own log ), below that the number as before. The hover title still holds the full number.

**Why:** requested - the full number is too long for pearlhash.

**Verified:** `node --check`; the formatter run on sample values ( 5, 999999, 1000000, 1234567, 8e9, 4503599627370496, 1.657e17 ). Not looked at in a browser. Every algo with a difficulty of a million or more now shows the short form.

## osn_activity in the telemetry and the worker list Docker popout

**What:** with `OSN_PRIMARY=1` and osn reachable the agent adds `osn_activity` to the stats ( `0` when idle, `1` while OCS runs a verification or a benchmark on the node; osn emits no sample when idle, read as 0 ). In `rigcontrol_telemetry.sh`, `rigcontrol_telemetry-exclude.sh` and the copy inside `copy-paste-update.sh`. The worker list popout Docker panel ( `static/js/app.js` ) gets an `OctaSpace node` entry with `osn_activity` `1 - verification / benchmark running` or `0 - none` when the worker sends the field; workers without it show nothing extra.

**Why:** requested.

**Verified:** the embedded python of both telemetry scripts compiles, `bash -n` on `copy-paste-update.sh`, `node --check` on `app.js`. Not run on a worker with osn or in a browser. The field is only sent with `OSN_PRIMARY=1`, as asked.

## Container image readmes: API port needs Port publishing

**What:** the wildrig-ng and bzminer image readmes now list **Port publishing** in the idle job fields ( `4000` to `4000` for wildrig-ng, `4014` to `4014` for bzminer ) with a note that the dashboard shows no stats without it. Network Host stays on and Privileged is listed ( the working wildrig-ng job has Network Host, Privileged and Port publishing 4000 to 4000 ). The bzminer one also says to add `--set http_address=0.0.0.0` to the Command if the stats stay empty.

**Why:** requested - the API port has to be published for the agent to read the stats.

**Verified:** read back. The wildrig-ng port publishing was confirmed by you on the node; the bzminer port and `http_address` note follow its documentation and were not run.

## wildrig-ng image readme: RTX 4070 Ti SUPER example

**What:** `Miner-scripts/Container-images/wildrig-ng/README.md` - both example Commands start with `--ui-plain` and use `WALLET.%WORKER_NAME%` ( the job fields table example too ); a second example Command, pearlhash on an RTX 4070 Ti SUPER ( `--ui-plain`, core clock 2580, core offset 150, memory clock 405, `--api-port 4000`, `WALLET.%WORKER_NAME%` with a placeholder wallet ).

**Why:** requested.

**Verified:** the flags are the ones from your 4070 Ti SUPER idle job ( it started and mined ). `--ui-plain` is described from its name and the miner's start log; not checked against the miner's help.

## bzminer image: %WORKER_NAME% replaced in the Command

**What:** `Miner-scripts/Container-images/bzminer/entrypoint.sh` replaces `%WORKER_NAME%` in the arguments with `WORKER_NAME` if set, otherwise `hostname`, and logs `[bzminer] %WORKER_NAME% = <name>`; plain `sh` ( no arrays ), special characters in the name are escaped. The readme says so.

**Why:** requested - same as the wildrig-ng image.

**Verified:** `sh -n`; run with a fake miner under `sh` ( placeholder in arguments, arguments with spaces kept, no placeholder, another command, `&` `/` `|` in the name ). Not tested in a container or on the node.

## wildrig-ng image: %WORKER_NAME% replaced in the Command

**What:** `Miner-scripts/Container-images/wildrig-ng/entrypoint.sh` replaces `%WORKER_NAME%` in the arguments ( and in `WALLET`, `WORKER`, `EXTRA` ) with `WORKER_NAME` if set, otherwise `hostname`, and logs `[wildrig-ng] %WORKER_NAME% = <name>`. The readme says so and that the container hostname may be its id.

**Why:** requested - the same `%WORKER_NAME%` placeholder as the flightsheets.

**Verified:** `bash -n`; tested with a fake miner ( placeholder in args, `WORKER_NAME` set, env mode, no placeholder ). Not tested in a container: whether the OctaSpace node's container hostname is the host's name is unknown, check the log line.

## wildrig-ng image readme: example Command with an overclock

**What:** `Miner-scripts/Container-images/wildrig-ng/README.md` - an example Command for pearlhash on an RTX 5070 Ti ( `--gpu-reset-oc --gpu-delay-oc 5 --gpu-core-clock 2860 --gpu-core-offset 499 --gpu-memory-clock 405 --api-port 4000` with a placeholder wallet ) and one line on what each flag does.

**Why:** requested.

**Verified:** the flags are the ones from your idle job log ( clock locked, offsets reset, mining ). Not run here; the flag descriptions follow the miner's start log.

## wildrig-ng container image: one self-updating image, `latest` tag

**What:** `Miner-scripts/Container-images/wildrig-ng/` is now one image: the self-updating `Dockerfile` and `entrypoint.sh` that were in the `1` folder are at the top of the folder ( the fixed version example is gone ) and the `1` folder is removed. The tag is `latest`: `YOUR_DOCKERHUB_USER/wildrig-ng:latest`. On every start the entrypoint logs `checking github version...`, `github reports version <v>` ( or `version set to <v>` when pinned ), `installing`, `downloading <url>`, `extracting ... ( --strip-components=1 )`, `installed <v>`, or the failure and the version used instead; the latest version comes from the redirect of `github.com/andru-kun/wildrig-ng/releases/latest`. `WILDRIG_NG_VERSION` pins a version, `WILDRIG_NG_UPDATE=0` skips the check. The image: `nvidia/cuda:12.8.1-runtime-ubuntu22.04`, wildrig-ng 1.0.10 baked in as the fallback, `ENV ALGO= POOL= WALLET= WORKER=` like `octaspace/wildrig-multi`. Arguments starting with `-` go to wildrig-ng ( the idle job Command field ); with no command the line is built from `ALGO` / `POOL` / `WALLET` / `WORKER` / `PASS` / `EXTRA`; `API_PORT` adds `--api-port`. The readme has one code block ( download the two files, log in, build, push ), the custom idle job fields, the variables, the start log and the commands to inspect any Docker Hub image.

**Why:** requested - just a `latest` tag that downloads the latest version, no `1` folder.

**Verified:** `bash -n`; the entrypoint tested with stub `curl` and fake miners ( upgrade, up to date, lookup failure, failed download, corrupt archive, pinned version, env mode with `--api-port` ). Built and pushed as `crossedwires/wildrig-ng:latest` and run as an OctaSpace idle job: the log showed `checking github version...`, `github reports version 1.0.10`, `1.0.10 is up to date`, then wildrig-ng 1.0.10 mining with accepted shares and the API on port 4000. The download / extract path was not triggered ( no newer release yet ). NVIDIA only.

## Container image readme: inspect any Docker Hub image

**What:** `Miner-scripts/Container-images/wildrig-ng/README.md` - new section with the `docker pull` / `docker inspect --format` commands that print an image's entrypoint, command and environment variables, and a `docker run --entrypoint cat` line that prints `/entrypoint.sh`; Windows cmd quoting noted.

**Why:** requested - the commands used to look at `octaspace/wildrig-multi`.

**Verified:** read back. Not run ( no docker in the sandbox ); the `inspect` command is the one that worked on your rig.

## OctaSpace warning points to the Container-images folder

**What:** the idle job sentence added to the OctaSpace warning ( `Miner-scripts/README.md`, `Miner-scripts/Miner-control/README.md`, both header copies in `Miner-control/miner-control.sh` ) now links to `Container-images` ( miner container images ) instead of the wildrig-ng `1` folder.

**Why:** requested - the folder now holds more than one image ( wildrig-ng, bzminer ).

**Verified:** `bash -n`; grep shows no remaining `wildrig-ng/1` link in those files. Text only.

## bzminer container image ( self-updating ) in Container-images

**What:** new `Miner-scripts/Container-images/bzminer/` - the uploaded bzminer docker package changed to fetch the latest release: `Dockerfile` ( ubuntu 24.04 with the AMD ROCm / Intel NEO / OpenCL ICD stack as before; bzminer downloaded from the GitHub release at build time with `--strip-components=1`, `BZMINER_VERSION` default v100.94 ), `entrypoint.sh` ( on every start: `checking github version...`, `github reports version ...`, `installing`, `downloading`, `extracting`, `installed`, or the failure and the version used instead; `BZMINER_VERSION` pins, `BZMINER_UPDATE=0` skips; the update runs before the `exec` so bzminer stays PID 1 ), `DOCKER.md` ( the package's README, updating section rewritten ) and a `README.md` laid out like the wildrig-ng one ( code block to download the files, log in, build and push to Docker Hub with a placeholder user, the custom idle job fields, variables, the log ). `build.sh`, `BUILDING.md` and `docker-compose.yml` of the package are not included.

**Why:** requested - same layout as the wildrig-ng image folder.

**Verified:** `sh -n`; the entrypoint tested with stub `curl` and a fake miner ( upgrade, up to date, offline, failed download, `BZMINER_UPDATE=0`, pinned version ). The image was not built ( no docker in the sandbox ) and not run on a GPU or OctaSpace; the real GitHub redirect, the archive layout ( one folder level, `bzminer` and `THIRD_PARTY_NOTICES.txt` at its top ) and bzminer's API on 4014 with Network Host are unchecked.

## OctaSpace warning points to the wildrig-ng image

**What:** the OctaSpace warning in `Miner-scripts/README.md`, `Miner-scripts/Miner-control/README.md` and the header of `Miner-control/miner-control.sh` ( both copies ) now adds: on OctaSpace run the miner as an idle job instead, with a link to `Container-images/wildrig-ng/1`. The other script headers with the warning are unchanged.

**Why:** requested.

**Verified:** `bash -n`; read back. Text only.

## Agent update: one action output line per worker

**What:** `static/js/app.js` - when a command sent through the Send Cmd pane carries a note ( the Update agent buttons ), each worker's reply also writes `<worker>: OK` or `<worker>: failed (exit N)` in the action output as it arrives. The full reply stays in the Send Cmd output and the final `Done: ...` summary is unchanged.

**Why:** requested - the action output showed only the start line until every worker had replied, so a long agent update looked like nothing was happening.

**Verified:** `node --check`. Not run in a browser. A worker whose agent restarts before it can reply still gives no line.

## Miner-control: stop leaves `docker events` and a subshell running

**What:** `Miner-scripts/Miner-control/miner-control.sh` - on stop ( TERM / INT / HUP ), on an events-stream restart and at the final cleanup it now kills the whole process tree under the script ( `kill_tree` / `kill_children` ) instead of `pkill -P $$`, which only reached direct children.

**Why:** the event watchers run as `watch_events <engine> &`, so `docker events` and the read loop sit one level below the script. They survived a stop, stayed in the unit's cgroup and, with `SendSIGKILL=no` in the unit, systemd refused to start it again ( `Will not start SendSIGKILL=no service ... while processes exist`, `Failed with result 'resources'` ). The archived script ran the pipeline directly so it did not show this.

**Verified:** `bash -n`; the tree kill tested with two backgrounded `sleep | while read` pipelines, all gone after one call. Not run under systemd with docker. The unit files are unchanged ( `SendSIGKILL=no` kept ).

## wildrig-ng: API settings

**What:** `Miner-scripts/write-api.conf` gets `WILDRIG_NG_API_HOST` / `WILDRIG_NG_API_PORT` ( 127.0.0.1 / 4000 ), the names miner-control looks up for `wildrig-ng`, like `WILDRIG_MULTI_API_*` for wildrig-multi. The agent keeps reading `WILDRIG_API_*` for every WildRig, so keep the two ports the same.

**Why:** the worker logged `No WILDRIG_NG_API_PORT found ... API disabled` and started the miner with `API: :0`.

**Verified:** read back. Not run on a worker. Existing workers need the two lines added to `/etc/rigcontrol/api.conf`.

## wildrig-ng: missed the copies inside write-script-files.sh and miner-control.sh

**What:** `write-script-files.sh` carries its own copy of the loader ( binary path and command-run lists ) and `Miner-control/miner-control.sh` its own API-port case; both now include `wildrig-ng`. Only `lib/02-load_configs.sh` had it before.

**Why:** the worker installed wildrig-ng but then stopped with `Unknown miner 'wildrig-ng', no binary path available`.

**Verified:** `bash -n`; grep shows no remaining `wildrig-multi` list without `wildrig-ng` outside conversion maps. Not run on a worker.

## wildrig-ng: strip the archive folder

**What:** the wildrig-ng install now passes `--strip-components=1` ( like xmrig ), in `Miner-scripts/lib/01-miner_install.sh` and `write-script-files.sh`. The first version passed no strip, copied from wildrig-multi whose archive is flat.

**Why:** the wildrig-ng tarball has the binary in a folder, install failed with `Expected binary 'wildrig-ng' not found`.

**Verified:** `bash -n`. Not run against the real tarball.

## New known miner: wildrig-ng ( beta channel )

**What:** `wildrig-ng` added next to `wildrig-multi`. `Miner-scripts/lib/01-miner_install.sh` and `write-script-files.sh` install it from `andru-kun/wildrig-ng` releases ( `wildrig-ng-linux-<version>.tar.gz`, e.g. 1.0.10 ) into `wildrig-ng/current/wildrig-ng`, version key `WILDRIG_NG_VERSION` ( flightsheet version, latest release or miner.conf, same as the others ), `WILDRIG_NG_BIN` in `miner_paths.env`, accepted in `MINER_SHA256_REQUIRE`. `lib/02-load_configs.sh` runs it with `MINER_COMMAND`, `manual_start_gpu*.sh` add the API port, `update_miner_versions.sh` tracks `WILDRIG_NG_VERSION`. Dashboard: `wildrig-ng` in the flightsheet miner list, known miners ( `templates.json` and the built-in defaults, same pool / algo flags as wildrig-multi ) and the pool command preview. The agent already mapped `wildrig-ng` to its WildRig stats.

**Why:** requested - wildrig-ng is a separate beta repo and binary, so it is its own miner and the stable `wildrig-multi` is untouched.

**Verified:** `bash -n` on the changed scripts, `node --check`, templates.json parses. Not run: I did not download the tarball, so the binary name `wildrig-ng` inside it is assumed ( the release page lists Linux `wildrig-ng-linux-1.0.10.tar.gz` ); not tested on a worker.

## Flightsheet and conf restart / enable / disable lines use the service name variable

**What:** `static/js/app.js`, `static/config/templates.json` - flightsheet templates, the flightsheet Restart / Enable / Disable options, the worker-panel flightsheet options and the conf editors' restart commands now write `sudo systemctl <verb> "${GPU_SERVICE_NAME:-miner-control_gpu.service}"` ( CPU / AUX the same ), the form the dashboard Enable / Disable buttons already use. The worker resolves the name from its agent conf. Loading a flightsheet converts `miner-control_*` and `docker_events_*` lines to that form, and detection of the options accepts either form.

**Also:** service log commands ( `journalctl -u` for cpu / gpu / aux / watchdog ) now have the same default instead of a bare `$GPU_SERVICE_NAME` ( empty if unset ), the service file view / edit paths use `/etc/systemd/system/${GPU_SERVICE_NAME:-miner-control_gpu.service}`, and the watchdog restart uses `${WATCHDOG_SERVICE_NAME:-rigcontrol_watchdog.service}`. Left as is: the server's fallback name when a worker has not reported one, and the legacy flightsheet migrate scripts.

**Why:** requested - consistent with the enable / disable buttons; workers with their own service names need no per-worker rewrite on the dashboard.

**Verified:** `node --check`; rename, restart line add / remove and a second rename ( unchanged ) tested on sample text. Not tested in a browser or on real workers. A `templates.json` you edited keeps its old lines; they are converted when a flightsheet is built.

## Important updates: older days condensed

**What:** `IMPORTANT-UPDATES.md` - removed Dec 8, Dec 7 and Dec 6 ( dashboard, stats, ack notice, sha256 and Windows agent items, none break the server / agent connection ). Dec 5, 4 and 3 cut to the update order and connection points ( boot safety needs both updated, offline re-send, signed messages and `COMMAND_SIGN_REQUIRE=1`, workers first then server ).

**Why:** requested - drop days with nothing that breaks the agent / server connection.

**Verified:** read back. Text only.

## Important update note ( Dec 9 ) condensed to the server and agent changes

**What:** the Dec 9, 2026 entry in `IMPORTANT-UPDATES.md` is now the bold title line plus two points: **server** ( update, edit the restart lines in your `templates.json`, saved flightsheets are renamed on load, overclock scripts / watchdog configs need editing ) and **agent, on each worker** ( two commands: the Miner-control `install.sh --rm-old --service gpu --enable`, then `update-service-names.sh --restart`; update the agent; `*_SERVICE_NAME` override; Windows NSSM names ). Removed: the long explanation, the separate stop / disable / rm commands ( `--rm-old` does it ) and the check code block.

**Why:** requested - only what the server and the agent need to change.

**Verified:** the two commands match the scripts in the repo; read back. Text only.

## Saved flightsheets: old service names renamed when loaded

**What:** saved flightsheets keep their full command text and Send sends it as saved, so `sudo systemctl restart docker_events_gpu` lines kept the old name. `loadFlightsheets` ( `static/js/app.js` ) now renames `systemctl <verb> docker_events_cpu|gpu|aux` to `miner-control_cpu|gpu|aux` in every flightsheet's text when the list is loaded, so Send and the editor use the new name; the stored copy is updated the next time the flightsheet is saved. Only `systemctl` lines are changed ( not notes or other text ). The Dec 9 important update note says this ( templates.json, overclock scripts and watchdog configs are still not renamed ).

**Why:** asked whether the restart lines in flightsheets update when loaded - they did not.

**Verified:** `node --check`; ran the rename function on a sample flightsheet ( restart / enable / disable lines, `.service` suffix, a comment line and an existing `miner-control_gpu` line ). Not run in a browser against saved flightsheets.

## Miner-control: podman inside a docker container, ignored containers, Nosana and Clore examples

**What:** new settings and `install.sh` flags: `PODMAN_IN_DOCKER_CONTAINER` ( `--podman-in-docker NAME`: podman is reached with `docker exec NAME podman ...`, as the old Nosana script did with the container `podman`; empty = podman on the host ) and `DOCKER_IGNORED_CONTAINERS` / `PODMAN_IGNORED_CONTAINERS` ( `--docker-ignored-containers`, `--podman-ignored-containers`: container name prefixes that never start / stop the miner, e.g. `tunnel-api-`, `frpc-api-` ). In `miner-control.sh` every engine call goes through a `ctr` wrapper, podman events use podman's own format ( `{{.Type}} {{.Status}} {{.Name}} {{.Image}}`, docker's `{{.Action}}` / `{{.Actor.Attributes...}}` fields are not valid for podman ), and `remove` counts as a stop event ( podman ). README and Docs tab: two new examples, Nosana ( podman ): `--docker false --podman true --podman-in-docker podman --podman-ignored-containers tunnel-api-,frpc-api- --idle-check-interval 5`, and Clore: `--docker true --podman false --docker-ignored-images cloreai/monitoring`; the flags table has the three new flags.

**Why:** requested - examples from the platform-specific Nosana and Clore scripts. The Clore scripts only contain the ignored image `cloreai/monitoring` ( no idle image / container name ), so the Clore example is idle mining with that image ignored. The Nosana example needed the exec-into-container and name-prefix ignore support.

**Verified:** `bash -n`; `install.sh` writes the new settings, rejects a bad `--podman-in-docker` value, keeps them on a re-run; a harness with a fake `docker` ran `ctr` / `any_container_running` for the exec case ( only tunnel-api- / frpc-api- containers = idle, an extra job container = busy, without the ignore list the children count as busy ) and the name-prefix ignore. Not tested: real podman ( the events format ), `docker exec` events streaming, a real Nosana or Clore node. The old Nosana script also waited up to 60 s for the `podman` container at start; miner-control treats an unreachable podman as "cannot confirm" and retries.

## Flightsheet Version is no longer written to miner.conf

**What:** applying a flightsheet from the dashboard no longer adds a `MINERNAME_VERSION` line to `/etc/rigcontrol/miner.conf` ( the `sudo touch` / `grep` / `sed` block put before the JSON ). The Version is only in the flightsheet JSON ( `version` -> `MINER_VERSION`, read first by `01-miner_install.sh` ), so it applies to that flightsheet only and `miner.conf` stays as it is. `fsApplyVersionBlock`, `fsMinerVersionKey` and the miner key map were removed from `static/js/app.js`; the three places that built the apply command use the block directly. The Version tooltip in `static/index.html` says so.

**Why:** requested - the Version should be used by that flightsheet only, not written to `miner.conf`.

**Verified:** `node --check`; no other reference to the removed functions. The apply command with a Version was not generated in a browser or run on a worker. A `MINERNAME_VERSION` line already written to a worker's `miner.conf` stays there ( it is only the fallback ).

## Flightsheet Version tooltip matches how the version is used

**What:** the tooltip of the Version field in the miner configuration window ( `static/index.html` ) only said it writes `MINERNAME_VERSION` to `/etc/rigcontrol/miner.conf`. It now says the version is used on the worker instead of the latest release and instead of `miner.conf`, that it is also saved as `MINERNAME_VERSION` in `miner.conf`, and what a blank field means. No code change: the Version goes into the flightsheet JSON ( `MINER_VERSION`, read first by `01-miner_install.sh` ) and the apply command still also writes the `miner.conf` line ( redundant while the flightsheet has the version, it is the fallback if the flightsheet version is later cleared ).

**Why:** reported - the tooltip contradicted "the flightsheet's Version field always wins".

**Verified:** read `fsApplyVersionBlock`, `buildRigGpuJsonBody` / `00-get_rig_conf.sh` ( `MINER_VERSION: $it.version` ) and `resolve_version` in `01-miner_install.sh`; the tooltip text was changed only. Not run on a worker.

## Miner-scripts README: latest version table replaced by bullets

**What:** the two-row on / off table in "Miner latest version" in `Miner-scripts/README.md` is now one line naming `MINER_LATEST_VERSIONS` and two bullets ( `1` on, the default; `0` off ), followed by the same bullets as before.

**Why:** requested - the table did not look good.

**Verified:** read back. Text only.

## Miner-scripts README: token note shortened again

**What:** removed "which many workers behind one IP can hit" from the optional `GITHUB_TOKEN` note in `Miner-scripts/README.md`.

**Why:** requested.

**Verified:** read back. Text only.

## Miner-scripts README: token note without the fallback remark

**What:** removed "( the installed version is kept, sha256 shows `UNVERIFIED` )" from the optional `GITHUB_TOKEN` note in `Miner-scripts/README.md`.

**Why:** requested - it does not belong there.

**Verified:** read back. Text only.

## Miner-scripts README: install locations joined to the redesigned install paths note

**What:** the standard Linux ( FHS ) locations line ( configs, miner installs, persistent state, runtime logs ) is now part of the "redesigned install paths... use binary short names etc" note under "What the scripts can do", and the separate "Install locations" section is removed.

**Why:** requested - it is the same note.

**Verified:** read back; no link pointed at the removed heading. Text only.

## Miner-scripts README: "Update the miner scripts" moved under "What the scripts can do"

**What:** in `Miner-scripts/README.md` "Update the miner scripts" ( the `write-script-files.sh` command ) is now a subsection of "What the scripts can do", before "Miner-control", with a line that it is run first, as the prerequisite for Miner-control. The remaining "Install and update" section only held the folder locations, so it is renamed "Install locations". The anchor `#update-the-miner-scripts` ( linked from the Docs tab ) is unchanged.

**Why:** requested.

**Verified:** read back the order of the headings; no other file links to `#install-and-update`. Text only.

## Miner-scripts README: GitHub token note shortened

**What:** the "Get a GitHub token" note in `Miner-scripts/README.md` ( how to create the token, where to add it, keep it private ) is now one optional line: `GITHUB_TOKEN` in the agent conf ( no scopes ) raises GitHub's 60 requests an hour per IP limit, the effect when the limit is hit, restart the miner service. The same hint was repeated in the last bullet of the section and is removed there.

**Why:** requested - it is an option, not a long explanation.

**Verified:** read back. Text only.

## Miner-scripts README: "Miner latest version" shortened

**What:** the "Miner latest version" section of `Miner-scripts/README.md` ( about 25 lines ) is now a small on / off table for `MINER_LATEST_VERSIONS` ( 1 = install the latest GitHub release when it differs, `miner.conf` not needed; 0 = install the `miner.conf` version ) and five short bullets: the flightsheet Version always wins, a failed lookup keeps the installed version, no version anywhere is an error, the "latest" release / renamed file note, and `miner.conf` / `GITHUB_TOKEN`. The GitHub token note at the top of the section is unchanged. Dropped: the log lines, the numbered 1-4 list, the manual installer note and the `v` prefix note, the line about how the flag gets into the agent conf.

**Why:** requested - the note was far too long.

**Verified:** compared with the previous text for anything that changes behaviour ( nothing is changed in code ). Text only.

## Miner-scripts README: notes tidied

**What:** `Miner-scripts/README.md`: the "What the scripts can do" list had the Miner-control link and the start / stop idle mining point in two places, now one bullet; the `-retry-on-failure` bullet ( about the removed example scripts, no longer anywhere in the repo ) was dropped. The "Miner-control" section moved to right after that list, before "Install and update", and no longer repeats the install details ( they are in `Miner-control/README.md` ); the keryx note moved into it. The "miner-control ignores a missing miner.conf" line moved from under the update command into the notes of "Miner latest version", where `miner.conf` is explained.

**Why:** requested - duplicated notes and notes in different places.

**Verified:** read back; the links were checked to exist. Text only.

## Docs tab: the two README example commands

**What:** the miner-control part of the Docs tab ( `static/index.html` ) now has the same two example commands as `Miner-scripts/Miner-control/README.md` above the table: install / update ( `--service gpu --enable` ) and no docker, no podman, just run the miner ( `--docker false --podman false --service gpu --enable` ), each with a one-line caption, replacing the single plain command.

**Why:** requested.

**Verified:** the two commands match the README text; div tags balance. Not viewed in a browser.

## Docs tab: miner-control table shows all flags

**What:** the options table in the miner-control part of the Docs tab ( `static/index.html` ) is now the same table as the README: flag, conf setting, default and what it does, with every flag including `--service`, `--enable`, `--rm-old`, `--reset-conf`, `--no-script` / `--no-conf` and `--dry-run` ( before only the conf settings were listed ). The note above it mentions `--rm-old` and `--help`.

**Why:** requested.

**Verified:** the rows were generated from the README table; div / table tags balance. Not viewed in a browser.

## Miner-control README cut down to two examples and one table

**What:** `Miner-scripts/Miner-control/README.md` is now the warning, a short description, two example commands ( install / update, and no docker / no podman just run the miner ) and one table of every flag with its default and what it does ( the conf flags, plus `--service`, `--enable`, `--rm-old`, `--reset-conf`, `--no-script` / `--no-conf`, `--dry-run` ). Removed: the `--rm-old` / plain pairs, the defaults and options lists, the extra examples, the update-only and update-while-running notes, the one-by-one commands, the Check block, the second settings table. The note on `--rm-old` for the first time and the update-while-running hint moved into the table and the first example. The check block is still in the Dec 9 important update note.

**Why:** requested - the README was too long.

**Verified:** table rows compared with the `install.sh` options and the defaults in the script. Text only.

## Docs tab: service files commands back at the bottom

**What:** the "Service files ( write the unit and reload systemd )" commands ( GPU, CPU, AUX ) are back at the bottom of the miner-control part of the Docs tab, after the options table. `static/index.html`.

**Why:** requested - they were removed with the other notes in the previous change.

**Verified:** div tags balance; the three URLs point at `Miner-scripts/Miner-control/service-files/miner-control_<type>-service.sh`. Not viewed in a browser.

## Docs tab: miner-control notes cut down to the install command and the options table

**What:** the miner-control part of the Docs tab ( `static/index.html` ) is now one short note, the plain install command ( `install.sh | bash`, keeps the current settings ) and the table of options with their defaults. Removed: the `--rm-old` versions, the two example commands, the update-while-running and update-only notes, the separate script / conf / service-file commands and the table of settings without an install option ( the note names `--service gpu --enable`, `--rm-old`, `--reset-conf` and `--help` ). The README still has all of them.

**Why:** requested.

**Verified:** the table in the Docs tab has a default for every setting ( 15 rows ); div / table tags balance. Not viewed in a browser.

## Miner-control: install.sh writes the default values, not empty ones

**What:** a setting that is not given and has no value yet is now written with its default ( `ALWAYS_LOGS="${ALWAYS_LOGS:-true}"`, `SCREEN_SESSION` true, `DOCKER` true, `PODMAN` false, `IDLE_CONFIRM_LOOPS` 7, `IDLE_CHECK_INTERVAL` 2, `STOP_EVENT_DELAY` 3, `MAX_LOG_BYTES` 10485760, `LOG_CHECK_INTERVAL` 10 ) instead of `${VAR:-}`. The same for an empty value in an existing conf ( written by the earlier version ) and for `--reset-conf`; the lists stay `()`. An empty value is still read as the default by `miner-control.sh`. Help text, README and Docs tab say so.

**Why:** reported - the written conf showed empty values for most settings.

**Verified:** `bash -n`; ran it on an empty path and on a conf with `${VAR:-}` lines ( defaults filled in ), and a re-run with one option ( other values kept ). Not run on a worker.

## Miner-control: install.sh writes the commented conf again

**What:** the conf written by `install.sh` had only two header lines, all the explanation and example comment lines ( the `# DOCKER_IGNORED_IMAGES=(...)` / `# DOCKER_WATCH_*=(...)` examples, the mode and watch list notes, the STOP_EVENT_DELAY explanation, the commented `MINER_CONF` / `API_CONF` / `AGENT_CONF` paths ) were only in `miner-control.conf.sh`. `install.sh` now writes the same commented layout with the values filled in; `miner-control.conf.sh` got a comment line above `ALWAYS_LOGS`. Cause: when `install.sh` was added its conf template was written without the comments.

**Why:** reported.

**Verified:** `bash -n`; the `install.sh` conf compared with the `miner-control.conf.sh` one ( same lines, three spacing differences in comments ); sourced the written conf, re-ran with one option ( other values kept ). Not run on a worker.

## Logs / Config and the conf editor: Miner-control conf, fan curve entries together

**What:** `Miner-control conf` ( `cat /etc/rigcontrol/miner-control.conf` ) is a new entry in the Logs / Config window, after `AUX rig conf`, and in the conf editor list in Settings ( view, edit, write; no restart command because the conf is shared by the gpu, cpu and aux services, restart them from the dashboard ). In the Logs / Config list `Fan curve log` now sits right after `Fan curve conf`, before the overclock and GPU reset scripts. `static/index.html`, `static/js/app.js`.

**Why:** requested.

**Verified:** `node --check`; the option lists were read back ( order, ids ); the label and the command of the new entry were evaluated from the app.js tables. Not clicked through in a browser or run against a worker.

## Miner-control: install.sh keeps the current settings

**What:** `install.sh` no longer resets the conf. With an existing `/etc/rigcontrol/miner-control.conf` a setting that is not given as an option keeps its current value; only the given options change. With no conf yet a setting that is not given is empty ( = the `miner-control.sh` default ), as before. A setting given as an empty value ( `--docker-watch-images ""` ) is cleared. New `--reset-conf` ignores the existing conf. The old conf is saved as `miner-control.conf.bak-<date>` before every rewrite ( hand-added lines such as `MINER_CONF` stay only in the .bak ). The old `WATCH_CONTAINERS` / `WATCH_IMAGES` lines are reported and not carried over ( the lists are per engine now ). `install.sh` with no options is now the plain update ( the update-only block in the README and the Docs tab uses it; `--no-conf` still skips the conf completely ).

**Why:** requested - a normal install run should keep the current settings like any other install script.

**Verified:** ran against a conf in /tmp with a fake `sudo`: first run with options, re-run with one option ( the others kept ), plain re-run ( all kept ), clearing one with an empty value, `--reset-conf` ( empty, backup made ), a conf with the old `WATCH_IMAGES` ( message shown, old line dropped ), `--dry-run` with an existing conf. Not run on a worker.

## Miner-control: update-only code block ( --no-conf )

**What:** a code block with `install.sh --no-conf` in the Miner-control README and the Docs tab: updates `miner-control.sh` and leaves `miner-control.conf` and the services alone ( the service keeps running ). Both say that `install.sh` with no options rewrites the conf with every setting empty ( = the defaults ).

**Why:** requested - an update that changes no settings.

**Verified:** `--no-conf --dry-run` prints no conf and only the script install; text only otherwise.

## Miner-control: miner-control.sh is replaced atomically, update without a restart

**What:** the installer in `Miner-scripts/Miner-control/miner-control.sh` now writes `/usr/local/bin/miner-control.sh.new`, makes it executable and moves it over `miner-control.sh`, instead of overwriting the file in place. A running service keeps its old file ( bash reads a script while it runs, rewriting the same file under it can break the running copy ). So `install.sh` without `--enable` / `--rm-old` updates the files and leaves the gpu service and the miner running; the new script and conf are used at the next restart. Noted in the README and the Docs tab.

**Why:** asked whether the update can leave the gpu service running.

**Verified:** ran the installer with the path pointed at /tmp: the file is replaced by a new one ( new inode ), is executable and passes `bash -n`, no `.new` file is left. Not tested with a running service on a worker.

## Miner-control: watch lists per engine

**What:** `WATCH_CONTAINERS` / `WATCH_IMAGES` are replaced by `DOCKER_WATCH_CONTAINERS`, `DOCKER_WATCH_IMAGES`, `PODMAN_WATCH_CONTAINERS` and `PODMAN_WATCH_IMAGES`, next to the ignored images of each engine. A container is matched against the lists of the engine it runs on. All four empty = idle mining as before; any filled = the miner runs only while a matching container runs, and an engine with empty lists matches nothing while the other engine has a list. `install.sh` options `--docker-watch-containers`, `--docker-watch-images`, `--podman-watch-containers`, `--podman-watch-images` replace `--watch-containers` / `--watch-images` ( the old options now report an unknown option ). `miner-control.sh`, `miner-control.conf.sh`, `install.sh`, the README tables and the Docs tab tables updated.

**Why:** requested.

**Verified:** `bash -n` on the three scripts; ran the match function with docker and podman lists ( 5 cases: image match, no match, name match on the other engine, other engine ignored, ignored image wins ) and the idle case; `install.sh --dry-run` writes the four arrays and rejects the old option. An existing conf with the old `WATCH_*` lines is not read any more ( the lists would be empty = idle mining ), re-run `install.sh` or edit it. Not run on a worker.

## Docs tab: miner-control.conf settings table

**What:** the Docs tab ( `static/index.html` ) has the same settings tables as the Miner-control README: every conf setting with its install option and default, the note on the watch lists, and the settings that have no install option. New `.docs-table` style in `static/css/app.css` ( theme colors, no new theme keys ).

**Why:** requested.

**Verified:** div / table tags balance; the table rows match the README. Not viewed in a browser, so the look of the table ( widths on a narrow window ) was not checked.

## Miner-control README: Settings lists every flag and default

**What:** the Settings section of `Miner-scripts/Miner-control/README.md` is now a table of every conf setting with its `install.sh` option, default and meaning ( ALWAYS_LOGS, SCREEN_SESSION, DOCKER, DOCKER_IGNORED_IMAGES, PODMAN, PODMAN_IGNORED_IMAGES, WATCH_CONTAINERS, WATCH_IMAGES, IDLE_CONFIRM_LOOPS, IDLE_CHECK_INTERVAL, STOP_EVENT_DELAY, MAX_LOG_BYTES, LOG_CHECK_INTERVAL ), plus the settings that have no install option ( MINER_CONTROL_CONF, MINER_CONF, API_CONF, AGENT_CONF ).

**Why:** requested.

**Verified:** the defaults were compared with `miner-control.sh` ( the `:=` lines and the `:-` values ). Text only.

## Check code block for the new services

**What:** a code block in `Miner-scripts/Miner-control/README.md` ( new "Check" section ) and the Dec 9 important update note: lists any `docker_events_*` unit ( should be none ), `is-active` / `is-enabled` for `miner-control_gpu`, and the last 15 lines of its journal.

**Why:** requested.

**Verified:** text only; the commands were not run on a worker.

## Agent: update-service-names.sh renames the service names in the agent conf

**What:** new `rigcontrol_agent/update-service-names.sh`, run on a worker with `curl ... | sudo bash [-s -- --restart]`. It changes `docker_events_cpu|gpu|aux` to `miner-control_cpu|gpu|aux` in `/etc/rigcontrol/rigcontrol-agent.conf`, both the commented example lines ( `#GPU_SERVICE_NAME=docker_events_gpu.service` ) and an active `*_SERVICE_NAME` value, keeps the old file as `rigcontrol-agent.conf.bak-names-<date>`, and prints the changed lines. `--dry-run` writes nothing, `--restart` restarts `rigcontrol-agent` ( and `rigcontrol_watchdog` when running ). Documented in `rigcontrol_agent/reference.md`, as a code block in the agent README ( install / update section ) and in the Dec 9 important update note.

**Why:** requested - an agent update leaves the old names in an existing conf; the agent reads the name from there ( falling back to the built-in default `miner-control_*` ) and the dashboard shows what the agent reports.

**Verified:** `bash -n`; ran it on a sample conf ( dry run changes nothing, real run rewrites the three lines and keeps the backup, a second run reports nothing to change, a bad option is rejected ). Not run on a worker, with `--restart`, or against the real agent.

## Miner-control: install.sh with options for the conf

**What:** new `Miner-scripts/Miner-control/install.sh`, run with `curl ... | bash -s -- [options]`. It installs / updates `/usr/local/bin/miner-control.sh`, writes `/etc/rigcontrol/miner-control.conf` and optionally the services. Options for every conf setting ( `--docker`, `--podman`, `--screen`, `--always-logs`, `--watch-containers`, `--watch-images`, `--docker-ignored-images`, `--podman-ignored-images`, `--idle-confirm-loops`, `--idle-check-interval`, `--stop-event-delay`, `--max-log-bytes`, `--log-check-interval` ); one that is not given is written empty, so `miner-control.sh` uses its default. Values written with `${VAR:-value}`, so a service `Environment=` still wins. Also `--service gpu,cpu,aux`, `--enable`, `--no-script`, `--no-conf`, `--dry-run`, `--help`. Booleans, numbers and list characters are validated. Added to `Miner-control/README.md`, the Docs tab ( `static/index.html` ) and the Dec 9 important update note. An example command ( no container / idle mining with docker watched, always logs, screen session, gpu service ) and a second one without docker and podman ( just run the miner while the service is active ) were added to the README and the Docs tab. `--rm-old` stops, disables and removes the old `docker_events_gpu|cpu|aux` services ( unit files in `/etc/systemd/system`, then `daemon-reload` ) before anything is installed; services that are not there are skipped. Documented in the README, the Docs tab and the Dec 9 note. The README lists the conf defaults before the first install command. Every install command in the README and the Docs tab has a `--rm-old` version above the plain one. `miner-control.conf.sh` is unchanged ( the fully commented template ).

**Why:** requested - one install / update command with the conf flags as command line options.

**Verified:** `bash -n`; `--help`; `--dry-run` output; rejected bad values ( yes, a quote in a list, `--enable` without `--service`, unknown option ); wrote a conf to /tmp with a fake `sudo`, sourced it the way `miner-control.sh` does ( empty values fall back to the defaults, set values and arrays come through, an environment value wins ); service download via a file:// copy reached the `tee` ( sandbox can not write /etc/systemd ). Not run against GitHub, with a real systemd, or on a worker.

## Important update note: new service names and dashboard control

**What:** a Dec 9, 2026 entry at the top of `IMPORTANT-UPDATES.md` with a bold title ( "New dashboard service control ..." ): the services are now `miner-control_gpu|cpu|aux`, the dashboard controls those by default, and before updating each worker should stop / disable the old `docker_events_*` services and rm the old service files, then install the Miner-control files. Also covers `*_SERVICE_NAME` overrides, saved flightsheets with old restart lines and the Windows NSSM names. The update links in the main, agent, Pi server and Windows server READMEs now say ( Dec 9, 2026 ).

**Why:** requested.

**Verified:** text only; the links and file paths in the note exist in the repo.

## Service names are now miner-control_gpu / _cpu / _aux everywhere

**What:** every `docker_events_gpu|cpu|aux` service name outside `Miner-scripts/archived` is now `miner-control_gpu|cpu|aux`: the three Miner-control service files ( unit names ), the dashboard ( restart / enable / disable commands, Send Cmd `cpu.svc` / `gpu.svc` / `aux.svc` unit paths, the flightsheet service-tail parsing, `templates.json`, both server .py files and migrate scripts, tooltips in `static/index.html` ), the ubuntu / rasp agent scripts and `rigcontrol_agent/README.md`, the Windows agent ( `rigcontrol_cmd.bat`, `README-windows-services.txt` - NSSM service names ), the watchdog ( `.py` and `.sh` defaults ), `compare-agent-files.sh`, `update_miner_versions.sh`, the keryx rig-confs and docs, and the READMEs. This undoes the "unit names back to docker_events_*" part of the previous change, as requested. The archived scripts still write `docker_events_*` units.

**Why:** requested - the service names follow the Miner-control files.

**Migrating a worker:** the old units keep running next to the new ones. On each worker: `sudo systemctl disable --now docker_events_gpu docker_events_cpu docker_events_aux` ( the ones that exist ), then `sudo rm /etc/systemd/system/docker_events_*.service`, install the new service files, `sudo systemctl daemon-reload` and `sudo systemctl enable --now miner-control_gpu`. Saved flightsheets / configs that contain `sudo systemctl restart docker_events_gpu` lines are not rewritten and will not match the new restart toggles; a worker whose agent conf sets `CPU_SERVICE_NAME` / `GPU_SERVICE_NAME` / `AUX_SERVICE_NAME` keeps using that value.

**Verified:** grep shows no `docker_events` left outside CHANGES.md and `archived/`; `node --check` on app.js; py_compile on both servers and migrate scripts; `bash -n` on the watchdog, compare, cmd and update scripts; `templates.json` parses. Not run on a worker, the dashboard in a browser, or the Windows agent.

## Miner-control moved into Miner-scripts, docs link to it only

**What:** `Miner-control/` moved to `Miner-scripts/Miner-control/` and got a short `README.md` ( files, install commands, settings ). `Miner-scripts/README.md` now has a single "Miner-control" section instead of the launcher / manual install / platform-specific sections and the platform monitors table. The root README, `keryx.md`, the Pi and Windows server READMEs ( the `add_api_flags` example, which also still linked the removed `no-docker_launcher.sh` ), `rigcontrol_agent/compare-agent-files.sh` ( service-file check ) and the Docs tab in `static/index.html` ( update miner-control, write the conf, service files ) point at Miner-control only; nothing links to `archived/` any more. The Docs tab ids changed ( `docs-miner-control`, `docs-miner-control-conf`; the service-file ids are unchanged ). **Fixed:** the service files I added earlier named the units `miner-control_*.service`; the dashboard, agent, watchdog and `compare-agent-files.sh` all use `docker_events_gpu|cpu|aux`, so the units are named `docker_events_*` again ( the files keep the `miner-control_*-service.sh` names ). Old folders: `remove-moved-miner-control.bat`.

**Why:** requested.

**Verified:** grep shows no `archived` / `Docker-Events` / `no-docker_launcher` link left in the READMEs, Docs tab or compare script; unit names and `ExecStart` in the three service files re-read. Docs tab not viewed in a browser; compare-agent-files.sh not run.

## Removed the no-docker launchers and service files

**What:** deleted `Miner-scripts/no-docker_launcher.sh`, `Miner-scripts/no-docker_launcher--no-screen-aux.sh` and `Miner-scripts/no-docker-service-files/`. Their links were removed from `Miner-scripts/README.md` ( including the empty "no docker" heading ), and `Miner-scripts/keryx/keryx.md` ( the archived Docker-Events README is left as it was ), and the "No docker" install commands ( launchers and service files ) were removed from the Docs tab in `static/index.html`. Use `Miner-control` with `DOCKER=false` and `PODMAN=false` instead. Delete them from an existing checkout with `remove-no-docker-scripts.bat`.

**Why:** requested - `miner-control.sh` covers running the miner with no docker / podman.

**Verified:** grep shows no remaining reference to the removed files; `static/index.html` div tags still balance ( 799 / 799 ). Docs tab not viewed in a browser.

## Docker-Events moved to Miner-scripts/archived

**What:** the whole `Miner-scripts/Docker-Events/` folder ( monitor scripts, service-files, manual install, platform-specific incl. clore / vast / podman, idle-image, its README ) moved to `Miner-scripts/archived/Docker-Events/`, since `Miner-control/miner-control.sh` replaces it. Everything in `Miner-scripts/` itself ( lib, write-api.conf, write-miner_conf.sh, write-script-files.sh, rig-confs, keryx, launchers ) stays. Links and curl URLs updated to the new path in `README.md`, `Miner-scripts/README.md`, `Miner-scripts/keryx/keryx.md`, the Pi and Windows server READMEs, `static/index.html` ( Docs tab install commands ) and `rigcontrol_agent/compare-agent-files.sh`; the archived README's relative links gained one `../`. Scripts themselves are unchanged. The old folder must be deleted from an existing checkout ( `remove-moved-docker-events.bat` ).

**Why:** requested.

**Verified:** link check over the edited .md files ( only two links that were already broken before: `/images/set-power-limit.png`, `keryx-miner%20--help.txt` ); grep shows no remaining old-path reference outside CHANGES.md. The raw.githubusercontent curl URLs only work once this is pushed. The static/index.html edit was not viewed in a browser.

## Miner-control: SCREEN_SESSION option and "no engine" mode

**What:** `Miner-control/miner-control.conf.sh` has `SCREEN_SESSION` true/false after `ALWAYS_LOGS`. true = miner in a screen session as before. false = no screen, miner in its own process group with output in the service journal ( the start/stop code from `no-container-docker_events_monitor--no-screen-log-aux.sh` is now inside `miner-control.sh` ). Also, `DOCKER=false` and `PODMAN=false` together is now valid: nothing is watched, the miner starts with the service, is restarted if it dies, and stops when the service stops. Previously that combination exited with an error.

**Why:** requested.

**Verified:** `bash -n`; ran the no-screen start / stop functions with a fake `sleep` miner ( started, alive, stopped ). Not run: the screen path after the refactor, the no-engine loop, or anything on a real worker or under systemd.

## Miner-control: clearer STOP_EVENT_DELAY comment

**What:** the comment above `STOP_EVENT_DELAY` in `Miner-control/miner-control.conf.sh` now explains what the pause is for ( container restarts ) and what happens after it in idle and watch mode. No code change.

**Why:** requested.

**Verified:** `bash -n`.

## Miner-control: ALWAYS_LOGS moved above Mode

**What:** `ALWAYS_LOGS` is now the first setting in `Miner-control/miner-control.conf.sh`, above `# --- Mode ---`. Value unchanged.

**Why:** requested.

**Verified:** file re-read; `bash -n`. Not run on a worker.

## Miner-control: per-engine ignored images, conf is now a sudo tee .sh

**What:** `IGNORED_IMAGES` is replaced by `DOCKER_IGNORED_IMAGES` ( under `DOCKER` ) and `PODMAN_IGNORED_IMAGES` ( under `PODMAN` ); an image is ignored only on the engine it is listed under. `Miner-control/miner-control.conf` is now `Miner-control/miner-control.conf.sh`, which runs `sudo tee /etc/rigcontrol/miner-control.conf` ( same style as `write-api.conf` ); the script still reads `/etc/rigcontrol/miner-control.conf`. `miner-control.sh` updated to pass the engine to the ignore check.

**Why:** requested.

**Verified:** `bash -n`; ran the wrapper with paths pointed at /tmp and sourced the result; tested the ignore function per engine ( 3 cases ). Not run on a real worker or with podman.

## Miner-control: POWER_LIMIT removed from the conf

**What:** `POWER_LIMIT` is no longer in `Miner-control/miner-control.conf`; it stays in the gpu service file ( `Environment="POWER_LIMIT="` ) as before. The script default ( empty ) is unchanged.

**Why:** requested - the conf is shared by the gpu, cpu and aux services, and a power limit is GPU only.

**Verified:** conf re-read, no `POWER_LIMIT` left in it. Not run on a worker.

## Miner-control: watch lists run the miner only while a watched container / image exists

**What:** corrected the meaning of `WATCH_CONTAINERS` / `WATCH_IMAGES`. Empty = idle mining ( miner runs only while no container does ). Filled = the miner starts when a matching container starts and stops once none match; other containers are ignored. Startup check follows the same rule. `Miner-control/miner-control.sh` and `miner-control.conf`.

**Why:** reported - my first version used the lists to stop the miner, the opposite of what was meant.

**Verified:** `bash -n`; the match function was tested earlier. The start/stop flow in watch mode was not run on a real worker.

## Miner-control: conf starts with docker / podman / no-container flags and a container / image watch list

**What:** `miner-control.conf` now opens with `DOCKER` and `PODMAN` ( true/false ), replacing `CONTAINER_RUNTIME`; then `WATCH_CONTAINERS` ( exact names ) and `WATCH_IMAGES` ( image prefixes ). With both watch lists empty any container counts ( minus `IGNORED_IMAGES` ); with entries only matching containers stop the miner. `miner-control.sh` watches every enabled engine ( docker and podman together if both true ), exits with a message if neither is true or an enabled one isn't installed. There is no no-container flag: empty watch lists already mean idle mining ( miner runs only while no container does ). Ignore list is checked first.

**Why:** requested.

**Verified:** `bash -n`; ran the ignore/watch matching function on 5 cases. The multi-engine event loop was not run on a real worker or with podman.

## New Miner-control folder: universal docker / podman idle watcher

**What:** new `Miner-control/` at the repo root. `miner-control.sh` is a copy of `Miner-scripts/Docker-Events/no-container-docker_events_monitor-log.sh` (still an installer that writes `/usr/local/bin/miner-control.sh`) with: runtime selection (`CONTAINER_RUNTIME` auto / docker / podman, all `docker` calls go through it), `/etc/rigcontrol/miner-control.conf` loaded at start, and `IDLE_CHECK_INTERVAL` / `STOP_EVENT_DELAY` tunables ( were fixed 2 s / 3 s ). `service-files/` are copies of the Docker-Events ones with the script changed to `miner-control.sh`, renamed `miner-control_{gpu,cpu,aux}`, and `Requires=docker.service` changed to `Wants=` plus `podman.socket` in `After=` so they also start on podman hosts. `miner-control.conf` holds runtime, idle loops/interval, stop delay, `IGNORED_IMAGES`, power limit and log settings; values use `${VAR:-default}` so service `Environment=` still wins. The old `IDLE_CONFIRM_LOOPS=7` line in the services moved to the conf ( default 7 ). Originals in Docker-Events untouched.

**Why:** requested - one script for docker and podman that stops the miner while a container runs and starts it when idle.

**Verified:** `bash -n` on the script only. Not run on a real worker, with podman, or under systemd.

## Backups: Delete summary is just OK / failed counts

**What:** the last line of a Delete in Action Output is now `Done: Delete - 3 OK, 1 failed`, the same as Backup and Restore. The step lines before it still show each item as `deleted` or `FAILED (reason)`. `static/js/app.js`.

**Why:** requested.

**Verified:** `node --check`; uses the same count helper as Backup and Restore. Not run in a browser or against DynamoDB.

## Backups: Backup and Restore summary is just OK / failed counts

**What:** the last line of a Backup or Restore in Action Output is now `Done: Backup - 3 OK, 1 failed` ( `Done: Restore - ...` ), the same style as the other summaries, instead of listing each item. The step lines before it still show each item with its result and any failure reason. Delete's summary is unchanged ( `Done: Delete - wallets OK, ...` ). `static/js/app.js`.

**Why:** requested.

**Verified:** `node --check`; ran the count helper on sample results. Not run in a browser or against DynamoDB.

## Backups: confirm popups list the selected items ( replaces the record counts )

**What:** the Backup, Restore and Delete confirmation popups now say how many list items are selected and name them, for example `2 items selected:` then `Wallets` and `Overclocks`. The record counts read from the server that the previous change added to these popups are gone ( no extra server request before the popup ). Backup still asks, Restore with `Import missing entries only` still asks, and the existing warnings are unchanged. `static/js/app.js` ( `backupSelectedText` replaces `backupItemCountText` ).

**Why:** reported - the count meant the items selected in the list, not the rows inside the files.

**Verified:** `node --check`; ran the helper on a sample list. Popups not seen in a browser.

## Backups: confirm popups with item counts

**What:** Backup now asks for confirmation ( it did not before ), and the Restore and Delete confirmations list the item count of each selected file and the total, for example `Wallets: 65 items`, `Total: 66 items`. Backup shows the counts of the LOCAL files, Restore the counts in DynamoDB, Delete the counts of the source being deleted ( Local files or the DynamoDB backup ). A restore with `Import missing entries only` ticked now also asks ( it did not before ). The counts are read from the server just before the popup; a count that can not be read shows `?` and the total says so. The existing warnings ( server file restore, delete can not be undone ) are unchanged. `static/js/app.js` ( new `backupItemCountText` ).

**Why:** requested.

**Verified:** `node --check`; ran the count function with a fake server ( counts, a missing count, a failed request ). The popups were not seen in a browser and nothing was run against DynamoDB. The Restore count needs the DynamoDB connection, so with no connection it shows `?`.

## Backups: item count after each Backup / Restore step

**What:** in Action Output each Backup and Restore step now has a second line when it finishes, with the number of items the server reported for that file, for example `Backups: Backing up to DynamoDB (1/3): wallets...` then `Backups: wallets - 65 items` ( or `wallets - FAILED (AccessDenied)` ). Delete shows `wallets - deleted` or the failure the same way. The final `Done: Backup - wallets OK, ...` line stays OK / FAILED only, without counts. `static/js/app.js`.

**Why:** requested - item counts for each step.

**Verified:** `node --check`; ran the Backup step loop with a fake server ( 65 items, a failure, 1 item ): the step, count and summary lines came out as above. Not run in a browser or against DynamoDB.

## Backups: shorter Action Output messages for Backup, Restore and Delete

**What:** each step line now only names what is being done, for example `Backups: Backing up to DynamoDB (2/5): wallets...` ( before, it also repeated the results of the earlier steps ). The result is one summary line with each item and OK or FAILED, for example `Done: Backup - wallets OK, overclocks FAILED (AccessDenied), flightsheets OK`; Restore and Delete the same with `Done: Restore - ...` / `Done: Delete - ...`. The item counts are no longer in the text. Delete shows `Backups: Refreshing item list...` while it reloads the preview. `static/js/app.js`.

**Why:** requested.

**Verified:** `node --check`; ran the summary function on sample results. Not run in a browser or against DynamoDB.

## Backups: Check Config and Test DB Connection show as popups only

**What:** the result of Check Config and of Test DB Connection ( success or failure ) is shown as a popup only. They no longer write to the Backups tab status text or to Action Output, and the "Checking config..." / "Testing DynamoDB connection..." progress texts are gone. `static/js/app.js`.

**Why:** requested.

**Verified:** `node --check` only. Not run in a browser. A slow DynamoDB test now gives no sign of progress until the popup appears.

## Backups: Import Access Keys stays in the Backups tab only

**What:** the Import Access Keys messages ( uploading, result, failure ) no longer go to Action Output; they show in the Backups tab status text ( and the alert for errors ) only. Action Output now only gets Backup, Restore and Delete progress and results from the Backups tab, plus the "Select at least one file first" / "deleting LOCAL server files is not allowed" messages. `static/js/app.js`.

**Why:** requested.

**Verified:** `node --check`; all three messages of `importAccessKeysFile` keep the message in the Backups tab. Not run in a browser.

## Backups: list loading and Preview stay in the Backups tab only

**What:** the messages of loading the file list and of Preview ( loading, item count, failures, "Select at least one file first" for Preview ) no longer go to Action Output; they show in the Backups tab status text ( and the alert for errors ) only. Now in Action Output: Backup, Restore and Delete progress and results, and Import Access Keys. Check Config and Test DB Connection are also Backups tab only. `static/js/app.js`.

**Why:** requested.

**Verified:** `node --check`; checked every `setBackupsStatus` call in `loadBackupFiles` and `runBackupsPreview` now keeps the message in the Backups tab. Not run in a browser.

## Backups: Backup, Restore and Delete progress and results only in Action Output

**What:** the progress ( `Backing up to DynamoDB (2/5): file...` ), the results and the failures of Backup, Restore and Delete are now written only to Action Output ( `Backups: ... ` ); they no longer go to the status text of the Backups tab and no longer open an alert, including the "finished with errors" result. Kept as before: the confirmation questions, the "Select at least one file first" and "deleting LOCAL server files is not allowed" messages ( status text + alert + Action Output ), and the other Backups messages ( list loading, Preview ) which show in both. Check Config and Test DB Connection still stay in the Backups tab only. `static/js/app.js` ( new `setBackupsActionOutput` ).

**Why:** requested.

**Verified:** `node --check` and a run of the new helper with sample messages ( repeats are not written twice ). Not run in a browser or against DynamoDB. A failed Backup / Restore / Delete now has no popup, so check Action Output for the result.

## Backups: Check Config and Test DB Connection stay in the Backups tab only

**What:** the messages of the Check Config and Test DB Connection buttons ( progress, result and failure ) are no longer written to Action Output; they only show in the Backups tab status text ( errors still show the alert ). Everything else on the Backups tab still goes to Action Output. `static/js/app.js` ( `setBackupsStatus` has a third argument that keeps a message in the Backups tab ).

**Why:** requested.

**Verified:** `node --check` and a run of `setBackupsStatus` with sample messages ( normal messages reach Action Output, the Backups-only ones do not ). Not run in a browser.

## Backups: status messages also go to Action Output

**What:** every status message of the Backups tab ( loading the file list, Backup / Restore / Delete progress and results, Preview, Check Config, Test DB Connection, Import Access Keys, and the errors ) is now also written to Action Output as `Backups: <message>`, newest on top. A message that repeats the previous one is not written twice. The status text under the Backups tab and the error alerts are unchanged. `static/js/app.js` ( `setBackupsStatus` ).

**Why:** requested - any status changes should show in Action Output.

**Verified:** `node --check` only. Not run in a browser or against a DynamoDB backup. A Backup / Restore / Delete of many files writes one row per file step ( `Backup (2/5): file... ` ), so those runs add several rows.

## Apply Stats shows the result in Action Output

**What:** pressing Apply on the Stats tab now writes to Action Output, in the same style as the server settings: a `# Stats settings` block ( collection on / off, interval, max history, the workers it was sent to ) between two `# Stats settings` lines, then `Done: Stats settings - sent to N workers. Workers do not send a reply`. On a failure the block shows `failed (reason)` and the summary says `Done: Stats settings - failed (reason)`. The values shown are the ones the server sent on to the workers. `static/js/app.js` ( new helper `addActionOutputBlock`, also used by the server settings block ). The `Applied to N workers` status text and the failure alert are unchanged.

**Why:** requested.

**Verified:** `node --check`; ran the function with a fake server reply: the block and summary for a success and for an HTTP 500. Not run in a browser or against a server. The server only publishes the setting to each worker, it does not wait for one, so `sent` means published, not applied by the worker.

## Themes: colour names centred above their pickers

**What:** `static/css/app.css`. The small names above the pickers ( Bg, Border, A, B, Active ... ) were centred over the picker plus its ✕ where there is one, so they sat off to the side of the colour. The ✕ is now placed beside the picker without taking width ( room is kept at the right ), so the name is centred over the colour itself. The caption width also matches the picker width ( 36px ).

**Why:** reported - some of the Bg etc. names were not centred above their colours.

**Verified:** static render of the Colors tab in the preview panel: Info Panels ( Border, Bg ✕ ), Action Output ( Text, Bg ✕ ), Worker Rows ( A, B ✕ ), Worker Search, Tab Text, WD Text all show the names centred over the pickers. Not opened in the full dashboard. The group's `Size` / `Color` header names are unchanged ( left aligned over their column ).

**Note:** the ✕ uses `:has()` to reserve its space, which needs a current Chrome / Edge / Firefox ( 2023 or later ).

## Themes: Worker Rows A / B captions

**What:** the `Worker Rows` row in Themes > Colors and Sizes now has `A` and `B` written above its two pickers ( B keeps its ✕ after it ), like the other multi colour rows. The tooltips are unchanged. `static/index.html` only; ids and theme keys unchanged.

**Why:** requested.

**Verified:** jsdom check: both ids and the ✕ exist once, A and B under their captions, tags balanced. Not opened in a browser.

## Themes: Bg last in the Bg / Border rows

**What:** in Themes > Colors and Sizes the rows with a background and a border now list the border first and the background last, with the transparent ✕ after the background where there is one: `Info Panels` ( Border, Bg ✕ ), `Input`, `Editor`, `Worker Search` ( Border, Bg ). `Action Output` already ended with Bg ✕. `static/index.html` only; ids and theme keys unchanged.

**Why:** requested - Bg last with the clear ✕ after it, like the other rows.

**Verified:** jsdom check: the order in each row as above, all 49 colour pickers still there, div and span tags balanced. Not opened in a browser.

## Themes: Worker Search background and border on one row

**What:** in Themes > Colors and Sizes `Worker Search Bg` and `Worker Search Border` are now one row `Worker Search` with Bg and Border ( names above the pickers ). `static/index.html` only; ids and theme keys unchanged ( `color-search-bg`, `color-search-border` ).

**Why:** requested.

**Verified:** jsdom check: both ids exist once, in the one row under their captions; all 49 colour pickers still there. Not opened in a browser.

## Themes: Info Panels background and border on one row

**What:** in Themes > Colors and Sizes `Info Panels` ( with its transparent ✕ ) and `Panel Border` are now one row `Info Panels` with Bg ( + ✕ ) and Border. `static/index.html` only; ids and theme keys unchanged ( `color-surface-panel`, `color-border-panel` ).

**Why:** requested.

**Verified:** jsdom check: the three ids exist once each, in the one row; all 49 colour pickers still there. Not opened in a browser.

## Themes: Input and Editor colours on one row each

**What:** in Themes > Colors and Sizes `Input Background` + `Input Border` are now one row `Input` ( Bg, Border ), and `Editor Background` + `Editor Border` one row `Editor` ( Bg, Border ), with the colour names above the pickers. `static/index.html` only; ids and theme keys unchanged.

**Why:** reported - these should not be separate titles.

**Verified:** jsdom check: each of the four ids exists once, sits in its row under the right caption, all 49 colour pickers are still there. Not opened in a browser.

## Themes: Watchdog and status moved under Page and tabs

**What:** in Colors and Sizes the first column is now `Text`, `Page and tabs`, `Watchdog and status`; `Popouts and modules` is the second column and `Worker list` the third. `static/index.html` only ( the box moved, nothing inside it changed ).

**Why:** requested.

**Verified:** jsdom check of the page: the columns hold the boxes above, all 49 colour pickers are still there and the div tags are balanced. Not opened in a browser.

## Themes: Page and tabs moved under Text

**What:** the Colors and Sizes boxes are now in three columns: `Text` with `Page and tabs` under it, `Popouts and modules` with `Watchdog and status` under it, and `Worker list`. ( Before, they flowed across in rows, so Watchdog and status sat under Text. ) `static/index.html` wraps the boxes in three `color-scheme-col` columns and `static/css/app.css` styles them ( the box rules now match boxes inside a column ). Nothing inside the boxes changed.

**Why:** requested.

**Verified:** jsdom check of the page ( the three columns hold the boxes above, all 49 colour pickers still there, div tags balanced ) and a static render of the tab in the preview panel ( Page and tabs sits directly under Text ). Not opened in the full dashboard.

## Themes: colour names written above each picker in the multi colour rows

**What:** in Themes > Colors and Sizes the rows with several colours now show the name of each colour in small text above its picker: `Tab Text` ( Color, Active, Hover ), `WD Text` ( Active, Paused ), `Status Text` ( Error, Warn, Muted, Uptime, Shares ) and `Action Output` ( Text, Bg ). `static/index.html` ( new `color-pick` / `color-pick-cap` wrappers ) and `static/css/app.css`. Ids and theme keys unchanged.

**Why:** requested - write the colour names along the top ( color, active, hover ... ).

**Verified:** jsdom check: every picker id is unique and sits under its caption; static render of the Colors tab checked in the preview panel ( captions sit above the pickers, those rows are a little taller ). The full dashboard was not opened in a browser.

## Themes: all colours of one text type on one row with one label

**What:** in Themes > Colors and Sizes the text rows that were split by state / kind are merged, each into one row with one label ( `static/index.html` ): `Tab Text` ( size, normal, selected, hover ), `WD Text` ( active, paused ), `Status Text` ( error, warning, muted, uptime, shares good ). With `Action Output` ( size, text, background ) from before. Each picker keeps its own tooltip saying which colour it is. Ids and theme keys are unchanged, so existing themes work as before.

**Why:** reported - all the colours for a text type are meant to be on one line with one label.

**Verified:** jsdom check of the page: every moved id exists once, each sits in the merged row, and every colour / size key the script knows still has a control. Row width not seen in a browser ( the 5 pickers of Status Text make that row the widest ).

## Themes: Action Output size, text colour and background on one row

**What:** in Themes > Colors and Sizes the two rows `Action Output Text` and `Action Output Bg` are now one row, `Action Output`: text size, text colour and background colour ( with its transparent ✕ button ) side by side. Ids and theme keys are unchanged ( `size-action-output`, `color-action-output-text`, `color-action-output-bg` ). `static/index.html` only.

**Why:** requested.

**Verified:** each id exists once in the page ( jsdom check ) and the script still finds them. Layout not seen in a browser: the two colour pickers share the row's colour column, so that column is wider on this row.

## Themes: "Status Output" renamed to "Action Output"

**What:** in Themes > Colors and Sizes the rows `Status Output Text` and `Status Output Bg` are now `Action Output Text` and `Action Output Bg`, and their tooltips say action output ( `static/index.html` ). Ids and theme keys are unchanged.

**Why:** requested - same name as the Action Output box.

**Verified:** searched the page, READMEs and IMPORTANT-UPDATES.md; no "status output" text is left. Text-only change, not seen in a browser.

## Action Output: scrolls to the top when closed, X works while expanded

**What:** `static/js/app.js`. ( 1 ) When the expanded Action Output closes ( it loses focus ) it is scrolled back to the top, so the newest line is what shows in the one line view. ( 2 ) The X ( clear ) button now works while the box is expanded: pressing the button used to take focus away from the box, the box collapsed and shrank before the click landed, so the click missed. The button no longer takes focus on mouse down, so the box stays open and the click clears it ( the box closes as before when you click anywhere else ).

**Why:** reported.

**Verified:** `node --check` only. Reasoned from the focus based expand / collapse code; not tested in a browser.

## Server settings output shows the saved SMS numbers

**What:** the `# Server settings` block in Action Output has a new line after Notifications: `# SMS numbers: primary 17057902895, secondary not set - OK`. The numbers come from the settings the server sends back after saving ( not from the boxes on the page ), so it shows what is stored. `static/js/app.js` only.

**Why:** reported - the saved SMS numbers were not shown.

**Verified:** `node --check` and the report code run on sample data ( both numbers set, secondary empty ). Not seen in a browser or against a server.

## Server settings block starts on a new line after the timestamp

**What:** the `# Server settings` block in Action Output now starts on its own line under the timestamp ( the block text begins with a line break, like the worker reply rows ), so the first `# Server settings` line is no longer on the same line as the time. `static/js/app.js` only.

**Why:** requested.

**Verified:** `node --check` only. The line break works the same way as the worker replies ( `pre-wrap` rows ); not seen in a browser.

## Server settings Apply shows details and a summary in Action Output

**What:** pressing Apply on the Server tab ( or Enter in the refresh interval box ) now writes a block to Action Output, one commented line per setting between two `# Server settings` lines, for example `# Offline threshold: 300s - OK` or `# Command ack timeout: 10s - failed (HTTP 500)`, followed by a summary line `Done: Server settings - OK` or `Done: Server settings - 2 of 7 failed`. Lines: Refresh interval ( `unchanged` when it was not changed ), Offline ping interval, Offline threshold, Notifications ( shows the email / SMS / Docker switches that were saved ), SMS test ( only when the test text failed and SMS was turned off again, with the reason ), WS push min interval, Missed refresh threshold, Command ack timeout, Command retry max age. The block is one row so the lines read top to bottom, the summary is the newest row ( above it ), like the other `Done:` lines. Existing behaviour is unchanged: the `Saved` status text and the alert on a failure. Change in `static/js/app.js` ( `applyServerSettings`, new `trackServerSetting`, `serverSettingsReportText`; the two save functions now return their promise ).

**Why:** requested.

**Verified:** `node --check` passes; ran the report code on sample results ( all OK, a failed request shared by two settings, a failed SMS test ): the block, the failed count and the summary came out as described. Not run in a browser or against a server.

## New theme: [Style] Grey

**What:** added `themes/[Style] Grey.json` ( theme name `[Style] Grey` ): the same settings and the same keys as `[Style] Dark` ( layout, shapes, text sizes, alignment, panel layout ) with dark and light greys instead of near black: page `#1c1c1c`, header `#262626`, rows `#232323` / `#2b2b2b`, panels / popouts `#333333`, row header and buttons `#3a3a3a`, borders `#4a4a4a`, hover `#3d3d3d`-`#4a4a4a`, selected `#505050`, text `#e2e2e2`-`#f0f0f0`. The tab bar stays transparent. Everything not listed uses the dashboard default.

**Why:** requested.

**Verified:** file loads as JSON, all colours are valid hex or `transparent`, it has exactly the keys of `[Style] Dark` with the same layout values, and the name is unique among the themes. Not looked at in a browser, so the contrast is unchecked by eye.

## New theme: [Style] Dark

**What:** added `themes/[Style] Dark.json` ( theme name `[Style] Dark` ) from your `dark (1).json` ( was named `dark` ). Your 34 settings are unchanged. The theme only sets the near black surfaces, text sizes and layout, and everything else stays at the dashboard default after the reset on load. Added 12 colours so the borders, inputs, editors and hover / selected backgrounds are neutral grey instead of the default blue grey: `color-border-panel`, `color-border-modal`, `color-border-list`, `color-input-bg`, `color-input-border`, `color-editor-bg`, `color-editor-border`, `color-button-border`, `color-button-hover-bg`, `color-tab-border`, `color-tab-hover-bg`, `color-list-item-selected`. All other keys ( button group colours, status colours, wallpaper ) are left out on purpose.

**Why:** requested - rename and check for missing tags.

**Verified:** file loads as JSON, all colours are valid hex or `transparent`, every key is one the dashboard knows and the name is unique among the themes. Not looked at in a browser; remove the 12 added lines if you prefer the default blue grey borders.

## Theme JSON import saves the theme on the server

**What:** in the Themes > JSON box the button is now `Import` ( was `Apply` ) and it saves the pasted theme to the server's themes folder, then applies it. The name is taken from the pasted JSON; if there is none ( or it has characters a file name can not have ) you are asked for one. If a theme with that name already exists on the server you are asked before it is overwritten. If the server save fails you get a message and the theme is still applied on this browser only. Changes in `static/js/app.js` ( `applyPastedColorSchemeJson`, new `promptValidThemeName` ) and `static/index.html` ( button text / tooltip ).

**Why:** reported - importing a theme did not save it to the server, you had to press Save afterwards.

**Verified:** `node --check` only. Not run in a browser or against a server. Saving needs the same access as the Save button.

## SMS test popup shows the reason it failed

**What:** when the test text sent after turning SMS on fails, the popup now lists the reason under "Reason:" ( for example `HTTP 401 error: Unable to create record: authentication failed, account ... is not active` ). The server keeps the last SMS error ( Twilio's message, "Twilio is not set up" or "Missing phone number" ) and returns it in `sms_test.errors` from `POST /api/notification-settings` and `POST /api/notifications/on` ( cut to 400 characters ); `static/js/app.js` shows it.

**Why:** requested.

**Verified:** both scripts compile and `node --check` passes; ran the new function against a fake Twilio client that raises the 401 error from your log, and with Twilio not set up: the reason came back in `errors`. Popup not seen in a browser; not run against real Twilio. Needs the server restart and the new `app.js`.

## Fix: settings could not be saved in Docker ( Device or resource busy )

**What:** `write_text_atomic` in both server scripts writes a temp file and renames it over the target. `rigcontrol_config.json` ( and `.env` ) are single files bind-mounted into the container, and Docker refuses a rename onto them: `[Config] Error saving settings: [Errno 16] Device or resource busy: '/app/rigcontrol_config.json.tmp' -> '/app/rigcontrol_config.json'`. When the rename fails with busy / cross-device / permission, the text is now written straight into the existing file ( same file kept, so the mount keeps working ) and the temp file is removed. Other errors ( disk full, ... ) still raise. Normal systems still use the rename.

**Why:** reported from the server log - settings changes ( SMS switches, telemetry columns, refresh and notification settings ) were not being written to `rigcontrol_config.json`, so they came back after a restart.

**Verified:** both scripts compile; tested the function on a temp file: normal rename works, a forced busy error falls back to an in-place write with the same file kept and no temp file left, a disk full error is still raised. Not run in Docker. Needs the server restart.

## README: link to the Twilio sign up / free trial docs

**What:** the email / sms notifications line in `README.md`, `rigcontrol_dashboard_server_pi/README.md` and `rigcontrol_dashboard_server_windows/README.md` now has a link, `Twilio sign up and free trial docs` ( https://www.twilio.com/docs/usage/trials ), next to the note that a paid subscription may be needed after the free trial.

**Why:** requested.

**Verified:** the link address was taken from Twilio's own search result for the trial docs; I did not open the page in a browser. Text-only change.

## SMS test text when SMS is turned on ( turned off again if it fails )

**What:** when a settings save turns an SMS switch on ( primary or secondary, normal or Docker State Change ), both server scripts now send one test text to that number straight away ( `run_sms_enable_test`, used by `POST /api/notification-settings` and `POST /api/notifications/on` ). If the text fails ( Twilio error, Twilio not set up, free credit used up ) the switches that were just turned on are turned off again and saved, and the reply carries `sms_test` with the failed channels. The dashboard ( `static/js/app.js` ) then unticks the boxes and shows "The test text failed ... that SMS was turned off again". Switches that were already on are not tested, and nothing is sent when no SMS switch changed to on.

**Why:** requested - when SMS is enabled, test it and disable right away if it fails.

**Verified:** both scripts compile and `node --check` passes; ran the new function against a fake Twilio client: no change sent nothing, a good test kept the switches on, a failing test turned the new switches off and saved once. Not run against real Twilio, a real server or a browser. Needs the server restart and the new `app.js`.

## SMS safety: turns SMS off after 3 failed texts in a row

**What:** both server scripts ( Pi `rigcontrol-ws/rigcontrol_dashboard_server.py` and Windows `rigcontrol_dashboard_server.py` ) count Twilio SMS sends that fail ( primary, secondary and test sends together ). A successful send resets the count. After 3 failures in a row the server turns off all four SMS toggles ( primary / secondary, and the Docker State Change primary / secondary ), saves the settings, writes it to the server log and sends one email: "RigControl: SMS notifications turned off" with the last Twilio error. Email notifications are unchanged. Turn SMS back on in Settings > Server and press Apply once the Twilio account is fixed. Sends that never reach Twilio ( no Twilio client, missing number ) are not counted, and the count restarts when the notification settings are refreshed.

**Why:** requested - a safety for when the Twilio free / trial credit has ended, so the server stops retrying SMS.

**Verified:** both scripts compile; ran the new code against a fake Twilio client: 2 failures changed nothing, a success reset the count, 3 in a row turned all SMS toggles off, saved once and sent one email, and later failures did not repeat it. Not run against real Twilio or on a real server. Needs the server restart ( server program changed ).

## New theme: christmas - santa clause

**What:** added `themes/christmas - santa clause.json` ( theme name `christmas - santa clause` ): charcoal panels, Santa suit red active tab and panel border, cream text, gold popout borders and accents, red / white / gold / dark buttons, and a Santa wallpaper ( `https://images.unsplash.com/photo-1511600173735-a896042389cf?...`, Santa Claus beside a lit tree by Tim Mossholder, free under the Unsplash License ) at opacity 0.3. Same colour keys as `christmas - colors`.

**Why:** requested.

**Verified:** file loads as JSON, every colour is a valid hex or `transparent`, the theme name is unique. The wallpaper link was found on its Unsplash page ( not loaded in the dashboard ), and the theme was not looked at in a browser, so the colours and contrast are unchecked by eye.

## New theme: christmas - candy cane

**What:** added `themes/christmas - candy cane.json` ( theme name `christmas - candy cane` ): dark cranberry panels and rows, white active tab with red text, white panel borders, red / white / green buttons, and a candy cane wallpaper ( `https://images.unsplash.com/photo-1576025916944-438d601fc0bf?...`, red and white candy canes by Deidre Schlabs, free under the Unsplash License ) at opacity 0.3. Same colour keys as `christmas - colors`.

**Why:** requested.

**Verified:** file loads as JSON, every colour is a valid hex or `transparent`, the theme name is unique. The wallpaper link was found on its Unsplash page ( not loaded in the dashboard ), and the theme was not looked at in a browser, so the colours and contrast are unchecked by eye.

## New theme: christmas - colors

**What:** added `themes/christmas - colors.json` ( theme name `christmas - colors` ): deep evergreen backgrounds, candy cane red active tab / borders / accents, white text, and red, green, white and gold buttons in rotation ( light buttons use dark text ). It has all 157 colour keys the other themes use, transparent page / header / tab bar / action output like the rest, no wallpaper and no toolbar icons. Delivered as a new file only, so `--update --themes` adds it without touching the others.

**Why:** requested.

**Verified:** file loads as JSON, every colour is a valid hex or `transparent`, and the theme name is unique. Not looked at in a browser, so the colours and contrast are unchecked by eye.

## Picker tooltips: Input / Editor colours

**What:** the tooltips of the Input Background, Input Border, Editor Background and Editor Border pickers in `static/index.html` now say what they colour. Editor colours apply to the raw config editors ( agent config, templates, miner / OC raw, watchdog script, raw content ), not to the Send Cmd box.

**Why:** reported - unclear what `color-input-bg` applies to.

**Verified:** checked against the CSS selectors that use the variables. Not run in a browser.

## Pickers for the colours that had none ( Themes > Colors and Sizes / Buttons )

**What:** 17 theme colours already applied from theme files but had no picker. `static/index.html` now has them: **Page and tabs** - Panel Border; **Popouts and modules** - Popout Border, Input Background, Input Border, Editor Background, Editor Border; **Watchdog and status** - Error / Warning / Muted / Uptime / Shares Good Text; **Worker list** - List Border, Selected Item; **Buttons > Toolbar and tabs** - the WD Toggle text picker ( the row had no text picker, so its colours sat one column off; it still follows WD Active Text unless set ); **Buttons > Hover borders** ( new box ) - Apply Stats, Clear and Delete / Danger hover border. No script change: the existing colour map already binds every picker by id.

**Why:** reported - add pickers.

**Verified:** every id exists once and sits in the intended box and tab ( jsdom check of the page ); CSS variables exist for all 17. The pickers were not clicked in a browser, so the column alignment and the colours shown by the pickers were not checked visually.

## Info Panels element ids

**What:** the element ids of the info panel controls are renamed in `static/index.html` and `static/js/app.js`: `stat-panel-shape-select`, `stat-panel-size-select`, `stat-panel-layout-select`, `stat-panel-image-fit-select` are now `info-panel-shape-select`, `info-panel-size-select`, `info-panel-layout-select`, `info-panel-image-fit-select`, and `btn-stat-panel-image-clear`, `btn-stat-panel-image-opacity-up`, `btn-stat-panel-image-opacity-down` are now `btn-info-panel-image-clear`, `btn-info-panel-image-opacity-up`, `btn-info-panel-image-opacity-down`. Not changed: CSS class names ( `.stat-panel`, `.stat-panel-value`, ... ), CSS variables ( `--stat-panel-*` ), localStorage keys and the theme-file keys already renamed to `infoPanel*`.

**Why:** reported - use the Info Panels name in the element ids too.

**Verified:** each new id exists in the page and every reference in the script uses it; no old id is left; `node --check` only. Not run in a browser.

## Theme keys renamed to infoPanel* ( themes match Info Panels )

**What:** the info panel settings in theme files are now `infoPanelShape`, `infoPanelSize`, `infoPanelLayout`, `infoPanelImageUrl`, `infoPanelImageOpacity`, `infoPanelImageFit` ( were `statPanel*` ). All 80 files in `themes/` were renamed ( values unchanged ), and theme export writes the new names. The theme loader reads the new names first and still accepts the old `statPanel*` names, so older exported / pasted themes keep working.

**Why:** reported - themes should match the Info Panels name.

**Verified:** every theme file loads as JSON and none has a `statPanel*` key left; `node --check` only for the script. Not run in a browser. Needs the updated `app.js` too: a server with the old `app.js` ignores the new names.

## Info Panels name used everywhere

**What:** the older names "Info Tiles" and "stat panel(s)" in `static/index.html` ( button / field titles, tooltips ) and `static/js/app.js` ( the WP choice prompt, alerts, console messages ) now say "Info Panels" / "info panels". Element ids, storage keys and theme keys ( `stat-panel-*`, `statPanel*` ) are unchanged, so saved settings and themes keep working.

**Why:** reported - use "info panels" wherever the panels are referenced.

**Verified:** `node --check` only; searched the page, script, READMEs and IMPORTANT-UPDATES.md and no visible "info tiles" / "stat panel" text is left. Not run in a browser.

## Update server: "safe to close this window" comment

**What:** the Send Cmd box text for Update server now has a second comment line under `# updating server, please wait for reply details`: `# safe to close this window`.

**Why:** reported - make it clear the window can be closed while the server updates.

**Verified:** `node --check` only. Not run in a browser.

## Removed themes/Jurassic World.json

**What:** deleted `themes/Jurassic World.json`. `--themes` does not remove files, so delete it on the server too.

**Why:** reported - not wanted ( its wallpaper link was dead ).

**Verified:** no other file refers to it. Not run on a real server / browser.

## Red Ferrari wallpaper, removed Predator 1987-2

**What:** `themes/Red Ferrari.json` has a wallpaper address again: `https://i.pinimg.com/1200x/55/0e/71/550e7142138aacbe4e1de7d8e1a8ccef.jpg` ( 784x1168 ). `themes/Predator 1987-2.json` is deleted. `--themes` does not remove files, so delete it on the server too.

**Why:** reported - the old `wallpapercave.com` link is gone, and the second Predator theme is not wanted.

**Verified:** file loads as JSON; no other file refers to `Predator 1987-2`. The link was not fetched ( not checked that it loads ), and nothing was run in a browser.

## Predator 1987 wallpaper

**What:** `themes/Predator 1987.json` has a wallpaper address again: `https://i.pinimg.com/1200x/3e/ab/e1/3eabe1e402cc8d1649a9292bae870af0.jpg` ( 1137x640 ).

**Why:** reported - the old `wallpapercave.com` link is gone.

**Verified:** file loads as JSON. The link was not fetched ( not checked that it loads ), and nothing was run in a browser.

## Theme wallpapers: dead wallpapercave.com links

**What:** `wallpaperUrl` removed from `Jurassic World.json`, `Predator 1987.json`, `Predator 1987-2.json` and `Red Ferrari.json` ( `wallpapercave.com` is gone, so the links no longer load ). `Jurassic Park 1993.json` now uses `https://i.pinimg.com/1200x/a0/7d/fa/a07dfa01c79c0ed3c0fc1643a083fe98.jpg` ( 538x810 ). The other wallpaper settings ( opacity, fit, tile ) are unchanged and are ignored while a theme has no wallpaper address.

**Why:** reported - those wallpaper links no longer exist.

**Verified:** all five files load as JSON and no theme links to `wallpapercave.com`. The new Pinterest link was not fetched ( not checked that it loads ), and nothing was run in a browser.

## Removed themes/raccoons_color_scheme.json and themes/looney_tunes_color_scheme.json

**What:** deleted both files. `The Raccoons (Evergreen Forest).json` and `Looney Tunes.json` remain. ( The entry about renaming the names inside these two files no longer applies. )

**Why:** reported - they were near copies of the other two files ( 5 settings differ for the Raccoons ). `--themes` does not remove files, so delete them on the server too.

**Verified:** no other file refers to them; theme names are still unique. Not run on a real server / browser.

## Removed themes/Alien (Nostromo)-icons.json

**What:** deleted `themes/Alien (Nostromo)-icons.json`. The Alien themes are now `ALIEN.json` ( `Alien (Nostromo)`, no icons ) and `ALIEN_icons.json` ( `Alien (Nostromo) - icons` ).

**Why:** reported - only two Alien themes wanted. `--themes` does not remove files, so delete it on the server too.

**Verified:** no other file refers to it. Not run on a real server / browser.

## Alien theme names ( ALIEN.json / ALIEN_icons.json )

**What:** file names unchanged. The theme name inside `themes/ALIEN_icons.json` is now `Alien (Nostromo) - icons` ( was `ALIEN_icons` ). `themes/ALIEN.json` stays `Alien (Nostromo)`. `themes/Alien (Nostromo)-icons.json` keeps its own name `Alien (Nostromo)-icons`.

**Why:** reported - keep the two theme files and only change the theme names: one without `icons` in the name, one with.

**Verified:** files load as JSON, no two themes share a name. Not run on a real server / browser.

## Alien themes: names match file names ( ALIEN_icons restored )

**What:** `themes/ALIEN_icons.json` is back with the theme name `ALIEN_icons` ( was `Alien (Nostromo)` ), and the name inside `themes/Alien (Nostromo)-icons.json` is `Alien (Nostromo)-icons`, so both match their file names. `ALIEN.json` stays `Alien (Nostromo)`. Nothing is removed; `remove-unused-files.bat` no longer lists `ALIEN_icons.json`.

**Why:** reported - update the theme names to match instead of removing files. The clash was two files named `Alien (Nostromo)` inside.

**Verified:** files load as JSON, no two themes share a name. Not run on a real server / browser.

## Alien themes: two only ( Alien (Nostromo), Alien (Nostromo) - icons )

**What:** the icons theme name inside `themes/Alien (Nostromo)-icons.json` is now `Alien (Nostromo) - icons`. `themes/ALIEN_icons.json` is removed again. The Alien themes are now `Alien (Nostromo)` ( `ALIEN.json`, no icons ) and `Alien (Nostromo) - icons` ( icons ).

**Why:** reported - one Alien theme with icons ( `icons` in the name ) and one without.

**Verified:** files load as JSON, no two themes share a name. Not run on a real server / browser. `ALIEN_icons.json` stays on the server until deleted there ( `--themes` never removes files ).

## Restored themes/ALIEN_icons.json ( theme name now ALIEN_icons )

**What:** `themes/ALIEN_icons.json` is back ( same content as before, with the newest colour names ). Its theme name inside the file is now `ALIEN_icons` ( was `Alien (Nostromo)` ), matching the file name. Alien themes in the list: `Alien (Nostromo)` ( `ALIEN.json`, no icons ), `ALIEN_icons` ( icons ) and `Alien (Nostromo) icons` ( `Alien (Nostromo)-icons.json`, icons ).

**Why:** reported - there should be two Alien themes, one with icons and one without, and nothing should be deleted. The earlier delete was wrong; the real problem was the duplicate name. `remove-unused-files.bat` no longer lists it.

**Verified:** file loads as JSON, no two themes share a name. Not run on a real server / browser.

## Applying a theme resets layout settings to default first

**What:** `resetThemeCustomizationsForLoad` in `static/js/app.js` ( runs before every theme load ) already reset wallpaper, panel images, list opacity, panel style, toolbar button style / icons and all colours and sizes. It now also resets page / tab / toolbar / workers / info alignment, tab layout ( top / side ), hidden info panels and the Action Output indicator checkbox to their defaults. The theme is then applied on top, so a setting the theme does not contain no longer keeps the previous theme's value.

**Why:** reported - applying a new theme should reset to default, then apply. Toolbar button icons are still kept when the toolbar button lock is on ( your choice ).

**Verified:** `node --check` only. Not run in a browser.

## Applying a theme without toolbar icons clears the previous icons

**What:** `applyThemeDataToolbarBtnIcons` in `static/js/app.js` returned early when a theme had no `toolbarBtnIcons` key, so the icons of the previously applied theme stayed. A theme without the key now resets the toolbar button icons to the default text ( same as an empty `toolbarBtnIcons` ). Still skipped when the toolbar button lock is on.

**Why:** reported - `Alien (Nostromo)` ( no icons ) still showed icons after using `Alien (Nostromo) icons`. `ALIEN.json` has no icon settings; the icons were left over.

**Verified:** `node --check` only; the change is a one line removal. Not run in a browser. If the toolbar button lock is on, icons are never changed by a theme.

## Theme names match file names ( Looney Tunes, Raccoons duplicates )

**What:** the theme name inside `themes/looney_tunes_color_scheme.json` is now `looney_tunes_color_scheme` ( was `Looney Tunes` ) and inside `themes/raccoons_color_scheme.json` it is `raccoons_color_scheme` ( was `The Raccoons (Evergreen Forest)` ). File names are unchanged.

**Why:** reported. The server lists themes by the name inside the file, not the file name, so two files with the same inner name showed as one entry ( the later file in name order won ). `Looney Tunes.json` and `The Raccoons (Evergreen Forest).json` already match their file names.

**Verified:** both files load as JSON and no two themes share a name. Not run on a real server / browser.

## Icon theme names ( Alien (Nostromo) icons, Cotton Candy icons )

**What:** the theme name inside `themes/Alien (Nostromo)-icons.json` is now `Alien (Nostromo) icons` ( was `Alien (Nostromo)-icons` ) and inside `themes/Cotton Candy-icons.json` it is `Cotton Candy icons` ( was `Cotton Candy-icons` ). File names are unchanged. Names are unique, so `Alien (Nostromo)` ( no icons ) and `Alien (Nostromo) icons` are separate entries in the list.

**Why:** reported - theme names should be unique and read as `... icons`.

**Verified:** both files load as JSON and no other theme uses these names. Not run on a real server / browser. Remove the old server copies only if the files were renamed there; the file names did not change.

## Send It with Confirm unchecked no longer uses Send Cmd

**What:** the Send It buttons ( Flightsheet, Overclock, Overclock manual command, Watchdog config, Agent conf, and the worker detail flightsheet / overclock sends ) with Confirm unchecked now send directly, like Start / Stop: the command is not put in the Send Cmd box ( your text there is left alone ), not recorded in the command history, and the replies print in the action output with the summary line. With Confirm checked nothing changes: the command is copied to Send Cmd and the window opens.

**Why:** requested - with Confirm off the Send Cmd window never opened, so its replies went to a hidden pane.

**Verified:** jsdom run on the overclock manual command Send It: unchecked sends the command, leaves the Send Cmd box and window untouched, no history entry, reply and `Done: OK` in the action output; checked fills the box and opens the window. The other Send It buttons use the same helper but were not run one by one. No jsdom errors, `node --check` passes. Not run against a real worker.

## Removed themes/ALIEN_icons.json ( it replaced the Alien theme in the list )

**What:** deleted `themes/ALIEN_icons.json`. Its theme name inside the file is `Alien (Nostromo)`, the same as `ALIEN.json`, and the server loads the files in name order and keeps the last one for a name, so the `Alien (Nostromo)` theme in the list was this file: with the toolbar icons ( including the Send Cmd, Themes and logout icons ) although `Alien (Nostromo)` has no icons. The icons version is `Alien (Nostromo)-icons.json` ( it has its own, newer colours ). `remove-unused-files.bat` lists the file too. Two other pairs have the same clash and were not touched: `Looney Tunes.json` / `looney_tunes_color_scheme.json` and `The Raccoons (Evergreen Forest).json` / `raccoons_color_scheme.json`.

**Why:** reported - the Alien theme without icons in its name was still changing the icons.

**Verified:** inner theme names of all files checked, only these three clashes exist; the loader code read ( `themes[name] = data` in sorted order ). Not run against a server. The file also has to be deleted on your server: `rm <server folder>/rigcontrol-ws/themes/ALIEN_icons.json`, a plain update does not remove files.

## Themes: removed old keys, main tab bar transparent

**What:** in all theme files ( `themes/*.json` ): the four `color-button-notify-*` keys are removed from the 84 files that had them ( the Apply Notifications colours no longer exist ), and the main tab bar background `color-surface-tabs` ( Tab Bar: the Overview / GPU's / CPU's / Stats row ) is set to `transparent` in the 84 files that had a colour, the other file already was. Nothing else in the files changed. The other keys already use the current names, the new colour and size controls ( toolbar, status bar, list text, worker name, Docker header, Apply Server / JSON buttons ) are not added, they follow the old settings until set. The ALL / CPU / GPU mode tab colours ( `color-tab-bg` ) are not touched.

**Why:** requested.

**Verified:** every file still parses as JSON, each file differs from the uploaded `themes-12-08` only by the removed notify keys and the `color-surface-tabs` value ( checked per file ), no `notify` and no non-transparent `color-surface-tabs` left. The look of the themes was not checked in a browser.

## Stats tab button says Apply

**What:** the button in the Stats tab is labelled `Apply` instead of `Apply Stats`. Its colour row in the Buttons tab keeps the name `Apply Stats`.

**Why:** requested.

**Verified:** label read back from the file. Not viewed in a browser.

## Apply Stats, Server Apply and JSON buttons have their own colours

**What:** the `Apply Stats` row of the Buttons tab was shared by three buttons and only half worked: the Apply Stats button took its background and hover from it but its border and text from the Refresh Now colours, and the Server tab `Apply` and the Themes `JSON` button used the same set. Now: `Apply Stats` has its own full set ( text, background, border, hover ) and the button uses all four, in the same blue style as the other Apply buttons ( dark grey background, blue border and text, blue hover ); new rows `Apply (Server)` ( Server tab Apply ) and `JSON (Themes)` ( the JSON button ) each have text, background, border and hover pickers. The two new sets start as aliases of the old ones ( the Server Apply keeps the Refresh Now border and text ), so a theme that sets the `color-button-apply-stats-*` colours ( 84 of the 86 theme files do ) still colours the Server Apply and JSON buttons as before, until one of the new rows is set. The new control ids are `color-button-apply-server-*` and `color-button-json-*`.

**Why:** requested.

**Verified:** jsdom run: all 12 pickers ( 3 buttons x 4 ) set their CSS variable, no errors; grep of the CSS read back. Not viewed in a browser. With the new blue defaults the Apply Stats button changes from the old look ( dark background `#1c1c1c` ) to `#2e2e2e` with a blue hover, and in themes that set the apply-stats text / border colours the Apply Stats button now shows them ( before they only coloured the JSON button ).

## Ranges titles smaller and not bold

**What:** the titles of the rows in the Ranges tab of the Themes window ( e.g. the value names ) use the label text size ( `Labels` in the size settings ) instead of the larger inherited size, normal weight instead of bold, and the secondary text colour.

**Why:** requested.

**Verified:** CSS value read back. Not viewed in a browser.

## Removed the unused Apply Notifications button colours

**What:** the `Apply Notifications` row ( four colour pickers ) is removed from the Buttons tab of the Themes window, with its four entries in the theme maps and its four `--button-notify-*` CSS variables. That button was merged into the single Apply button of the Server tab earlier and nothing used these colours. Saved themes that still contain the `color-button-notify-*` keys ignore them.

**Why:** requested - the colours did nothing.

**Verified:** grep finds no `button-notify` left in the code, `node --check` passes, div count balanced. Not viewed in a browser.

## Themes: Info Panels colour moved to Page and tabs

**What:** the `Stat Panels` colour row moved from the Worker list box to the Page and tabs box ( after Tab Bar ) and is called `Info Panels`. The control id is unchanged, so saved themes keep their value.

**Why:** requested.

**Verified:** row positions read back from the file, the colour input exists once, div count balanced. Not viewed in a browser.

## Themes: box order in Colors and Sizes

**What:** the boxes in `Colors and Sizes` are now in the order Text, Page and tabs, Popouts and modules, Watchdog and status, Worker list ( was Page and tabs, Worker list, Popouts and modules, Text, Watchdog and status ).

**Why:** requested.

**Verified:** box order and div balance read back from the file. Not viewed in a browser.

## Themes: the missing text sizes and text colours

**What:** every text item in `Colors and Sizes` now has both a size and a colour where it makes sense. New text colours ( each starts as the colour in use now, so existing themes look the same until you change one ): Toolbar Buttons ( the tab buttons in windows, was `Tab Text` of the Buttons tab ), Worker Toolbar ( the `.action-btn` buttons of the main toolbar ), GPU List Text ( GPU list rows ), List Item Text ( the lists in windows: flightsheets, overclocks, wallets, watchdog, status log, command history, suggestion lists ), List Item Title Text ( the list titles in flightsheets, overclocks, wallets, watchdog ), Status Bar Numbers, Status Bar Labels, Status Output Text ( the line and its time ). New text sizes: Worker Name Text ( the worker names, Watchdog Active / Paused colours use the same size ) and Docker Header Text ( title of the Docker / miner popout ). Tab Text Active and Tab Text Hover use the Tab Text size, so their Size cell is empty. The new settings are saved in themes under the control ids `color-toolbar-btn-text`, `color-worker-toolbar-text`, `color-gpu-table-text`, `color-list-item-text`, `color-list-item-title-text`, `color-status-value-text`, `color-status-label-text`, `color-action-output-text`, `size-worker-name`, `size-docker-header`. Each is a CSS variable defined as an alias of the one it replaced ( for example `--toolbar-btn-text: var(--tab-text)` ), so until it is set it follows the old setting, and the CSS rules that had that colour or size now use the new variable.

**Why:** requested.

**Verified:** jsdom run: setting each of the 8 new colours and 2 new sizes stores it in the theme and sets the CSS variable ( the colours as hex, the sizes as px ), no jsdom errors; every size and colour input has an entry in the maps; the CSS edits were read back ( 27 rules ). Not checked in a browser: that the picker shows the right starting colour, and that each new colour changes what it should. Only the main rules are wired: for example Worker Toolbar leaves the `.action-tab` and `.reset-btn` buttons on their own colours, and GPU List Text only colours the table cells that had no colour of their own ( status colours stay ). The Backups lists and some other list rows are not wired to List Item Text yet.

## Themes: Colors and Text Sizes in one tab, text size before the text colour

**What:** the Themes window has one `Colors and Sizes` tab ( Style, Colors and Sizes, Buttons, Ranges ), the `Text Sizes` tab is gone. Every row has one title; where an item has a text colour its text size input sits in the same row, before the colour. The boxes have `Size` and `Color` columns. Sizes joined to a text colour: Tab Text ( Tabs ), Worker List Header Text ( Worker List Title ), Worker List Text, Miner Details Text ( Popout Details Text ), Primary Text ( Input Text ), Secondary Text ( Labels ), Accent Text ( Section Headers ), Muted Text ( Hint Text ). The size input tooltip starts with the size name, e.g. `Text size (Labels): ...`. The sizes with no text colour are rows with only the size, at the top of their box: Toolbar Buttons, Worker Toolbar, GPU List Text, List Item Text, List Item Title Text, Status Bar Numbers, Status Bar Labels, Status Output Text. Rows without a size leave the Size cell empty. All ids are unchanged, so saved themes and sizes work as before.

**Why:** requested.

**Verified:** all 16 size inputs and all 152 colour pickers exist once, div count balanced, the rows listed were read back from the file, a static render shows the Page and tabs box with the Size and Color columns and Tab Text with its size and colour on one row. The other boxes and the real dashboard were not checked. Which size goes with which text colour is my choice ( from the CSS: labels use the secondary text colour, section headers the accent colour ), say if one should move.

## Server tab sits before Backups

**What:** the Settings tabs are now Docs, General, Stats, Templates, Server, Backups ( Server was after General ).

**Why:** requested.

**Verified:** tab order read back from the file. Not viewed in a browser.

## Server tab: footer button text no longer wraps

**What:** the Refresh Now, Ping Now and Test Alert buttons in the Server tab footer wrapped their text because the width rule for those buttons only matched the old Actions group. The footer left buttons now get the same auto width and padding as the right ones, and the text of both sides stays on one line.

**Why:** reported.

**Verified:** CSS selectors read back, the rules now match `#refresh-modal .footer-buttons-left .cmd-btn`. Not viewed in a browser.

## Server tab: Docker State Change before Notification

**What:** in the Server tab the `Docker State Change` group and the `Notification` group swapped places ( SMS Numbers, Docker State Change, Notification ).

**Why:** requested.

**Verified:** group order and div balance read back from the file. Not viewed in a browser.

## Server tab: one Apply button

**What:** the Server tab has one `Apply` button that saves everything on the tab: the refresh intervals, offline threshold, SMS numbers and notifications ( as before ) and the WS push, missed refresh and command settings ( was `Save Push / Commands` ). Both groups are checked first, if any value is invalid nothing is sent and the usual message is shown, so the settings are never half saved. Enter in the Normal Interval box applies everything too.

**Why:** requested.

**Verified:** jsdom run: Apply with valid values sends the notification settings, offline ping interval, offline threshold and advanced server settings; with WS Push Min Interval 99 nothing is sent and the WS push message is shown. The second button is gone. `node --check` passes. Not run against a real server.

## Server tab: Commands next to Waiting Commands, actions in the footer

**What:** in the Server tab the `Commands` group moved to the bottom row, left of `Waiting Commands`. The status line at the bottom ( Active, Workers, Offline, Last Notification ) is removed, together with the code that filled it ( `updateStatusDisplay`, and the last notification time set by Test Alert ). The `Actions` group is gone: Refresh Now, Ping Now and Test Alert are now left-justified buttons in the footer bar, `Save Push / Commands` and `Apply` stay on the right.

**Why:** requested.

**Verified:** ids and div balance checked, `node --check` passes, a static render shows the footer with the three buttons on the left and the two on the right. The settings window is narrow in that render so the groups stack in one column, the side by side layout of the bottom row was not seen. Not run in the real dashboard.

## Settings: new Server tab with grouped boxes

**What:** the Settings window has a new `Server` tab ( Docs, General, Server, Stats, Templates, Backups ). All the server related settings moved into it and are grouped in boxes with a title, like the themes window: Refresh ( Normal Interval, Offline Ping, WS Push Min Interval ), Offline ( Offline Threshold, Missed Refresh Threshold ), Commands ( Command Ack Timeout, Command Retry Max Age ), SMS Numbers, Notification, Docker State Change, Waiting Commands and Actions ( Refresh Now, Ping Now, Test Alert ). The status line ( Active, Workers, Offline, Last Notification ) is at the bottom of the tab. General now only has Browser Settings ( Reset browser data ). The Advanced Settings tab is gone. Stats, Templates and Backups are unchanged. The two save buttons keep doing what they did: `Apply` saves the intervals, offline threshold, SMS numbers and notifications, `Save Push / Commands` ( was `Save` in Advanced ) saves WS Push, Missed Refresh Threshold and the command settings. No ids and no code changed except the Waiting Commands list loading when the Server tab opens.

**Why:** requested - the server settings were split between General and Advanced.

**Verified:** every input / button id still exists once, the div count is balanced, `node --check` passes, a static render of the Server tab shows the boxed groups with titles ( viewed at a narrow width only, groups wrap there ). Not run in the real dashboard: saving, the Waiting Commands load and the wide layout were not tested. The README caption `Render tuning... Advanced Server Settings` and its screenshot still show the old layout.

## Status output text default size 12

**What:** the default size of the status / action output text ( `Status Output Text` in the themes size settings ) is 12 px, was 10 px. A size you or a theme set is kept. The box height stays 28 px, the line is 16 px, so a 12 px line fits.

**Why:** requested.

**Verified:** the value is changed in `app.css`. Not viewed in a browser.

## Theme option to disable the action output indicator

**What:** in the themes window, next to Toolbar Button Style, a new group `Action Output` with a checkbox `Disable new text indicator`. Checked, the action output box no longer shows the colored border when new text is added. The choice is saved in the browser and, like the tab layout, saved in a theme file as `actionOutputIndicatorOff` and applied when a theme that has it is loaded; a theme without it leaves your setting alone. The existing theme files are not changed.

**Why:** requested.

**Verified:** jsdom run: the checkbox is in the new group, the border is on by default, off when checked ( stored, border removed ), a theme with `actionOutputIndicatorOff: false` turns it back on, a theme without the key keeps the setting. The look of the group was not checked in a browser.

## Action output summary tracks the command id

**What:** the summary line is now matched by command id. Sending a command returns an id ( the server already did ) and a worker's reply carries it, so each send is a batch with its own id and set of workers. Several batches can be open at once, a new send no longer drops the summary of an earlier one. A reply is matched by id plus worker name, a second reply for the same id and worker ( a retry ) is ignored: not printed and not counted. A reply with an id from no batch ( sent from elsewhere ) prints as a plain row, as before. Before the id has come back from the send, a reply is matched on the worker name. Only the last 20 batches are kept ( finished ones too, they are what recognise duplicates ), older ones are dropped; no timer.

**Why:** requested - the summary was matched on the worker name only.

**Verified:** jsdom run: two overlapping sends to the same two workers with interleaved replies give two correct summaries ( `1 OK, 1 failed` and `2 OK, 0 failed` ), duplicate replies are ignored, a reply with an unknown id prints as a plain row, 25 sends keep 20 batches. A send whose response has no id ( worker name matching ) still gives its summary. The older jsdom scripts were lost with the sandbox and were not re-run. Not run against real workers.

## Action output shows a colored border for 10 s on new text

**What:** when a line is added to the action output ( a send, a reply, a summary, a status link ), the box gets a 1 px border in the accent color ( `--text-accent` ) for 10 seconds, restarted by each new line, and removed when the output is cleared. It is drawn inside the box ( inset shadow ), so the size does not change, it appears at once and fades out slowly over 3 s when the 10 seconds are over ( the expanded box keeps its drop shadow ).

**Why:** requested - to notice that something new appeared without watching the box.

**Verified:** jsdom run: the border class is added with a new line, removed on clear, the timer is 10000 ms. The look was not checked in a browser.

## Important update notes: plain update, not --all

**What:** the Dec 7 and Dec 8 notes in `IMPORTANT-UPDATES.md` said to update with `--update --all`. They now say `--update` ( Pi ) or `-Update` ( Windows ): neither change adds new options to `.env`, `docker-compose.yml` or `rigcontrol_config.json`, so `--all` is not needed. The Dec 8 note also no longer lists the static folder separately, a plain update already copies it.

**Why:** requested.

**Verified:** read back in the file. The older note that says to update with `--update --all` and rebuild ( it changed the Dockerfile ) is left as it was.

## Important update note: dashboard first open

**What:** a Dec 8, 2026 section at the top of `IMPORTANT-UPDATES.md`: the dashboard could show old data on first open, now workers that have not reported lately show `--` until they reply to the refresh, and a worker that misses a refresh shows `--` on the next update. The four "Important update notes" links in the READMEs now say ( Dec 8, 2026 ).

**Why:** requested.

**Verified:** read back in the files.

## Uptime shows -- when there is no data

**What:** the worker uptime shows `--` when the worker has no uptime value ( no data ), instead of `0m`. A real uptime under a minute still shows `0m`.

**Why:** requested - workers pushed without data showed `0m`.

**Verified:** read in the code, `getFormattedSystemUptime(0 / undefined)` returns `--`, `(30)` returns `0m`. Not viewed in a browser.

## Update server adds a comment line above the command

**What:** the command Update server sends now starts with `# updating server, please wait for reply details`, above the update command, so it shows in the Send Cmd box, the output and the history. It is a comment, the shell ignores it.

**Why:** requested - the dashboard restarts during the update and the reply takes a while.

**Verified:** jsdom run: the command sent is `# APPLY_TO=srv1`, the comment line, then the update command. Not run against a real server.

## A worker that missed a refresh is pushed without its old values

**What:** while a dashboard is open, the snapshot pushed to the dashboard no longer carries a worker's last stored values when that worker has not reported for longer than `Broadcast interval` + `WS push min interval` + 1 s ( 14 s with the defaults 10 s and 3 s ), which means it missed the last refresh. That worker is sent as `{ rig, no_data, last_seen, last_seen_formatted }`, so the dashboard shows `--` for its hashrate, power and so on and the totals leave it out, until it reports again. The stored data and the online / offline state are not changed: the offline marking ( `Missed Refresh Threshold` ), alerts and everything else work as before. The age is counted from the last full report ( new `telemetry_updated` ), not from the last check report: a worker that only answers the offline ping keeps its "last seen" fresh but its old values are not sent, so opening a dashboard no longer shows hours old values. Workers that are already offline are sent as before. With no dashboard open nothing changes. Both servers ( Pi and Windows ).

**Why:** requested - after the Windows agent was stopped for updates the dashboard kept showing its hashrate and power for 1 - 2 minutes, until the offline rule marked it. Only data that was reported lately is sent now, never an old copy.

**Verified:** called `build_current_snapshot()` on both servers with a fresh worker ( 5 s old ), a worker that missed a refresh ( 30 s old ) and an offline worker: with a dashboard open the fresh one keeps its values, the missed one is `no_data`, the offline one is `offline`, the stored data stays intact; a worker whose last full report was 2 hours ago but answered a check 2 s ago is also sent as `no_data`; with no dashboard open all are sent as stored. Not run with a live broker and real workers. When a dashboard first opens, workers that have not reported lately show `--` for the first seconds until the refresh replies arrive.

## Update agent no longer opens Send Cmd

**What:** Update agent ( normal and Pi ) still sends through Send Cmd ( recorded in the command history, replies in the Send Cmd output pane ) but the Send Cmd window is no longer opened, and your text in the Send Cmd box is left alone. The action output shows the sending line, then the summary line ending with `Open Send Cmd to see the detailed reply.` on the same line. The Send Cmd output pane is cleared at the start of the send, as opening the window used to do. Update server is unchanged: it still opens the Send Cmd window, because the server restarts during the update and the dashboard reconnects, so the output has to be on screen while it arrives.

**Why:** requested.

**Verified:** jsdom run on Update agent with 2 workers: command sent, one history entry, window stays closed, Send Cmd box unchanged, both replies in the Send Cmd output pane, action output shows the sending line and the summary with the note on the same line. Update server not re-run after reverting it to the earlier code. Not run against a real worker.

## Important update links show the latest date

**What:** the "Important update notes" links in the main, agent, Pi server and Windows server READMEs now say ( Dec 7, 2026 ) instead of ( Dec 6, 2026 ), the date of the newest entry. The date on these links has to be changed whenever a new dated entry is added.

**Why:** requested.

**Verified:** grep shows the four links with the new date and no Dec 6 link left.

## Important update note for the action output summary

**What:** added a Dec 7, 2026 note at the top of `IMPORTANT-UPDATES.md`: commands sent from the dashboard end with an OK / failed summary line, and Send It with Confirm unchecked sends direct.

**Why:** requested.

**Verified:** read back in the file.

## Action output: summary line after all workers reply

**What:** every reply to a command sent to workers still prints as it arrives, and once all workers have replied one summary line follows naming the action that was sent ( `Done: Rebooting 10 workers - 9 OK, 1 failed` , `Done: Rebooting rig-a - OK` for a single worker ). There is no timer: if a worker never replies, no summary line is printed. A new send replaces the batch being waited on. Replies to a command sent through Send Cmd ( Update agent / server, Restart agent, quick actions, the Send It buttons ) always print in the Send Cmd output pane, whether or not the window is open; only the summary line goes to the action output. Direct sends ( Start / Stop / Restart, Enable / Disable, Reboot / Shutdown ) print their replies in the action output.

**Why:** requested.

**Verified:** jsdom run: 3 workers ( 1 OK, 2 failed ) print their three replies then `Done: Rebooting 3 workers - 1 OK, 2 failed`, single worker prints its reply then `Done: Rebooting rig-a - OK`. No jsdom errors, `node --check` passes. Real worker replies were not run.

## Every action with a confirm goes through Send Cmd

**What:** the rule is now: an action that asks for a confirmation sends through Send Cmd ( fills the Send Cmd box, adds the workers line, is recorded in the command history ). Start / Stop / Restart ( CPU, GPU, AUX, ALL, watchdog ) are the exception and stay direct: they send a short keyword ( `gpu.start` ), show only in the action output and are not recorded in the history. Changed: Restart agent ( agent config module ) also goes through Send Cmd. Update agent ( normal and Pi ) and Update server now open the Send Cmd window and run there, so the long install output is read in the Send Cmd output pane. Reboot and Shutdown are direct too: they send `reboot now` / `shutdown now` ( short, nothing to review ), show only in the action output and are not recorded in the history. Already so, unchanged: Quick actions, compare, the Flightsheet / Overclock / Watchdog / config Send It buttons. Without a confirm and not recorded: Enable / Disable, the background loads, Logs, mode and WD buttons.

**Why:** requested.

**Verified:** jsdom run with a fake fetch: Start and Stop ( GPU and ALL mode ) send `gpu.start` / `cpu.stop` with no history entry, Enable sends with no history, Reboot sends with no history entry, Update agent opens the Send Cmd window and records, Restart agent records. No jsdom errors, `node --check` passes. Not run against a real worker.

## Enable / Disable are not recorded in the command history

**What:** the toolbar Enable and Disable buttons now send their `systemctl` command directly, like Start / Stop / Restart, and no longer go through Send Cmd, so they are not added to the command history. They still write their line in the action output and the worker response shows as before. Update agent, Reboot and Shutdown still go through Send Cmd.

**Why:** requested, they are not commands that need to be run again from history.

**Verified:** jsdom run with a fake fetch: Enable and Disable send the `systemctl enable` / `disable` command and no history entry is recorded, Reboot still records one. `node --check` passes. Not run against a real worker.

## Action output lines always say how many workers

**What:** every line written when a command is sent now includes the number of workers it goes to ( the worker name when it is just one: `Starting GPU miners on rig-a`, `Rebooting rig-a` ): `Starting GPU miners on 2 workers`, `Enabling GPU miners (start on boot) on 2 workers`, `Rebooting 2 workers`, `Updating the agent on 2 workers`, `Restarting the agent on 2 workers`, `Sending quick action A to 2 workers`, `Sending flightsheet <id> to 2 workers`, `Sending command to 2 workers`. The server update names the worker it runs on: `Updating the server on <worker>`. A label now holds a `{n}` placeholder and the line is written when the command is really sent ( from `sendCommandToSelectedRigs`, which knows the final target list ), so a send that is cancelled or has no worker selected writes nothing.

**Why:** requested.

**Verified:** jsdom run with a fake fetch, 3 scripts: Start in GPU and ALL mode, Enable, Reboot, silent loads, a raw command, Overclock / Flightsheet Send It, the manual command, the Confirm path and a cancelled Confirm, Quick action A, compare, the Send Cmd box. All lines carry the worker count, no jsdom errors, `node --check` passes. Not run against a real worker.

## Action output names the type of command, not the command text

**What:** the automatic line for a command now says `Sending command to N workers` without the first line of the command, and the actions that have a type say it: `Sending quick action A`, `Sending compare command`, `Sending watchdog config`, `Sending <config name>` ( config editor ), `Sending overclock manual command` ( also in the worker detail ), `Restarting the agent on N workers`. The command text helper is removed.

**Why:** requested, the details of a raw command are not important there.

**Verified:** jsdom run with a fake fetch: Quick action A, compare, a raw command and the Send Cmd box print the lines above, with no command text. No jsdom errors, `node --check` passes. Not run against a real worker.

## Flightsheet and Overclock sends say their ID in the action output

**What:** the action output line for a flightsheet or overclock send now names it: `Sending flightsheet <id> to N workers`, `Sending overclock <id> to N workers`, and for the worker detail flightsheet send `Sending flightsheet <id> ( GPU ) to N workers`. Covers the Flightsheet and Overclock Send It buttons, sending several selected flightsheets ( one line each ), the worker detail flightsheet and overclock send buttons, and the manual py-nvtool command ( `Sending overclock manual command to N workers` ). An unsaved one says `(unsaved)`. When Confirm is checked the line is written when the command is sent from the Send Cmd window, and nothing is written if that window is closed without sending.

**Why:** requested.

**Verified:** jsdom run with a fake fetch: Overclock Send It, Flightsheet Send It, the manual command, the Confirm path ( opens the window, line only after Send ), and a cancelled Confirm followed by a plain send ( generic line, no stale ID ). No jsdom errors, `node --check` passes. Not run against a real worker.

## Every command sent to the workers prints one line in the action output

**What:** a command sent from the dashboard now always writes one line in the action output. Actions that have a label keep it ( `Starting GPU miners…`, `Enabling GPU miners (start on boot)…`, `Rebooting selected workers…`, the update lines ), anything else gets `Sending command to N workers` ( no command text, the line has a time stamp ): the Send Cmd window and raw commands. The rest are named by type: `Sending quick action A`, `Sending compare command`, `Sending watchdog config`, `Sending <config name>` for the config editor, `Sending overclock manual command`, `Restarting the agent on N workers`, and the flightsheet / overclock ID lines below. Background loads that only read a file for a panel ( watchdog config, algo and log term counts, config edit fetch ) and the Logs module stay quiet. Also: Start / Stop / Restart printed their label twice ( once in the button, once in the cpu / gpu / aux / watchdog function ), now only the function prints it, so ALL mode shows a CPU line and a GPU line. The label and the automatic line come from one place ( `sendCommandToSelectedRigs` ), a label is used for the next send only.

**Why:** requested, so every command sent shows something.

**Verified:** jsdom run with a fake fetch: Start in GPU mode prints one line and sends `gpu.start`, ALL mode prints a CPU and a GPU line, Enable and Reboot one line each, a mode switch and the WD toggle print nothing, a silent `cat` prints nothing, a raw command prints `Sending to 2 workers: uptime -p`. No jsdom errors, `node --check` passes. Not run against a real worker.

## Mode buttons and the WD toggle print nothing in the action output

**What:** switching the action mode ( ALL / CPU / GPU / AUX ) no longer writes `Mode: GPU` in the action output, and neither does the page start ( the saved mode is applied on load, which printed it once at every start ). The active mode is still shown on the tab and in the button tooltips. The watchdog toggle ( WD on / off ) prints nothing either now, it is shown by the highlighted WD button and the button tooltips.

**Why:** requested.

**Verified:** `app.js` passes `node --check`, the only `Mode:` output line is gone. Not viewed in a browser.

## IMPORTANT-UPDATES: Dec 7 bullets, most recent first

**What:** the Dec 7, 2026 bullets are now most recent first, going down: stats days + hours, the agent conf sort script and new layout ( new bullet ), the Overclock manual command ( with the module note added to the same bullet ), then the server improvements.

**Why:** requested, the file says newest first. The agent conf script had no bullet.

**Verified:** read back the entry. Not viewed on GitHub.

## Stats: time range in days + hours ( default 6 hours )

**What:** the stats Time Range is now two fields, days and hours ( days can be 0, default 0 days + 6 hours ), 1 hour at the least. The Start Date still follows the range, and the status line says for example `last 6 hours` or `last 1 day 12 hours`. The range is sent to the worker as a fraction of a day ( 6 hours = 0.25 ). The server accepts fractions ( down to about 1 hour, whole numbers are still sent as whole numbers, so the signature stays the same ). The Ubuntu agent ( `rigcontrol_agent.sh` and the copy in `copy-paste-update.sh` ) and the Windows agent now take a decimal `days` in a stats request ( `-0.25 days` works in the SQLite query as it is ). An agent that is not updated answers a fractional range with `missing or invalid 'days'`, whole days still work.

**Why:** requested, so a short range can be shown in more detail. With the 4000 point limit, 6 hours is about 2160 samples at the default 10 s interval, so every sample is shown.

**Verified:** days + hours to days: 0+6 = 0.25, 0+0 = 1 hour, 2+6 = 2.25, 0+36 = 1.5; the labels; the server turns 0.5 / 1.0 / 0.2 / 0 / "x" / 5 into 0.5 / 1 / 0.0417 / 0.0417 / 1 / 5; the SQLite window query with `0.5 days`; `app.js` `node --check`, both agents and both servers parse; 33-check server harness passes. Not run with a real worker and browser. Update the agents ( and the server ) before using hours. Tried on a worker: 6 hours loads, 2079 entries, the chart covers the 6 hours.

## Server: stats history is limited to 4000 points by default

**What:** the stats history request now always carries a point limit: 4000 when the dashboard sends none, at most 10000 ( `STATS_DEFAULT_POINTS`, `STATS_MAX_POINTS` ). The worker already picks evenly spread samples when it has more than the limit. Both servers, no agent change.

**Why:** a 5 day range on a 12 GPU worker was 49058 samples ( about 220 MB, 1234 MQTT chunks ). The server log showed it complete and forwarded, then `[WS] Dropped a client: WebSocketDisconnect` 4 seconds later: the browser closed the connection while receiving that single message, so the charts never updated. The send timeout fix before this was not the cause here ( the drop was a disconnect, not `send timed out` ). 4000 points is about 18 MB, and a chart does not show more points than that.

**Verified:** request test: none -> 4000, 0 or over 10000 -> 10000, a bad value -> 4000, 500 stays 500. 33-check harness passes. Not run with a real worker and browser: please load 5 days again after updating the server.

## Server: a big stats history is not dropped by the 5 s dashboard send timeout

**What:** `ws_send_all` now allows `WS_SEND_TIMEOUT` ( 5 s ) plus one second per MB of the message ( a client has to take at least 1 MB a second ), and the stats history response is turned into text in a thread ( `big=True` ) instead of on the event loop. Both servers.

**Why:** the dashboard send timeout added earlier treated any send over 5 s as a stuck dashboard and closed it. A multi-day stats history can be hundreds of MB ( about 4.5 KB per sample on a 12 GPU worker, about 40 MB a day at 10 s ), so a longer range could be cut off while the browser was still receiving it, and the charts were not updated.

**Verified:** test with a 90 MB response: a fast client gets it, a client slower than 1 MB a second is still dropped, the longest event loop stall while building and sending was 39 ms. 33-check harness passes. Not run with a real worker and browser, so it is not confirmed to be the cause of the charts not changing ( the server log line `[WS] Dropped a client: send timed out` would show it ).

## Agent reference: "Sort the agent conf" section

**What:** a new "Sort the agent conf" section in `rigcontrol_agent/reference.md`, before "Useful commands", with the `rebuild-agent-conf.sh` curl run, the `--dry-run` line and four notes ( backup and no write if a setting would change, other flags heading, descriptions from GitHub, no questions so Send Cmd works ).

**Why:** requested.

**Verified:** the two curl lines match the script's usage lines. Not viewed on GitHub, and the raw link only works once the script is pushed.

## Agent conf template: flags first, descriptions at the bottom

**What:** the new-install agent conf now has the same layout the rebuild script writes: server settings, then the flag sections, then the `USER FLAG DESCRIPTION` block last. Changed in all three places the template lives: `rigcontrol_agent/ubuntu/rigcontrol-agent-local.sh`, `rigcontrol_agent/ubuntu/copy-paste-update.sh` ( the generated copy, same move ) and the agent conf template in `static/js/app.js`. Flags and descriptions are the same lines, only the description block moved. `install.sh --update` now puts flags kept from the old config ( not in the template ) under `# --- other, not in the template ---` before the description block ( it used to add them after the block ), and the rebuild script uses the same heading, so an updated conf is already in the rebuild order.

**Why:** requested, so new installs match a rebuilt conf.

**Verified:** all three files have exactly the same lines as before ( only the order changed, plus the `+` / `;` joining the JS string lines ), `bash -n` on both shell files, `node --check` on `app.js`. `install.sh`'s merge function run on an old messy conf and the new template: values carried over, the extra flag lands above the descriptions, and the rebuild script then reports no change. Not run through a real `install.sh --update` on a worker.

## Agent: `rebuild-agent-conf.sh` re-sorts an older or messy agent conf

**What:** new script `rigcontrol_agent/rebuild-agent-conf.sh`. On a worker it rewrites `/etc/rigcontrol/rigcontrol-agent.conf` in the same order as the current config template: the server settings block first ( with the TLS groups ), then the sections boot wait, command signing, telemetry, local stats history, miner downloads, services, custom miners, per-miner api, then flags the template does not have under `# --- other ---`, and the `USER FLAG DESCRIPTION` block at the bottom in the same order. Descriptions are taken from the current template on GitHub ( `RIGCONTROL_TEMPLATE_FILE` = a local copy of `rigcontrol-agent-local.sh`, `RIGCONTROL_TEMPLATE_URL` = another address ), a flag with no description there keeps its own, and when the template can not be fetched the descriptions already in the file are kept. Values and commented flags are carried over as they are, own comment lines stay with the flag below them, repeated lines for one flag are merged, a comment block at the top of the file stays at the top. `--dry-run` prints the result. The old file is kept as `rigcontrol-agent.conf.bak-<date>`, owner and mode are kept, no restart is needed.

**Why:** requested, to clean up older confs: after updates and edits the description block sits in the middle and the flags are in no order.

**Verified:** on a messy old conf ( flags in no order, description block in the middle, own flag with its own description, repeated and commented lines ): active values identical, commented flag kept, descriptions refreshed from the template, own description kept under `other`, a second run says nothing changed, and with the template unreachable it keeps the file's descriptions. Also on the conf the installer template writes. Not run on a real worker, and not linked from a README yet.

## Overclock module: note above the per-algorithm settings

**What:** a note above "Per-Algorithm Overclock Settings", in the large section title style, starting with `* `, with a blank line below: "* Best to use the miner's own overclocking commands when available, This is meant to be a backup option." and a second line under it, "- Overclocks are only used when the flightsheet has APPLY_OC enabled." ( the flightsheet checkbox is labelled `APPLY_OC` )

**Why:** requested, so the overclock module is not mistaken for the first choice.

**Verified:** the line is in `index.html` above the section header. Not viewed in a browser.

## Manual py-nvtool command: multi-line, one setting per line

**What:** "Manual - py-nvtool Command (selected algo)" in the Overclock module and in the worker detail overclock tab is now a multi-line box (5 lines, drag the bottom corner to make it taller) and holds one `py-nvtool` call per line, the same as the Overclock apply script: `--setmem`, `--setmemoffset`, `--setcore`, `--setcoreoffset`, and `--setpl` only when a power limit is set. Before it was one long line with all the options. Copy and Send it use the whole text.

**Why:** requested. One setting per call is how the apply script runs them, a safer way to apply an overclock, and it is easier to read and edit. Noted in IMPORTANT-UPDATES.md ( Dec 7, 2026 ).

**Verified:** the new line builder gives the expected 4 or 5 lines, `app.js` passes `node --check`. Not viewed in a browser, and a send was not tried on a worker.

## IMPORTANT-UPDATES: Dec 7, 2026 server improvements

**What:** a new Dec 7, 2026 entry in `IMPORTANT-UPDATES.md` listing the server changes of the day: nothing blocking the loop, one scheduler task, one push per refresh, fewer disk writes, the offline rule, the handler split, the redrawn pictures, and how it was checked.

**Why:** requested.

**Verified:** the entry matches the code (5 s ws timeout, 10 s publish timeout, 5 s write delay, 5 s stale check). Not viewed on GitHub.

## README design images redrawn for the current server

**What:** `images/rigcontrol_server_broadcast_flow.png` and `images/rigcontrol_full_worker_server_tree.png` (same file names, so the main README links are unchanged) redrawn. Flow: scheduler tick (1 s), refresh every 10 s, rig replies / push timer / stale check (age of the last report), one WS push, offline threshold and background alert. Process tree: rig agent, broker, one server process with its four tasks, per-kind MQTT handlers, WS push, settings / SQLite in threads, alert worker threads.

**Why:** the old images showed the earlier design (separate broadcast, offline-ping and sweep loops, a 1.2 s coalesce window).

**Verified:** rendered and looked at both PNGs (2720 px wide, like the old ones), on a dark background. The README text around them was not changed.

## Server: fewer settings writes ( shared Pi disk )

**What:** (1) `save_all_settings` skips the write when the settings are the same as the last write (the `last_updated` stamp is ignored for that check, it is only added when a write happens). (2) Worker-report changes (service states, applied flightsheet / overclock) now go through `save_settings_soon()`: one write 5 s after the first change covers every change in between. Saves started from the dashboard settings are still immediate. Both servers.

**Why:** the Pi also runs other things (Home Assistant) on the same disk, and every write is an atomic write with fsync. Before, each changed report was its own write, and repeated saves of identical settings still rewrote the file because of the timestamp.

**Verified:** test: 5 changes in a burst give 1 write, an unchanged explicit save gives 0, a real change gives 1. 33-check harness passes (Pi file). Not run on a Pi. The SQLite status-log writes were not changed (they only happen on events).

## Server: the worker report handler no longer waits for the settings write

**What:** `remember_service_states` is now a plain function. The service state and applied flightsheet / overclock dicts are still updated inline, and when something changed the settings write is started with `spawn_bg(save_all_settings_async())` and not waited for. Both servers.

**Why:** the MQTT handler waited for the disk write before taking the next message, and a Raspberry Pi can be slow at that. An audit of every `async def` for disk or database calls made directly on the event loop found no others (the rest already use `asyncio.to_thread`, or are startup / shutdown only).

**Verified:** test with a settings write that sleeps 1 s: the call returns in 0.0 s, the write still runs once, an unchanged report starts no write. 33-check harness passes (Pi file). Not run on a real Pi.

## Server: first dashboard connection waits for the rigs before the first push

**What:** when the first dashboard connects, the push timer (`WS_PUSH_MIN_INTERVAL`) now starts before the refresh request goes out, like the scheduler's refresh. Both servers.

**Why:** after a server restart the rig list is empty (it only fills from worker reports), so the browser saw "No rigs", then 1 rig (the first report pushed at once), then all 12 over several pushes. The replies are now collected during the wait and sent in one push. The first snapshot is still empty after a restart, since the server keeps no rig data on disk. The `1006` disconnect in the log is just the server restarting.

**Verified:** 33-check server harness passes (Pi file). Not run against real workers or a browser.

## Server: one push per refresh, after the wait for the rigs to reply

**What:** the scheduler now starts the push timer (`WS_PUSH_MIN_INTERVAL`) before it sends the refresh request, `request_broadcast` does nothing while a push is already waiting, and the delayed push also keeps the minimum gap to the last push. Both servers.

**Why:** the first worker report arriving after a refresh pushed straight away (nothing was waiting yet, and the timer only started after the publish), then the timer's push followed about 2 s later. Now the replies are collected during the wait and sent in one push.

**Verified:** test with a 1.5 s minimum: reports arriving inside the wait give a single push at the end of it, not one at the first report. 33-check server harness passes (Pi file). Not run on real workers or in a browser.

## Settings > Docs: link to the Windows worker install

**What:** a new "Add a Windows worker" link in the Settings > Docs list, right after "Add a new worker", opening the agent README section "Windows worker - install" on GitHub.

**Why:** requested.

**Verified:** the link target matches the README heading (`#windows-worker---install`). Not opened on GitHub (the section has to be pushed first) and not viewed in a browser.

## Toolbar agent update asks: worker agent or Pi limited agent

**What:** the toolbar agent update button (selected workers) now opens a small "Update Agent" dialog instead of a plain confirm ("Update the agent on N selected workers?", then one line each: "Yes = the full worker agent." and "No = the Pi limited agent ( limited telemetry, for a Raspberry Pi )."): `Yes` (the full worker agent) sends the existing `updates.agent_update` command, `No` (the Pi limited agent) sends the new `updates.agent_update_pi` (the same command with `--pi`, so the Pi keeps the limited telemetry file), `Cancel` / the X closes it without sending. The buttons are labelled just `Yes` and `No`. The dialog is 430px wide with a blank line above the Yes line. The new command is in `static/config/templates.json` and in the built-in defaults in `app.js`, so a `templates.json` without it still works. The two buttons are disabled in view-only mode like the other update buttons. Ctrl+click compare is unchanged.

**Why:** requested; sending the plain update to a Pi would replace its limited telemetry with the full one.

**Verified:** `node --check`; in jsdom: no workers selected alerts and opens nothing, the dialog shows the selected count, Yes sends `... --update -y`, No sends `... --update --pi -y`, Cancel and X send nothing, Ctrl+click compare still opens no dialog, no page errors. Not viewed in a browser (dialog layout and button colours are unchecked, they reuse the update server dialog styles) and not run against a real worker.

## Server: MQTT handler split per message kind, offline / docker alerts split

**What:** `rigcontrol_dashboard_server.py` ( Pi and Windows ), no behavior change, the previous entry's follow up.

* `handle_mqtt_message` ( about 190 lines ) is a short dispatcher now, one small function per kind of message: `handle_cmd_ack`, `handle_cmd_response`, `handle_stats_response_chunk` ( as before ), `handle_watchdog_alert` ( background ), and for telemetry / check reports `handle_rig_report` which uses `record_rig_report` ( stores the report, says whether the worker was offline ) and `follow_up_pending_cmds` ( warns about a command that never reported a result, re-sends one that was never acknowledged ). None of them waits on a database, a file or a dashboard.
* `check_offline_rigs_and_notify` is split into `_queue_offline_alert` ( one alert per worker per day ), `_docker_state_change` ( tracks Docker containers per worker, says when a change should be reported ) and `_notify_docker_changes` ( the bundled email / SMS, skipped while a dashboard is open ). The Docker notification is queued after the locks are released, it was queued while holding them.
* `remember_service_states` is still awaited in the report handler, it only waits when a worker's service state actually changed, and it writes through a thread.

**Why:** requested.

**Verified:** a differential test that runs the ORIGINAL server file ( before the scheduler change ) and the new one with the same 16 MQTT messages ( telemetry, check, ack with a matching and a wrong rig, responses, restore response, chunked stats, watchdog alert, invalid JSON, ignored topics ): same worker state, pending / running commands, log lines, publishes, database writes, queued notifications and dashboard pushes. The offline / docker check run through 5 scenarios ( default, dashboard open, docker alerts off, notifications off, both ): same notifications queued in both. The earlier 33 check harness still passes on both servers. Not run against a real broker or workers.

## Server: one scheduler task, nothing blocking on the event loop

**What:** `rigcontrol_dashboard_server.py` ( Pi and Windows ).

* **One scheduler instead of three loops.** `scheduler_loop` ( one second tick, started in `lifespan`, cancelled on shutdown ) replaces `broadcast_loop`, `offline_ping_loop` and `maintenance_sweep_loop`. With a dashboard open it publishes the refresh every `BROADCAST_INTERVAL` and schedules a snapshot push, with none open and notifications on it publishes the light check every `OFFLINE_PING_INTERVAL`, every 5 s it marks silent workers offline and runs the offline / docker alert check, and it starts the maintenance sweep as a background task when due. The websocket handler no longer starts, stops and awaits tasks ( about 60 lines ), it only sets `dashboard_since` when the first dashboard connects and clears it when the last one leaves. Removed: the stop events, task handles, `offline_ping_lock`, the never read `broadcast_loop_running` / `offline_ping_running` flags and the `rig_missed_refreshes` counter and its lock. Fixed on the way: the offline ping loop was only started when the last dashboard closed or at startup, so turning notifications on later did nothing until then, the scheduler looks at it every tick.
* **One offline rule, a shorter one while a dashboard is open.** `mark_stale_rigs` marks a worker offline when its last report is older than `OFFLINE_THRESHOLD` ( default 300 s, used for the alerts and when no dashboard is open ) or, while a dashboard is open, older than `min( OFFLINE_THRESHOLD, ( missed refresh threshold + 1 ) x refresh interval )`, 40 s with the defaults ( 3 and 10 s ). The shorter window is counted from the time the dashboard opened, so workers get a full window to answer the first refresh. Same offline data stub as before, built in one place ( `offline_rig_data` ). Changes you can see: workers silent for more than 300 s are now shown offline right when a dashboard opens, also with notifications off; the old counter went offline after 2 to 4 refresh intervals depending on timing, it is now a fixed ( threshold + 1 ) intervals; the Missed Refresh Threshold setting keeps its meaning, its tooltip says so.
* **Pushes to the dashboards can not stall anything.** The five `push_*_to_ws` functions and `broadcast_snapshot` go through one `ws_send_all`: the clients lock is only held to copy the list ( it was held for every send in `broadcast_snapshot` ), the message is serialized once, all dashboards are sent to at the same time, a dashboard that errors or does not take the message in 5 s is dropped from the list and closed. Pushes that come from MQTT messages ( command responses, stats chunks, status log events ) run as background tasks, so a stuck browser no longer holds up telemetry processing. The two second push coalescing is one `schedule_push`.
* **MQTT receive path.** The watchdog alert ( notification + status log database write ) runs as a background task ( `handle_watchdog_alert` ), `resend_pending_cmd`, `restore_services` and the action notice too. Background tasks are kept in a set so they are not garbage collected mid run, and a failure is logged ( `spawn_bg` ). `mqtt_publish` times out after 10 s instead of waiting for a stuck connection.
* **File I/O off the event loop.** `save_all_settings` ( called from about 12 async routes ) now writes through a lock and a temp file renamed over the target ( two writers at the same time, the thread from `remember_service_states` and a route, could interleave and leave a broken `rigcontrol_config.json` ), and async routes use `await save_all_settings_async()`. The three `.env` writers ( refresh interval, offline ping interval, offline threshold ) share `set_env_value` in a thread, templates.json read / write, the accessKeys upload and the backup file size checks run in threads.

**Why:** requested ( simplify the server loop, find anything that blocks the loop ).

**Verified:** a harness that imports the real server file with fake websockets, a stubbed `mqtt_publish` and a slow database, run against the Pi and the Windows server, 33 checks each: a stuck and a failing dashboard cost one 0.5 s timeout ( set short for the test ), the others got the message, the clients lock stays free during a stuck send, a command response with a stuck dashboard and a watchdog alert with a 1 s database return in under 0.1 s and telemetry is accepted meanwhile; the offline rule ( no dashboard: 300 s, dashboard open: 40 s, grace after opening, limit never above the threshold ); the first / second / last dashboard state and the first refresh; the scheduler sends the light check with no dashboard and the refresh with one, marks a silent worker offline, runs the alert check and the sweep, pushes after a refresh and stops on cancel; four writers and a reader on the settings file never saw a half written file; the `.env` routes keep other lines. `pyflakes` shows no undefined names and no `save_all_settings()` or `open()` is left inside an async function. Not run against a real MQTT broker, real workers or a browser. The Windows server needs `python-dotenv` as before.

## Default action mode is GPU

**What:** the mode tabs ( ALL / CPU / GPU / AUX ) start on GPU: `currentActionMode` falls back to `"gpu"` ( was `"all"` ) and the `active` class in `index.html` is on the GPU tab ( it was on CPU, which `setActionMode` corrected at startup ). A browser that already saved a mode keeps it.

**Why:** requested.

**Verified:** a jsdom run of the page with nothing saved: GPU tab active, `currentActionMode` gpu, no errors; `node --check`. Not looked at in a browser.

## Defaults: Confirm checkboxes off, Logs 100 lines / 5 s / auto off

**What:** all the Send "Confirm" checkboxes ( watchdog, agent conf, flightsheet, overclock, and the per service / overclock ones in the watchdog worker panels ) are unchecked by default ( `getSendConfirmPref` returns false when nothing is saved, the `checked` attribute is removed from the four in `index.html` ), so Send sends immediately until a user ticks Confirm. The Logs / configs module starts with Lines `100` ( was 200 ), interval `5` s ( was 10 ) and Auto off ( it already was ), the fallbacks in `fetchLogs`, `startLogsAutoRefresh` and `adjustLogsInterval` match. A browser that already saved a Confirm choice, lines, interval or Auto keeps its own values.

**Why:** requested.

**Verified:** a jsdom run of the page: the four Confirm checkboxes are unchecked, Logs shows 100 / 5 / Auto off, no errors; `node --check`. The per worker Confirm boxes were not opened, they use the same `getSendConfirmPref` default. Not looked at in a browser.

## Efficiency info panels

**What:** the main page info panels get an "Efficiency" panel type: one panel per GPU algo, labelled with the algo name only ( the value `MH/s/W` shows it is the efficiency ), with the hashrate per GPU watt ( for example `5.00 MH/s/W` ) of the selected workers ( all workers when none are selected, workers excluded from totals are left out as for the other panels ). Only workers that mine one GPU algo and report GPU power are counted for that algo ( the same rule as the Efficiency column of the worker list ), workers with two GPU algos, CPU only workers and workers without power are skipped, the tooltip says how many workers are in the figure. "Efficiency" is added to the Info panels dropdown ( key `efficiency` ), shown by default, and is saved and restored with themes through `infoPanelsHidden` like the other panels. Existing themes do not list it, so they show it.

**Why:** requested.

**Verified:** a jsdom run with stubbed worker data: two pearlhash workers ( 2 GH/s at 400 W and 1 GH/s at 200 W ) give `5.00 MH/s/W`, keryxhash `2.00 MH/s/W`, a worker with two GPU algos, a CPU only worker and one without power are not counted; the dropdown lists Efficiency checked, unchecking hides the panels and stores `efficiency`, applying a theme with and without `efficiency` in `infoPanelsHidden` hides / shows them, one selected worker gives only its algo. Not looked at in a real browser, not tried on live data.

## Miner install script installs unzip when it is missing

**What:** `01-miner_install.sh` ( and its copy in `write-script-files.sh` ) installs `unzip` with `apt-get install -y unzip` ( through `sudo` when not root ) when a custom miner `.zip` is extracted and `unzip` is not installed. The "run once `sudo apt install -y unzip`" note is removed from the Miner-scripts README.

**Why:** requested.

**Verified:** the `.zip` case block run under `set -Eeuo pipefail` with `apt-get` and `sudo` stubbed: `unzip` missing calls `apt-get install -y unzip`, `unzip` present extracts and installs nothing; both script copies have the same block. Not run on a worker, a real `apt-get` install was not tried.

## Miner-scripts README: update line says only /usr/local/bin/lib

**What:** "run on each worker to rewrite the miner scripts ( `/usr/local/bin/lib` ) from github", "and the launchers" is removed, `write-script-files.sh` only writes the library files.

**Why:** requested.

**Verified:** docs only.

## Note reworded: the new docker-events scripts ignore a missing miner.conf

**What:** the note in the Miner-scripts README ( Install and update ) and the bullet in `IMPORTANT-UPDATES.md` are one line: the new docker-events scripts ignore a missing `miner.conf` when `MINER_LATEST_VERSIONS=1`.

**Why:** requested.

**Verified:** docs only.

## Worker list opacity default is fully solid

**What:** `WORKER_LIST_OPACITY_DEFAULT` in `static/js/app.js` is `1` ( was `0.2` ). A browser with no saved worker list opacity, or after a reset, and a theme without a `workerListOpacity` value now gets solid rows. Opacity already saved in a browser, and the `workerListOpacity` stored in each theme file ( `themes/*.json` ), are not changed.

**Why:** requested.

**Verified:** the constant is the only default ( the css fallback is already 100% ); the themes were counted, see the reply. Not looked at in a browser.

## Settings > Docs: miner api conf command

**What:** Settings > Docs has a "Write the miner api conf" block with a copy button below "Update the miner scripts": `curl -fsSL ".../Miner-scripts/write-api.conf" | bash`, with a note that it writes `/etc/rigcontrol/api.conf` and overwrites an existing file.

**Why:** requested.

**Verified:** the command is the one in the agent README; `write-api.conf` is a plain script that runs `sudo tee /etc/rigcontrol/api.conf` ( the overwrite note comes from reading it ). Not run, not looked at in a browser.

## Settings > Docs: py-nvtool install block

**What:** Settings > Docs has an "Install py-nvtool ( NVIDIA )" block with a copy button above "Install fan control": the three upstream commands ( `wget` v0.2.0 `py-nvtool.py`, `chmod +x`, `sudo cp` to `/usr/sbin/py-nvtool` ) and a source link to github.com/Akisoft41/py-nvtool. The fan control note now says "Needs py-nvtool ( above )".

**Why:** requested.

**Verified:** the commands are the ones in the Fan-control README step 1; the id is unique and the copy button uses the shared handler. Not run, not looked at in a browser.

## Settings > Docs: fan control install command

**What:** Settings > Docs has an "Install fan control ( NVIDIA )" block with a copy button, below the experimental line and above "Update the miner scripts": `curl -fsSL .../Fan-control/py-nvtool/install_fan-curve.sh | sudo bash -s -- --curve "30:30,45:55,55:65,60:85,65:100"` ( the install example of the Fan-control README ). A line says py-nvtool has to be in `/usr/sbin/py-nvtool` first, the install script does not install it.

**Why:** requested.

**Verified:** the script path and the `--curve` option exist ( `install_fan-curve.sh` parses `--curve` ), the id is unique. Not run, not looked at in a browser.

## Settings > Docs: experimental warning above the miner scripts

**What:** a bold all caps line `[ FOR EXPERIMENTAL USE, TESTING ]` above "Update the miner scripts" in Settings > Docs, so it also covers the launcher and service file blocks below.

**Why:** requested.

**Verified:** the markup only; not looked at in a browser.

## Settings > Docs: service file commands for the no container scripts

**What:** Settings > Docs has copy blocks for the no container service files ( `Docker-Events/service-files/docker_events_{gpu,cpu,aux}-service.sh` ), above the no docker ones. Both "Service files for ..." lines are section headers ( the blue titles ) like "Update the miner scripts".

**Why:** requested.

**Verified:** the three files exist, the ids are unique. Not run, not looked at in a browser.

## `write-script-files-LATEST.sh` renamed to `write-script-files.sh`

**What:** `Miner-scripts/write-script-files-LATEST.sh` is now `Miner-scripts/write-script-files.sh`, content unchanged. The links and curl commands in the Miner-scripts README, Docker-Events README, `lib/readme.md`, the agent README, `IMPORTANT-UPDATES.md` and Settings > Docs use the new name. Older entries in this file keep the old name.

**Why:** requested.

**Verified:** no old name is left outside this file; `bash -n` on the renamed file. The old file has to be deleted on GitHub, anything that still curls the old name ( an older README, a saved quick action ) will fail. Not looked at in a browser.

## Launcher scripts renamed: LATEST and FIXED removed from the names

**What:** `Docker-Events/no-container-docker_events_monitor--LATEST-log.sh` is now `no-container-docker_events_monitor-log.sh`, `Docker-Events/no-container-docker_events_monitor--no-screen-log-aux-FIXED.sh` is `no-container-docker_events_monitor--no-screen-log-aux.sh` and `no-docker_launcher--no-screen-aux-FIXED.sh` is `no-docker_launcher--no-screen-aux.sh`. The content is unchanged. The links in the Miner-scripts README, Docker-Events README, `keryx.md`, the Pi and Windows server READMEs and the Settings > Docs curl commands use the new names. Older entries in this file keep the old names. `write-script-files-LATEST.sh` is not a launcher and keeps its name.

**Why:** requested.

**Verified:** no old name is left outside this file; every markdown link containing "monitor" or "launcher" points to a file that exists. The old files have to be deleted on GitHub, anything that still curls an old name will fail, a worker's installed `docker_events_universal.sh` is not affected. Not looked at in a browser.

## Miner-scripts README: service file links for each launcher type

**What:** the "Launcher scripts" section of `Miner-scripts/README.md` is grouped by type ( no container, no docker, manual install, platform specific ), each with its scripts and links to the service files that go with it ( `Docker-Events/service-files`, `no-docker-service-files`, `Docker-Events/manual install/service-files` ), and says to restart the service from the dashboard after an update. The platform specific ( clore, vast, podman, idle image ) scripts point to the no container service files, those write the same `docker_events_universal.sh`.

**Why:** requested.

**Verified:** every linked path was checked to exist. Not looked at on GitHub.

## Manual install scripts: services moved to separate files

**What:** the four `Docker-Events/manual install/docker_events_{cpu,gpu}[-podman]-manual-install.sh` scripts only write `/usr/local/bin/docker_events_<cpu|gpu>.sh` now. Their systemd unit and `daemon-reload` are in `Docker-Events/manual install/service-files/docker_events_{cpu,gpu}[-podman]-manual-service.sh`, same unit text as before. The `enable` / `start` / `stop` / `status` / `journalctl -f` / `disable` lines that followed the unit ( they ran in that order when the script was run, which stopped the service again right after starting it ) are kept in the service files as comments. A worker has to write the unit once with the service file, then restart the service from the dashboard. Docker-Events README lists them. The other launchers ( the no container monitors, idle-image, clore / vast / podman monitors ) already wrote no services.

**Why:** requested.

**Verified:** `bash -n` on all eight files; the four service files run with `sudo` / `systemctl` stubbed wrote their unit ( gpu podman keeps `ExecStopPost` and `IDLE_CONFIRM_LOOPS`, cpu has no `ExecStopPost` ). Not run on a worker.

## No docker launchers: services moved to separate files

**What:** `no-docker_launcher.sh` and `no-docker_launcher--no-screen-aux-FIXED.sh` only write `/usr/local/bin/docker_events_universal.sh` now ( like the no container monitors ). The three systemd units they wrote, and their `systemctl enable` / `restart` and `journalctl -f` lines, are in `Miner-scripts/no-docker-service-files/no-docker_gpu-service.sh`, `no-docker_cpu-service.sh` and `no-docker_aux-service.sh` ( each writes `docker_events_<gpu|cpu|aux>.service` and runs `daemon-reload` ). The unit names and contents are the same as before, one set is used for both launchers: the screen launcher had `TimeoutStopSec=30`, the no screen one `60`, the files use `60`. Because the launchers no longer enable or restart anything, a worker needs `sudo systemctl enable --now docker_events_gpu.service` once, and a restart after each launcher update. Settings > Docs has copy blocks for the three service files and the note, Miner-scripts README and Docker-Events README link them.

The Settings > Docs note now reads: "The scripts only write /usr/local/bin/docker_events_universal.sh, they do not write or restart any service. After an update restart the service from the dashboard."

**Why:** requested.

**Verified:** `bash -n` on the launchers, the extracted universal scripts and the service files; each service file run with `sudo` / `systemctl` stubbed wrote its unit with the right `OC_FILE`; the units were compared with the ones that were embedded. Not run on a worker, not looked at in a browser.

## Settings > Docs: curl commands for the launcher scripts

**What:** Settings > Docs has a new "Update the launcher scripts" section with a copy button for each: `no-container-docker_events_monitor--LATEST-log.sh` ( screen ), `no-container-docker_events_monitor--no-screen-log-aux-FIXED.sh`, `no-docker_launcher.sh` ( screen ) and `no-docker_launcher--no-screen-aux-FIXED.sh`, each `curl -fsSL <raw url> | bash`. A line says the no container scripts only write `/usr/local/bin/docker_events_universal.sh` ( restart the service after ), the no docker scripts also write and restart the services.

**Why:** requested.

**Verified:** the four paths exist in the repo, which of them write the services was read from the scripts ( the no docker ones run `systemctl enable` / `restart` ). Not run, not looked at in a browser.

## Settings > Docs: ssh commands only, miner scripts update command added

**What:** the two "From Send Cmd ( -y ... )" blocks ( agent and Raspberry Pi agent ) are removed from Settings > Docs, the "Over ssh" blocks stay. A new "Update the miner scripts" block with the `write-script-files-LATEST.sh` curl command and a copy button is added, labelled "Over ssh or from Send Cmd" ( the command asks no questions, so the same one works for both ).

**Why:** requested.

**Verified:** the copy buttons use the shared `data-copy-target` handler ( no per-id code ), the ids are unique, no id removed is used in `app.js`. Not looked at in a browser.

## Quick actions: default C is "update miner versions", A and B are empty

**What:** the default quick actions are now A empty, B empty, C the "update miner versions" script ( was A ). The "update server from github" default ( was B ) is removed. Changed in `static/js/app.js`, `rigcontrol_dashboard_server.py` ( Pi and Windows ) and the shipped `rigcontrol_config.json` ( Pi and Windows ). Quick actions already saved on a server are not changed ( `install.sh --update` keeps your values ), only a new install, or a server with no saved quick actions, gets the new defaults.

**Update:** C is now a curl run: `command -v jq >/dev/null || sudo apt install -y jq` then `curl -fsSL .../Miner-scripts/update_miner_versions.sh | sudo bash -s -- --output`, instead of a 250 line copy of the script. `Miner-scripts/update_miner_versions.sh` is now the plain script ( it was an install wrapper that wrote `/usr/local/bin/update_miner_versions.sh` and ran it ), so arguments can be passed after `--`, for example miner names. The "Update miner versions on workers" section of `rigcontrol_agent/README.md` is updated ( quick action C ). The file has to be on `main`.

The first comment line of C now reads `# update miner versions - latest releases, prints the miner.conf command ( fallback versions, or the versions used when MINER_LATEST_VERSIONS=0 )`.

**Why:** requested.

**Verified:** `node --check` on `app.js`, `py_compile` on both servers, both JSON files load and have a/b empty and c with the script. Not tried in a browser or on a running server.

## Miner-scripts README reorganised

**What:** `Miner-scripts/README.md` is regrouped under headings: What the scripts can do, Install and update ( paths, "Update the miner scripts" with the docker-events note ), Launcher scripts ( screen / no screen, keryx ), Miner downloads ( unzip, sha256, "Miner latest version" with the GitHub token note ), Overclock and power limit, Platform-specific monitors, Useful commands, Development Notes. The text is the same, the loose "Notes" list and the stray "# set power limit" heading are gone. The anchors `#miner-latest-version` and `#update-the-miner-scripts` still work.

**Why:** requested; the page was a mix of unrelated notes.

**Verified:** docs only; the key names, links and commands were counted in the old and new file, none were lost. Rendering on GitHub was not checked.

## Miner-scripts README: shorter sha256 note

**What:** the sha256 bullet in the Notes of `Miner-scripts/README.md` is cut to what it is, the logged results, and `MINER_SHA256_REQUIRE` with the suggested list. The removed detail ( refused twice stops the service, miner names, which miners carry a sha256, `GITHUB_TOKEN` ) is still in the agent conf template description and `IMPORTANT-UPDATES.md`.

**Why:** requested; the note was too long.

**Verified:** docs only.

## Note: new docker-events script needed for the latest miner versions

**What:** `Miner-scripts/README.md` ( "Miner latest version" ) and `IMPORTANT-UPDATES.md` say the old docker-events monitor / launcher / manual start-stop scripts exit on a missing `miner.conf`, so the updated scripts are needed ( `write-script-files-LATEST.sh` does not replace them ), a worker that keeps its `miner.conf` works with either.

**Why:** requested.

**Verified:** docs only; the script names come from the 16 files changed in the previous entry.

## miner.conf not required while the latest version lookup is on

**What:** the 16 launcher / monitor / manual start-stop scripts in `Miner-scripts` ( `no-docker_launcher*.sh`, `manual_*_gpu*.sh`, `Docker-Events/**/*.sh` ) no longer exit with `Missing miner.conf`, they print `No miner.conf ... not needed while MINER_LATEST_VERSIONS is on` and go on. `01-miner_install.sh` ( and its copy in `write-script-files-LATEST.sh` ) has a new `no_pinned` check: when a miner ends up with no version at all ( no flightsheet version, lookup off or failed and the miner not installed, no line in `miner.conf` ) it prints `ERROR: no version for <miner>: ... set the version in the flightsheet, turn on MINER_LATEST_VERSIONS ( agent conf ), or add it to miner.conf` and the install stops. The log line for a new release shows `miner.conf: not set` when there is none. Miner-scripts README note added.

**Why:** requested; with the latest lookup on, `miner.conf` is only a fallback so the worker should not need it.

**Verified:** `bash -n` on all changed scripts; the version functions under `set -Eeuo pipefail` with no `miner.conf` and a stubbed `wget`: lookup ok gives 7.0.0, lookup failed + not installed errors with the new message, flag `0` + no version errors, lookup failed + installed keeps the installed version, the error aborts a `set -e` script. Not run on a worker: a real start without `/etc/rigcontrol/miner.conf` was not tried, and other scripts that read `miner.conf` ( for example `update_miner_versions.sh` ) were not changed.

## Miner-scripts README: "Update the miner scripts" section, Settings > Docs link

**What:** `Miner-scripts/README.md` has a new section "Update the miner scripts" with the `write-script-files-LATEST.sh` curl command, and Settings > Docs has an "Update the miner scripts" link to it.

**Why:** requested; the agent `install.sh --update` does not update the miner scripts.

**Verified:** the command is copied from `rigcontrol_agent/README.md`; the anchor `#update-the-miner-scripts` was not checked on GitHub.

## Highlighted note about getting a GitHub token, `GITHUB_TOKEN` can be set in the agent conf

**What:** `Miner-scripts/README.md` ("Miner latest version") starts with a highlighted note: get a GitHub personal access token ( no scopes ), add `GITHUB_TOKEN=...` to `/etc/rigcontrol/rigcontrol-agent.conf`, restart the miner service. `01-miner_install.sh` ( and its copy in `write-script-files-LATEST.sh` ) now reads `GITHUB_TOKEN` from the agent conf when the environment variable is not set, before this it only read the environment, which the miner services do not set. Both agent conf templates get a described, commented `#GITHUB_TOKEN=` line ( `install.sh --update` carries an existing value over ). `IMPORTANT-UPDATES.md` has a matching bullet.

**Why:** requested; with latest versions on by default every miner start does a GitHub lookup and the unauthenticated limit is about 60 an hour per IP.

**Verified:** `bash -n` on both script copies, the new block run under `set -Eeuo pipefail` ( token read from a conf, commented line and missing key give empty ), `install.sh` merge carries `GITHUB_TOKEN=tok` into the new template. Not run on a worker, no real GitHub call made with a token.

## Latest miner version on by default, miner.conf fallback only, the flightsheet version wins

**What:** `01-miner_install.sh` (and its copy in `write-script-files-LATEST.sh`) now picks the miner version in this order: 1) the flightsheet's Version field (`items[0].version` of `rig-gpu.json` / `rig-cpu.json` / `rig-aux.json`, read through a new `MINER_VERSION` key in `00-get_rig_conf.sh`, used when the installer runs for the flightsheet's own miner, so not for `01-miner_install.sh <miner>` run by hand), 2) the latest GitHub release (`MINER_LATEST_VERSIONS`, now **on by default**: a missing line, an empty value or any value except `0`, `false`, `no`, `off`, `none` is on), 3) the installed version when the lookup fails, 4) `miner.conf` only for a miner that is not installed yet. With `MINER_LATEST_VERSIONS=0` the lookup is skipped and `miner.conf` is used as before, the flightsheet version still wins. `latest_version` is renamed `resolve_version` and logs `version check: <miner> <version> from the flightsheet ( overrides MINER_LATEST_VERSIONS and miner.conf )`, the banner says "Miner Versions in miner.conf ( fallback only ... )" and shows a `Flightsheet:` line when the flightsheet has a version. The agent conf templates set `MINER_LATEST_VERSIONS=1` and say so in the description, `install.sh --update` adds the line to an existing conf, a worker that set `0` or `1` keeps it. Miner-scripts README section "Miner latest version", the feature highlights and `IMPORTANT-UPDATES.md` are rewritten for the new default. The older entry below (off by default) describes the first version of the flag.

**Why:** requested; the flightsheet's own version option should beat every other version setting, and `miner.conf` should only be the fallback.

**Verified:** the real `00-get_rig_conf.sh` reads `MINER_VERSION` from a sample `rig-gpu.json`; the version block run under `set -Eeuo pipefail` with `wget` stubbed: flightsheet xmrig 6.20.0 gives 6.20.0 with the flag on and off while another miner still gets the latest / the miner.conf version, a flightsheet without a version gives the latest (flag on) or miner.conf (flag `0`), a name given by hand ignores the flightsheet version, the flightsheet `trex` matches the install name `trexminer`; the flag block with no key / empty / `1` / `0` / `false` / `Off` / `no` and env `0` over conf `1`; `install.sh --update` merge adds `MINER_LATEST_VERSIONS=1` to an old conf and keeps `0`. Not run on a worker and not against api.github.com. A worker now updates its miners by itself at every service start, which is a behaviour change.

## `MINER_LATEST_VERSIONS`: always install the latest miner release (agent conf flag, off by default)

**What:** `MINER_LATEST_VERSIONS=1` in `/etc/rigcontrol/rigcontrol-agent.conf` (or as an environment variable, which wins) makes `01-miner_install.sh` ask GitHub (`https://api.github.com/repos/<owner>/<repo>/releases/latest`) for the latest release of each miner it is about to install, and use that tag instead of the version in `miner.conf`. It runs each time the miner service starts, so a new release is installed at the next start of the service, `miner.conf` is not changed. Same tag rules as `update_miner_versions.sh` (leading `v` removed for xmrig, onezerominer and teamredminer, the other tags are used as they are), `1`, `true`, `yes` and `on` turn it on. Missing, commented, `0` or anything else is off. When the lookup fails (rate limit, no network, no `tag_name`) the version that is already installed is kept (the miner is not touched), and only a miner that is not installed yet uses the `miner.conf` version; a line says which. Each service start logs the comparison with the version that is installed (`<miner dir>/current/.installed_version`): `latest version check: <miner> installed <v>, latest on GitHub <tag>: up to date`, or `... : installing the latest ( miner.conf has <v> )` (the installer then downloads it because the installed version differs), or `installed <v>, GitHub not reachable ..., keeping the installed version`, or (miner not installed yet) `not installed, GitHub not reachable ..., using <v> from miner.conf`. Nothing is logged with the flag off. `GITHUB_TOKEN` is sent when set. The agent conf templates (`rigcontrol-agent-local.sh`, `copy-paste-update.sh`) describe the flag and set an active `MINER_LATEST_VERSIONS=0` line (not commented out), so a new install has it and `install.sh --update` adds it to an existing agent conf, it stays off until you change it to `MINER_LATEST_VERSIONS=1`; a worker that already set it to `1` keeps `1` (the update merge carries the value over). The sha256 check runs on the new download as usual.

A "latest miner versions ( optional, off by default )" bullet is added to the Feature highlights of the main README and the Pi server README (not the Windows server README).

The behaviour is explained in the Miner-scripts README, section "Miner latest version" (the Feature highlights and `IMPORTANT-UPDATES.md` link to it).

**Why:** requested; keeping `miner.conf` up to date by hand or with `update_miner_versions.sh` is a separate step.

**Limits:** a new release that renames its Linux file makes the download fail (no fallback to the miner.conf version in that case), turn the flag off or fix `miner.conf`. The latest release is GitHub's "latest" (not a pre-release or draft). Without a token GitHub allows about 60 lookups an hour per IP, a miner service that keeps restarting uses them up, the installed version is kept when that happens.

**Verified:** `bash -n`; the flag block and `latest_version` run under `set -Eeuo pipefail` with `wget` stubbed (installed = latest, newer on GitHub, never installed, GitHub not reachable, flag off silent): off with no file / no key / commented / `0`, on with `1` and `True` in the conf, the environment variable over the conf, tag with and without the leading `v`, lookup failing / bad JSON / no `tag_name` keeps the installed version (miner.conf version when not installed), unchanged version logs nothing; both script copies and both agent conf templates identical; the real `merge_settings` from `install.sh` run on the new template: an old conf without the key gets `MINER_LATEST_VERSIONS=0`, an old conf with `=1` keeps `=1`. Not run on a worker and not against api.github.com (the sandbox cannot reach it).

## Required miner refused twice stops the service

**What:** when a miner in `MINER_SHA256_REQUIRE` is refused (mismatch or no sha256 listed), `01-miner_install.sh` counts it per file in `/var/lib/rigcontrol/sha_fail/<file>`. The first refusal exits as before, the service restarts after 10 seconds and tries once more. The second refusal prints a `>> FAILED SHA <<` block "was refused 2 times in a row, stopping the service" and runs `systemctl stop --no-block <its own unit>` (the unit name is read from `/proc/self/cgroup`, nothing is guessed), the counter is reset, so a manual start gets two fresh tries. A successful check clears the counter. A manual run outside systemd (no unit found) only exits. Miners not in the list never count.

**Why:** requested; a refused miner made the service exit, restart every 10 seconds, download the miner again and repeat the GitHub lookup, which would use up the 60 lookups an hour GitHub allows without a token.

**Verified:** run under `set -Eeuo pipefail` with `systemctl` stubbed: refusal 1 counts, refusal 2 prints the stop block and calls `systemctl stop --no-block docker_events_gpu.service`, a manual start after that gets two fresh tries, a match clears the counter, no unit found means no `systemctl` call, a miner not in the list never counts. Not run on a worker with a real service stop.

## SHA256 check fixed for `set -Eeuo pipefail` (first run on a worker)

**What:** the first run on a worker (onezerominer 1.8.7 in `docker_events_gpu`) printed `GITHUB_TOKEN: unbound variable` and refused the miner as "no sha256 listed". The launchers run with `set -Eeuo pipefail`, the check was only tested without it. Fixed in `01-miner_install.sh` and its copy in `write-script-files-LATEST.sh`: `GITHUB_TOKEN` is read as `${GITHUB_TOKEN:-}`, the digest lookup (`wget | python3`, no network, rate limit, non GitHub url) can no longer end the script through `pipefail` / `-e` (`|| true`, so a failed lookup is just "no sha256 listed"), and the agent conf read no longer exits when the file has no `MINER_SHA256_REQUIRE=` line (`grep` finding nothing).

**Why:** a worker with a required miner in the list could not install it, and without the list line the installer would have stopped on any worker whose agent conf had no `MINER_SHA256_REQUIRE=` line.

**Verified:** the whole block run under `set -Eeuo pipefail` with no token: agent conf without the key, with the key, no conf file, wget failing for a required and a not required miner, a non GitHub url, a matching digest with a token set, a mismatch. Not run against api.github.com or a real download, the sandbox cannot reach it. Whether onezerominer 1.8.7 lists a sha256 on GitHub is not checked.

## SHA256 check for miner downloads

**What:** `01-miner_install.sh` (and its copy inside `write-script-files-LATEST.sh`) now checks every miner download against the sha256 GitHub lists for that release file. The release url gives the repo, tag and file name, `https://api.github.com/repos/<owner>/<repo>/releases/tags/<tag>` returns each asset's `digest`, and the downloaded file's `sha256sum` must match. Every download logs `Checking sha256 of <file> ( <miner>, required: <yes|no> ) ...` and then `sha256 OK`, `sha256 UNVERIFIED` or a `>> FAILED SHA <<` block between `!!!` lines (a mismatch with both hashes, or a required miner with no sha256; red when stderr is a terminal, plain text in logs). For a miner in `MINER_SHA256_REQUIRE` a failure deletes the download and stops the install before anything is extracted, so the installed miner stays as it was. For a miner not in the list (the default, nothing is required) a mismatch only logs the `>> FAILED SHA <<` block saying it is installed anyway, and the install continues. When no sha256 can be found (custom miner url that is not a GitHub release, API rate limit, no network, an asset without a digest) it prints `sha256 UNVERIFIED` and continues. `MINER_SHA256_REQUIRE` is a worker setting in `/etc/rigcontrol/rigcontrol-agent.conf` (an environment variable of the same name overrides it): a comma separated list of the miners that must be verified, one in the list is refused and stops the install on a mismatch or a missing sha256. Not set = none required (the commented example line in the agent conf template and the docs suggest `xmrig,srbminer,onezerominer,lolminer,wildrig-multi,rigel`, the miners whose current releases carry a digest), `all` or the old `1` mean every miner, `none` (or `off` / `0`) means no miner, an unknown name prints a warning and is ignored. The installer reads it with `grep` from the agent conf (it is sourced by the miner launchers before they read any other setting, and the rig config it gets in the services is `rig-gpu.json`, which does not carry this key), and `rigcontrol-agent-local.sh` / `copy-paste-update.sh` list it in the flag descriptions with a commented example line, so `install.sh --update` carries a value you set over. `GITHUB_TOKEN` is sent with the lookup when set. Applies to all miners and to `CUSTOM_MINER_URL` when it is a GitHub release.

A "sha256 miner verification" bullet is added to the Feature highlights of the main README and the Pi server README (not the Windows server README, the miner installer is the Ubuntu one).

**Why:** requested; miner archives were extracted without any check of what was downloaded.

**Status:** verified on one miner on a worker: onezerominer 1.8.7 on Ubuntu, in `MINER_SHA256_REQUIRE`, the journal showed `Checking sha256 ... required: yes` and `sha256 OK, matches the GitHub release`, then the install and the miner start went on. Marked "( verified on one miner: onezerominer on Ubuntu )" in `IMPORTANT-UPDATES.md`, the feature highlights and the Miner-scripts README. Not yet seen on a worker: the `>> FAILED SHA <<` block for a real mismatch, `sha256 UNVERIFIED`, a miner not in the list, and the stop after two refusals.

**Verified:** `bash -n`; the url parsing and the API url for the xmrig, lolMiner, SRBMiner and OneZeroMiner download urls; the digest lookup against a sample API response (right asset picked, asset without digest and bad JSON give nothing, token sent as one header); match, upper case hash, mismatch (file deleted), no digest (warning) and `MINER_SHA256_REQUIRE` as a list, `all`, `1` and empty (required miner refused and file deleted, others continue, unknown name warned) on a test file. The agent conf read run on sample files: default with no file, a value in the file, quoted value with a space, a commented line only (default), `none`, and the environment variable overriding the file; both template copies are identical. Not run with a real download, the sandbox could not reach api.github.com; the `digest` field was read from the live API for xmrig 6.26.0 and lolMiner 1.98a. The digest is computed by GitHub when a file is uploaded, so this catches a corrupt or swapped download, not a release published with a bad file.

## Windows agent update.bat

**What:** `--install --server IP --user NAME --pass PASSWORD` installs a new worker in one go: the three values are written into the new `rigcontrol_agent.conf` (by `update_merge.py conf-set`, read from environment variables so special characters survive, except `%`) and the agent is started when all three are given. `--install` also replaces an existing config (old one in `backup`), the flags are refused without it on an installed worker. Options are now `--local` and `--no-start` (`/local` and `/nostart` still work). It also installs a new Windows worker without flags: with no `rigcontrol_agent.conf` in the agent folder it downloads and copies the files, does not start the agent and tells you to set `BROKER_HOST`, `BROKER_USER` and `BROKER_PASS` in the config and then run `run.bat` (README section "Windows worker - install").

**Update:** `rigcontrol_agent/windows/update.bat` and `update_merge.py`. Run `update.bat` from the agent folder (`C:\rigcontrol`): it creates the `update` folder next to it and downloads the agent files from GitHub into it with `curl.exe` (a failed download stops it before anything is changed; `update.bat /local` skips the download and uses the files already in `update`, `/nostart` skips starting the agent). It behaves like `install.sh --update` on Ubuntu: it first applies the installed `rigcontrol_agent.conf` settings to the new one (values carried over, new options at their defaults, unknown keys kept at the bottom, connection settings pinned as the agent behaved before) and the installed `USER FLAGS` values of `rigcontrol_telemetry.py` to the new one, working on the copies in `update`, so a failed merge changes nothing. Then it stops the agent (`rigcontrol_agent_win.py`), saves the old files in `backup\<date-time>`, copies every file in `update`, verifies that every setting and flag is unchanged, runs `pip install -r requirements.txt` in `.venv` when it exists, and starts `run.bat` in a new window (`update.bat /nostart` skips the start). `start-*.bat` is never overwritten, a newer `update.bat` is saved as `update.bat.new`, subfolders of `update` (for example `certs`) are ignored, and leaving `rigcontrol_agent.conf` out of `update` keeps the config file as it is. Steps are in the agent README, section "Windows worker - update", linked from the Windows agent note in `IMPORTANT-UPDATES.md`.

**Why:** requested; the Windows agent had no updater, `run.bat` only installs the packages when it creates a new `.venv`, and copying `rigcontrol_telemetry.py` over the old one lost the `USER FLAGS` values. `update_merge.py` is a port of `user_flags` / `merge_settings` / `verify_settings` from `rigcontrol_agent/install.sh`.

**Verified:** `update_merge.py` run in a sandbox on sample files (changed settings and flags carried over, new option added with its default, unknown key kept, pinned connection settings, CRLF kept, a backslash value kept, both verify steps passed). `update.bat` is not run and nothing was downloaded, there is no Windows here, it was read through for batch syntax only (a `%DLFAIL%` check inside a parenthesised block would always read the old value, so it is outside the block). The download only works once these files are pushed to the GitHub repo. The agent process match excludes its own PowerShell process, otherwise the command would stop itself.

## Windows agent uses the paho-mqtt v2 callback API

**What:** `rigcontrol_agent_win.py` creates the client with `mqtt.CallbackAPIVersion.VERSION2` and its `on_connect` / `on_disconnect` take the v2 arguments (`flags, reason_code, properties` and `disconnect_flags, reason_code, properties`). The authentication failure hint now checks reason codes 134 / 135 (paho v2 maps the old MQTT 3.1.1 return code 4 / 5 to these). `requirements.txt` is now `paho-mqtt>=2.0`.

**Why:** paho-mqtt 2.x printed `DeprecationWarning: Callback API version 1 is deprecated` on every start.

**Verified:** `py_compile`; paho 2.x client creation with VERSION2 and the reason code comparisons (`== 0`, `!= 0`, `in (134, 135)`) on sample reason codes, plus paho's own 3.1.1 return code mapping. Not run on Windows against a broker. A worker still on paho-mqtt 1.x fails to start until `python -m pip install -r requirements.txt` is run.

## ACKs and command results must match their topic's rig

**What:** both servers now check `cmd_ack` and `cmd_response` messages: the rig in the payload must equal the rig in the topic (`rigcontrol/<rig>/cmd_ack`). A mismatch is ignored and logged as `[MQTT] ignored cmd_ack: payload rig 'x' does not match topic rig 'y'`.

**Why:** the server used the payload's `rig`, so a worker could clear another worker's pending command or post a fake result for it. Broker topic rules stop topic spoofing but not this.

**Verified:** `py_compile` of both servers, the check on sample topics and payloads (match passes, mismatch ignored). The agents already send the same `RIG_NAME` in both places. Not run with a real broker.

## Remote unlock cookie is secure, accessKeys.csv out of the docker image, ACK stages

**What:**
- The remote unlock cookie is set with `secure=True` (and removed with the same flags) in both servers. Browsers keep it over https and on localhost; plain http to a remote address no longer keeps the unlock.
- Pi server: `COPY accessKeys.csv` is removed from the Dockerfile, a `.dockerignore` keeps it out of the build context, and `docker-compose.yml` mounts `./rigcontrol-ws/accessKeys.csv:/app/accessKeys.csv:rw`. It is mounted read / write on purpose: Settings > Backups > import accessKeys.csv writes that file, a read-only mount would make the import fail. `install.sh` already creates the file from the example when it is missing, which the bind mount needs.
- Command ACKs carry a `stage`: `received` (valid, will run), `rejected` (bad signature, a result with return code 126 follows) or `duplicate` (repeat of the last id). Both servers log `[CMD_ACK] ... stage=...`, keep a command that was `received` in `executing_cmds` until its `cmd_response` arrives, and when the worker reports back in more than `CMD_EXEC_WARN_AFTER` seconds later (default 900, 0 = off, added to `docker-compose.yml` and both `.env.example`) show an action output notice that it received the command but never reported a result. Re-sends still stop at the ACK, as before, so a command is never run twice. The Ubuntu agent (and the copy in `copy-paste-update.sh`) now also publishes a result when running the command raises an error, the Windows agent already did. ACKs without `stage` (older agents) are not tracked.

**Why:** from the review suggestions: keep the unlock cookie off plain http, keep AWS credentials out of image layers, and tell receipt from execution.

**Verified:** `py_compile` of both servers and the Windows agent, the Ubuntu agent bodies parse, the server ACK / response block run on sample messages (received tracked, duplicate and stage-less ignored, response clears it). Not run with a real broker, worker or docker build. The old image still holds the file until its layers are pruned.

## GPU values of -1 show as "--"

**What:** the agent reports -1 for a GPU value it could not read (for example a GPU in passthrough or blocked). The dashboard's GPU getters (`DataHelper.getGpuTemp`, `getGpuMemTemp`, `getGpuUtil`, `getGpuMemUtil`, `getGpuFan`, `getGpuCoreClock`, `getGpuMemClock`, `getGpuVram`) now treat -1 as missing, so the Overview, GPU's tab and worker detail show "--" instead of "-1°C", "-1%", "-1 MHz" "-1 GB" and the per-GPU power text ("-1" is now "--" there too).

**Why:** requested; those rows showed -1 values.

**Verified:** `node --check`; the getters on sample GPU objects with -1 and with real values in node. Not viewed in a browser.

## Important update notes in their own file

**What:** the dated "Important update notes" moved out of the agent, Pi server and Windows server READMEs into one file, `IMPORTANT-UPDATES.md` in the repo root (newest first, Dec 6, 2026 on top, links rewritten from the root). The three READMEs' contents links, the boot safety bullets (server READMEs and the main README), a new line under the main README description and a new link in Settings > Docs all point to it, with "( Dec 6, 2026 )" after the link text where it is a contents or top link. The old sections at the bottom of the three READMEs are removed.

**Why:** requested; one copy to keep up to date instead of three that had to match.

**Verified:** the file's relative links rewritten and checked for leftovers; not opened on GitHub.

## Reference: Pi section intro split into two notes

**What:** the intro of "Raspberry Pi / worker without a GPU" in `reference.md` is two bullet notes: add `--pi` to the agent install and every agent update ( only for those ), and certificates, signed commands and the other steps are the same as for every worker.

**Why:** requested.

**Verified:** text only.

## New worker steps: Pi note reworded

**What:** the Raspberry Pi line in step 1 of "New worker: certificates and signed commands" is now a note: add `--pi` to the install command and later agent updates only, and follow the same steps for certificates, signing etc., with a link to the Pi install and update details.

**Why:** requested.

**Verified:** text only.

## Important update notes: Dec 6, 2026 (Pi agent) and dated links

**What:** a Dec 6, 2026 entry at the top of "Important update notes" in the agent, Pi server and Windows server READMEs: the Pi limited telemetry agent was using an older agent version, it now uses the same agent as every worker with a different telemetry file, with a link to the Pi update steps. The "important update notes" link in each README's contents now ends with "( Dec 6, 2026 )", and "the Dec 5 entry" mention is "the Dec 5, 2026 entry". All dated headings are month, day, year.

**Why:** requested.

**Verified:** text only.

## Settings > Docs: copy button for the Pi agent update command

**What:** Under the links in the Docs tab there are four code blocks with a copy-to-clipboard button each, the regular agent update first (`install.sh --update` for ssh, with `-y` for Send Cmd) then the Raspberry Pi agent update: `install.sh --update --pi` for ssh (asks questions) and the same with `-y` for Send Cmd (no terminal to answer) (same copy helper as the other copy buttons, shows a check mark when copied, falls back to a hidden textarea on plain http).

**Why:** requested.

**Verified:** `node --check`; HTML div balance; not viewed in a browser.

## New worker steps: --pi note

**What:** Step 1 of "New worker: certificates and signed commands" in the agent README has a line for a Raspberry Pi / no GPU worker: add `--pi` to the install command and to later agent updates only (limited telemetry); certificates, signing and the other steps are the same for every worker. Links to the Pi section in `reference.md`, which says the same.

**Why:** requested.

**Verified:** text only.

## Pi telemetry: EXCLUDE_FROM_TOTALS is a flag

**What:** `rasp-telemetry.sh` has a USER FLAGS block like the full telemetry with `EXCLUDE_FROM_TOTALS = True` (default for the Pi). Change it in `/usr/local/bin/rigcontrol_telemetry.py` to `False` to count the Pi in the dashboard totals; `install.sh --update --pi` carries your value over like the full telemetry flags. `reference.md` says so instead of "always on".

**Why:** requested; it was hardcoded, and the docs I wrote said the Pi telemetry has no flags.

**Verified:** the telemetry python parses and runs; the flag merge was tested on sample files (old value kept over the new default). Not run on a Pi.

## Agent docs: Raspberry Pi / no GPU install and update

**What:** `reference.md` has a "Raspberry Pi / worker without a GPU" section under "Updating an install" with the `--pi` install, update and update `-y` commands, how an old Pi with the separate Pi scripts moves over (`--update --pi`), that `EXCLUDE_FROM_TOTALS` is always on for the Pi telemetry, and that the compare script shows the telemetry file as different on a Pi. The agent README's update line links to it.

**Why:** requested; the update steps for the Pi were only in the server README.

**Verified:** text only; the `--update --pi` path was not run on a Pi.

## The Pi runs the normal agent, only the telemetry differs

**What:** the Pi (no GPU) now installs the normal agent with `install.sh --pi`: same `rigcontrol_agent.py`, `rigcontrol_cmd.sh`, config and service as every worker, so signed messages, boot safety, re-send and the other agent features all apply. `--pi` only swaps the telemetry file: `rigcontrol_agent/rasp/rasp-telemetry.sh` (limited telemetry) is installed as `rigcontrol_telemetry.py` instead of the full one. `rasp-telemetry.sh` got the functions and values the agent calls (`collect_full_stats(visible_groups)`, `resolve_active_miner_api`, `collect_active_flightsheets`, `collect_active_overclocking`, the custom miner and service name hooks), plus `aux_service`, `watchdog_service` and `telemetry_filtered` in its output. Removed the separate Pi scripts `rasp-rigcontrol_agent.sh`, `rasp-rigcontrol_cmd.sh` and `rasp-rigcontrol-agent-local.sh`. The server README's Pi section uses `install.sh ... --pi`, and the line in `guides/command-signing.md` saying the Pi agent does not check signatures is gone.

**Why:** requested; telemetry should be the only difference between a Pi and any other worker. The old Pi scripts were an old copy of the agent without signature checking.

**Verified:** `bash -n install.sh`; the new telemetry file parses and runs, the agent-called functions return the expected shapes in a sandbox. Not run on a real Pi, and `install.sh --pi` was not run end to end. To use it on an existing Pi: run the install command above with `--new ... --pi` (replaces the config) or `--update --pi` if it already has the normal agent. Delete the three removed scripts from your repo copy.

## Pi agent wording: same agent, limited telemetry

**What:** `guides/command-signing.md` no longer calls the Pi's agent a separate "Pi agent (`rasp`)"; it says the agent on the Pi (same service, limited telemetry, no GPU) does not check signatures yet. The server README's Pi section says "install the agent on the Pi ( same service as the workers, limited telemetry, no GPU )". Headings and anchors unchanged.

**Why:** the old wording read as if it were a different agent. The facts did not change: the scripts the Pi install downloads (`rigcontrol_agent/rasp/`) have no signature code, so `COMMAND_SIGN_REQUIRE` must stay off while the Pi is connected.

**Verified:** text only.

## Settings: Docs is the first tab

**What:** The Docs tab button moved to the front of the Settings tab row and Docs is the tab that opens by default (initial markup and `switchSettingsMainTab("docs")` when Settings opens).

**Why:** requested.

**Verified:** HTML only; not viewed in a browser.

## Settings > General button says "Apply"

**What:** The Settings > General button `btn-refresh-save` is labeled "Apply" instead of "Apply Notifications". The id and the Themes > Buttons color row name are unchanged.

**Why:** requested; the button applies the whole General tab, not just notifications.

**Verified:** HTML only; not viewed in a browser.

## Settings > Stats interval shows 10s

**What:** The Stats Database "Interval (s)" field defaults to (and its placeholder shows) 10, matching the agent's `STATS_DB_INTERVAL_SECONDS` default; it said 90.

**Why:** requested; the field disagreed with the agent default.

**Verified:** HTML only; not viewed in a browser.

## Settings: new Docs tab with links to the GitHub READMEs

**What:** Settings has a "Docs" tab listing links (new browser tab) to: Add a new worker (the "New worker: certificates and signed commands" section of the agent README), the agent README, the server READMEs for Raspberry Pi / Ubuntu and for Windows, the Miner scripts README, and the main README. Only the "Add a new worker" link goes to the README file (with the section anchor); the others open the GitHub page of the repo or folder, which shows its README below the file list. All on `github.com/greenfirn/RigControl-public`, `main` branch.

**Why:** requested; puts the setup docs one click from the dashboard.

**Verified:** div balance and the link list by script; links not opened. The section anchor assumes GitHub's usual heading slug.

## Worker search tooltip

**What:** The worker name search box has a tooltip: "Search worker names. Separate several terms with commas (rig1, rig2) to show workers matching any of them." The comma-separated matching itself was already in place.

**Why:** requested; the tooltip was missing.

**Verified:** HTML parses; not viewed in a browser.

## Wallets: tick boxes to select and delete several

**What:** Wallet rows have a checkbox like the Flightsheets list, with a select-all checkbox in the header (visible rows only). Delete removes every ticked wallet after a warning popup that lists the names (up to 15) and says it cannot be undone; with nothing ticked it deletes the highlighted wallet with the short confirm, as before. Clicking a row still loads it into the editor. Failures are reported by name. The Ctrl/Shift+click selection from the first version is gone.

**Why:** requested; same selection boxes as the Flightsheets and Overclocking lists.

**Verified:** `node --check`; not tested in a browser or against the server.

## Info Panels selector: label removed

**What:** The "Info Panels" text label beside the dropdown button is gone; the group title already says it. The button keeps an `aria-label` and tooltip.

**Why:** requested.

**Verified:** HTML div balance; not viewed in a browser.

## Info Panels dropdown arrow at the right end

**What:** The Info Panels button is a flex row with "Show..." on the left and the down arrow pushed to the right end (`justify-content: space-between`).

**Why:** requested.

**Verified:** HTML parses; not viewed in a browser.

## Info Panels selector as wide as its widest item

**What:** The Info Panels button and its popup list are both set to the width of the widest list item (measured once when the Themes controls start), and the button text is left-aligned.

**Why:** requested.

**Verified:** `node --check`; not viewed in a browser. The measure runs at startup, so a very different font size set later is not re-measured until reload.

## Themes: "Panel Style" group renamed Info Panels, selector moved in

**What:** The Style & Icons group "Panel Style" is now "Info Panels" and holds the Info Panels show/hide dropdown as its first field (five fields in one row). Page Layout no longer has it. Ids unchanged.

**Why:** requested; the group's options all style the info panels.

**Verified:** HTML div balance; not viewed in a browser.

## Info Panels dropdown: choose which info panels to show

**What:** New "Info Panels" button in Themes > Style & Icons > Page Layout opens a checkbox list: Workers, GPU, Docker, CPU Services, GPU Services, AUX Services, GPU Watts, and Mining algos (all the per-algorithm hashrate panels together). Unchecked panels are hidden from the info bar immediately. The hidden list is saved in this browser and in themes as `infoPanelsHidden`; themes without the key leave the current choice alone. Default is everything shown. The list is a fixed-position popup so the Themes scroll area does not clip it.

**Why:** requested.

**Verified:** `node --check`; HTML div balance; not viewed in a browser.

## Info Panels Align (centered or left)

**What:** New "Info Panels Align" select in Themes > Style & Icons > Page Layout: Centered or Left for the info panels bar (`#action-stats-bar`, class `info-align-left` on the body). Saved in themes as `infoAlign` and applied when a theme loads. The Page Layout "Left" choice still left-aligns them as before.

**Why:** requested, same as the other alignment options.

**Verified:** `node --check`; HTML div balance; not viewed in a browser.

## Workers Align is its own select

**What:** "Workers left" is no longer a third Page Layout choice. Page Layout is Centered/Left again, and a new "Workers Align" select (Centered/Left) beside it left-aligns only the Overview, GPU's and CPU's lists (`layout-workers-left` on the body). Saved in themes as `workersAlign` and applied when a theme loads. A browser that had Page Layout set to the old "workers-left" value starts with Workers Align = Left and Page Layout = Centered.

**Why:** requested; each alignment is now its own setting.

**Verified:** `node --check`; HTML div balance; not viewed in a browser.

## Start/Stop/Restart/Enable/Disable tooltips follow the selected mode

**What:** The five action buttons' tooltips now name what they act on: the watchdog when watchdog control is on, otherwise the selected mode (ALL, CPU, GPU or AUX). Updated whenever the mode or watchdog toggle changes (`updateActionButtonTooltips`). Static tooltips in `index.html` remain as the initial text.

**Why:** requested; the old tooltip listed every target.

**Verified:** `node --check`; not viewed in a browser.

## Toolbar Align (centered or left) for the worker toolbar

**What:** New "Toolbar Align" select in Themes > Style & Icons > Page Layout: Centered or Left for the worker toolbar (`#action-bar`) and filter bar (`#filter-bar`) via `toolbar-align-left` on the body. Saved in themes as `toolbarAlign` and applied when a theme loads. The Page Layout "Left" choice still left-aligns them as before.

**Why:** requested, same as Tab Align.

**Verified:** `node --check`; not viewed in a browser.

## Tab Align (centered or left) for the top tab row

**What:** New "Tab Align" select in Themes > Style & Icons > Page Layout: Centered or Left for the top tab row (`tabs-align-left` on the body). Saved in themes as `tabAlign`, applied when a theme loads. It only matters in Top tabs mode; the Page Layout "Left" choice still left-aligns the tabs as before.

**Why:** requested, same as Page Layout.

**Verified:** `node --check`; not viewed in a browser.

## Page Layout saved in themes

**What:** Saving a theme writes `pageAlign` (`centered`, `left` or `workers-left`); loading a theme applies it. Themes without the key leave the current Page Layout alone.

**Why:** requested; Page Layout was browser-only, so a saved theme did not carry it.

**Verified:** `node --check`; not tested in a browser.

## Themes Page Layout: "Workers left" option

**What:** Page Layout has a third choice, "Workers left" (`workers-left`, class `layout-workers-left` on the body). It left-aligns only the Overview, GPU's and CPU's lists; the toolbar, tabs and status panel stay as in Centered. Stored in the browser like the other Page Layout values.

**Why:** requested.

**Verified:** `node --check`; CSS reviewed only; not viewed in a browser.

## Agent logs mask the message signature

**What:** The agent's `log()` (Ubuntu, Raspberry Pi, the copy in `copy-paste-update.sh`, and Windows) replaces the value of any `"sig"` field with `***`, so the RAW lines for commands, server messages and stats messages no longer print the Ed25519 signature.

**Why:** requested; signatures have no use in the logs and make the RAW lines long.

**Verified:** the substitution on a sample RAW line, and the agent python bodies parse. Not run on a worker.

## Worker list opacity also fades the GPU's and CPU's list boxes

**What:** `#gpus-tab-info` and `#cpus-tab-info` (the boxes holding the worker rows) use `--worker-list-mix` like the Overview, so the GPU's and CPU's tabs follow the same opacity setting.

**Why:** the rows faded but the box around them stayed solid, hiding the wallpaper.

**Verified:** CSS reviewed only; not viewed in a browser.

## Page Layout "Left" now applies to the filter toolbar and the Overview, GPU's and CPU's dialogs

**What:** `#filter-bar` no longer has a later rule forcing it centered when Left is chosen (`body.layout-left #filter-bar` is `flex-start` again). The Overview, GPU's and CPU's dialogs get `margin-left: 0; margin-right: auto` under `body.layout-left` (the Overview one was `auto` on both sides).

**Why:** the Left setting was overridden by later rules on those elements.

**Verified:** CSS reviewed only; not viewed in a browser. If a part still stays centered, tell me which one.

## Themes toolbar: "Opacity" label, up/down tooltips

**What:** An "Opacity:" label sits before the three opacity arrow pairs (wallpaper, info tiles, worker list). Their tooltips say "Wallpaper: up/down", "Info tiles: up/down" and "Worker list: up/down".

**Why:** requested.

**Verified:** ids and div balance checked by script; not viewed in a browser.

## Worker list opacity saved in themes, default 80% see-through

**What:** Themes now carry `workerListOpacity` (0-1 = how solid the worker list is). Saving a theme writes the current value, loading one applies it, and the opacity arrows still adjust it. When a theme (or the browser) has no value, the default is 0.2, which is 80% see-through. All theme files in `themes/` got `"workerListOpacity": 0.2` added. Themes Reset and theme loads clear the stored value first, so a theme without the key gets the default.

**Why:** requested; the arrows' setting was browser-only and the old default followed the wallpaper opacity.

**Verified:** `node --check`; every theme file still parses as JSON and has the key. Not viewed in a browser. Note: with no wallpaper the rows now show the page background through them at the default.

## Worker list opacity: containers fade too

**What:** The worker list opacity also fades the Overview dialog, the Overview info box and the GPU's/CPU's dialogs (their `.cmd-body` is transparent so the dialog color is the one that fades). Default (100%) looks the same as before.

**Why:** only the rows faded; the solid boxes around them hid the wallpaper.

**Verified:** CSS reviewed only; not viewed in a browser.

## Worker list opacity buttons (Overview, GPU's, CPU's)

**What:** New up/down arrows in the Themes toolbar, after the other opacity buttons, set how solid the worker list rows and header are (10% steps, saved in this browser under `rigcontrol_worker_list_opacity`, cleared by Themes Reset). Up = more solid, down = more see-through. Until used, the list keeps following the wallpaper opacity as before; the first click starts from the current look. Applies through `--worker-list-mix` on `.rig-row`, `.rig-row:nth-child(even)`, `.rig-row.selected` and `.rig-header`. Locked in view-only mode like the other opacity buttons. Not saved to the server theme.

**Why:** requested; the list was tied to the wallpaper opacity only. Fix after first report that clicking did nothing: later rules in `app.css` painted the Overview and GPU's/CPU's rows with fixed solid colors (`#16191d` / `#1c2128`), which overrode the variable, so final rules at the end of `app.css` now apply `--worker-list-mix` to those colors too (default 100% = same look as before). Step changed from 5% to 10% so each click is visible.

**Verified:** `node --check`, ids and div balance by script; not viewed in a browser.

## Themes toolbar: opacity buttons right after WP

**What:** The wallpaper and info tiles opacity up/down buttons moved from after the wallpaper clear (X) to right after WP. Ids unchanged.

**Why:** requested.

**Verified:** order and div balance checked by script; not viewed in a browser.

## Text Sizes: new "lists" group

**What:** In Themes > Text Sizes, GPU List Text, Worker List Title, Worker List Text, List Item Text and List Item Title Text moved into a new "Text sizes: lists" box. "Text sizes: lists and details" is now "Text sizes: details" (Labels, Section Header, Input, Hint, Popout Details). Ids unchanged.

**Why:** requested grouping.

**Verified:** div balance and ids checked by script; not viewed in a browser.

## Themes toolbar: back to one row, note moved into the Save tooltip

**What:** Removed the "saved in browser only, themes on server." note and put "Changes are in this browser only until saved to the server." in the Save button tooltip. The two toolbar rows are one row again (`color-scheme-footer-row`, wraps if narrow). Order: theme selector, Save, Reset, JSON, WP, Fit, Tile, BG, wallpaper clear, opacity buttons, Collapse/Expand, Close.

**Why:** requested; the note wrapped and the toolbar was too tall.

**Verified:** div balance checked by script; not viewed in a browser.

## Themes toolbar: note stays on one line

**What:** `.color-scheme-footer-hint` is `flex: 0 0 auto` with `white-space: nowrap` (was a 90-200px flex box that wrapped).

**Why:** the note wrapped onto a second line.

**Verified:** CSS reviewed only; not viewed in a browser.

## Themes toolbar: Reset moved next to Save

**What:** Reset moved to row 1, right of Save. Row 2 ends with Collapse/Expand and Close.

**Why:** requested.

**Verified:** order checked by script; not viewed in a browser.

## Themes toolbar: Collapse/Expand left of Reset

**What:** Row 2 order is Collapse/Expand, Reset, Close. The right-justify `margin-left: auto` moved from Reset to Collapse/Expand.

**Why:** requested.

**Verified:** order and CSS reviewed only; not viewed in a browser.

## Themes toolbar: Collapse/Expand right of Reset

**What:** Row 2 order is now Reset, Collapse/Expand, Close. Reset already had `margin-left: auto`, so the three sit together at the right end; the extra auto margin on Collapse was removed.

**Why:** requested; Collapse was separated from Reset.

**Verified:** order and CSS reviewed only; not viewed in a browser.

## Themes toolbar: Collapse/Expand pushed to the right

**What:** `#btn-color-scheme-collapse` has `margin-left: auto`, so Collapse/Expand, Reset and Close sit at the right end of row 2.

**Why:** requested.

**Verified:** CSS reviewed only; not viewed in a browser.

## Themes Buttons tab: single-column rule now reaches the button tables

**What:** The forced `--cols: 1` also targets `.btn-color-table`, because the Buttons tab sets `--cols` on the table (inline) rather than on the group box, so the box rule never applied there.

**Why:** Buttons groups were still stretched out horizontally in multiple columns.

**Verified:** CSS reviewed only; not viewed in a browser.

## Themes dialog: fixed minimum width removed

**What:** Removed `min-width: 820px` (and the 95vw minimum on narrow screens) from the Themes dialog. It now sizes to the active tab's content, capped at 98vw.

**Why:** requested; narrow tabs no longer get padded out to 820px.

**Verified:** CSS reviewed only; not viewed in a browser.

## Themes Buttons tab: duplicate header rows hidden

**What:** Each Buttons group has its Txt/Bg/Brd/Hvr header row repeated once per column in the HTML. With one column per group, only the first header shows now (`.btn-color-header ~ .btn-color-header` hidden).

**Why:** with the single-list layout the repeated headers stacked up as extra rows above the buttons.

**Verified:** CSS reviewed only; not viewed in a browser.

## Themes: theme selector moved next to Save

**What:** The "Select theme..." dropdown moved from row 2 to the left of Save in row 1 of the Themes toolbar. Ids unchanged.

**Why:** requested.

**Verified:** div balance checked by script; not viewed in a browser.

## Themes Buttons tab: one button per row again

**What:** The forced `--cols: 1` applies to every Themes box tab again, including Buttons, so each button is one row (name plus its swatches) and each group is a single list. Reverts the "groups back to their set columns" entry.

**Why:** that change was a misreading; the single-row layout is what was asked for.

**Verified:** CSS reviewed only; not viewed in a browser.

## Opacity buttons moved into the Themes toolbar

**What:** The wallpaper and info tiles image opacity up/down buttons moved from the main page toolbar to row 2 of the Themes toolbar, right after the wallpaper clear (X). Ids unchanged, so the handlers and view-only locking still apply.

**Why:** requested; keeps the main toolbar shorter and puts them with the wallpaper controls.

**Verified:** div balance checked by script; not viewed in a browser.

## Themes toolbar in two rows

**What:** The Themes footer toolbar is two rows (`color-scheme-footer-row`). Row 1: Save, JSON, WP and the "saved in browser only, themes on server." note. Row 2: theme list, Fit, Tile, BG, wallpaper clear, Collapse, Reset, Close. Ids unchanged.

**Why:** requested layout.

**Verified:** div balance checked by script; not viewed in a browser.

## Themes: edge sizer removed, Colors / Text Sizes / Buttons fixed 3 wide

**What:** Removed the right edge sizer, its saved `themesDialogWidth` use and the `--wide` reflow. Colors, Text Sizes and Buttons grids are 3 boxes wide again. The dialog is back to fit-content width.

**Why:** requested; simpler fixed layout.

**Verified:** `node --check`; no references to the sizer remain. Not viewed in a browser.

## Themes Style & Icons: Panel Style on its own second row, horizontal

**What:** Page Layout and Toolbar Button Style are on the first row; Panel Style moved to a second row below them, with its four options in one horizontal row (`--cols:4`). Ids unchanged.

**Why:** requested layout.

**Verified:** div balance checked by script; not viewed in a browser.

## Themes Buttons tab: groups back to their set columns

**What:** The forced single-list `--cols: 1` now applies to every Themes box tab except Buttons; Buttons boxes use the `--cols` set in `index.html` again (button rows side by side inside each group).

**Why:** requested; the single list made the Buttons groups too tall.

**Verified:** CSS reviewed only; not viewed in a browser.

## Themes: Text Sizes moved to its own tab

**What:** The two "Text sizes" boxes moved out of "Colors & Text Sizes" into a new "Text Sizes" tab (`data-tab-panel="textsizes"`); the old tab is now "Colors". Input ids unchanged.

**Why:** requested; keeps the Colors tab shorter.

**Verified:** DOM structure checked by script only; not viewed in a browser.

## Themes: right edge sizer, box grid reflows to the width

**What:** The Themes dialog has a drag handle on its right edge (centered dialog, so width changes by twice the drag). The width is remembered in `themesDialogWidth` (localStorage). A `ResizeObserver` sets how many boxes fit per row (`--wide`, based on the widest box) on the Colors & Text Sizes and Buttons grids. The dialog body now scrolls if content is taller or wider than the dialog.

**Why:** requested; the fixed 3-wide grid could not adapt to the dialog width.

**Verified:** `node --check` only; layout and dragging not tested in a browser.

## Themes boxes: 3 groups wide, one column of items each

**What:** In Themes > Colors & Text Sizes and Buttons the group boxes sit in a grid 3 wide (each column sized to its widest box), and the items inside each box are a single list (`--cols` forced to 1). Replaces the column-wrap layout from the previous box entry.

**Why:** requested layout; the multi-column items inside boxes made them wide and uneven.

**Verified:** CSS reviewed only; not viewed in a browser.

## Icon dropdowns: plain text labels removed

**What:** In Themes > Style & Icons, the field label beside the input is hidden for fields managed by the Toolbar Button Icons/Text and tab icons dropdowns (`toolbar-icon-field-managed`). The dropdown option already names the field.

**Why:** the name was shown twice.

**Verified:** `node --check` only; not viewed in a browser.

## Themes boxes autosize to their longest item and pack together

**What:** In Themes > Colors & Text Sizes and Buttons, the group boxes now size to their longest label (the button name column was a fixed 150px, now `max-content`) and stack in columns with an 8px gap, wrapping to a new column at 62vh, so there is no extra space between boxes. Boxes in the same column share the widest box's width. Style tab grid gap tightened to 8px 16px. CSS only, ids unchanged.

**Why:** boxes were flex-wrapped rows, so each row left vertical gaps under shorter boxes and names did not fit their longest item.

**Verified:** CSS reviewed only. Not viewed in a browser; no browser available here.

## MQTT_CONNECT_WAIT_SECONDS: how long the miner services wait for the agent (agent conf)

**What:** `MQTT_CONNECT_WAIT_SECONDS` in `/etc/rigcontrol/rigcontrol-agent.conf` (default 300, clamped 0-600, 0 = no wait) is the most time after the agent starts that the cpu, gpu and aux services wait for the MQTT connection plus the re-send wait. When it runs out, the agent itself writes `/run/rigcontrol-agent.connected` ("starting miner services anyway"). After the file has been written once, later disconnects do not remove it. The unit hold in `rigcontrol-agent.service` is now `timeout 650` with `TimeoutStartSec=700`, a fixed safety cap above the largest setting, so the conf is the only place the timing is set.

**Why:** a worker booting before the network or the dashboard server is ready can take longer than 30s to connect, and the right wait differs per rig. The default is 300s so there is time to log in locally and make a change (for example disable a crashing miner service) before the miners start. The old fixed 60s hold lived in the unit file, which cannot read the conf.

**Verified:** `bash -n`, python bodies parse, the clamp expressions. Not run on a rig. Cost: if the dashboard server is unreachable, the miner services start `MQTT_CONNECT_WAIT_SECONDS` (300s by default) after the agent starts, and `systemctl restart rigcontrol-agent` takes that long to return. Needs the agent unit rewritten (an agent update does this) and `daemon-reload`. `MQTT_READY_WAIT_SECONDS` max is 90.

## MQTT_READY_WAIT_SECONDS in the agent conf

**What:** `MQTT_READY_WAIT_SECONDS` in `/etc/rigcontrol/rigcontrol-agent.conf` sets the agent's boot wait for a missed command re-send (default 30, clamped to 0-90, 0 = no wait). Read when the agent starts, a bad value falls back to 30. Added to the conf template and flag description in `copy-paste-update.sh` and `rigcontrol-agent-local.sh`, and to the agent README.

**Why:** the 30s was fixed in the script. The agent unit hold is now 120s (`timeout 120`, `TimeoutStartSec=150`), so the max is 90 to leave room for the MQTT connect.

**Verified:** `bash -n`, python bodies parse, the clamp expression checked with a few values. Not run on a rig. Existing conf files without the key use 30.

## The agent unit waits for the ready file, the miner services only use After=

**What:** `rigcontrol-agent.service` (in `rigcontrol_agent-service.sh` and `copy-paste-update.sh`) now has `ExecStartPre=-/bin/rm -f /run/rigcontrol-agent.connected` and `ExecStartPost=-/bin/bash -c 'timeout 60 bash -c "until [ -f /run/rigcontrol-agent.connected ]; do sleep 1; done"'`. The `ExecStartPre` wait lines in the cpu, gpu and aux service files (`service-files/` and the manual install scripts) are removed; they keep `After=docker.service rigcontrol-agent.service`.

**Why:** systemd treats a unit as started only after its `ExecStartPost` finishes, and units ordered `After=` it wait for that. So the wait lives in one place (the agent) and any service with `After=rigcontrol-agent.service` waits for the agent's connect and re-sent command, with no per-service script. The `rm` stops a stale file from an earlier run releasing the wait at once.

**Verified:** `bash -n`; the wait command tested earlier (times out at rc 124, returns at once when the file exists). Not run on a rig. Existing rigs need the agent unit rewritten (an agent update does this) and the old `ExecStartPre` line removed from the miner unit files, then `sudo systemctl daemon-reload`. Note: `systemctl restart rigcontrol-agent` now takes up to 30s to return (60s cap). The Important Update Notes in the three READMEs have bullets about the 30s wait and about using it to get out of a gpu, cpu or aux boot crash (send a disable command while the worker is booting).

## Agent holds the ready file until a re-sent command has finished (max 30s)

**What:** after the connect announce, the Ubuntu agent (`rigcontrol_agent.sh`, `copy-paste-update.sh`) no longer writes `/run/rigcontrol-agent.connected` straight away. It waits up to 30s (`MQTT_READY_WAIT_SECONDS`) for a command to arrive and finish, then writes the file. No command in 30s: the file is written after 30s. The cpu, gpu and aux service files now wait up to 60s for the file (agent connect time plus the 30s).

**Why:** a command that was waiting for the worker (for example disable, sleep, stop gpu service) now runs before the miner services start, instead of the miner starting first and being stopped a few seconds later.

**Verified:** `bash -n`, the python parses; the wait logic is `asyncio.wait_for` on an event set by the command task's done callback. Not run on a rig. Cost: on a normal boot with nothing waiting, the miner services start 30s after the agent connects, because the agent cannot tell "nothing is waiting" from "not here yet". Any command received in that window ends the wait when it finishes, including a refresh or one sent by hand.

## Agent announces itself right after connecting to MQTT

**What:** after subscribing, the agent publishes one light `check` status message (online, no telemetry collected) and logs `Connected - announced online to the server`. Done in the Ubuntu agent, `copy-paste-update.sh` and the Pi agent. In the Ubuntu agent it happens before `/run/rigcontrol-agent.connected` is written.

**Why:** the agent used to publish only in reply to something (offline ping, refresh, command), so after a reboot the server's re-send of an unacknowledged command waited for the next 10s offline ping. The server re-sends on any status message from the rig, so the command now arrives within a second or so of the connect, and the worker shows online on the dashboard right away.

**Verified:** `bash -n` on the three scripts, the python bodies parse. Server handling checked by reading `handle_mqtt_message` (a `check` message marks the rig online and triggers the re-send when the command is unacknowledged). Not run on a rig.

## CPU, GPU and AUX services wait up to 30s for the agent's MQTT connection

**What:** the agent writes `/run/rigcontrol-agent.connected` once it has connected to MQTT and subscribed, and removes it when it starts a connection attempt (so also on a disconnect). The `docker_events_cpu`, `docker_events_gpu` and `docker_events_aux` service files got `ExecStartPre=-/bin/bash -c 'systemctl is-enabled --quiet rigcontrol-agent.service && timeout 30 bash -c "until [ -f /run/rigcontrol-agent.connected ]; do sleep 1; done"'`. Changed in `rigcontrol_agent/ubuntu/rigcontrol_agent.sh`, `copy-paste-update.sh`, the three `service-files/` and the four manual install scripts. The Pi agent (`rasp`) is unchanged.

**Why:** `After=rigcontrol-agent.service` only waits for the agent process to start, not for a working MQTT connection. Now the miners start once the agent can receive commands, or after 30s at most.

**Verified:** the wait command with a missing file (times out, rc 124, ignored by the `-` prefix) and an existing file (rc 0 at once); `bash -n` on both agent scripts; the new python helper parses. The Important Update Notes in the server and agent READMEs have a bullet about it. Not run on a rig. Notes: if the agent is not enabled the wait is skipped; if the broker is unreachable each miner service start waits 30s. `/run` is cleared on boot, so the file only exists after the agent has connected in that boot.

## CPU, GPU and AUX service files start after the agent

**What:** `After=docker.service rigcontrol-agent.service` in the `docker_events_cpu`, `docker_events_gpu` and `docker_events_aux` service files (`service-files/` and the four manual install scripts).

**Why:** on boot the agent is up before the miners start, so the agent can receive commands and report the worker while miners are starting.

**Verified:** `grep` of the changed lines only. `After=` does not pull the agent in: if the agent is disabled, missing or fails, the services start as before. Existing installs need the same line added to their unit file (`sudo systemctl edit` drop-in or edit `/etc/systemd/system/...`), then `sudo systemctl daemon-reload`.

## Advanced tab: section title and Waiting Commands layout

**What:** the first section in Settings, Advanced tab, is titled `Refresh and Commands` (it repeated the tab name `Advanced Settings`). In Waiting Commands the worker selector is a fixed width and the Clear button sits right next to it, instead of the selector stretching and Clear being pushed to the far right. Browser Settings is its own row under Waiting Commands, left aligned, instead of sitting against the right edge.

**Why:** the repeated title was noise, and the stretched row looked disconnected.

**Verified:** html and css edits only, not viewed in a browser.

## Server README: full install

**What:** new section "Full install ( certificates and signed commands )" in `rigcontrol_dashboard_server_pi/README.md`, linked first in the contents (the step list is now "step-by-step"): install the server, the enrollment service, the signing key, the workers (link to the agent README full install), verified mode for the dashboard server, require certificates, turn on enforcing.

**Why:** one list for a new server that uses certificates and signed commands from the start.

**Verified:** read through, commands copied from steps 1, 4, 5, 6 and 7. Not run on a real server.

## Themes: Colors and Buttons tabs in titled group boxes

**What:** the Colors tab (colors and text sizes) and the Buttons tab (button colors) are no longer columns. Each is a set of titled boxes with a square edge border, laid out in a wrapping grid. Colors: Page and tabs, Worker list, Popouts and modules, Text, Watchdog and status, Text sizes: toolbar and status, Text sizes: lists and details. Buttons: Toolbar and tabs, Send and unlock, Apply, Send Cmd, Save, delete and cancel, Stats, refresh and alerts (each with its own Txt / Bg / Brd / Hvr header). `index.html` and `app.css`.

**Why:** requested, the columns had no titles and the rows were in no clear order.

**Layout:** inside every box (these two tabs and the three Style boxes) the items fill a grid that is as square as it gets, `ceil(sqrt(items))` columns, filled from the top left, so a last row with fewer items stays left aligned; the boxes are as wide as their content and wrap. The Buttons boxes repeat the Txt / Bg / Brd / Hvr header over each column. Set with `--cols` on each box.

**Verified:** a script moved the existing rows without editing them: every row of the two tabs (43 color / size rows, 32 button rows) is in exactly one box, the set of element ids in the page is identical before and after, and the div count is balanced. Not opened in a browser. The page already has `color-button-text` twice (Toolbar and Mode Tabs rows), it was left as it was.

## Themes: style options in bordered square boxes

**What:** in Themes > Style the options are grouped into three boxes with a square edge border: Panel Style (Shape, Size, Layout, Panel BG), Page Layout (Page Layout, Tab Layout, moved out of Panel Style into their own box) and Toolbar Button Style (Shape, Size). `index.html` and `app.css`, the select ids are unchanged so saving and applying work as before.

**Why:** requested, the options were one loose row.

**Verified:** the markup read back, every select id is still present once. Not opened in a browser.

## Themes: toolbar button and tab icons picked from a dropdown

**What:** in Themes > "Style & Icons" (the two lower groups), "Toolbar Button Icons/Text" and "Tab Icons" show a dropdown with the buttons (Mode: All ... Quick C) or tabs (Overview ... Settings) and only the field of the selected one, instead of all the fields at once. The fields stay in the page, so saving, loading, the preview, Reset All and the icon picker work as before; picking another item focuses its field so Apply puts the chosen icon there. `app.js` (`initIconFieldSelect()`, started at the beginning of the theme setup in its own try/catch so an error in another theme setting cannot stop it), `app.css`.

**Why:** requested, the list of fields was long.

**Verified:** `node --check` on `app.js`; the real `app.js` run against the page in jsdom creates both dropdowns (14 buttons, 10 tabs), also with every saved `rigcontrol_*` browser setting set to invalid data, and selecting an item shows only its field. Not opened in a real browser.

## Keryx notes: miner folder path

**What:** the keryx-miner folder in `Miner-scripts/keryx/keryx.md`, `keryx-miner-update.txt` and `keryx-miner --help.txt` is `/opt/miners/custom/keryx-miner/current` (was `/opt/miners/keryx-miner/current`), where `01-miner_install.sh` installs custom miners. The same path is used in the `escrow.cert` copy of the seven `Overclocks/gpu_apply_ocs*.sh` scripts and in the `#KERYX_MINER_BIN=` example of the dashboard's blank agent.conf template (`app.js`). `keryx-miner-update.sh` and `keryx-miner.service.sh` use `/opt/miners/keryx-miner` (another install layout) and were not changed.

**Verified:** read back; the agent resolves custom miners to `<base>/custom/<name>/current/<name>`. Docs only.

## Main README: feature highlights

**What:** the same "Feature highlights" list as the Pi server README, above "Work in progress..." in the main README, with the links pointing into `rigcontrol_dashboard_server_pi/` and `rigcontrol_agent/`. "Work in progress..." is now a second-level heading like it.

**Verified:** every linked file exists; the heading anchors are the ones used in the Pi README. Docs only.

## Install paths note moved to the Miner-scripts README

**What:** the note "redesigned install paths... use binary short names etc" is no longer in the main README's Work in progress block, it is under Important in `Miner-scripts/README.md`. The line "keryx-miner: see keryx.md" moved from the Work in progress block to the last item of the Get started list.

**Verified:** read back. Docs only.

## Main README: dashboard images moved after Get started

**What:** all the dashboard screenshots (overview / GPU's / CPU's, flightsheet apply to, the wallpaper themes, render tuning, themes, multi-gpu pane, search, worker statistics, view only / unlock) are now one block right after the Get started list. The Design section at the bottom keeps only the two design diagrams. No image or text was changed or removed. The intro paragraph also has a "Description" heading above it.

**Why:** requested, the page now starts with the links and then shows the dashboard.

**Verified:** the list of images before and after is identical; read back. Docs only.

## Reset worker button moved next to the update buttons

**What:** the reset worker history button (the circular arrow) is now right after the update server button in the top toolbar, it was at the end of the filter bar. It is now a regular toolbar button like the update buttons (grey button background, green 14px refresh icon) instead of the round red one. `index.html`, `app.css` and the selector of the disabled state in `app.js`, same id and click behaviour.

**Why:** requested, it sits with the other maintenance buttons.

**Verified:** the markup order read back; the button keeps `id="btn-reset"`, the click handler and the disabled state find it by id. Not opened in a browser.

## Pi server README: description trimmed

**What:** removed "one install command sets all of it up." from the Description.

**Verified:** read back. Docs only.

## Server READMEs: feature highlights

**What:** a "Feature highlights" section under Description in the Pi and Windows server READMEs, bullets for TLS, signed messages, boot safety and re-sending the last command to an offline worker (Pi and Windows), plus a first bullet for the three cpu / gpu / aux services the dashboard controls, one for the docker containers and image names shown for rental platforms, one for the OctaSpace node stats (no double stats collection), one for remote access with Tailscale (Pi only), one for the email / sms notifications (sms uses Twilio, a paid subscription may be needed after the free trial) (Pi only, the Windows agent has no docker details), MQTT topic rules and the update-from-GitHub toolbar buttons (Pi only: the Windows server has no topic rules setup and the update server button runs the Pi install script), with links.

**Why:** the main server features were only found by reading the steps.

**Verified:** read back; the link anchors match the headings. The bullets are written for the full setup (encrypted connection, workers verify the server certificate, the broker requires a worker certificate, workers refuse unsigned messages), no "can". Docs only.

## Server READMEs: re-send last command note

**What:** a "re-send last command" note above the flightsheets note in the Pi and Windows server READMEs: a flightsheet change sent while a worker is offline is applied on its next boot as long as it is the last command sent to that worker, only the last command is kept (in memory), no time limit unless `Command Retry Max Age` is set.

**Why:** the retry limit was removed, this says what it means for a flightsheet applied to an offline worker.

**Verified:** read back. Docs only.

## Command retry has no time limit by default

**What:** `Command Retry Max Age` (server settings, `cmd_retry_max_age`, `CMD_RETRY_MAX_AGE`) accepts 0 = no limit and is 0 by default (was 600 s). The last command that a worker never acknowledged is re-sent every time the worker reports back in, however old it is. Both servers, the settings page (0 or 30-3600), `.env.example`, `docker-compose.yml` and the default `rigcontrol_config.json`. The Dec 3 and Dec 5 update notes say so.

**Why:** a flightsheet or overclock applied to a worker that was offline for longer than 10 minutes was dropped, and the worker then booted with a mismatch and its service got disabled.

**Details:** a server that already has a saved value keeps it (`rigcontrol_config.json` is merged, your values win), set it to 0 in the advanced server settings to get no limit. Only the last command per worker is kept, in memory, so a server restart forgets it. A stale command such as a reboot or a stop is also re-sent when the worker returns, set a limit again if you do not want that.

**Verified:** `py_compile` on both servers, `node --check`, both `rigcontrol_config.json` files parse; the age check run with limit 0 and 600 in a harness. Not run on a worker or in a browser.

## Boot check of the applied flightsheet and overclock ids

**What:** the server also remembers, per worker, the applied flightsheet id of the cpu, gpu and aux service and the applied overclock id (ids only, no copies), saved in `rigcontrol_config.json` as `worker_applied`. They are updated from the worker's refresh data and from commands sent from the dashboard that write `/etc/rigcontrol/rig-<cpu|gpu|aux>.json` (the `flightsheetID` in it) or `gpu_apply_ocs.sh` (the `# overclockingID=` line), also while the worker is offline. The agent now adds `flightsheets` and `overclocking` to its connect announce (`publish_check(announce=True)`, two small file reads) so the server can compare at boot, before the miner services start. If the ids differ from what the dashboard applied, the same restore command also runs `systemctl --no-block disable --now` on that service (an overclock mismatch disables the gpu service), the remembered state becomes disabled so it stays off after the next boot too, and the action output line at the top shows, for example, `worker1 booted: gpu flightsheet 'x' was applied from the dashboard but the worker has 'y', gpu service disabled, apply the flightsheet again and enable the service!`. These notices are kept for 24 hours and shown again to a dashboard page that connects later (older than a minute they get the date in front). Both servers, `rigcontrol_agent.sh` and the copy in `copy-paste-update.sh`.

**Why:** a worker that came back with a different flightsheet or overclock than the dashboard last applied, for example a command lost while it was offline, would start mining the wrong config.

**Details:** nothing is disabled for a service when the waiting (not yet acknowledged) command sets a flightsheet / overclock id for it (it is applied when the worker returns, whatever the id is), when the server remembers no id for that service, or when the agent is not updated (no ids in its announce). The remembered ids are not updated from refresh data for 2 minutes after a boot is detected. After a mismatch the service stays disabled until a flightsheet is applied from the dashboard with the enable option ticked (or an enable command).

**Verified:** `py_compile` on both servers, `node --check`, `bash -n` on the agent files; the id parser run on the real flightsheet and overclock command forms; the boot check in a harness: mismatch disables the service and writes the notice, matching ids do not, a waiting command with the same ids does not, an announce without ids does nothing. Not run on a worker or in a browser.

## Server READMEs: note about service states applied on boot

**What:** the boot safety text (what is remembered, what keeps it up to date, the id mismatch handling, when it is not triggered, the limits and the off switch) is the Dec 5, 2026 entry of "Important update notes" at the bottom of the Pi server, Windows server and agent READMEs. It was a note above the flightsheets note in the server READMEs, that note is removed in the Pi and Windows server READMEs: the server remembers each worker's enabled / disabled services and sends them back at boot before the miner services start, needs the updated agent, `SERVICE_RESTORE=0` turns it off.

**Why:** the boot restore (see the entry on it) changes what happens after a reboot, so it is stated at the top of the README.

**Verified:** read back. Docs only.

## READMEs: miner_command explained as a batch file command

**What:** the flightsheet troubleshooting note in the Pi and Windows server READMEs now says `miner_command` (it is the same as a miner batch file command without the miner name at the start, with `%URL%`, `%WAL%`, the worker name etc. still to be substituted).

**Why:** "the final command the miner uses" did not say what the command looks like.

**Verified:** read back. Docs only.

## Server READMEs: api discovery mentioned in the miner api settings note

**What:** the "miner api settings" note in the Pi and Windows server READMEs is now a bulleted list like the flightsheets note and says that on ubuntu workers the agent can find a custom miner's api port itself with `API_DISCOVERY=1` in `rigcontrol-agent.conf` (off by default), with a link to the agent README section.

**Why:** the note only said the api flags have to be added to the args by hand.

**Verified:** read back; the link anchor matches the agent README heading "7. Miner API ports ( api.conf )". Docs only.

## READMEs: important update notes moved to the bottom

**What:** the "Important Update Notes" block is no longer at the top of the Pi server, Windows server and agent READMEs. It is the last section ("Important update notes", same dated list) and the first item of Contents links to it.

**Why:** the notes at the top pushed the install steps down the page.

**Verified:** read back in all three READMEs; the Contents link matches the heading anchor. Docs only.

## Important Update Notes: dated

**What:** the "Important Update Notes" block at the top of the Pi server, Windows server and agent READMEs now has a date (Dec 3, 2026) and newer dated notes (Dec 4, 2026 for the signed server messages and the broker topic rules, Dec 5, 2026 for boot safety) as its own bullet, and the "latest server and agents need updating together" text, the points and the update links are nested under it. Newer notes can be added above as a new dated bullet.

**Why:** the notes had no date, so it was not clear which update they belong to.

**Verified:** read back in all three READMEs. Docs only.

## Worker panel: "applied flightsheet" wording, text color follows the service

**What:** the line above the flightsheet in the worker panel (CPU / GPU / AUX tabs) now says "This is the applied flightsheet" / "Applied flightsheet: ..." / "No applied flightsheet" instead of "active", and the System tab section is "Applied flightsheets". The line's text is green while that service is active and yellow while it is not (inactive or disabled); hovering shows the service state and, when the agent reports it, enabled / disabled. The overclock line is unchanged.

**Why:** "active flightsheet" read like the service was running.

**Verified:** `node --check` on `app.js`. Not opened in a browser. The yellow / green split uses the service state, `enabled` is only in the tooltip and needs the agent update that reports it.

## Server restores each worker's enabled / disabled services after a boot

**What:** the dashboard server remembers, per worker, whether the cpu, gpu, aux and watchdog services are `enabled` or `disabled` from the last refresh data (saved in `rigcontrol_config.json` as `service_states`, so it survives a server restart). When a worker announces itself with an uptime under 10 minutes (a boot), the server sends it one signed command 3 seconds later: `systemctl enable <unit>` for the enabled ones and `systemctl --no-block disable --now <unit>` for the disabled ones. The agent's boot wait (`MQTT_READY_WAIT_SECONDS`) already holds the miner services until a command arrives and finishes, so this runs before they start. The command id starts with `restore-` and its response is only logged, not shown on the dashboard. Both servers.

**Why:** a worker that crashes or loses power comes back with a service you disabled running again. Only enable / disable is applied: an enabled service starts on its own, a disabled one must not. `disable --now` instead of plain `disable` because at boot the start of a unit is already queued and plain `disable` would not cancel it; `--no-block` so it does not wait on the miner service jobs queued behind the agent.

**Dashboard commands:** `systemctl enable` / `disable` in a command sent from the dashboard (also `sudo`, `--now`, several units, `${VAR:-default.service}`, a unit name with or without `.service`) update the remembered state of the matching unit at once, so changes made while the worker is offline are applied at its next boot. Only units the worker has already reported are matched. The boot restore is also sent when a command is waiting to be re-sent.

**Status line:** when such a command changes the state of a worker that is offline, the dashboard's action output line at the top shows, for example, `worker1 is offline: docker_events_gpu.service disabled, applied when it boots!` (a `action_notice` websocket message from the server, shown with `setActionOutput`).

**Details:** nothing is sent if nothing is remembered, or for a reconnect that is not a boot (same boot time within 2 minutes is sent once). The remembered state is not updated for 2 minutes after a restore. Turn it off with `SERVICE_RESTORE=0` in the server `.env`. It only knows what the last refresh reported, so a service changed by hand on the worker or from the dashboard in the seconds before a crash is not remembered. Needs the agent update that reports `enabled` (`svc-enabled-paths.zip`), without it nothing is remembered or restored.

**Verified:** `py_compile` on both servers; the new functions run in a harness (remember skips unchanged data and states that are not enabled / disabled, one save for repeated identical data, the command built for enabled and disabled units, a unit name with shell characters skipped, nothing sent while a command is pending, remember blocked right after a restore). The boot trigger inside `handle_mqtt_message` and `disable --now` against a queued unit were not run on a worker.

## Agent refresh reports whether each service is enabled

**What:** each service entry in the refresh data (`cpu_service`, `gpu_service`, `aux_service`, `watchdog_service`) now also has `enabled`, the output of `systemctl is-enabled` (`enabled`, `disabled`, `static`, `masked`, ... or `unknown`), next to the existing `state` (active / inactive). In `rigcontrol_telemetry.sh`, `rigcontrol_telemetry-exclude.sh`, `rasp-telemetry.sh` and the copy inside `copy-paste-update.sh`.

**Why:** the dashboard server can then know the boot setting of each service, a first step for restoring service states on a worker that was offline when they were changed.

**Verified:** the collector run against a fake `systemctl` (active+enabled, inactive+disabled) in all three scripts; `bash -n` on every file. The dashboard does not show the field yet and the Windows agent does not send it. Not run on a worker.

## Server README full install: step 8 has the plain command and the --full command as separate blocks

**What:** step 8 (broker topic rules) of the server full install now shows the plain `mosquitto-acl.sh` command, and the `--full homeassistant,zigbee2mqtt` command in its own block for setups with other broker clients.

**Why:** the only command shown had Home Assistant names that most installs don't have.

**Verified:** read back in the README. Docs only.

## Agent conf: one description per flag, same order as the flags, grouped by type

**What:** the commented flag descriptions in the agent conf now have one line per flag (they used to merge several flags per line), in exactly the order the flags appear, with matching group headings: connection, boot wait, command signing, telemetry, local stats history, services, custom miners, per-miner api / binary / log. `MIN_TELEMETRY_PULL_INTERVAL_SECONDS` moved from the server-settings block into the telemetry group. Same change in all three copies of the Ubuntu template (`rigcontrol-agent-local.sh`, `copy-paste-update.sh`, the dashboard's blank agent.conf template in `app.js`) and in the Windows `rigcontrol_agent.conf`, which now has a description above every flag.

**Why:** the descriptions and flags were in different orders and a few flags had none.

**Verified:** a script checks that the flag keys and the described keys are the same list in the same order in both shell copies; `bash -n` and `node --check` pass. The `app.js` template is the dashboard's editor default (port 1883, no signing / API_DISCOVERY / boot-wait flags), left as it was apart from the regrouping. Flag keys are unchanged, so `install.sh --update` and the signing scripts (which match by key) are unaffected. Not run on a worker.

## Worker detail: back button and worker name moved below the main tabs

**What:** the "Overview" back button and the worker name are no longer the first row inside the worker detail panel. They are a bar (`#worker-detail-bar`, back button left, worker name right) right under the main nav tabs, shown while a worker's detail is open and hidden when it closes, at 14px, transparent background, the worker tooltip on the Overview, CPU and GPU's tabs reads "Open config for <worker>", plain-text back link (no button styling, no hover underline), and after the worker name, following a dash, the CPU name, GPUs (count) and LAN IP (`wdRenderBarInfo()`, refreshed with the panel), kept the same width as the worker panel (follows it when it is resized). In the side tab layout the bar is placed at the top of the page content instead. `app.js` (`placeWorkerDetailBar()` is called from `applyTabLayout()`, shown / hidden in `openWorkerDetail()` / `closeWorkerDetail()`, the back button listener points at the bar), `index.html` and `app.css`.

**Why:** the title and back button took a row of the panel, and the panel's own tabs now start at the top.

**Verified:** `node --check` on `app.js`; the old title-row markup is gone and the ids the code uses (`btn-worker-detail-back`, `worker-detail-title`) are on the new bar. Not opened in a browser, so the spacing under the tabs is unchecked.

## Server README: broker topic rules are step 8

**What:** `rigcontrol_dashboard_server_pi/README.md` has a new step 8, "Broker topic rules ( optional )", with the two commands (plain, and with `--full` for Home Assistant and zigbee2mqtt) and a note to run it on the server and not from Send Cmd. The Windows dashboard server step is now step 9 (contents, anchor, and the link in `guides/server-reference.md`), the full install section has the step as its step 8, and step 6 points to steps 7 and 8. `guides/mosquitto-acl.md` now has the delivery test (a subscribe is always answered with success on this broker version, the test is whether the message arrives) instead of looking for a refused subscribe.

**Why:** the rules were tested on the real broker (mosquitto 2.1.2): the worker receives its own topic and the broadcasts and its publish to another worker's topic is dropped.

**Verified:** on the real broker with a worker certificate: a message on the worker's own topic was delivered, a message on another topic was not, a publish from the worker to its own topic reached the server and a publish to another topic did not. The README and guide were read through.

## Broker topic rules (ACL) for the workers

**What:** new `scripts/mosquitto-acl.sh` and `guides/mosquitto-acl.md` (linked from the server README). The script adds `use_identity_as_username true` to the TLS listener and `acl_file` to `mosquitto.conf` and writes `mosquitto/config/acl`: the dashboard certificate names (default `rigcontrol-dashboard`, more with `--dashboard`) get `rigcontrol/#`, clients named with `--full` (Home Assistant, zigbee2mqtt) keep every topic, every other client gets `pattern readwrite rigcontrol/%u/#` and read of `rigcontrol/all/cmd` and `rigcontrol/all/check`. It needs `require_certificate true`, keeps a backup of `mosquitto.conf`, restarts mosquitto and puts the old file back when the broker does not start. `--off` removes the two lines. The enrollment service now also refuses the worker name `all` (a worker called `all` would have been allowed to write the broadcast topics).

**Why:** certificates only prove a client is one of yours, any worker could still publish to another worker's topics (fake status or telemetry for another rig).

**Verified:** `bash -n`, the script run against a temp install with a fake docker (conf and acl written, backup, `--off`, the roll back when the broker does not start, bad names, `require_certificate` missing). Not run against a real mosquitto broker, and the Windows bridge was not tried. Worker names match their certificate names (agent: host name, certificate step: host name, the Windows agent lower-cases both).

## Update server window: option checkboxes start cleared

**What:** the `--all`, `--themes`, `--caddy` and `--mos` checkboxes in the update server window are cleared when the window opens and again when it closes (cancel, the X, or after Update server). They are no longer saved in the browser (the old `rigcontrol_update_server_options` entry is removed on open). The selected server worker is still remembered.

**Why:** `--caddy` and `--mos` replace config and restart containers, a leftover tick from the last time should not be run again by accident.

**Verified:** `node --check` on `app.js` and a small DOM-free check of the open / close functions. Not clicked in a browser.

## Server: no worker called "all" any more

**What:** `handle_mqtt_message()` in both servers returns at once for messages on `/cmd`, `/check`, `/server` and `/stats_request` (they are what the server sends to the workers, no worker publishes on them), and ignores a message whose `rig` is `all`.

**Why:** the server subscribes to `rigcontrol/+/+`, so it receives its own broadcasts. Since broadcast `refresh` and `check` are signed for the rig `all`, they carry `"rig": "all"` and the server added a worker called `all` to its list.

**Verified:** `py_compile` on both servers, the worker topics checked in the agent (status, cmd_ack, cmd_response and stats_response only). Not run against a live broker. A worker `all` that is already in the list goes away when `rigcontrol-ws` restarts (the known workers are in memory only) or with the Reset button.

## Everything the server sends to a worker is signed

**What:** the dashboard server (Pi and Windows) now signs `refresh` (broadcast on `rigcontrol/all/cmd`, signed for the rig `all`, and direct), `check` (the offline ping, `all/check`) and stats history requests, next to commands and the `server` topic settings. New `sign_msg()` / `signed_check_msg()`; check ids are now `check-<ms>-<n>` (they were `offline-ping-<seconds>`), a stats request gets a `sid` (`stats-<ms>-<n>`, signed and used for the replay check, the old `id` still matches the response). The Ubuntu and Windows agents check them with `verify_stream()`: signed for this worker, or for `all` when the message came on a broadcast topic, a valid signature, an id newer than the last of the same kind, and a message identical to the last one is refused as a replay. Each kind keeps its own last id in memory. `COMMAND_SIGN_REQUIRE=1` now refuses unsigned `refresh` / `check` / stats requests too (`refresh` is no longer exempt). To keep the log quiet a refresh or check that verifies is not logged and a refused one is logged at most once a minute; commands, settings and stats requests log as before. The "not signed" notes in the agent and server READMEs and `guides/command-signing.md` are removed and the guide and conf comments describe the new rules.

**Why:** the signature should cover everything the server sends, a refresh or ping forged by someone with the MQTT login can still make every worker do work.

**Verified:** server signing and agent checking run together on both servers and both agents with a real Ed25519 key, after a JSON round trip: refresh for all / direct, replay of the same and of an older message, a message for `all` on a direct topic, a message for another rig, unsigned with enforcing on and off, check (tampered), stats request (with and without limit / start date, tampered), command, tampered command, settings. `py_compile`, `bash -n`, agent python parses. The MQTT dispatch code was not run on a real worker. Update the agents first: an old agent ignores the extra fields and keeps working, but `COMMAND_SIGN_REQUIRE=1` should only be set once every worker runs the new agent and the server is signing, otherwise the workers refuse the dashboard's refresh and show offline.

## Signed commands note in the agent and server READMEs

**What:** a one-line note under the signed commands heading in `rigcontrol_agent/README.md` (step 5) and `rigcontrol_dashboard_server_pi/README.md` (step 7), and under the full install headings in both ("New worker: certificates and signed commands", "Full install"): broadcast commands, refresh, stats and other read-only style commands are not signed by the server.

**Why:** so it is clear which messages the signature does not cover.

**Verified:** read through.

## Miner API port discovery as a fallback

**What:** discovery is off by default and turned on with `API_DISCOVERY=1` in `rigcontrol-agent.conf` (read live, no restart; `API_DISCOVERY=0` is in the conf template with a description, and the `*.api` commands say to set it when there is no port). `discover_miner_api()` in the Ubuntu telemetry code (`rigcontrol_telemetry.sh`, `rigcontrol_telemetry-exclude.sh`, and their copy in `copy-paste-update.sh`). It takes the miner's pid, collects the pid and its child processes from `/proc`, reads the TCP ports they listen on (`/proc/net/tcp`, `tcp6`, matched by socket inode, no `ss` needed), and tries each port with `/stats`, `/v1/miner/stats`, `/2/summary`, `/summary`, `/api/v1/summary` and `/` until one answers JSON. It is used (1) by `collect_named_custom_miner_stats()` when no `<NAME>_API_PORT` is set or the set port does not give stats (a set port always goes first), with only the paths the custom reader understands, and (2) by `resolve_active_miner_api()` for the `cpu.api` / `gpu.api` / `aux.api` commands when a known miner has no port set and for unknown binaries. Ports listening on 127.0.0.1 are tried first, then 0.0.0.0 (or ::), then ports bound to one specific address, and the first two kinds are reached on 127.0.0.1. A port only counts as found when its JSON holds a hashrate number: `_find_hashrate_hs()` knows the HiveOS (`hs`, `total_khs`), keryx (`total_hashrate_hs`) and xmrig (`hashrate.total`) shapes and otherwise looks for a key with hashrate / hs / speed in its name, also in nested objects and device lists, taking the unit from the key name (kh / mh / gh / th, else H/s is assumed). A port that only answers JSON without a hashrate is skipped for custom miners and is never saved, it is only shown by the `*.api` commands. The custom miner reader (`_collect_named_miner_api_stats`) now also reads an unknown JSON shape through `_generic_json_miner_result()` (hashrate, plus accepted / rejected shares and uptime when easy to find), and returns an error `answered, but no hashrate field was found` instead of zeros when there is none. When discovery finds a port for a miner that has no api setting, `_save_discovered_api()` appends `<NAME>_API_HOST` / `<NAME>_API_PORT` to `/etc/rigcontrol/api.conf` (with a `# added by API discovery` comment), so the next start does not need to search again. It only adds keys that are in neither `api.conf` nor `rigcontrol-agent.conf`, so a known miner's settings are never overwritten, and a miner whose set port failed for a moment is not touched (that case is only cached for the life of the process). A found port is cached for the life of the process and re-checked each time, a failed search is repeated at most every 60s, and a found port is logged once as `API discovery (<miner>): found <host>:<port><path>`. Agent README step 7 has a note.

**Why:** custom miners with unknown api settings showed no stats until a port was set by hand.

**Verified:** the flag off (empty, 0) returns nothing and on (1) finds the port; all three copies parse; the discovery functions run against a fake miner (a bash parent with a python child listening on a non-JSON port and a JSON port): both ports found, the JSON one chosen, the 127.0.0.1 port listed before the 0.0.0.0 one, cached result reused, skip of the configured port, unknown pid returns nothing; saving to a temp `api.conf`: new keys added, an existing key and a key set in the agent conf left alone, no duplicates on a second run; the hashrate finder on HiveOS, keryx, xmrig, nested, device-list, string and no-hashrate JSON, and discovery with a JSON-only port next to a port with a hashrate. Not run on a real miner or worker. Limit: a miner bound only to an IPv6 address other than `::` is probed on 127.0.0.1 and is not reached.

## Windows agent: signed commands

**What:** `rigcontrol_agent_win.py` now checks command signatures like the Ubuntu agent: `COMMAND_SIGN_PUBKEY` / `COMMAND_SIGN_REQUIRE` in `rigcontrol_agent.conf` (read for every command, no restart), same checks (signed for this worker, valid signature, id newer than the last one), refused commands are acknowledged and answered with return code 126, `Signature OK` / `Unsigned message accepted` / `Command REJECTED` in the log, `refresh` is exempt, and the `all` command topic only accepts `refresh`. It subscribes to the new signed `server` topic (stats settings arrive there) and the old `stats_control` topics and the `all/stats_request` subscription are removed (the server only sends stats requests to the worker's own topic), as on the Ubuntu agent. New `rigcontrol_agent/windows/command-signing-set.ps1` (`-Key`, `-Require`, `-Optional`) sets the conf options, `cryptography` is added to the Windows `requirements.txt`, the conf template has the two options. `command-signing-keys.sh` also prints the PowerShell command for Windows workers. New agent README section "Windows worker - signed commands" (and its contents entry), `guides/command-signing.md` updated.

**Why:** the Windows rigs ran every command unchecked and no longer received stats settings after the old topic was removed.

**Verified:** `py_compile`, the check and server message functions run with a real Ed25519 key (valid, tampered, wrong worker, unsigned with require on and off, replay, repeat, bad server signature, `all` topic guard). The PowerShell script and the Windows agent were not run on a real Windows worker (no PowerShell here), read carefully only.

## Agent logs show the signature check

**What:** the Ubuntu agent (`rigcontrol_agent.sh`, `copy-paste-update.sh`) logs `Signature OK: <id> is signed by the dashboard server for <worker>` when a command or server message verifies, and `Unsigned message accepted: <id> (COMMAND_SIGN_REQUIRE is off)` when a worker with a public key gets an unsigned one. Refused ones were already logged as `REJECTED`.

**Why:** proof in the log that commands are signed and checked.

**Verified:** `bash -n`, the agent python parses, the check function run with a real Ed25519 key (valid signature gives the OK line, unsigned with require off gives the accepted line). Not run on a real worker.

## Agent README: new worker with certificates and signed commands

**What:** new section "New worker: certificates and signed commands" in `rigcontrol_agent/README.md` (and its contents), six steps with code blocks: enrollment code on the server, install the agent, certificates, print the signing key command, run it on the worker and enforce, check.

**Why:** one list for adding a worker to a server that already uses certificates and signed commands.

**Verified:** read through, commands copied from the existing steps. Not run on a real new worker.

## Signed commands: every step is a curl command

**What:** new `rigcontrol_agent/command-signing-set.sh` (`--key PASTE_KEY`, `--require`, `--optional`) sets the options in the worker conf. `command-signing-keys.sh` now runs with curl on the server and finds the install folder itself (`~/rigcontrol-server`, `/home/*/rigcontrol-server`, `/root/rigcontrol-server`). The agent README step 5 and `guides/command-signing.md` use these commands, no run-from-a-folder or sed steps left.

**Why:** the steps should be simple curl commands, also runnable from send cmd. The key script prints the finished worker command with the public key in it, like the certificate scripts.

**Verified:** `bash -n`, key creation and folder search in a temp folder, conf edits (commented line, existing line, bad key rejected). Not run on real workers.

## Agent README: signed commands shows every step

**What:** `rigcontrol_agent/README.md` step 5 (signed commands) now lists all the steps as short instructions with code blocks, same style as the install steps: update agents, update server `--update --all`, create the key, give the workers the public key, test and enforce, check refused commands.

**Why:** the step only pointed at the guide.

**Verified:** read through, commands copied from the guide.

## The old stats_control topic is removed

**What:** the dashboard server (Pi and Windows) no longer publishes the old unsigned `rigcontrol/<rig>/stats_control` message next to the signed one on the `server` topic, and the Ubuntu agent (`rigcontrol_agent.sh`, `copy-paste-update.sh`) no longer subscribes to it. The compatibility handler `handle_legacy_stats_control` is gone; stats settings arrive only as a `stats_control` message on `rigcontrol/<rig>/server`. `guides/command-signing.md` is updated.

**Why:** no leftovers once the agents are updated. It also means an unsigned message can no longer change the stats settings, whatever `COMMAND_SIGN_REQUIRE` is.

**Verified:** `py_compile` of both servers, `bash -n`, the agent python parses, no references left to the removed names. Not run on real workers. Notes: the Windows agent only listens on `stats_control`, so stats settings from the dashboard no longer reach Windows workers until that agent gets the `server` topic; with an old agent and a new server (or the reverse) the stats settings do not arrive, update the workers first and the server right after.

## Agent install no longer prints the MQTT password in the confirm details

**What:** `rigcontrol_agent/install.sh` listed the new config values before the update question, including `BROKER_PASS=<the real password>`. It now prints `BROKER_PASS=(set, hidden)`. The other lines (host, port, user, tls and certificate paths) are unchanged.

**Why:** the details end up in the terminal scrollback, in the dashboard's Send Cmd output and history when the update is sent from the dashboard, and in anything pasted for support. The `carried over ... settings` line already hid it.

**Verified:** `bash -n`; the `sed` on a sample config. Not run on a worker. A password that was already printed in an earlier update is still in those places, change it if it matters (the Mosquitto `passwd` entry and `BROKER_PASS` on every worker).

## The Ubuntu agent only keeps the all topics for refresh and the offline ping

**What:** the Ubuntu agent (`rigcontrol_agent.sh`, `copy-paste-update.sh`) no longer subscribes to `rigcontrol/all/stats_control`, `rigcontrol/all/stats_request` and `rigcontrol/all/server` (the server never published on them). It still listens on `rigcontrol/all/cmd` and `rigcontrol/all/check`, but a message on `all/cmd` is only handled when its command is `refresh`; anything else is logged as `Ignored a message on rigcontrol/all/cmd` and not run. The guide `command-signing.md` describes it.

**Why:** the server uses `all/cmd` only for the refresh broadcast and `all/check` for the offline ping, and it needs them: the server does not save the list of workers, so after a restart or a Reset the broadcast is how it finds the workers that are still connected. Removing them would break that. A broadcast route that could run a command was the only thing about them that mattered for signing, and it is now closed, so every command and every settings change goes to the worker's own topic and is signed for that worker.

**Verified:** `bash -n`, the python parses, no leftover references to the three removed constants; the `refresh`-only check was run on sample payloads (refresh allowed; a shell command, an invalid json and a list refused). Not run on a real worker. The Pi (`rasp`) and Windows agents still subscribe to all of their old topics.

## One signed server topic for everything that is not a command

**What:** the dashboard server sends the stats settings (`/api/stats/control`) on a new topic, `rigcontrol/<rig>/server`, as `{id, type: "stats_control", settings: {...}}` plus `rig` and `sig` when the signing key exists (id `srv-<ms>-<n>`, signature over `rig`, `id`, `type` and the settings as sorted compact json). The Ubuntu agent (`rigcontrol_agent.sh`, `copy-paste-update.sh`) subscribes to `server` (and `all/server`), checks the signature with the same `COMMAND_SIGN_PUBKEY` / `COMMAND_SIGN_REQUIRE` rules as commands (the check is now one function, `check_signature`, used for both), skips a repeat id and refuses an id that is not newer than the last one applied, then hands `stats_control` to the existing handler. A refused message is logged as `Server message REJECTED` (there is no reply channel for settings). The server still also sends the old `stats_control` message (same settings plus the same `id`) for agents that have not been updated, such as the Windows agent; an updated agent ignores that old topic when `COMMAND_SIGN_REQUIRE` is on, and skips it when the same id was already applied from the server topic. Both servers changed, `guides/command-signing.md` describes the two signed topics.

**Why:** so there are only two topics to sign, the command topic and one universal server topic (named `server`, since it carries anything the server tells a worker, not only settings), and later settings do not need new topics or new signing code. The stats settings were the one thing besides commands that changed the worker's conf.

**Verified:** `py_compile`, `bash -n`, python parses. Server `sign_settings_msg` and the agent handlers run together: valid message applied; repeat ignored; changed id, changed settings and a message signed for another rig rejected; old-topic message with an already applied id skipped; old-topic message applied when `COMMAND_SIGN_REQUIRE` is off and ignored when on; signed message applied and unsigned one refused with require on. Not run on real workers. Notes: the last server message id is kept in memory only (a restart forgets it, a replayed old server message is accepted once after a restart); `stats_request` (a read only request) stays on its own topic and unsigned; the Pi (`rasp`) and Windows agents do not know the new topic yet and keep using the old one.

## Signed commands (Ed25519), the next step after advanced TLS

**What:** the dashboard server signs every command it sends to a worker (`/command` and the re-send of an unacknowledged command) with an Ed25519 key. The message gets two new fields, `rig` (the target worker) and `sig` (base64 signature over `rig`, `id` and `command`). The key is `mosquitto/config/certs/command-signing.key` (the folder the server container already mounts as `/mqtt-certs`), made by the new `scripts/command-signing-keys.sh`, which prints the `COMMAND_SIGN_PUBKEY=...` line for the workers (`--show` prints it again, `--new` replaces the key). Without the key file the server sends unsigned messages as before, and picks the key up as soon as it appears (no restart). The Ubuntu agent (`rigcontrol_agent.sh`, `copy-paste-update.sh`) has two new conf options: `COMMAND_SIGN_PUBKEY` (base64 public key) and `COMMAND_SIGN_REQUIRE` (default 0). With a public key set, a signed command must verify (right worker, valid signature, id newer than the last command, which stops replays because the ids carry the time in ms); with `COMMAND_SIGN_REQUIRE=1` unsigned commands are refused too, `refresh` is excepted. A refused command is acknowledged (so the server stops re-sending) and answered with return code 126 and the reason in the Send Cmd output, and logged as `Command REJECTED`. The agent reads the conf for every command, no restart. The agent installer (`rigcontrol_agent-service.sh`, and its copy in `copy-paste-update.sh`) installs the python package `cryptography` into the agent venv when it is missing, a failure there only warns. `cryptography` is added to `requirements.txt` of the Pi and Windows servers; the Windows server signs when `COMMAND_SIGN_KEY_FILE` is set. New guide `guides/command-signing.md`, README step 7 (the agent README has a matching step 5 right after the certificates, and a link in its contents; the OctaSpace and miner api steps are now 6 and 7) (the Windows bridge is now step 8), a pointer at the end of `mosquitto-tls-advanced.md`, and the conf option descriptions in the conf templates.

**Why:** TLS and client certificates only prove who is connected, a stolen MQTT login or a compromised broker could still publish commands that the agent runs as root. A signature only the dashboard server can make closes that, and the rig name and the increasing id stop a command being redirected or replayed.

**Verified:** `py_compile` of both servers, `bash -n` of the agent scripts and the key script, the agent python parses. With the real key script (openssl) and the server and agent code run together: valid signature accepted; changed command rejected (bad signature); command for another rig rejected; unsigned accepted with `COMMAND_SIGN_REQUIRE=0` and refused with 1; older id rejected, the same id (the re-send) and a newer id accepted; require on without a public key refuses; server without a key sends the message unchanged and logs when the key is removed. Not run on a real server and worker. Notes: the server image needs `cryptography`, which comes with `--update --all` (a plain update does not change `requirements.txt`), until then the server logs that it could not load the key and sends unsigned; `refresh`, stats requests and stats settings are not signed; the Pi (`rasp`) and Windows agents do not check signatures yet, so `COMMAND_SIGN_REQUIRE` must stay off for them; update the workers before turning signing on.

## File compare scripts for the agent and the server, Ctrl+click on the update buttons

**What:** two read-only scripts that download the files from GitHub to a temp folder (removed again) and compare them with the installed ones, exit code 0 when everything matches, 1 when something differs, `--diff` shows the differences. `rigcontrol_agent/compare-agent-files.sh` runs on a worker: the agent, telemetry, command runner and service files (extracted from the installer scripts, so what is compared is what the installer writes), the cpu / gpu / aux service files (skipped when not installed), and the options `rigcontrol-agent.conf` lacks. `rigcontrol_dashboard_server_pi/scripts/compare-server-files.sh` runs on the server (finds the folder like the old Quick action B, or `--dir`): web files, the server program, the other server files, scripts, guides, the new options missing from `.env`, `docker-compose.yml`, `rigcontrol_config.json` and `templates.json` (using `merge_settings.py --dry`), the optional themes, Caddyfile and mosquitto.conf (ignoring your allowed networks and `require_certificate`), and whether the running `rigcontrol-ws` container has the same server program and web files as the disk. Each group shows the update option that fixes it. In the dashboard, Ctrl+click on the agent update button runs the agent compare on the selected workers, and Ctrl+click on the server update button runs the server compare on the saved server worker (or opens the window when none is saved, which also has a `Compare files` button). The output shows in the Send Cmd window. The commands are `updates.agent_compare` and `updates.server_compare` in `templates.json`. Tooltips, the agent README, the Pi README and `guides/server-reference.md` mention it.

**Why:** to see what a worker or the server is missing before running an update, and to check afterwards that it worked, without logging in.

**Verified:** `bash -n` and `node --check`. Agent script: with the installed files extracted to a fake root, it reported same, a changed telemetry file with its diff, a missing command runner, a conf missing `MQTT_READY_WAIT_SECONDS`, a changed gpu unit and a skipped aux unit, exit 1. Server script, against a fake install made by `install.sh --update --all --themes --caddy --mos` with a stubbed docker: all same, exit 0; after editing `app.js`, deleting a guide, removing a compose option, removing `updates` from `templates.json` and changing `mosquitto.conf` it reported each one with the fixing option, and ignored an added `remote_ip` in the Caddyfile. The container check and the dashboard buttons were not run. The scripts must be on GitHub main before the buttons work.

## Toolbar: agent and server update buttons

**What:** two buttons before the last-update time in the main toolbar, a package with a download arrow, the agent one orange and first, the server one yellow and second. Agent: asks for confirmation, then sends `updates.agent_update` from `templates.json` to the selected workers (and records it in the command history like the other toolbar buttons). Server: opens an `Update Server` window with a dropdown of the workers (the list scrolls when there are many), the choice is remembered in the browser (`localStorage` key `rigcontrol_update_server_worker`, cleared by Reset browser data). The window also has checkboxes for `--all`, `--themes`, `--caddy` and `--mos`, remembered the same way (`rigcontrol_update_server_options`). After a confirmation (it names the options, says `--caddy` / `--mos` recreate containers, and that some updates will not apply until the browser cache is cleared) it sends `updates.server_update` with the ticked options appended to that one worker. Both are disabled in view-only mode. Changed `index.html`, `app.js`, `app.css`.

**Why:** updating the workers and then the server no longer needs the Send Cmd window or pasting commands; the commands come from the Templates tab so they can be edited in one place.

**Tooltip:** the `--all` checkbox says it merges the options and updates the scripts and saves the guides to the server (the guides are markdown files copied to the server's `guides/` folder).

**Verified:** `node --check app.js`; the icon rendered in both colours. Not clicked in a browser. The command is `updates.server_update` plus the ticked flags, so the other `server_update_*` entries are not used by the button.

## templates.json is part of --update --all, not a plain --update

**What:** a plain `--update` copies `static/` but keeps your existing `static/config/templates.json` as it is. `--update --all` merges the new version's `templates.json` into yours: new keys and sections are added (for example `updates`), every value you have is kept, a backup is kept as `templates.json.bak-<date>`. With no `templates.json` on the server the new one is copied. `merge_settings.py` json mode now keeps the file's own indent (templates.json uses 4) and does not escape non-ASCII characters. The Pi README and `guides/server-reference.md` bullet lists have the file under `--all`.

**Why:** `templates.json` is edited from Settings, Templates tab, and a plain update replaced it every time, wiping those edits.

**Verified:** with the stubbed docker and a zip of the repo, against a fake install whose `templates.json` had a custom `agentconf.restart_command` and no `updates` section: plain `--update` left the file as it was, `--update --all` added `updates`, kept the custom value and made the backup, a second `--all` added nothing. `bash -n`, `py_compile`. Not run on a real Pi. Changed values in the new default `templates.json` (not new keys) are not applied by `--all`, edit them in the Templates tab.

## Server update: separate --themes, and the update commands in templates.json

**What:** `install.sh --update --themes` copies the themes folder (86 entries). A plain `--update` and `--update --all` no longer copy it (a new install still does); `--themes` is refused without `--update`. `static/config/templates.json` has a new `updates` section holding the update commands as they are run from Send Cmd: `server_update` (`--update`), `server_update_all` (`--update --all`), `server_update_themes`, `server_update_caddy`, `server_update_mos` and `agent_update` (the agent `install.sh --update -y`, `-y` because Send Cmd has no terminal to answer). The same section is in the built-in `TEMPLATES_CONFIG` defaults in `app.js`, so it is also there when the json lacks it, and shows in Settings, Templates tab. Usage text, the Pi README and `guides/server-reference.md` list `--themes`.

**Why:** the themes are a lot of files that rarely change, so they should not be copied on every quick update. The commands are in one editable place instead of only in README blocks.

**Verified:** with the stubbed docker and a zip of the repo: plain `--update` and `--update --all` left the themes folder alone, `--update --themes` and `--update --all --themes` copied it, `--new --themes` was refused; `bash -n`; `node --check app.js`; `templates.json` parses and the `updates` section equals the intended commands. Not run on a real Pi. The `updates` section is stored only, no button reads it yet. Note: `templates.json` is part of `static/`, so an update replaces your edits to it.

## Server update: quick web files update, --all for the rest, --caddy and --mos for big changes

**What:** in `install.sh`, a plain `--update` is now a quick update: it copies only `static` and `rigcontrol_dashboard_server.py` (themes need `--themes`), then stops, builds and starts `rigcontrol-ws` alone (the same steps as the old Quick action B). It no longer touches `.env`, `docker-compose.yml`, `rigcontrol_config.json`, the Dockerfile or the scripts. `--update --all` picks up everything else server related: merges `.env`, `docker-compose.yml` and `rigcontrol_config.json` keeping your values, updates the scripts, guides and other `rigcontrol-ws` files, and runs `docker compose up -d` for mosquitto, `rigcontrol-ws` and caddy as before. New: `--caddy` replaces `caddy/Caddyfile` with the new one and keeps your `remote_ip` allowed networks, then recreates caddy; `--mos` replaces `mosquitto/config/mosquitto.conf` and keeps your `require_certificate` setting, then recreates mosquitto (workers reconnect). Both keep the old file as `<file>.bak-<date>`, work with `--update` and `--update --all`, and are refused without `--update`. Updated usage text, the Pi README and `guides/server-reference.md`, both with a bullet list of the files each option updates.

**Why:** most updates are only web files and the server program, so a plain update should be quick and leave the rest alone (and not restart caddy or mosquitto). Rare big changes to the Caddyfile or mosquitto.conf needed a way that does not wipe per-install settings (allowed networks, verified mode).

**Verified:** `bash -n`; with a stubbed `docker` and a zip of the repo, against a fake install with custom `.env`, compose, json, scripts, Dockerfile, Caddyfile and mosquitto.conf: plain `--update` replaced only the web files and the server py (docker calls: stop, rm, build and up of `rigcontrol-ws` only), `--update --all` merged compose and json (custom values and comments kept, new options added) and brought up all three, `--update --caddy --mos` kept the allowed networks and `require_certificate true`, replaced the rest of both files, made backups and force-recreated `caddy mosquitto`, and `--new --caddy` is refused. Not run on a real Pi. Caddyfile and mosquitto.conf edits other than the two kept settings are only in the backup. Quick action B still runs `--update --all`.

## Server update finds the install folder when run as root (send cmd)

**What:** when `install.sh` runs as root without `--dir` (Quick action B sent with send cmd), and there is no `.env` in `/root/rigcontrol-server`, it looks for `/home/*/rigcontrol-server` and `/root/rigcontrol-server` and uses the first with a `.env`. If it runs as root with no sudo user, the owner of that folder is used as the user to chown files to (so files stay owned by the normal user, not root).

**Why:** send cmd runs as root, so the default `~/rigcontrol-server` became `/root/rigcontrol-server` and the update stopped with `no existing install found in /root/rigcontrol-server`. The old B searched `/home/*` for the folder.

**Verified:** `bash -n install.sh`. Not run against a real Pi.

## Server update does a full rebuild of rigcontrol-ws

**What:** `install.sh --update` now stops and removes the `rigcontrol-ws` container, runs `docker compose build rigcontrol-ws`, then `docker compose up -d mosquitto rigcontrol-ws caddy`. Same sequence the old Quick action B used.

**Why:** `up -d --build` can keep the old container running when only the image changed under it; a stop, remove, build and start always runs the new code.

**Verified:** `bash -n install.sh`. Not run against a real Pi.

## Quick action B: server update via install.sh, title note

**What:** the default for Quick action B is now `curl ... install.sh | sudo bash -s -- --update` (the quick web files and server program update), with a commented second line for `--update --all` (merges new options into `.env`, `docker-compose.yml` and `rigcontrol_config.json`, keeping your values). The first (comment) line of the command says `run on server, or use send cmd`. Changed in `app.js`, both servers' defaults and both `rigcontrol_config.json`.

**Why:** B was a hand-rolled file download that did not cover new files, `.env` or compose changes; the installer update does. B updates the server itself, so it only makes sense run on the server (terminal) or sent with send cmd.

**Verified:** `node --check` on `app.js`, python compile of both servers, both json files parse and hold the new B text. Not clicked in a browser. A saved B in an existing `rigcontrol_config.json` is kept (only the default changed), so edit B with Ctrl+click to use the new one.

## Waiting Commands: clear a worker's waiting command from Advanced Settings

**What:** a `Waiting Commands` section in Settings, Advanced tab, under the timing fields. A selector lists `All workers (N waiting)` plus each worker the server is still waiting on, with the first line of its command and how long ago it was sent, and a `Clear` button that stops waiting for the selected worker (or all workers). A cleared command is not re-sent. The list reloads when the tab is opened and after a clear. Both servers: `GET /api/pending-cmds` (rig, id, first line of the command cut to 80 characters, age) and `POST /api/clear-pending-cmds` (`{"rig": "<name>"}` or `"all"`, returns how many were cleared). The `Clear` button is disabled in view-only mode with the other buttons, and the Advanced section wraps so the new section sits on its own row.

**Why:** a command that was never acknowledged (a worker that stays offline, a command sent to the wrong worker) would otherwise be re-sent when that worker reports in until `CMD_RETRY_MAX_AGE` passes, there was no way to cancel it.

**Verified:** python syntax of both servers, `node --check` on `app.js`. The two endpoints run with stubs on both servers: both commands listed with the first line only and the age, clearing one worker clears one (clearing it again clears none), clearing all empties the list. The Settings page layout was not opened in a browser.

## Command ack timeout and retry max age are settings

**What:** `CMD_ACK_TIMEOUT` (seconds to wait for a worker to acknowledge a command before it is re-sent, default 10) and `CMD_RETRY_MAX_AGE` (seconds after which an unacknowledged command is no longer re-sent, default 600) can now be set in four places: `.env` (both `.env.example` files), the Pi `docker-compose.yml` environment list (`${CMD_ACK_TIMEOUT:-10}` / `${CMD_RETRY_MAX_AGE:-600}`, the default stops an existing `.env` without the lines from passing an empty value), `rigcontrol_config.json` (`cmd_ack_timeout`, `cmd_retry_max_age`, both servers) and the Settings page, Advanced tab (`Command Ack Timeout (s)` 2-120 and `Command Retry Max Age (s)` 30-3600, saved with the existing Advanced Settings Save button). The saved json value wins over `.env`, same as the offline threshold. Both servers: `/api/set-advanced-server-settings` takes the two new fields (optional, an older browser page that does not send them keeps the current values) and `/api/config` returns them.

**Why:** the values were only environment variables read inside the container, and the compose file only passes the variables it lists, so they could not be changed without editing the code.

**Verified:** python syntax of both servers, both json files parse, the compose file parses, `node --check` on `app.js`. `set_advanced_server_settings` run with stubs on both servers: valid values are applied and returned, a request without the new fields keeps the current ones, and 1 / 500 / 5 / 9999 are rejected. The Settings page was not opened in a browser.

## Agent update: `-y` shown in the update commands

**What:** the agent README (step 1) and `reference.md` (`Updating an install`) show a second update command with `-y` added (`... install.sh | sudo bash -s -- --update -y`) that updates without any questions and replaces all the agent files. The `-y` / `--yes` flag was already in `install.sh`, only the docs did not show it. The README line says to use it for the dashboard Send Cmd, there is no terminal there to answer questions.

**Verified:** `bash -n` on `install.sh`, text read through. The `-y` update was not run on a worker here.

## Server update: `--all` merges the server files and keeps your options

**What:** `install.sh --update --all` (Pi server) merges the three files that hold your options instead of replacing them: the new options are added to `.env`, `docker-compose.yml` and `rigcontrol_config.json`, every value and line you already have is kept, and each file is backed up as `<file>.bak-<date>`. The merge is done by the new `scripts/merge_settings.py` (`env`, `json` and `compose` modes, with `--dry` to only list what would be added). In the compose file it adds missing environment lines, volumes, ports and other list items per service, missing sections, and whole missing services, by a line based merge that keeps your comments, order, line endings and values; in the json it adds missing keys at every level (and skips `last_updated`); in `.env` it appends missing keys. A plain `--update` works as before (the compose file is replaced with a backup, new keys are added to `.env`) and the json is left alone, but it now lists the new options in `rigcontrol_config.json` that were not added and says to use `--all`. `--all` with `--new` is refused. The Pi README update block and `guides/server-reference.md` show the `--all` command and say what it changes. The Caddyfile, `mosquitto.conf`, certificates, passwords and databases are never touched.

**Why:** the update used to replace `docker-compose.yml` and could not add new options to `rigcontrol_config.json`, so an existing install kept old defaults and any change you made to the compose file was lost (only a backup remained).

**Verified:** `bash -n install.sh`, the merge script run on its own with an old compose file that had your own env line, a changed `restart: always`, a missing volume, a missing service and a missing section (CRLF too): only the missing items were added, nothing you had was changed, a second run added nothing, the result parsed as valid YAML. `install.sh` run end to end with a stubbed `docker` and a local copy of the download: plain `--update` and `--update --all` (values kept, three backups made), and `--all` without `--update` refused. Not run on a real Pi. The Windows installer (`install.ps1 -Update`) does not have this option.

## READMEs: Description heading

**What:** a `## Description` heading above the intro paragraphs of the Pi server, Windows server and agent READMEs (`the dashboard server runs ...`, `what you need ...`, `the agent runs on every worker ...`), between the notes and `## Contents`.

**Verified:** text read through, the heading is not in the Contents list.

## READMEs: Important Update Notes

**What:** a short `Important Update Notes` block at the top of the Pi server, Windows server and agent READMEs, right under the title: the latest server and agents need updating together, workers must be updated first and then the server, the update includes a command / reply design change, a new command ack the worker sends at once when it receives a command with more robust unique command ids, and a command sent while a worker is offline or rebooting is re-sent once the worker reports back in (the extra bullets).

**Why:** the agents now send a `cmd_ack` and the server re-sends an unacknowledged command, an old agent with the new server can run a slow command twice, and an old server mistakes a `cmd_ack` for a status message.

**Links:** the note ends with links to the update code blocks: the agent update (`1. Install the agent` in the agent README, where the `--update` command is) and the server update (`Update the server from github` in the Pi README, `Update` in the Windows README).

**Verified:** text read through.

## Agents acknowledge a command at once, the server re-sends one that was never acknowledged

**What:** an agent now sends a short `cmd_ack` message (`rigcontrol/<rig>/cmd_ack`, just the command id) as soon as it receives a command, before it runs anything. The dashboard server remembers the last command sent to each rig (`pending_cmds`: id, text, time sent, time last tried) and clears it when the `cmd_ack` (or the later `cmd_response`) with that id arrives. Each time a rig reports in (any telemetry / check message), the server re-sends its last command with the same id when that command is still unacknowledged and either the rig had been marked offline, or `CMD_ACK_TIMEOUT` (default 10 seconds, env var) has passed since it was sent or last tried. A command older than `CMD_RETRY_MAX_AGE` (default 600 seconds, env var) is dropped instead of re-sent. Logged as `[CMD] <rig> is reporting in but never acknowledged <id>, re-sent the command`. Only commands from the Command box / quick actions (`/command`) are tracked, not refreshes.

**Log:** the agent logs `Command ack sent (<id>)` each time it sends the ack, next to `Command received RAW` and `Command executed`.

**Agents:** the last command id is saved to disk (`/var/lib/rigcontrol/last_cmd_id` on Ubuntu and Pi, `last_cmd_id.txt` next to the config on Windows), written before the command runs, and read again at start-up. A command with the same id as the last one is not run again, the agent answers it with another `cmd_ack` so the server stops waiting. Ubuntu, Pi (rasp), the copy-paste updater and Windows agents, Pi and Windows servers.

**Why:** QoS 0 gives no delivery confirmation, so a command sent to a rig that is booting or briefly disconnected is lost, and the server's offline flag only turns on after the offline threshold (300s by default), so a short drop never counted as offline. Waiting for the finished reply would have meant a long timeout, a slow command (a miner install) would look lost. The ack arrives within a second of the command being received, so the wait can be 10 seconds, and it does not matter how long the command itself takes. The saved id matters for a `reboot` or an agent update that restarts the agent: the agent has already acknowledged and saved the id, so a re-sent copy is skipped instead of run again.

**Update order:** update the agents together with (or before) the servers. An old agent never sends the ack, so the new server would re-send a slow command to it after 10 seconds and it would run twice. An old server receiving a `cmd_ack` from a new agent treats it as a rig status message, update the Pi and the Windows server too.

**Verified:** python syntax of both servers and the agent code in all four agent files. On each agent `handle_command` run with stubs: the ack is published first, a repeated id gets only an ack and runs nothing, and the last id is read back from the file after a simulated restart. The server hook and the `/command` change were read through but not run against a live broker or rig.

## Unique command ids, agents skip a repeated or id-less command

**What:** the dashboard server builds command ids as `cmd-<milliseconds>-<counter>` (and `refresh-<milliseconds>-<counter>` for the refresh broadcasts) instead of whole seconds, using a counter that starts at 1 when the server starts (`new_cmd_id` in `rigcontrol_dashboard_server.py`, Pi and Windows). The agents (`rigcontrol_agent.sh`, `copy-paste-update.sh`, `rasp-rigcontrol_agent.sh`, `rigcontrol_agent_win.py`) now ignore a command with no `id`, and skip a command whose `id` is the same as the last one they ran. `refresh` is handled before that check, so a refresh is never skipped.

**Why:** the ids were whole seconds, so two different commands to the same rig in the same second shared an id. A repeat check on those would have dropped the second one. A command with no id cannot come from the dashboard (the server always adds one), it was run anyway under the id `unknown`. Only the last id is kept, a command id never repeats on purpose.

**Note:** a hand-made `mosquitto_pub` command now needs an `id`, for example `{"id":"test-1","command":"..."}`. The agents must be updated together with the server, an old agent still runs a command with a new id, and a new agent ignores a command from an old server only if it has no id (the old server always sent one).

**Verified:** python syntax of both servers and the agent code in all four agent files. `handle_command` run with stubs on each agent: no id is ignored, a repeated id is skipped, a new id and a `refresh` with the same id as the last command still pass. 1000 generated ids were all unique. Not run against a live broker or rig.

## Default offline threshold 300s

**What:** the default offline threshold is now 300 seconds (was 90 in the server code, 60 in `rigcontrol_config.json`, 3600 in the Pi `.env.example`, 90 in the Windows `.env.example`). Changed in the Pi and Windows `rigcontrol_dashboard_server.py` (env default and the config default), both `rigcontrol_config.json`, both `.env.example`, the Settings input default and placeholder in `index.html` (`30-86400`), and the two `localStorage` fallbacks in `app.js`. A value already saved in `rigcontrol_config.json` or `.env` on a running server still wins, so existing installs keep their current threshold until it is changed in Settings.

**Why:** brief reconnects and agent restarts (an agent update restarts the service for a second or two) were sending `offline for 1 minute` alerts to several rigs at once. 300s gives rigs five minutes before an alert.

**Verified:** python syntax of both server files, both json files parse, `node --check` on `app.js`. Not tested in the browser or on a running server.

## Agent README: change or remove the reserved rental ports

**What:** under `2. Reserve rental ports` in the agent README, two code blocks after the create block: one to change the range (rewrite `/etc/sysctl.d/99-rental-ports.conf`, `sysctl --system`, print the active range) and one to remove the reservation (delete the file and clear the live value).

**Why:** the create block only showed how to set a range the first time, changing it later was not written down. The tee overwrites the file, so the change block is the same command with the new range.

**Verified:** the text was read through. The commands were not run.

## ha-docker README: new certs for zigbee2mqtt

**What:** `rigcontrol_dashboard_server_pi/ha-docker/README.md` has a `new certs for zigbee2mqtt` section: copy the new `ca.crt`, make a client key and certificate signed by the CA, restart zigbee2mqtt, and two checks (zigbee2mqtt log, broker `Protocol error` count). The config block notes the `cert:` / `key:` lines needed when the broker has `require_certificate true`.

**Why:** after a certs reset zigbee2mqtt failed with `self-signed certificate in certificate chain` and was restarted by docker about every 18 seconds, each try logged as a `Protocol error` in the mosquitto log and buried the real client disconnects.

**Verified:** the commands were run on the Pi, zigbee2mqtt reconnected and the probe count went to 0. The README text was read through, links not clicked.

## Pi server README: update from github code block

**What:** a `Update the server from github` section under step 1 of the Pi server README, with the quick update commands (find the `rigcontrol-server` folder, download the dashboard files and server program, rebuild and restart `rigcontrol-ws`), linked from the Contents under `install the server`. Same commands as the quick action B default.

**Verified:** links read through, not clicked. The commands were not run.

## Agent README: link to the update section

**What:** the agent README Contents has an `update an installed agent` link under step 1, and the update command in step 1 links to `reference.md` `Updating an install`.

**Verified:** links read through, not clicked.

## Overview CPU | GPU | AUX tooltip always the service

**What:** the tooltip on the `CPU | GPU | AUX` cells in the overview now always shows the service (`GPU service: docker_events_gpu.service (active)`). It used to switch to `GPU Shares: x accepted, y rejected` while shares were showing. The accepted / rejected numbers are still the cell text.

**Verified:** `node --check` on `app.js`. Not tested in the browser.

## NVIDIA stats: an unreported field no longer drops the GPU

**What:** in `collect_nvidia_gpu_stats()` the numeric fields (temp, util, mem util, power, fan, clocks, vram) are read with `_smi_int` / `_smi_float`, which return `None` for `N/A` / `[N/A]` / `[Not Supported]` instead of raising. The dashboard shows those as `--`; `getGpuTemp` and `getGpuVram` in `app.js` treat `null` as missing (before, `null` temp read as 0°C). Before, one such field made the whole GPU line get skipped. In `rigcontrol_telemetry.sh`, `rigcontrol_telemetry-exclude.sh` and `copy-paste-update.sh`.

**Why:** a worker with an RTX 5070 Ti (driver 620.70.06) where `nvidia-smi` works by hand but the agent logged `[0 gpus]` and `GPU tool guard: nvidia-smi call failed (no GPU data returned)`. The cause was `temperature.gpu` now reporting a decimal (`33.93`), which `int()` rejected, so the whole GPU line was skipped. `temperature.memory` reports `N/A` on this card.

**Verified:** python syntax of the three files, and the collector run against a fake `nvidia-smi` line with `[N/A]` in util, mem util and fan (before: 0 GPUs, after: 1 GPU with those as None). The fix was installed on the affected rig and the agent then reported `[1 gpus]`.

## Agent retries GPU detection

**What:** `detect_gpu_once()` no longer keeps a failed detection forever. When no GPU is found it checks again every 60 seconds (and logs `GPU detection: nvidia-smi / rocm-smi found no GPU, checking again in 60s`), and a plain failed `nvidia-smi -L` / `rocm-smi` call during detection no longer counts toward the GPU tool guard. Timeouts still block as before. In `rigcontrol_telemetry.sh`, `rigcontrol_telemetry-exclude.sh` and `copy-paste-update.sh`.

**Why:** a worker showing `[0 gpus]` in the telemetry log while `nvidia-smi` works by hand. If the first `nvidia-smi -L` after the agent started failed (driver not ready yet), the agent cached `no GPU` until it was restarted, and a second failed call would have blocked the tool for good.

**Verified:** python syntax of the three files, and the detection run against a fake `nvidia-smi` that fails first and works later (found on the next check after 60s). Not run on the affected rig.

## Per GPU, per algo hashrate from the agent

**What:** the SRBMiner and lolMiner collectors add `algo_hashrates` to each GPU entry, a map of algo name to that GPU's hashrate in H/s, e.g. `{"ethash": 30000000, "kaspa": 5000000}`. Added to `rigcontrol_telemetry.sh`, `rigcontrol_telemetry-exclude.sh`, `copy-paste-update.sh` and the Windows `rigcontrol_telemetry.py`. The existing `hashrate_hs` on the GPU entry is unchanged.

**Why:** on multi algo / dual runs `hashrate_hs` only held one algo (SRBMiner: the first algo, lolMiner: the last one overwrote the others), so a per GPU per algo split was not possible. SRBMiner already sent it inside each algo (`gpu_hashrates`), lolMiner had it in `thread_hashrates`.

**Dashboard:** the GPUs tab and the overview GPU popover table show a GPU's hashrate as `1.00 GH/s neb_tess | 3.00 GH/s pearlhash` when `algo_hashrates` has more than one algo for that GPU. With one algo nothing changes.

**Verified:** python syntax of all four files, and both collectors run against fake dual algo API responses. Not run against real miners. GMiner and the other miners report a single algo here, so nothing was added for them.

## Miner view dropdown

**What:** a `Miner view` dropdown after `Columns` with checkboxes for `All`, `CPU`, `GPU` and each active miner. Tick any combination, nothing ticked (`All`) shows everything. It only changes what the overview Miner column shows. Every worker stays listed and the worker details are unchanged. The choice is saved in the browser (`minerDisplaySel`).

**Verified:** `node --check` on `app.js`. Not tested in the browser. The GPUs and CPUs tabs are not filtered. The dropdown is only shown on the overview tab.

## Columns dropdown after the worker search box

**What:** a `Columns` dropdown after the search box lists the columns of the tab being shown (overview, GPUs or CPUs) as checkboxes, plus `Show all`. Each tab keeps its own choices: the overview uses the existing hidden column setting (same as clicking a header), the GPUs and CPUs tabs save theirs in the browser (`hiddenGpuCols`, `hiddenCpuCols`). A hidden GPUs or CPUs tab column is left out of every worker line, and the line widths adjust.

The overview now hides the `Load 1m / 5m / 15m` column by default when the browser has no saved column choice. `Show all` saves an empty choice so it stays shown after a reload.

Clicking an overview header to hide a column, and clicking `Name` to show all, are removed - the dropdown is the only way now (`Show all` is in the dropdown).

**Verified:** `node --check` on `app.js`. Not tested in the browser. The first field of each GPUs / CPUs line (name) is always shown, and some right-aligned column styles in those tabs are by position, so alignment can shift when columns before them are hidden.

## Efficiency column in the overview and the GPUs tab

**What:** a new `Efficiency` column before `Miner` in the overview, and a field before `Miner` on each GPU line of the GPUs tab. It shows hashrate per watt scaled to the unit, then the algo, e.g. `1.25 GH/s/W pearlhash`. It is only filled when one GPU algo is being mined, otherwise `--`. Overview uses the rig's GPU hashrate and total GPU power, the GPUs tab uses each GPU's own hashrate and power draw.

**Why:** pearl is read in GH/s per W, and the raw `hashrate_hs` and watts are already in the data. Multi algo rigs need a per GPU, per algo split, which is not done yet.

**Verified:** `node --check` on `app.js`, the helper functions run in node (single algo, two algos, cpu only, small values). Not tested in the browser. The overview column index shifted: Miner is now column 18, the Efficiency column 17 can be hidden by clicking its header.

## keryx files in Miner-scripts/keryx/

**What:** the keryx scripts and files moved from `Miner-scripts/` into `Miner-scripts/keryx/`: `keryx.md`, `keryx-miner.service.sh`, `keryx-miner-update.sh`, `keryx-miner-update.txt`, `keryx-miner --help.txt`, `keryx-node-update.sh`, `keryxd.service.txt` and `keryxd.service-log-output.txt`. Links in the main, agent, Miner-scripts and Docker-Events READMEs and inside `keryx.md` are updated. The keryx flightsheets in `rig-confs/` stay there.

**Verified:** every relative link in the changed READMEs resolves.

## More keryx notes moved into keryx.md

**What:** the keryxd node and keryx miner api settings (`rigcontrol-agent-local.sh`) from the agent README `Custom api / logs` section, and the `cp -a` keryx-miner to `/opt/miners/custom` note from the main README, are now in `Miner-scripts/keryx.md`, with a link left in their place. `keryx.md` also lists the keryx files in `Miner-scripts/`. The Docker-Events README no longer calls the monitor script `best for keryx-miner`.

**Verified:** read through the changed files. Links not clicked.

## keryx-miner.service.txt renamed to .sh

**What:** `Miner-scripts/keryx-miner.service.txt` is now `keryx-miner.service.sh`. It holds the install and service file commands (`sudo tee`, `systemctl`), so it is a script. The link in `Docker-Events/README.md` already pointed to the `.sh` name.

**Verified:** `bash -n`.

## keryx.md

**What:** new `Miner-scripts/keryx.md` holds the keryx notes: the keryx-miner update / escrow file notes, the escrow `--escrow-key-file` arg note from `rig-confs/README.md`, the keryxd log commands, and the `with screen session and logs` launcher list. Those notes are removed from `Miner-scripts/README.md`, `Docker-Events/README.md` and `rig-confs/README.md` and replaced with a link. The screen session list stays in `Miner-scripts/README.md` under the title `with screen session:`.

**Verified:** read through the changed files. Links not clicked.

## Docker Events service files as separate scripts

**What:** `Miner-scripts/Docker-Events/service-files/` has `docker_events_gpu-service.sh`, `docker_events_cpu-service.sh` and `docker_events_aux-service.sh`. Each writes its systemd unit with `sudo tee` and runs `daemon-reload` only, enable and restart are left to you. The three unit blocks (and the enable / restart / journalctl lines after them) are removed from all 10 monitor scripts in `Docker-Events/` and `platform-specific/`, which now end after writing `docker_events_universal.sh` and the `chmod`.

**Why:** the same three unit blocks were at the end of every monitor script (cpu and aux identical in all 10, gpu in two variants). The leftover `150` argument on `ExecStopPost=gpu_reset_poststop.sh` in the idle-image and vast scripts is dropped, so there is one gpu block, in `docker_events_gpu-service.sh`.

**Verified:** `bash -n` on every changed script, and each service script run with a stub sudo (unit written, daemon-reload). Not run with systemd.

## Miner list always shows every miner

**What:** the MINER suggestion list no longer filters by what is typed in the box.

**Why:** with a miner already filled in, the list showed only that match, so picking a different miner meant clearing the box first.

**Verified:** `node --check` on `app.js`. Not tested in the browser.

## Miner template info button

**What:** an `i` in a circle after the MINER box in the flightsheet editor. Hovering shows the template of the miner currently typed (algo flag, pool template, how pools are joined), updated as the miner changes. Clicking shows the same text in a small popup, click again or elsewhere to close it. The srbminer miners add a line that multiple algos are separated with `;`.

**Verified:** `node --check` on `app.js`, the template text function run in node for known, custom, empty and unknown miners. Not tested in the browser.

## srbminer, srbminer-gpu, srbminer-cpu flightsheet miners

**What:** the flightsheet miner suggestions list `srbminer`, `srbminer-gpu` and `srbminer-cpu` (replacing `SRBMiner-MULTI` / `SRBMiner-MULTI-cpu`). The command uses the matching algo flag: `--algorithm`, `--algorithm-gpu`, `--algorithm-cpu`. Importing a flightsheet that names `srbminer-gpu` is recognised. The worker scripts already handle these three names.

**Verified:** `node --check` on `app.js`, `templates.json` parses. Not tested in the browser.

## use args only checkbox, Pi agent server/user/pass options

**What:** the miner configuration has a `use args only, ignore other fields` checkbox under ARGS (saved as `miner_config.args_only`). For known miners the `miner_command` is then just the ARGS text, and the worker still substitutes `%URL%`, `%URL%[n]`, `%WAL%` etc. PASS now defaults to empty. `rasp-rigcontrol-agent-local.sh` takes `--server`, `--user` and `--pass` (defaults 127.0.0.1 / admin / CHANGE_ME), and the Pi server README has the Pi agent curl block, ending with `rigcontrol_agent-service.sh` (the same one the Ubuntu agent uses: venv, service file, enable and restart).

**Why:** the built in formatting can get a known miner's command wrong, and the Pi agent had no way to set the broker details without editing the config by hand.

**Verified:** `node --check` on `app.js`, the rasp script run with a stub sudo (with and without options, special characters in the password). Not tested in the browser or on a Pi.

## Click-to-insert %WORKER_NAME% on the WALLET field

**What:** a blue `%WORKER_NAME%` chip (the same `worker-name-token` style as the miner configuration chips) sits after the WALLET label in the flightsheet editor. Clicking it inserts `%WORKER_NAME%` at the cursor of the WALLET field (`wireUpFsFieldToken()` in `static/js/app.js`) and refreshes the raw content. Like the other chips it only works while the cursor is in that field, it does not focus the field. The chip has a fixed 11px font in `static/css/app.css` (`#wallet-field-worker-name-token`): the shared 70% of the label's 10px was about 7px, much smaller than the 70% of 16px the miner configuration chips get.

**Why:** the multi algo `wallet_address` needs `%WORKER_NAME%` typed after each wallet, and a chip next to the label saves typing it.

**Verified:** `node --check` on `app.js`. Not tested in the browser.

## New quick action defaults

**What:** quick action A is now the miner versions updater (the `update_miner_versions.sh` writer, ending with `--output` so it only prints the latest `miner.conf` command), B ("# update server from github") is the Pi server web page and server program update (finds the rigcontrol-server folder under /home or /root because send cmd runs as root, stops on the first error, then curl the `static` files and `rigcontrol_dashboard_server.py`, rebuild `rigcontrol-ws`, show the last 30 log lines) and C is empty. Changed in `DEFAULT_QUICK_ACTION_A` / new `DEFAULT_QUICK_ACTION_B` in both `rigcontrol_dashboard_server.py` files (Pi and Windows) and `static/js/app.js`, and in the `quick_actions` of both `rigcontrol_config.json` files.

**Why:** the old defaults wrote a fixed `miner.conf` with old versions, and the shipped config held personal copy commands for B and C.

**Verified:** `python3 -m py_compile` and `node --check`; the defaults in both servers, `app.js` and both config files compared equal to the supplied JSON. B is written for the Pi server paths (`~/rigcontrol-server`). Existing installs keep their saved quick actions until reset.

## ARGS is a multi-line stretchable text area

**What:** the ARGS field in the miner configuration (`#fs-field-args`) is now a `<textarea>` (resizable vertically, monospace) instead of a single-line input, so long args can be written one option group per line. `joinArgLines()` in `static/js/app.js` turns the lines (and any run of spaces) into single spaces for custom miners when `user_config` is saved. For known miners the command builder (`resolveKnownMinerArgs()`) already collapsed line breaks into single spaces, so `miner_command` is one long command line.

**Why:** long args such as multi-GPU overclock options were hard to read and edit on one line, and a line break reaching the worker would break the command.

**Verified:** `node --check`, and `joinArgLines()` / `buildKnownMinerCommand()` run on a multi-line args sample (CRLF, indentation, blank line): one single-spaced line out for custom and known miners. The click-to-insert tokens work on a textarea (they use `selectionStart` on any `.fs-field-input`). Not tested in the browser.

## Placeholders in ARGS / MINER_COMMAND resolved in a loop

**What:** `resolve_tokens()` (new, in `Miner-scripts/lib/00-get_rig_conf.sh` and the mirrored copy in `write-script-files-LATEST.sh`) replaces the fixed list of seven `resolve_*` lines for `ARGS` and `MINER_COMMAND` in `02-load_configs.sh`. For each placeholder (`%WORKER_NAME%`, `%WALLET%`, `%WAL%`, `%PASS%`, `%URL%[n]`, `%URL%`, `%ALGO%`) it checks if the value contains it and only then substitutes, then repeats (at most 5 passes) until a pass changes nothing.

**Why:** the single pass ran `%WORKER_NAME%` first and `%WALLET%` / `%WAL%` after it, so a `%WORKER_NAME%` inside the inserted wallet text (for example a `wallet_address` holding two wallets, each followed by `.%WORKER_NAME%`, for multi algo) was never replaced and reached the miner literally.

**Verified:** `bash -n` on the three files, and a test with a two-wallet `wallet_address`: the old order left `neb1q.%WORKER_NAME% --wallet prl1p.%WORKER_NAME%` in the command, `resolve_tokens` gives `neb1q.5950X-1 --wallet prl1p.5950X-1`. The first pass runs the same order as before, so commands without nested placeholders come out the same. Not run on a worker.

## No password flag when the pass is empty

**What:** `buildKnownMinerCommand()` in `static/js/app.js` takes the pass and, when it is empty, drops the password flag and its `%PASS%` from the known-miner command (`--password` for srbminer, `-p` for xmrig, rigel, t-rex and teamredminer, `--pass` for gminer, lolminer and onezerominer, `--pool_password` for bzminer). A new `stripKnownMinerPassFlag()` removes the `<flag> %PASS%` pair from the pool template and the suffix template; both call sites pass `values.PASS` / `mc.pass`.

**Why:** an empty pass left a bare `--password ` in the command, so the miner read the next flag as the value or rejected the command.

**Verified:** `node --check`, and `buildKnownMinerCommand()` run on the real templates for eight known miners with an empty pass (no flag), `x` (flag kept) and no pass argument (unchanged). Custom miner args are not touched. Not tested in the browser.

## No TLS / SSL command modifiers

**What:** the dashboard no longer changes pool URLs or adds TLS/SSL flags for any known miner. In `static/config/templates.json` and the default copy in `static/js/app.js` every known miner now uses `url_mode: "full"` and no `conditional_flag` (this removes `--tls` for xmrig and srbminer, `--tls true/false` for the srbminer family and `--ssl 1/0` for gminer). Also removed from `app.js`: the conditional-flag prefix in `buildKnownMinerPoolArgs()`, `injectMinerTlsFlag()` and its call when a flightsheet loads, the `--tls` appended from `miner_config.tls` when the args are rebuilt, writing `miner_config.tls` on save, and adding `stratum+ssl://` to a pool without a scheme when `pool_ssl` is true on import.

**Why:** the builder stripped `stratum+ssl://` / `stratum+tcp://` from the pools of xmrig, wildrig and gminer and the srbminer family and put a flag in its place. Pools now stay exactly as typed and any flag is only what you put in the args.

**Kept:** `pool_ssl` is still saved as information (set from the URL scheme), the pool SSL / TLS checkboxes still exist, and a `"tls"` key you write yourself in an xmrig user config is still turned into `--tls`, because that is what you typed.

**Verified:** `node --check` on `app.js`, and `buildKnownMinerCommand()` run on the real templates for xmrig, wildrig-multi, gminer, srbminer, t-rex, rigel, lolminer and bzminer: `stratum+ssl://` and `stratum+tcp://` pools come out as typed with no TLS/SSL flag. Flightsheets already saved with `--tls` or `--ssl` in their args keep it until you edit them. Not tested in the browser.

## Agent reads miner API host/port from api.conf

**What:** `rigcontrol_telemetry.sh`, `rigcontrol_telemetry-exclude.sh` and the embedded copy in `copy-paste-update.sh` now look up every miner `<MINER>_API_HOST` / `<MINER>_API_PORT` through `_api_setting()`: `rigcontrol-agent.conf` (always overrides), then `/etc/rigcontrol/api.conf` (the defaults file), then the built-in default. Environment variables are no longer used for API settings, so those two files are the only source and there is nothing else to conflict with them.

**Why:** the launchers (`add_api_flags`) took the port from `api.conf` and only used `rigcontrol-agent.conf` as a fallback, but the agent's known-miner collectors only read environment variables, so changing a port in `api.conf` started the miner on the new port while the agent kept polling the default and showed no stats. Only custom/unknown miners read `rigcontrol-agent.conf`.

**Verified:** py_compile on the extracted telemetry script; helper and the launchers' override block tested for precedence (agent conf > api.conf > default, environment ignored). Not tested on a live rig.

**Launchers:** the 14 launcher scripts under `Miner-scripts` now apply the `rigcontrol-agent.conf` value over whatever `api.conf` set, before the existing lookup runs, so the launcher and the agent resolve the same port.

**No built-in API values:** the hardcoded fallback hosts/ports are gone from the agent collectors, `resolve_active_miner_api()` (now a single `_ep()` helper, teamredminer included) and the 14 launchers (no `127.0.0.1` host fallback; a port without a host disables the API). `_api_setting()` / `_api_port()` only read `rigcontrol-agent.conf` then `api.conf`, and a collector with no value returns an `offline` result saying which key is missing. `api.conf` is written by `write-api.conf`, a separate step in the agent readme (step 6); a worker without it needs that step or the `<MINER>_API_*` keys in `rigcontrol-agent.conf`. `write-api.conf` gained PeakMiner (4068). Windows agent unchanged. Not tested on a live rig.

**Log source:** the `[api] Found specific API_PORT/API_HOST` lines now name the file the value came from (`api.conf` or `rigcontrol-agent.conf`) instead of listing both.

**Name mismatch fix:** a flightsheet miner `t-rex` was looked up as `T_REX_API_PORT` (hyphen becomes `_`) while `api.conf` and the agent use `TREX_*`, and `srbminer-gpu` / `srbminer-multi` had no `api.conf` entries, so the launcher found no port and added no API flags for them. The launchers now map `T_REX` to `TREX`, and `api.conf` (and the installer copy) gained `SRBMINER_GPU_*` / `SRBMINER_MULTI_*` (21550). Existing workers keep their current `api.conf`, so add those lines there by hand or rerun `write-api.conf`.

## Miner scripts writer renamed

**What:** `Miner-scripts/write - script files-LATEST.sh` is now `Miner-scripts/write-script-files-LATEST.sh` (no spaces) so it can be run with a plain `curl ... | bash` from the agent README. Older entries below still use the old name. `write - api.conf` and `write - miner_conf.sh` are now `write-api.conf` and `write-miner_conf.sh`.

## Miner install: overwrite in place, never delete

**What:** `install_miner()` / `install_custom_miner()` in `Miner-scripts/Docker-Events/lib/01-miner_install.sh` (and the embedded copy in `write - script files-LATEST.sh`, which is what actually deploys it to `/usr/local/bin/lib/01-miner_install.sh` - see the deploy note below).

**Why:** previously `current` was a symlink (`ln -sfn`) pointing at a version-numbered directory, and old version directories got `rm -rf`'d by `cleanup_old_versions()` after a successful install. Requested change, in the user's own words: "current be kept as a constant, new versions just copy over top" - i.e. never delete anything, ever.

**How it works now:**
- `current` is a permanent real directory (`$BASE_DIR/<name>/current`), not a symlink to a version-numbered directory.
- A plain-text marker file `.installed_version` inside `current` tracks what's actually installed there.
- On install: if the binary is missing or `.installed_version` doesn't match the requested version, `mkdir -p` the (already-existing) `current` dir and extract the new archive directly on top of it - no `rm -rf` first. Anything already sitting in `current` that isn't overwritten by the new archive (e.g. `escrow.cert` for keryx-miner) survives untouched.
- `cleanup_old_versions()` and both its call sites were removed entirely - there are no more version-numbered directories to clean up.
- Same treatment for `install_custom_miner()`.

**First-run behavior:** on a brand new rig with no `current` dir yet, this still works the same way - `mkdir -p` creates it, the archive extracts into it, and `.installed_version` gets written for the first time. No special-casing needed.

**Verified:** confirmed live via `journalctl` on rig `5950x-4-4070tis` - a `keryx-miner` version bump overwrote in place successfully with `escrow.cert` surviving the update.

## Workers tab: Logs module

**What:** A "Logs" button next to the worker-search box on the Workers tab. Requires exactly one selected worker. Opens a floating, corner-resizable panel (position/size saved to `localStorage`) with a dropdown, a Lines field, Refresh, and an Auto-refresh checkbox + interval spinner (default 10s).

**Dropdown options and how each one is fetched:**

| Option | Command sent | Notes |
|---|---|---|
| CPU / GPU / AUX log | `tail -n <lines> /run/rigcontrol/{cpu,gpu,aux}_miner.log` | Raw shell, sent through the existing Send-Cmd raw-exec path. |
| CPU / GPU / AUX service log | `journalctl -u "$CPU_SERVICE_NAME" -n <lines> --no-pager` (and GPU/AUX) | Same raw-exec path. Uses the service-name env vars the agent already exports (respects per-rig custom service names, not hardcoded `docker_events_*.service`). |
| CPU / GPU / AUX screen snapshot | `screen -S cpu -X hardcopy /tmp/... && cat /tmp/...` | Dumps the current visible terminal buffer of the `cpu`/`gpu`/`aux` screen session - catches in-place progress-bar redraws that a scrollback log won't show cleanly. Lines field doesn't apply here (disabled in the UI). |
| CPU / GPU / AUX API call | Structured command `cpu.api` / `gpu.api` / `aux.api` | See below - this one needed real backend work, not just a shell one-liner. |

All of the above ride on the **existing** `/command` → MQTT → `rigcontrol_cmd.sh` pipeline (same one the Send Cmd box uses). The log/service-log/snapshot options needed **zero backend changes** - they're just shell text built client-side in `app.js` (`LOGS_COMMAND_BUILDERS`).

**Why the API call option is different:** a miner's local stats API (port, path, JSON shape) is different per miner (xmrig, lolMiner, teamredminer, srbminer, keryx-miner/custom, etc.) and depends on which miner is actually configured for that specific CPU/GPU/AUX slot on that specific rig. That can't be a fixed one-line shell command the way `tail` or `journalctl` can.

**How it works:**
1. `resolve_active_miner_api(slot)` in `rigcontrol_telemetry.sh` finds the real miner process for that slot by walking the process tree under the `screen -S <slot>` session (not a system-wide `ps` grep - a system-wide grep can't tell which of several simultaneously-running miners belongs to which slot). It then maps the matched binary to a URL using the *same* default-port env-var conventions the existing `collect_xmrig_stats()`-style functions already use, so there's one source of truth for "what port does miner X's API live on." Unrecognized/custom binaries fall back to the `<NAME>_API_HOST`/`<NAME>_API_PORT` convention already used by `collect_named_custom_miner_stats()`. TeamRedMiner is flagged as raw-TCP (cgminer text protocol on :4028) instead of HTTP, since it doesn't speak JSON.
2. `rigcontrol_agent.sh`'s `handle_command()` intercepts the `cpu.api`/`gpu.api`/`aux.api` command, calls the resolver, and passes the result to `rigcontrol_cmd.sh` via `<SLOT>_API_*` env vars (`_METHOD`, `_URL`, `_URL_FALLBACK`, `_TCP_HOST`, `_TCP_PORT`, `_TCP_PAYLOAD`, `_MINER`, `_REASON`).
3. `rigcontrol_cmd.sh`'s `rc_miner_api_fetch()` just fetches whatever it was handed and pretty-prints it: `jq` first, falling back to `python3 -m json.tool`, falling back to raw text (covers both "neither is installed" and "the response isn't JSON," e.g. TeamRedMiner).

This keeps miner-port knowledge in exactly one place (Python, next to the existing collectors) instead of duplicating a second copy of the same port table in bash.

**Files touched:** `static/index.html`, `static/js/app.js`, `static/css/app.css`, `rigcontrol_agent/rigcontrol_cmd.sh`, `rigcontrol_agent/rigcontrol_agent.sh`, `rigcontrol_agent/rigcontrol_telemetry.sh`, `rigcontrol_agent/copy-paste-update.sh` (kept byte-identical to the three standalone files above, verified by diff after every change).

**Deploying this:** the log/service-log/snapshot options need nothing extra - they land the moment `static/` is updated. The API-call option needs an actual agent redeploy + restart, since `rigcontrol_cmd.sh`/`rigcontrol_agent.py`/`rigcontrol_telemetry.py` changed:
```
sudo bash copy-paste-update.sh
sudo systemctl restart rigcontrol-agent.service
```
Overwriting the files alone does nothing - the running Python process doesn't hot-reload. Confirm a real restart happened by checking the PID changes in `sudo journalctl -u rigcontrol-agent.service -f` (this bit anyone tonight more than once - a "redeploy" that only touches the launcher script and never re-runs the agent's own deploy script leaves the old code running).

## Miner-scripts: no-docker_launcher parity fixes + non-docker scripts moved out of Docker-Events

**What:** Audited `no-docker_launcher.sh` and `no-docker_launcher--no-screen-aux-FIXED.sh` against their docker-events-monitor counterparts (`no-container-docker_events_monitor--LATEST-log.sh` and `no-container-docker_events_monitor--no-screen-log-aux-FIXED.sh`) to confirm they're the same launch logic minus the Docker event-watch loop. Found and fixed 3 real drifts, then moved every script/folder in `Miner-scripts/Docker-Events/` that has no actual Docker/Podman/container involvement up to `Miner-scripts/` directly, leaving `Docker-Events/` containing only the genuine container-event-watching scripts.

**Drifts found and fixed:**
- `no-docker_launcher.sh`: the AUX systemd unit's `Description=` said "CPU Miner Launcher" (copy-paste leftover from the CPU unit above it) instead of "AUX Miner Launcher". The no-screen sibling already had this right - only the base file was wrong.
- `no-docker_launcher--no-screen-aux-FIXED.sh`: `start_miner()` unconditionally wrote a log file and piped through `tee`, even for miners with a working stats API. Its monitor sibling had already been refined to skip the log file entirely when `API_PORT>0` (nothing reads it) and only write+rotate the log for API-less miners. Brought the launcher in line - spliced in the monitor's exact log-writing block rather than hand-editing, then verified both the outer wrapper and the embedded `docker_events_universal.sh` payload with `bash -n`.
- `no-docker_launcher--no-screen-aux-FIXED.sh`: `handle_signal()` called `stop_miner` bare; the monitor sibling uses `stop_miner || true` so a non-zero return from a stuck cleanup doesn't trip `set -e` and skip the final `exit 0`. Matched it. Also bumped `TimeoutStopSec` from 30 to 60 in its three systemd units to match the monitor sibling - `stop_miner`'s worst case (10s SIGINT wait + 5s retry wait + another 10s wait) can get close to 30s on its own.

**Files moved out of `Docker-Events/` to `Miner-scripts/` root** (classified by grepping every file for real `docker`/`podman`/`container` usage - hits that were just the `docker_events_*.service`/`docker_events_universal.sh` naming convention, kept identical on purpose so rig-conf scripts don't need to know which launcher mode is deployed, didn't count):
`no-docker_launcher.sh`, `no-docker_launcher--no-screen-aux-FIXED.sh`, `manual_start_gpu.sh`, `manual_start_gpu--no-screen.sh`, `manual_stop_gpu.sh`, `manual_stop_gpu--no-screen.sh`, `keryx-miner.service.sh`, `keryx-miner-update.txt`, `amd driver install.txt`, `convert-conf-to-rig-gpu-json.sh`, `strip_flightsheet_zero.bat`/`.py`, `update_miner_versions.sh`, `write-api.conf`, `write - miner_conf.sh`, `write - script files-LATEST.sh`, `srbminer 2nd instance example.conf`, and the whole `lib/` and `rig-confs/` folders (shared by every launcher variant, docker and no-docker alike - not docker-specific).

**Stayed in `Docker-Events/`:** `README.md`, `idle-image-docker_events_monitor.sh` (+ no-screen), `no-container-docker_events_monitor--LATEST-log.sh`, `no-container-docker_events_monitor--no-screen-log-aux-FIXED.sh`, `manual install/` (4 files), `platform-specific/` (6 scripts + README) - all of these call `docker`/`podman` directly or exist specifically to install something that does.

**Note:** the reorg used the `Miner-scripts-08-19.zip` the user uploaded, which had already picked up unrelated in-progress edits to several `Docker-Events/` monitor scripts (`idle-image-*`, `no-container-docker_events_monitor-*`, `platform-specific/*`) - those came along as part of the copy since they weren't in scope for this specific review.

## Docker-Events: brought all remaining monitor scripts up to date

**What:** Followed up on the note above - did the same scrutiny pass (diff each script against its screen/no-screen sibling and the most up-to-date reference) across the other 10 `docker_events_universal.sh`-based scripts (`idle-image-docker_events_monitor.sh` + no-screen, `no-container-docker_events_monitor--LATEST-log.sh`, and the 3 `platform-specific/` pairs - clore, vast, podman) plus the 4 standalone `manual install/` scripts. Everything was already consistent on the earlier `RIG_GPU_JSON`/`OC_FILE .json`/`SCREEN_NAME` simplification/`/run/rigcontrol` PID dir/AUX-unit fixes documented above - those had already propagated to all 10. Three more drifts hadn't:

- **`ALWAYS_LOGS=true` dead code, screen-based scripts only** (`idle-image-docker_events_monitor.sh`, `no-container-docker_events_monitor--LATEST-log.sh`, and all 3 `platform-specific/no-container-docker_events_monitor-{clore,vast}.sh` + `podman_events_monitor.sh`): same bug as the `no-docker_launcher--no-screen-aux-FIXED.sh` fix from the entry above - `ALWAYS_LOGS=true` was hardcoded, so the `if [[ "$API_PORT" -gt 0 && "${ALWAYS_LOGS,,}" != "true" ]]` branch that skips the log file for API-having miners could never run. All 5 no-screen counterparts had already dropped `ALWAYS_LOGS` and restored the real `API_PORT`-only condition; the 5 screen-based ones hadn't. Removed the dead variable and condition in all 5, collapsing the now-pointless "ALWAYS_LOGS enabled..." vs "No API for this miner..." message branch into a single accurate message.
- **Bare `stop_miner`/`start_miner` calls under `set -e`:** the no-screen "FIXED" reference file guards every call site with `|| true` (so a non-zero return - e.g. "miner still exists after retry" - doesn't trip `errexit` and abort the script before it reaches its own error handling/exit). None of the 5 screen-based scripts had this, and 2 of the no-screen scripts (`idle-image-docker_events_monitor--no-screen.sh`, `platform-specific/podman_events_monitor--no-screen.sh`) only had it on some call sites, not all. Added `|| true` to every remaining bare call across all 7 affected files.
- **`TimeoutStopSec=30` too short for the real worst case:** `stop_miner()`'s retry path (`kill_by_pid` ~11s + 5s retry wait + `kill_by_pid` again ~11s + 2s final sleep) adds up to ~29s, right at the edge of a 30s timeout - if systemd's stop timeout fires first, it SIGKILLs the script mid-cleanup, skipping the GPU-reset step. Bumped `TimeoutStopSec` from 30 to 60 in the same 7 files as above, plus all 4 `manual install/` scripts (which have the identical `stop_miner()` retry structure).

**Bonus find in the 4 `manual install/` scripts:** each systemd unit had `TimeoutStopSec` set **twice** - once near the top of `[Service]` (the one the 30→60 fix above targets) and a second, later `# Allow up to 5 seconds for graceful shutdown` / `TimeoutStopSec=5` pair that silently overrode it, since systemd uses the last occurrence of a repeated directive. The *effective* timeout in all 4 was actually 5 seconds - nowhere near enough for the ~29s worst-case cleanup path. Removed the stale duplicate line + comment from all 4 files; the real timeout is now the intended 60s.

**Verified:** every script's outer wrapper *and* its embedded `docker_events_universal.sh` payload (extracted from between the `<<'EOF'`/`EOF` markers) checked with `bash -n` - all pass. Re-ran the audit grep table (RIG_GPU_JSON json-detection, `.conf`→`.json`, `SCREEN_NAME` lookup, PID dir, AUX unit, `TimeoutStopSec=30`, `ALWAYS_LOGS`, bare calls) across all 14 files afterward - fully consistent, zero stragglers.

## Correction: ALWAYS_LOGS was not dead code - it's needed for screen, not for no-screen

**What happened:** the entry above called `ALWAYS_LOGS=true` "dead code" and stripped it from the 5 screen-based scripts, reasoning that it made the "skip the log file for API-having miners" branch unreachable. That reasoning was backwards. `ALWAYS_LOGS=true` is a deliberate flag - it forces a log file to be written even when a miner has a working stats API, and it exists because **a `screen` session's output isn't followable through the service's journal.** `screen -fn -dmS "$SCREEN_NAME" ...` gives the miner its own detached pseudo-terminal; that output lives in the screen session's pty buffer, not in any file descriptor the systemd unit (`StandardOutput=journal`) is watching. `journalctl -u docker_events_gpu.service -f` shows nothing for what's happening inside `screen -r gpu` - the only way to see it is to attach directly, which doesn't work for remote/dashboard-driven monitoring. So for the 5 screen-based scripts, `ALWAYS_LOGS=true` is correct and necessary. Reverted the removal in all 5 (`idle-image-docker_events_monitor.sh`, `no-container-docker_events_monitor--LATEST-log.sh`, `platform-specific/no-container-docker_events_monitor-{clore,vast}.sh`, `platform-specific/podman_events_monitor.sh`).

**First overcorrection, then the real distinction:** initially added `ALWAYS_LOGS=true` to the 5 no-screen scripts too, on the assumption it should be forced everywhere for consistency. That was wrong in the other direction - the no-screen scripts launch the miner via `setsid bash -c '...' < /dev/null &` with no output redirection, so the miner's stdout/stderr inherit the parent script's file descriptors, which the systemd unit already routes to the journal (`StandardOutput=journal`). `journalctl -u <service> -f` already shows everything for these, log file or not. Forcing a redundant log file there would just double-write the same output for API-having miners with no benefit. Undid that addition - the no-screen scripts (`idle-image-docker_events_monitor--no-screen.sh`, `no-container-docker_events_monitor--no-screen-log-aux-FIXED.sh`, `platform-specific/no-container-docker_events_monitor--no-screen-{clore,vast}.sh`, `platform-specific/podman_events_monitor--no-screen.sh`, and `Miner-scripts/no-docker_launcher--no-screen-aux-FIXED.sh`) are back to skipping the log file when `API_PORT>0`, matching their original (correct) behavior.

**Final shape - `ALWAYS_LOGS` everywhere, but as an overridable default:** rather than leaving it present-only-on-screen (hardcoded `true`) and absent-on-no-screen, changed all 12 files to `: "${ALWAYS_LOGS:=true}"` - the same "default unless the environment already set it" idiom the scripts already use for `IDLE_CONFIRM_LOOPS`, `MAX_LOG_BYTES`, `POWER_LIMIT`, etc. (the earlier hardcoded `ALWAYS_LOGS=true` in the screen scripts was itself inconsistent with that convention). Every launcher - screen and no-screen alike - now defaults to always writing a log file, but an operator can opt a specific service out via `Environment="ALWAYS_LOGS=false"` in its systemd unit (most useful on the no-screen/`setsid` variants, where the log file duplicates what's already in the journal). Re-verified every outer wrapper and embedded payload with `bash -n` after this pass too.

## Docker-Events + manual_stop_gpu*: POWER_LIMIT support everywhere gpu_reset_poststop.sh is called

**What:** a broader audit of every place `gpu_reset_poststop.sh` gets called (the RESET_OC-gated GPU-clocks-and-power-limit reset that runs when a miner stops) turned up 4 scripts that called it bare, with no `POWER_LIMIT` argument, while every other script in the family declares `: "${POWER_LIMIT:=}"` and calls `gpu_reset_poststop.sh "$POWER_LIMIT"`. Currently harmless everywhere it was missing (each of those 4 has `RESET_OC` hardcoded/defaulted to `false`, so the call never actually runs today) but a real gap if that ever changes.

**Fixed:**
- `Docker-Events/manual install/docker_events_cpu-manual-install.sh` and `docker_events_gpu-manual-install.sh` - added `: "${POWER_LIMIT:=}"` (matching their podman siblings, which already had it) and now pass `"$POWER_LIMIT"` to the reset call. The GPU variant's systemd unit also gained `Environment="POWER_LIMIT="`, matching `docker_events_gpu-podman-manual-install.sh`.
- `Miner-scripts/manual_stop_gpu.sh` and `manual_stop_gpu--no-screen.sh` - added `: "${POWER_LIMIT:=}"` right after their existing `RESET_OC` default line, and pass it to the reset call. These aren't systemd services (plain `/usr/local/bin/manual_stop_gpu.sh` scripts a user runs by hand), so no `Environment=` line applies.

**Verified:** grepped every `gpu_reset_poststop.sh` call site across the whole `Miner-scripts/` tree afterward - all 18 files that call it now declare `POWER_LIMIT` and pass it as an argument, zero stragglers. `bash -n` clean on outer wrappers and embedded payloads for all 4 changed files.

**Also confirmed while auditing this:** the 4 `manual install/` scripts' internal script/service names, `SCREEN_NAME`, and `ExecStart=` all correctly match their slot (cpu-manual/cpu-podman → `docker_events_cpu.*`/`SCREEN_NAME="cpu"`; gpu-manual/gpu-podman → the gpu equivalents) - no mismatches. Each script's top-of-file `stop`/`disable` of both the CPU and GPU services before installing is intentional cleanup for a from-scratch manual install, not a slot bug - consistent across all 4.

## SCREEN_NAME renamed to SERVICE_TYPE everywhere

**What:** `SCREEN_NAME` was a misnomer for what the variable actually represents - which slot (`cpu`/`gpu`/`aux`) a given service instance is running, not literally a GNU `screen` session name (it only doubles as one in the screen-based launchers; the no-screen/`setsid` variants never touch `screen` at all and were using the name purely for PID/log file naming). This matches the same rename already done on the dashboard frontend side (`app.js`'s `fsDualModeSlots`/`priorValues.SCREEN_NAME` → `SERVICE_TYPE`) earlier in this project.

**Fixed:** renamed every occurrence of `SCREEN_NAME` → `SERVICE_TYPE` (and `MINER_SCREEN_NAME` → `MINER_SERVICE_TYPE`) across all 20 files that used it - the 12-file universal launcher family, the 4 `manual install/` scripts, and `manual_start_gpu.sh`/`manual_start_gpu--no-screen.sh`/`manual_stop_gpu.sh`/`manual_stop_gpu--no-screen.sh`. Pure rename - `screen -S "$SERVICE_TYPE"` / `screen -list | grep -q "$SERVICE_TYPE"` calls in the screen-based scripts still work identically, since the value itself (`"cpu"`/`"gpu"`/`"aux"`) is unchanged and still happens to double as the screen session name there.

**Also added:** a comment documenting the 3 valid values wherever `SERVICE_TYPE` gets set. The 12 universal-launcher files derive it from `OC_FILE` via a `case` statement - added `# SERVICE_TYPE: one of "cpu" / "gpu" / "aux" - fixed by which service instance this is, not user-configurable` right above it. The 8 single-slot scripts (manual-install and manual start/stop, each hardcoded to one slot) got `# SERVICE_TYPE is one of "cpu" / "gpu" / "aux" system-wide - this script is hardcoded to <slot>` next to their hardcoded assignment.

**Verified:** `grep -rln SCREEN_NAME` across the whole `Miner-scripts/` tree returns nothing - zero stragglers. `bash -n` clean on every outer wrapper and embedded payload afterward.

## Rig-conf examples converted from .conf to .json layout

**What:** the config format shipped by these scripts moved from `KEY GPU_ID "value"` flat `.conf` files to a structured `{"items":[...]}` JSON file (`rig-cpu.json`/`rig-gpu.json`/`rig-aux.json`), per `Miner-scripts/lib/00-get_rig_conf.sh`'s `RIG_GPU_JQ_FILTER`. Two example/reference files were still written in the old `.conf` format and needed converting to match.

**Field mapping used:** `TARGET_IMAGE`/`TARGET_NAME`/`RESET_OC`/`APPLY_OC` -> same-named top-level keys (only included when the original had a non-empty value, matching what `generate_rig_gpu_json_from_conf()` would produce); `SCREEN_NAME` -> dropped entirely, the slot is now implied by which file it's written to; `MINER` -> top-level `miner`; `ALGO`/`PASS`/`ARGS` -> `miner_config.algo`/`.pass`/`.user_config`; `WALLET` -> `miner_config.template`; `POOL` -> `miner_config.url` with the `stratum+ssl://`/`stratum+tcp://` prefix stripped, plus a top-level `pool_ssl` boolean.

**Multi-pool handling:** a few examples smashed 2 failover pool addresses into a single `POOL` value - comma-separated (srbminer examples) or, in the "rigel octa" example, a raw ` -o stratum+ssl://...` string hacked directly into the value to inject a second CLI flag. Converted all of these to the proper top-level `"pool_urls": [...]` array (bare `host:port` strings) instead, which `lib/02-load_configs.sh`'s `get_pool_url_list()` already prefers over a single `POOL` when present. `miner_config.url` is still populated with the first address as a fallback/primary-pool reference.

**Files:**
- `Miner-scripts/srbminer 2nd instance example.conf` -> replaced with `Miner-scripts/srbminer 2nd instance example.sh` (now writes `/etc/rigcontrol/rig-gpu.json` and `rig-cpu.json` directly - the old file already used the FHS `/etc/rigcontrol/` path, just in `.conf` format, so this was a pure format conversion).
- `Miner-scripts/rig-confs/rig conf examples.txt` - all 10 `rig-cpu.conf`/`rig-gpu.conf` examples converted to `.json` blocks (xmrig Nosana, xmrig octa, xmrig clore, trex clore, srbminer clore, rigel octa, bzminer clore, bzminer octa, teamredminer octa x2), plus the existing keryx-miner custom-download example carried over unchanged (it already matches `rig-confs/keryx-custom-rig-gpu.sh`). The `miner.conf` version-pins block at the top is a different, unrelated schema (miner binary version pins, not a rig-cpu/rig-gpu/rig-aux config) and was left in its original `KEY "value"` format. Header comments updated to describe the JSON fields (`pool_urls`, `miner_alt`/`install_url`, slot-by-filename) instead of the old `.conf` key names, and the `tee` target paths updated from the file's old `/home/user/rig-*.conf` to the current `/etc/rigcontrol/rig-*.json` convention, matching every other script in the tree.

**Verified:** `bash -n` clean on both outer wrappers; every embedded JSON body parsed with `json.loads`/`jq` (11 blocks across the two files, all valid).

## keryxd.service: log path moved from /tmp to /run/rigcontrol

**What:** the `keryxd.service` unit (Keryx node daemon, run as the AUX slot's custom miner via `CUSTOM_MINER_BIN_AUX`) wrote its own rotating log to `/tmp/keryxd.log`. Every other log/pid file in this codebase lives under `/run/rigcontrol/` - `/tmp` was never used anywhere else in the tree (confirmed by an earlier full-tree grep in this same audit pass). Also, `rigcontrol_agent.sh`'s custom-miner resolver reads the log location from `KERYXD_LOG_PATH` in `/etc/rigcontrol/rigcontrol-agent.conf` for the "Accepted N blocks" telemetry scraper (`KERYXD_LOG_STYLE=blocks`) - so the service's actual log path and that config value need to agree, and `/run/rigcontrol/keryxd.log` is the value already set there.

**Fixed:** all 3 `/tmp/keryxd.log` references (the `ExecStartPre` cleanup, the in-loop rotation check, and the final `tee -a` target) changed to `/run/rigcontrol/keryxd.log`. Also added `ExecStartPre=/bin/mkdir -p /run/rigcontrol` - `/run` is a tmpfs cleared on every boot, and unlike `/tmp` (which always exists), `/run/rigcontrol` is only created by the one-time `rigcontrol-agent-local-keryxd.sh` setup script; without a guaranteed create-on-start step here, a reboot before that setup script's directory got recreated would make the service fail to write its log. Saved as `Miner-scripts/keryxd.service.sh` (new file - this unit wasn't previously part of the repo, only referenced via `AUX_SERVICE_NAME=keryxd.service` in the agent config).

**Verified:** outer wrapper checked with `bash -n`; the embedded `ExecStart=/bin/bash -c '...'` payload extracted and checked with `bash -n` separately (systemd unit files aren't themselves valid shell, so the outer check alone doesn't validate the `ExecStart` script body).

## keryxd.service: switched to the shared aux_miner.log path

**What:** further follow-up to the entry above - moved from keryxd's own dedicated `/run/rigcontrol/keryxd.log` to the same `/run/rigcontrol/aux_miner.log` path every other AUX-slot miner uses via `${SERVICE_TYPE}_miner.log`. This makes the dashboard's "Logs / Config" -> AUX -> `aux.log` view (`tail -n N /run/rigcontrol/aux_miner.log` in `static/js/app.js`) work for keryxd directly, instead of only `aux.svclog` (journalctl) being useful.

**Fixed:** all 4 `keryxd.log` references (`ExecStartPre` cleanup, in-loop rotation check + its `.tmp` file, final `tee -a` target) changed to `aux_miner.log`. Also picked up the user's added `keryxd` flags (`--disable-upnp --ram-scale=10.0 --addpeer=141.95.35.181`) in the same pass.

**Follow-up needed on the config side (not part of this file):** `rigcontrol-agent.conf`'s `KERYXD_LOG_PATH=/run/rigcontrol/keryxd.log` now points at a file this service no longer writes - it should be updated to `/run/rigcontrol/aux_miner.log` to match, or removed entirely. `rigcontrol_agent.sh`'s custom-miner resolver already auto-derives `/run/rigcontrol/aux_miner.log` as the default for any custom AUX miner when `<NAME>_LOG_PATH` isn't explicitly set (see `resolve_custom_miner()`), so removing the line is the simpler option and lets the auto-default apply.

**Verified:** outer wrapper and the extracted `ExecStart` bash payload both checked with `bash -n`.

## rigcontrol-agent-local-keryxd.sh: KERYXD_LOG_PATH updated to match

**What:** closes the loop from the entry above - `KERYXD_LOG_PATH` in `rigcontrol_agent/rigcontrol-agent-local-keryxd.sh` still pointed at `/run/rigcontrol/keryxd.log`, the path `keryxd.service` no longer writes to now that it writes `aux_miner.log` directly.

**Fixed:** `KERYXD_LOG_PATH=/run/rigcontrol/keryxd.log` -> `KERYXD_LOG_PATH=/run/rigcontrol/aux_miner.log`, so `rigcontrol_telemetry.sh`'s blocks-counting scraper (`KERYXD_LOG_STYLE=blocks`) reads the file keryxd is actually writing.

**Verified:** `bash -n` clean; embedded conf block unchanged otherwise.

## Logs / Config: added Watchdog conf

**What:** the Workers tab's Logs/Config dropdown had `watchdog.svclog` (journalctl of the watchdog service) but no way to view the watchdog's actual config file, unlike cpu/gpu/aux which each have both a `.conf` (cat the config) and `.svclog`/`.log` pair. Added `watchdog.conf` -> `cat /etc/rigcontrol/rigcontrol-watchdog.conf` (the file `watchdog/rigcontrol_watchdog.sh`/`.py` reads via `--conf`, generated by the dashboard's own Watchdog Config module).

**Fixed:** added the option/label/command-builder/no-lines-input entry in the 4 places every other `.conf` type appears - `static/index.html`'s `<select id="logs-type-select">`, and `static/js/app.js`'s `LOGS_TYPE_LABELS`, `LOGS_TYPES_WITHOUT_LINES`, `LOGS_COMMAND_BUILDERS`. Placed next to `watchdog.svclog`, matching the pairing pattern used for the cpu/gpu/aux slots and `agent.conf`/`agent.svclog`.

**Verified:** `node --check` clean on `app.js`; diffed the dropdown's option values against `LOGS_TYPE_LABELS` and `LOGS_COMMAND_BUILDERS` keys - all 21 entries match exactly in both directions (no dropdown option without a label/builder, no label/builder without a dropdown option).

## Logs / Config: added Fan curve conf

**What:** matching the Watchdog conf addition above, `fancurve.svclog` (journalctl of `fan-curve.service`) had no config-viewing counterpart. Unlike the watchdog/cpu/gpu/aux slots, the fan curve has no separate `/etc/rigcontrol/*.conf` file - its curve points live directly in the `ExecStart=` line of `/etc/systemd/system/fan-curve.service` (`Fan-control/py-nvtool/fan-curve.service.sh` writes it there, edited per-rig by hand per that script's own comment).

**Fixed:** added `fancurve.conf` -> `cat /etc/systemd/system/fan-curve.service` in the same 4 places (`static/index.html`'s dropdown, `LOGS_TYPE_LABELS`, `LOGS_TYPES_WITHOUT_LINES`, `LOGS_COMMAND_BUILDERS`), placed next to `fancurve.svclog`. Used `cat` rather than `tail` - the unit file is ~44 lines and `tail`'s default 10-line window would risk cutting off the `ExecStart` curve line depending on exact length, while `cat` always shows the whole thing.

**Verified:** `node --check` clean; dropdown options vs `LOGS_TYPE_LABELS`/`LOGS_COMMAND_BUILDERS` keys diffed again - still an exact match in both directions (22 entries now).

## POOL display: stopped truncating to a bare middle-domain-label

**What:** the dashboard's per-miner POOL stat card showed only a fragment of the actual pool address - e.g. `pool.pearlhash.xyz:9000` (wildrig's real `connection.pool` value) displayed as just `pearlhash`. Two layers were stripping information: `rigcontrol_telemetry.sh`'s `extract_pool_host()` (shared by 11 different miner collectors - xmrig, trex, bzminer, srbminer, wildrig, teamredminer, rigel, gminer, onezerominer, lolminer, peakminer) stripped the port; then `static/js/app.js`'s POOL card render (Workers tab, miner detail card) applied its own domain-shortening heuristic on top of that (`"pool.pearlhash.xyz".split('.')` -> took the second-to-last label), losing the subdomain too.

**Fixed:**
- `extract_pool_host()` in `rigcontrol_agent/rigcontrol_telemetry.sh`, `rigcontrol_telemetry-exclude.sh`, and `copy-paste-update.sh` (all 3 carry the same embedded `rigcontrol_telemetry.py` payload, kept in sync) - now only strips the scheme prefix (`stratum+ssl://` etc.) if present, keeping the full `host:port`.
- `static/js/app.js`'s POOL stat card (Workers tab) - removed the domain-shortening regex/split logic entirely; now shows `pools[0]` as-is, i.e. whatever the backend now sends.

**Scope confirmed with the user:** full `host:port` display for every miner's pool field, not just wildrig - both changes apply uniformly across every collector/card, not per-miner.

**Verified:** `node --check` clean on `app.js`; `bash -n` clean on all 3 changed `.sh` wrappers plus `python3 -m py_compile` clean on each extracted embedded payload; manually checked `extract_pool_host()`'s new behavior against the real wildrig pool string, a `stratum+ssl://` example, and a no-scheme example - all return the full host:port unchanged apart from scheme-stripping.

## POOL stat item: auto-size width instead of fixed min-width

**What:** follow-up to the POOL-display fix above. `.miner-stat-item` has a shared `min-width: 70px`, fine for short fixed-shape values (HASHRATE, SHARES, UPTIME) but not ideal now that POOL can show a full `host:port` string of very different lengths per miner.

**Fixed:** added a `pool` class to the POOL item's wrapping `<div class="miner-stat-item">` in `static/js/app.js`, and a `.miner-stat-item.pool { min-width: auto; width: auto; }` override in `static/css/app.css` - only the POOL item drops the shared 70px floor, sizing purely to its own content. The other stat items (hashrate/algorithms/shares/uptime) keep the existing 70px min-width unchanged.

**Verified:** `node --check` clean on `app.js`; CSS brace-balance sanity check (836/836) on `app.css`.

## Windows telemetry: same POOL truncation fix

**What:** `rigcontrol_agent/windows/rigcontrol_telemetry.py` has no shared `extract_pool_host()` helper like the Linux version - each miner collector inlined its own version of the same pattern, and one (bzminer) was worse than the Linux bug: it stripped the port *and* reduced the hostname to just the second-to-last dot-separated label (`"pool.pearlhash.xyz"` -> `"pearlhash"`), the exact same over-truncation that was just removed from the frontend.

**Fixed** (kept the port, only strip the scheme prefix if present, same as the Linux `extract_pool_host()` fix):
- `collect_bzminer_stats()` (~line 768-774): dropped the `.split(":")[0]` port-strip and the `.split(".")[-2]` middle-label reduction entirely - now just takes everything after `://`.
- `collect_rigel_stats()` (~line 835): `pool_data.get("url", "").split("://")[-1].split(":")[0]` -> `.split("://")[-1]`.
- `collect_xmrig_stats()` (~line 1148): same pattern fix on `connection.get("url", "")`.
- `collect_trex_stats()` (~line 1196): same pattern fix on `data.get("url", "")`.
- `collect_nbminer_stats()` (~line 1234): same pattern fix on `data.get("stratum", {}).get("url", "")`.
- `collect_lolminer_stats()`, `collect_onezerominer_stats()`, `collect_gminer_stats()` were already passing the miner's own `"Pool"`/`"pool"` field through unmodified - nothing to change there.

**Verified:** `python3 -m py_compile` clean; manually checked the new bzminer and rigel/xmrig/trex/nbminer extraction patterns against `"stratum+ssl://pool.pearlhash.xyz:9000"` - both return the full `pool.pearlhash.xyz:9000` unchanged apart from scheme-stripping, matching the Linux-side fix.

## rigcontrol-agent-local.sh / -local-keryxd.sh: replaced with the fuller reference version

**What:** the user uploaded `rigcontrol_agent-08-20.zip` (their current live copy) to confirm what predates today's other fixes. Diffing it against the repo showed `rigcontrol_telemetry.sh`, `rigcontrol_agent.sh`, `rigcontrol_cmd.sh`, `copy-paste-update.sh`, `rigcontrol_telemetry-exclude.sh`, and `windows/rigcontrol_agent_win.py` were already byte-identical, and `windows/rigcontrol_telemetry.py` differed by exactly the pool-truncation fix from the previous entry (confirming that upload predates only that one change).

`rigcontrol-agent-local.sh` and `rigcontrol-agent-local-keryxd.sh` differed in a way unrelated to today's work: the uploaded versions carry a fuller commented reference block documenting every override variable (`#CPU_SERVICE_NAME=`, `#WATCHDOG_SERVICE_NAME=`, `#CUSTOM_MINER_BIN_GPU/CPU/AUX=`, the per-custom-miner override explanation, `#KERYXD_BIN=`, etc.) that the repo's copies were missing.

**Fixed:** replaced both repo files with the exact content from the upload (verified byte-identical via `diff`). The repo's old `rigcontrol-agent-local.sh` also had a `KERYX_MINERX_API_HOST`/`PORT` pair (the built-from-source variant of keryx-miner) that the uploaded version doesn't include - confirmed with the user this isn't a typo, just not currently in use, and dropped per their instruction ("i can add back x version later").

**Verified:** `bash -n` clean on both.

## Resync from GitHub-08-20.zip

**What:** user uploaded a fresh export of both GitHub repos (`RigControl` private, `RigControl-public`) to check sync. Diffing my working copy against the uploaded `RigControl-public` found that every code file from this session's work (frontend, telemetry, agent scripts) was already in sync - but several docs/scripts had drifted independently on GitHub since the last time those specific files were touched here.

**Adopted from the upload as-is:**
- `Miner-scripts/Docker-Events/README.md`, `Miner-scripts/README.md` - fixes a wrong heading in the old copy here (`# Docker Events` instead of `# Miner-scripts`) plus restructuring already done on GitHub.
- `Miner-scripts/keryx-miner.service.sh` - newer keryx-miner release (v0.4.9-PoM) with expanded install/update notes; the old copy here was still on v0.4.2-OPoI.
- `Miner-scripts/keryxd.service.sh` - replaced with GitHub's plain (no log-rotation) version.
- `Miner-scripts/keryxd.service-log-output.sh` - new file, the log-rotation variant (parallels the screen/no-screen pairing pattern used elsewhere in this repo). Per the user: keep both `keryxd.service.sh` and `keryxd.service-log-output.sh` as distinct files, don't merge them, don't change either one's flags (both leave `--disable-upnp`/`--ram-scale` as commented notes rather than active flags - not touched).
- `rigcontrol_agent/README.md` - GitHub's version replaced two screenshot-image references with actual text code blocks for the `rigcontrol-agent.conf` examples.
- `rigcontrol_dashboard_server_pi/README.md` - picked up additional notes (docker-compose optional extras, mosquitto bridge-mode note) added independently on GitHub.
- Removed `rigcontrol_agent/windows/__pycache__` - a stray Python bytecode cache directory, not real content.

**Kept as-is (not touched):**
- `CHANGES.md` - this file is a superset of GitHub's copy (has the most recent "Windows telemetry" entry GitHub doesn't have yet).
- `themes/*.json` (7 files) - differ from GitHub's copies, but unrelated to any of this session's work and not part of the resync decision - flagged separately rather than guessed at.

**Still open (not resolved in this pass):**
- On GitHub, `Miner-scripts/rig-confs/` has `rig-confs--rig conf examples.txt` and `srbminer 2nd instance example.sh` sitting in the wrong place/wrong name - artifacts of extracting a "flat" delivery zip instead of the "paths" one. The correctly-placed versions (`Miner-scripts/rig-confs/rig conf examples.txt` and `Miner-scripts/srbminer 2nd instance example.sh`) already exist correctly in this working copy - GitHub needs the misplaced copies removed and replaced with these.
- `themes/*.json` divergence not yet reconciled either direction.

**Verified:** `bash -n` clean on all 3 changed/added `.sh` files; `diff -q` confirmed byte-identical match against the upload for every adopted file.

## Correction: srbminer 2nd instance example.sh belongs in rig-confs/

**What:** the previous entry flagged `Miner-scripts/rig-confs/srbminer 2nd instance example.sh` on GitHub as a misplaced flat-zip artifact. That was wrong - the user confirmed `Miner-scripts/rig-confs/` is the correct, intended location for it (alongside `rig conf examples.txt` and the other named rig-conf examples).

**Fixed:** moved `srbminer 2nd instance example.sh` from `Miner-scripts/` to `Miner-scripts/rig-confs/` in this working copy, matching GitHub. `rig conf examples.txt` was already correctly placed in `rig-confs/` under its plain name (not the `rig-confs--` prefixed name GitHub currently has, which does look like a flat-zip naming leftover specifically on that one file - not addressed here, only the srbminer file's location was corrected).

**Verified:** `bash -n` clean.

## Themes: adopted GitHub's versions

**What:** the 9 theme files flagged as differing in the earlier resync (`ALIEN_icons.json`, `Alien (Nostromo)-icons.json`, `Bugs Bunny (Dark).json`, `Columbo (Classic Detective).json`, `Cotton Candy-icons.json`, `Daffy Duck (Dark)-humorous.json`, `Daffy Duck (Dark).json`, `Sylvester (Money Pile).json`, `THX.json`) were left untouched pending confirmation. User confirmed both GitHub repos (`RigControl` and `RigControl-public`) already agree with each other on these files (yesterday's theme update was already pushed to both), so this working copy's older versions - which had extra button labels neither GitHub repo has - were replaced.

**Fixed:** copied all 9 files from the GitHub upload as-is.

**Verified:** `diff -rq` confirms the full `themes/` directory now matches GitHub exactly; `python3 -m json.tool` validated every file.

## Removed remaining stale "source/" path references

**What:** a full-tree grep for `source/` found 2 more stale path references beyond the one already fixed by adopting GitHub's `Docker-Events/README.md`: `Miner-scripts/Docker-Events/README.md` still referenced `source/manual_start_gpu.sh`/`source/manual_stop_gpu.sh`, and `Miner-scripts/README.md`'s platform-specific monitors table referenced `source/no-container-docker_events_monitor-vast.sh` and `source/podman_events_monitor.sh`. None of these paths exist - there's no `source/` directory anywhere in the repo.

**Fixed:**
- `Docker-Events/README.md`: `'source/manual_start_gpu.sh', 'source/manual_stop_gpu.sh'` -> `'manual_start_gpu.sh', 'manual_stop_gpu.sh' (in Miner-scripts/)`.
- `Miner-scripts/README.md`'s table: `source/no-container-docker_events_monitor-vast.sh` -> `Docker-Events/platform-specific/no-container-docker_events_monitor-vast.sh`; `source/podman_events_monitor.sh` -> `Docker-Events/platform-specific/podman_events_monitor.sh` - the actual current locations.

**Verified:** re-grepped the whole tree for `source/` afterward - the only remaining hit is unrelated prose in `themes/README.md` ("original source/license is usually lost," about Pinterest re-uploads), not a path reference.

## READMEs: hardcoded GitHub URLs converted to relative links

**What:** every README's "Get started" and image links hardcoded `https://github.com/greenfirn/RigControl#get-started` or `.../RigControl-public#get-started` (and similarly for image blob URLs). Both `RigControl` and `RigControl-public` are real, separate repos, and the same README file lives in both, so a hardcoded link to one repo name is wrong when viewed from the other.

**Fixed:** converted all 17 occurrences across 9 README files to relative links instead (`../README.md#get-started`, `../../README.md#get-started` for the 2-levels-deep `Docker-Events/README.md`, and `../images/...png` for image blobs) so every link resolves identically no matter which repo/mirror it's viewed from.

**Verified:** a Python script resolved every relative link against the actual file tree - all clear.

## READMEs: bare filename mentions converted to clickable links

**What:** most READMEs referenced script/config filenames as plain quoted text (`'rigcontrol-agent-local.sh'`) instead of as clickable markdown links, and a full audit surfaced several stale/wrong filenames left over from earlier reorganizations.

**Fixed:**
- Converted bare-quoted filenames to `[name](relative/path)` links across `rigcontrol_agent/README.md`, `Miner-scripts/README.md`, `Miner-scripts/Docker-Events/README.md`, `Miner-scripts/rig-confs/README.md`, `Notify/README.md`, and `rigcontrol_dashboard_server_windows/README.md`.
- `Miner-scripts/README.md`: fixed a broken link target (`no-container-docker_events_monitor--no-screen-log.sh` -> the actual `...-aux-FIXED.sh` file) and a wrong `py-nvtool` filename (`py-nvtool.txt` -> `py-nvtool-install-usage.txt`, same fix already applied to `Docker-Events/README.md` earlier).
- `Fan-control/README.md`: fixed 4 occurrences of a wrong filename, `fan-curve_service.sh` (underscore) -> the real `fan-curve.service.sh` (dot), and linked the Files table's real repo files (`nvtool.py`, `fan_curve.sh`, `install_fan-curve.sh`, `fan-curve.service.sh`). Left `fan_curve.py`/`fan-curve.service` as plain code text (not links) since those are deploy-time filenames written into `/usr/local/bin/` or `/etc/systemd/system/` by the scripts, not files that exist in the repo - added a short note to the table clarifying which script writes each.
- `rigcontrol_dashboard_server_windows/README.md`: fixed `accessKeys.csv` -> `accessKeys.csv.example` (the actual file; matches the existing `.env.example` rename-after-download pattern).
- Removed `'keryx-dummy-cpu-service.sh'` from `Docker-Events/README.md` and `'nosana_monitor-1.sh'` from `Miner-scripts/README.md`'s platform table - neither file exists anywhere in the repo and the user confirmed to drop them (Nosana/Podman row now points only at the real `podman_events_monitor.sh`).
- `run.bat` (referenced 3x in `rigcontrol_dashboard_server_windows/README.md`) also doesn't exist in the repo - left as plain text, not yet resolved.

**Verified:** re-ran the link-resolution script across all `.md` files in the repo after every batch of edits - 0 broken links at final check.

## Docker-Events / Miner-scripts READMEs: added missing `--no-screen` script variants

**What:** the user pointed out `Miner-scripts/Docker-Events/platform-specific/` has `--no-screen` variants for clore, vast, and podman that weren't mentioned in either README - only the screen-session versions were referenced. This is also why the earlier removed `'nosana_monitor-1.sh'` reference existed in the first place - it was a stale/wrong name for what should have pointed at the real `podman_events_monitor--no-screen.sh`.

**Fixed:** added links for `podman_events_monitor--no-screen.sh`, `no-container-docker_events_monitor--no-screen-clore.sh`, and `no-container-docker_events_monitor--no-screen-vast.sh` alongside their existing screen-session counterparts in both `Miner-scripts/README.md`'s platform table and `Miner-scripts/Docker-Events/README.md`'s notes.

**Verified:** re-ran the link-resolution script - 0 broken links.

## READMEs: root-relative links converted to genuine relative paths

**What:** 7 links across `Miner-scripts/README.md`, `Miner-scripts/Docker-Events/README.md`, `rigcontrol_agent/README.md`, and `rigcontrol_dashboard_server_windows/README.md` used a leading-slash "root-relative" path (e.g. `/py-nvtool/py-nvtool-install-usage.txt`, `/images/Screenshot-test-windows.png`). These render fine on github.com (GitHub resolves a leading `/` against whichever repo is currently being browsed), but the user flagged one rendering as a hardcoded `github.com/greenfirn/RigControl/blob/main/...` URL - and a leading-slash path isn't portable outside GitHub's renderer (local markdown viewers, other git hosts, or a plain file browser would treat it as an absolute filesystem path and break).

**Fixed:** converted all 7 to genuine dot-relative paths (`../py-nvtool/...`, `../images/...`, `Docker-Events/no-container-...`, etc.) computed from each file's actual location, matching the style already used for the "Get started" links. Also clarified the py-nvtool note in `Miner-scripts/README.md` to explicitly say "not Fan-control/py-nvtool/" since two folders share that name.

**Verified:** re-ran the link-resolution script and a separate check for any remaining leading-slash links - 0 broken links, 0 root-relative links left.

## README links: label text trimmed to just the filename

**What:** the platform-specific monitors table in `Miner-scripts/README.md` and the two `py-nvtool-install-usage.txt` links were using the full relative path as the visible link text (e.g. `[Docker-Events/platform-specific/podman_events_monitor.sh](...)`), making the table cramped and harder to scan.

**Fixed:** shortened every link's visible label to just the filename (`[podman_events_monitor.sh](...)`), keeping the full path only in the link target. Applied to the VastAI/Nosana-Podman table rows in `Miner-scripts/README.md` and the `py-nvtool-install-usage.txt` links in both `Miner-scripts/README.md` and `Miner-scripts/Docker-Events/README.md`.

**Verified:** re-ran the link-resolution script plus a check for any remaining link label containing a `/` - 0 broken links, 0 path-containing labels left.

## py-nvtool link: dropped the redundant disambiguation note

**What:** the `py-nvtool-install-usage.txt` links in `Miner-scripts/README.md` and `Miner-scripts/Docker-Events/README.md` carried a `(repo-root py-nvtool/, not Fan-control/py-nvtool/)` note added when the reference was still plain text. Now that it's a working relative link, the target path itself (`../py-nvtool/...` vs `Fan-control/py-nvtool/...`) already makes clear which folder it points to - the note was redundant clutter.

**Fixed:** removed the parenthetical from both mentions.

**Verified:** link-resolution script still 0 broken links.

## Removed stale note from Docker-Events/platform-specific/README.md

**What:** `Miner-scripts/Docker-Events/platform-specific/README.md` only contained "have not tested these no screen variants" - stale now that the `--no-screen` variants are linked as normal options elsewhere.

**Fixed:** cleared the note per the user's instruction.

## Docker-Events/README.md: removed duplicate warnings

**What:** the user spotted two lines duplicated verbatim in `Miner-scripts/Docker-Events/README.md`: a standalone `no-docker_launcher.sh` mention (already covered in the numbered setup list, item 4) and the full `update_miner_versions.sh` rate-limit warning (appeared both in the `# Important` section and again as item 7 of the numbered setup list).

**Fixed:** removed the standalone `no-docker_launcher.sh` line entirely (item 4 already covers it). Trimmed item 7 to just link the script with a pointer back to the `# Important` section instead of repeating the full warning text.

**Verified:** re-ran the link-resolution script on the file - 0 broken links.

## Docker-Events/README.md: merged the removed line's detail into item 4

**What:** the earlier dedup pass deleted the standalone `no-docker_launcher.sh ... same miner conf,api,etc for no docker mining rigs` line outright since item 4 already linked the script. The user wanted that description kept, just merged into item 4's bullet rather than dropped.

**Fixed:** item 4's `no-docker_launcher.sh` bullet now reads "-- same miner conf,api,etc for systems without docker", combining both descriptions instead of losing the "same miner conf,api,etc" detail.

## Added missing run.bat to rigcontrol_dashboard_server_windows/

**What:** the user uploaded the `run.bat` referenced-but-missing from earlier ("idk how run.bat dissaapeared"). Its content ran `rigcloud_agent_win.py` under a "RigCloud Agent" title - both stale from before the RigCloud -> RigControl rename. That mismatched what `rigcontrol_dashboard_server_windows/README.md` describes the file doing (starting `rigcontrol_dashboard_server.py`), so I first placed it in `rigcontrol_agent/windows/` (renaming the script call to match `rigcontrol_agent_win.py`) since the content looked agent-shaped. The user then confirmed via its actual location on their disk that it genuinely belongs in `rigcontrol_dashboard_server_windows/` instead - the uploaded copy just had stale/wrong content from an old version.

**Fixed:** moved the file to `rigcontrol_dashboard_server_windows/run.bat` and corrected its content to match what that folder actually needs: title "RigControl Dashboard Server", and both `python` calls changed from `rigcloud_agent_win.py` to `rigcontrol_dashboard_server.py`. Linked all 3 `'run.bat'` mentions in `rigcontrol_dashboard_server_windows/README.md` that were previously left as plain text pending this file.

**Verified:** confirmed `.gitignore` has no `*.bat` exclude (it was just dropped during the rename, not intentionally excluded); re-ran the link-resolution script on the README - 0 broken links.

## rigcontrol_dashboard_server_windows/requirements.txt: fixed stale MQTT dependency

**What:** the user asked whether `requirements.txt` was up to date. Cross-checked its 6 packages against every import actually used in `rigcontrol_dashboard_server.py` (via a Python AST parse, not just grep). Found `aiomqtt>=2.4,<3.0` listed but never imported anywhere in the file - the Pi/Docker twin (`rigcontrol_dashboard_server_pi/rigcontrol-ws/rigcontrol_dashboard_server.py`) genuinely uses `aiomqtt` (async client), but a diff showed the Windows `.py` was switched to the synchronous `paho.mqtt.client` at some point without updating `requirements.txt` to match. `psutil` (used for process lookups) was also missing entirely.

**Fixed:** replaced `aiomqtt>=2.4,<3.0` with `paho-mqtt` and added `psutil`. A fresh `pip install -r requirements.txt` would previously install an unused package and skip two required ones, causing `ModuleNotFoundError` the first time the server actually started.

**Verified:** AST-parsed every top-level import in the file and confirmed every third-party module now has a matching requirements.txt entry (pydantic and botocore are transitive deps of fastapi/boto3, intentionally not listed separately, matching this repo's existing convention).

## static/config/templates.json: added missing aux_template, fixed stale readme

**What:** the user asked where the "template files" were, which led to auditing `static/config/templates.json` (the file that controls the dashboard's auto-generated Flightsheet/Overclock/Watchdog scripts) against its actual consumer, `static/js/app.js`. Two real gaps found:
- `flightsheet` only had `cpu_template`/`gpu_template`. `app.js` (line ~7035) also looks up `fsCfg.aux_template` when generating a Flightsheet for the AUX slot, but since the JSON didn't define it, AUX generation silently fell through to a hardcoded default baked into `app.js` itself - meaning AUX flightsheets weren't actually editable from this file the way the `_readme` claims everything in it is.
- The `_readme` block documented overclocking placeholders (`%Fan Args%`, `%FAN Curve%`) and a single `apply_script_template` field that no longer match reality - at some point the apply script was split into `apply_script_header`/`apply_script_algo_block`/`apply_script_footer`, and the placeholders `fillPlaceholders()` actually substitutes are `Fan Mode`, `Fan Value`, and `FAN_CURVE_BLOCK` (confirmed by reading the substitution call in `app.js` directly, not just the JSON).

**Fixed:**
- Added `flightsheet.aux_template`, mirroring `cpu_template`/`gpu_template` but writing `/etc/rigcontrol/rig-aux.json` and restarting `docker_events_aux` (matching `app.js`'s existing hardcoded default for the same field).
- Rewrote the `_readme` block's overclocking section to describe the real 3-way header/algo_block/footer split, the actual placeholder names (`%ALGO%`, `%Lock Core Clock%`, `%Core Clock Offset%`, `%Lock Memory Clock%`, `%Memory Clock Offset%`, `%Power Limit%`, `%Fan Mode%`, `%Fan Value%`, `%FAN_CURVE_BLOCK%`), and clarified that `fan_curve_service_template` has no `%...%` tokens of its own - its `"$FAN_VALUE"` is a literal bash variable that relies on the enclosing script already having set it.

**Not touched:** `app.js`'s own hardcoded `TEMPLATES_CONFIG` fallback (lines 1-63, used only if the `templates.json` fetch fails) is still on the old single-field `apply_script_template` structure with the old placeholder names. It's dead weight for overclocking specifically (the generation code only ever reads the new field names), but rewriting JS fallback logic is a bigger, more consequential change than a JSON/docs fix - flagged here rather than changed without being asked.

**Verified:** `python3 -m json.tool` clean; cross-checked every placeholder name against the exact strings `fillPlaceholders()` passes in `app.js`.

## Added rigcontrol_agent/windows/run.bat and requirements.txt

**What:** confirmed via the user's local path (`...\GitHub\RigControl\rigcontrol_agent\windows`) that a second, separate run.bat genuinely belongs here too - this is the Windows *agent's* run.bat, distinct from the dashboard server's copy added earlier. Same stale content as the earlier upload (`title RigCloud Agent`, `python rigcloud_agent_win.py`) from before the RigCloud -> RigControl rename. The folder also had no `requirements.txt` at all, even though run.bat depends on one existing to install anything.

**Fixed:**
- Added `rigcontrol_agent/windows/run.bat`, title corrected to "RigControl Agent", both `python` calls changed to `rigcontrol_agent_win.py` to match the actual script in that folder.
- Added `rigcontrol_agent/windows/requirements.txt` (didn't exist before) - AST-parsed both `rigcontrol_agent_win.py` and `rigcontrol_telemetry.py` (windows) for third-party imports: `paho` (paho-mqtt), `psutil`, and `wmi`/`pythoncom` (the `WMI` package, which needs `pywin32` for `pythoncom`). Note this agent uses `paho-mqtt` directly, unlike the Linux agent's venv which installs both `aiomqtt` and `paho-mqtt` inline via `copy-paste-update.sh`/`rigcontrol_agent-service.sh` - not a discrepancy, just a different MQTT client choice per platform.

**Not yet done:** no README currently documents Windows agent setup (`rigcontrol_agent/README.md` only shows a Linux/systemd workflow plus one Windows test screenshot); `rigcontrol_agent/windows/README-windows-services.txt` covers NSSM service registration only, not the run.bat/venv setup. Flagging in case a Windows agent setup section is wanted.

## rigcontrol_agent/windows/: replaced 4 files with the user's live working copy

**What:** the user uploaded `windows.zip` labeled as their actual live working copy of the Windows agent. Diffing it against the repo found real two-way divergence in `rigcontrol_agent_win.py` specifically - the repo had `mqtt_publish_resilient()`, an `_iso_to_sqlite_utc()` helper, an extra `start_date` param on `query_stats_history()`, and the `MIN_TELEMETRY_PULL_INTERVAL_SECONDS` overlap-guard (confirmed genuinely wired up, not dead code) that the live copy lacks - but the live copy was 786 lines vs the repo's 651, meaning it has real content the repo doesn't have anywhere else. Also confirmed `rigcontrol_telemetry.py`'s live copy still has the old `.split("://")[-1].split(":")[0]` POOL-truncation bug fixed earlier this session (Windows telemetry POOL fix entry, above) - the live deployment never got that fix pushed to it.

**Fixed:** per explicit user instruction ("treat windows.zip as source of truth"), replaced all 4 shared files as-is: `rigcontrol_agent.conf`, `rigcontrol_agent_win.py`, `rigcontrol_cmd.bat`, `rigcontrol_telemetry.py`.

**Known regressions from this replacement (flagging, not silently fixing):** this reintroduces the POOL-truncation bug in `rigcontrol_telemetry.py` (back to stripping `:port`) and drops `mqtt_publish_resilient()`, `_iso_to_sqlite_utc()`, the `query_stats_history()` `start_date` param, and the `MIN_TELEMETRY_PULL_INTERVAL_SECONDS` overlap-guard from `rigcontrol_agent_win.py`. None of these were re-applied on top of the uploaded files - the user can say if any should be layered back in.

**Verified:** `python3 -m py_compile` clean on both `.py` files.

## rigcontrol_agent/windows/: reverted the windows.zip replacement, matched GitHub instead

**What:** the user then uploaded `GitHub-08-20c.zip` and asked whether anything functional was missing for the server and agents. Diffing it exposed that the windows.zip replacement above was a mistake in the other direction: GitHub's copies had `mqtt_publish_resilient()`, the `MIN_TELEMETRY_PULL_INTERVAL_SECONDS` guard, and no POOL-truncation bug - all things windows.zip's version lacked or reintroduced. `rigcontrol_cmd.bat` turned out to be a bigger structural difference than a simple feature gap: GitHub's version controls 3 separate services (CPU/GPU/AUX, each with its own stop-flag file), matching the AUX-slot architecture built out everywhere else this session (keryxd, `CUSTOM_MINER_BIN_AUX`, `flightsheet.aux_template`, etc.); windows.zip's version instead controlled a single COMMON service with no AUX support at all. `rigcontrol_agent.conf` was also missing `MIN_TELEMETRY_PULL_INTERVAL_SECONDS` to match.

**Fixed:** per user confirmation, replaced all 5 files (`rigcontrol_agent.conf`, `rigcontrol_agent_win.py`, `rigcontrol_cmd.bat`, `rigcontrol_telemetry.py`, `run.bat`) with GitHub's versions, undoing the windows.zip replacement from the previous entry. GitHub's `run.bat` had already been fixed to "RigControl Agent" / `rigcontrol_agent_win.py` almost everywhere, except the `:: run hidden` PowerShell line at the bottom still called `'rigcloud_agent_win.py'` - fixed that one remaining stale reference too.

**Verified:** `rigcontrol_dashboard_server_pi/` confirmed fully in sync with GitHub (0 diffs); `rigcontrol_dashboard_server_windows/` confirmed in sync except `requirements.txt` (expected - that fix hasn't been pushed to GitHub yet); `python3 -m py_compile` clean on both `.py` files after the revert.

## Added rigcontrol_dashboard_server_windows/migrate_flightsheets_to_json.bat

**What:** the user confirmed run.bat's disappearance was a broader pattern - all run.bat files were dropped at some point during the RigCloud -> RigControl rename across the renamed repos, and separately recalled `migrate_flightsheets_to_json.py` used to have a `.bat` wrapper too. Checked all 4 uploads received so far (rigcontrol.zip, windows.zip, both GitHub exports) for one - not present in any of them. The user then uploaded `rename_flightsheet_conf_paths.py`/`.bat` "from old repo" (a related but different migration script - renames CPU/GPU conf tee paths inside a flightsheet DB, not the same as the JSON-format migration) plus a `copy-from-to-pi.txt` referencing a `migration-helper-scripts\` folder that doesn't exist anywhere in the current repo.

**Fixed:** wrote `migrate_flightsheets_to_json.bat` from scratch (no original recovered), modeled directly on `rename_flightsheet_conf_paths.bat`'s exact structure - DB_PATH/SCRIPT_PATH variables, existence checks, dry-run first, y/N confirm before writing - but wired to `migrate_flightsheets_to_json.py`'s actual CLI (`--list` to classify, `--show-diff` for the dry-run preview, `--apply` to write, matching its real argparse interface rather than guessing flag names).

**Deliberately not done:** did not add a `migration-helper-scripts/` folder or `rename_flightsheet_conf_paths.py`/`.bat` to the repo - user confirmed these are one-off/personal migration tools not meant for the tracked repo, not a missing-file gap to fix.

## app.js: handled the offline_threshold_changed WebSocket broadcast

**What:** the user shared a browser console screenshot from a fresh Windows dashboard server install showing `WebSocket: Unexpected message format: (4) ['offline_threshold_changed', 'old_threshold', 'new_threshold', 'timestamp']`. That log line is `console.warn('WebSocket: Unexpected message format:', Object.keys(msg))` - so the warning was printing the message's key names, not a malformed payload. Checked `rigcontrol_dashboard_server.py` and confirmed the server broadcasts a well-formed object (`{offline_threshold_changed: true, old_threshold, new_threshold, timestamp}`) whenever the offline threshold setting changes - `app.js`'s WebSocket `onmessage` handler just had no branch for it (only `status_log_event`, `rigs`, and `interval_changed` were handled), so every legitimate broadcast fell through to the "unexpected format" warning.

**Fixed:** added a `msg.offline_threshold_changed` branch to the `onmessage` dispatcher and a new `handleOfflineThresholdChangeNotification()` function, mirroring the existing `handleIntervalChangeNotification()` pattern exactly: updates `localStorage.offlineThreshold` and the `#offline-threshold` input (both already used elsewhere in `app.js`), guarded by the same `#refresh-modal` visibility check so it won't stomp on a value the user is actively editing in the Settings tab (the offline-threshold input lives in that same modal).

**Verified:** `node --check` clean on `app.js`.

## app.js: handled the offline_ping_interval_changed WebSocket broadcast too

**What:** same "Unexpected message format" warning showed up again for a second broadcast type, `offline_ping_interval_changed`. Grepped the server for every `"*_changed": True` broadcast to check there weren't more: only 3 exist total (`interval_changed`, `offline_threshold_changed`, `offline_ping_interval_changed`) - the first two were now handled, this was the last unhandled one.

**Fixed:** added a `msg.offline_ping_interval_changed` branch and `handleOfflinePingIntervalChangeNotification()`, same pattern as the other two - updates `localStorage.offlinePingInterval` and the `#offline-ping-interval` input, guarded by the same `#refresh-modal` visibility check.

**Verified:** `node --check` clean; confirmed via grep that all 3 server-side `_changed` broadcast types now have a matching `app.js` handler, none left falling through to the warning.

## Flightsheet: custom-miner pool no longer gets baked in as a literal address

**What:** saving a Custom-configuration flightsheet wrote the real pool address straight into `miner_config.url` instead of leaving it as the `%URL%` token that's supposed to get resolved rig-side from `pool_urls`. First pass (`buildRigGpuItemObject` in `static/js/app.js`) removed the `isCustom ||` condition that was forcing the literal address for every custom miner regardless of whether the user had set an explicit pool-token override. That alone didn't fully fix it - flightsheets that had already been saved with the bug baked in kept re-saving the same literal address on every subsequent edit, since the load path (`applyFsItemToFields`) was populating the pool-token field straight from the corrupted `miner_config.url` with no way to tell "this is a real override" from "this is leftover corruption."

**Fixed:** added a mirrored-pool heuristic on load - if the loaded item's `miner_config.url` is non-empty, isn't already `%URL%`, and its bare host:port matches the flightsheet's own `POOL` value, treat it as corruption from the old bug rather than a genuine user override, and populate the pool-token field with `%URL%` instead of the stored literal. A real override (a address that differs from `POOL`, e.g. a deliberately different backup pool) still loads and re-saves correctly. Verified against the user's actual saved rig-gpu.json (custom keryx-miner, `miner_config.url` mirroring `pool_urls[0]`) via a jsdom harness running the real unmodified `app.js` - resave now correctly produces `"url": "%URL%"` while `pool_urls`/`user_config`/`install_url`/`miner_alt` stay untouched.

## Custom miner %URL% token: fixed the rig-side resolution gap the fix above exposed

**What:** once flightsheets correctly started saving `miner_config.url` as the literal token `%URL%` instead of a hardcoded address, custom miners on the rigs started launching with a literal, un-substituted `%URL%` in their command line (e.g. `-s %URL%` instead of `-s 10.10.0.126:22110`) - a real production regression surfaced by the frontend fix above. Root cause: `Miner-scripts/lib/00-get_rig_conf.sh`'s jq filter maps a custom miner's `POOL` straight from `miner_config.url` (`POOL: ... $mc.url`), so `POOL` itself became the literal string `"%URL%"`. `02-load_configs.sh`'s `resolve_url()` then substitutes any `%URL%` token elsewhere (e.g. inside `user_config`/`ARGS`) with the *value of* `$POOL` - but since `$POOL` was itself still the unresolved token, every substitution was `%URL%` -> `%URL%`, a no-op.

**Fixed:** added a resolution step in `02-load_configs.sh` (and its mirrored copy inside `"write - script files-LATEST.sh"`) right after `POOL_URLS` loads: if `$POOL` still contains the literal `%URL%` token, resolve it to `pool_urls[0]` (the primary/first entry) before it's used as the substitution source for anything else - matching the existing `%URL%[N]` indexed-backup convention already used elsewhere for reaching a specific backup pool. Known/built-in miners were unaffected and already correct - `build_pool_cmd_args()` already loops over the *entire* `pool_urls[]` list (primary + all backups) as repeated flags for every built-in miner type; this gap only existed for the single-value `%URL%` token custom miners reference directly in their `user_config` args.

**Verified:** reproduced the exact bug with the user's real command line (`keryx-miner-supr --resident-tree ... -s %URL% -a keryx:...`) by running the real jq filter + resolve chain against a synthetic `rig-gpu.json` - confirmed it reproduced the literal `%URL%` before the fix and resolved to the correct primary pool address after. Confirmed `bash -n` clean on both files, and confirmed (per explicit request) that "known miners" already correctly fill primary+backups from `pool_urls[]` via a live functional test against xmrig/bzminer/srbminer/t-rex - unchanged by this fix.

## Watchdog: mining-pause note + Logs tab moved first

**What:** added an explanatory note to the top of the Watchdog config's Mining tab documenting when mining checks pause automatically (no CPU/GPU/AUX docker_events service active, or a Docker container is currently running - checked via `docker ps -q`, i.e. actively running containers, not merely existing/stopped ones), since this pause behavior wasn't visible anywhere in the UI. Also swapped the Watchdog modal's default tab from Mining to Logs.

**Fixed:** `static/index.html` - reordered the two `.wdconfig-main-tab-btn` buttons/panels so Logs is `active`/visible by default and Mining carries `hidden`; added `.wdconfig-mining-pause-note` as the first child inside the Mining tab panel specifically (not a modal-wide sibling - it should only show while the Mining tab is open). `static/css/app.css` - styled the note as a bordered/backgrounded callout box. Went through a mid-stream mixup where a request to reposition the pre-existing `#wdconfig-status` "Loaded 'X'" profile-load indicator got applied to this new pause-note instead (both are worded similarly as "the loaded note" in shorthand); corrected once screenshots clarified which element was meant - `#wdconfig-status` moved to sit as a sibling right after the tab buttons (visible on both tabs, styled the same bordered/backgrounded callout), and the pause-note was walked back to mining-tab-only.

**Verified:** div/span tag-balance check on `index.html` before/after every edit; visually confirmed via user screenshots after a couple of rounds of cache/deploy-timing false alarms.

## Log Watcher: sizing bug, GPU default slot, faster default intervals

**What:** three small Watchdog config fixes bundled together. The log-term table's Contains/Not-Contains input fields were being squeezed to a fixed 77px regardless of available space - a later, lower-specificity CSS override rule was losing to an earlier, higher-specificity `.wdconfig-table td:nth-child(2) .wdconfig-input { max-width: 77px }` rule despite coming later in the file. New log-watcher term rows always defaulted their Slot dropdown to "All" instead of the more commonly-needed GPU. Both the Log Watcher and Mining Watchdog check intervals defaulted to 60s.

**Fixed:**
- `static/css/app.css` - scoped the 77px-capping rule with `:not(.wdconfig-logterm-table)` so it no longer applies to the log-term table at all, rather than trying to out-specificity it; the log-term table's own override (`max-width: none; min-width: 90px`) now applies cleanly.
- `static/js/app.js` - `addWdLogTermRow()`'s default row object now sets `slot: "gpu"` instead of `slot: "all"`.
- `static/js/app.js` - `WD_LOG_WATCHER_INTERVAL_DEFAULT` changed 60 -> 10, `WD_MINING_INTERVAL_DEFAULT` changed 60 -> 30 (plus the two hardcoded `|| 60` raw-content-parsing fallbacks switched to reference the constants); `static/index.html`'s matching `value="..."` attributes on the two interval inputs updated to match. `watchdog/rigcontrol_watchdog.py` (and its `.sh` mirror) - `DEFAULT_GLOBAL_SETTINGS`'s `mining_interval_seconds`/`log_watcher_interval_seconds` and the two `run_one_cycle()`/main-loop fallback reads updated to match on the backend side too.

**Verified:** `node --check` clean on `app.js`; `python3 -m py_compile` + `bash -n` clean on both watchdog files, plus a `diff` confirming the `.sh` heredoc body stayed byte-identical to the `.py` file after the line-number-based edit.

## Stats tab: algo dropdown auto-selects the most recently active algorithm

**What:** the Stats tab's algorithm filter dropdown always defaulted to "-All-" on load/rig-switch, even when a rig has one obviously-current algorithm and the "-All-" view is rarely what's wanted first.

**Fixed:** added `mostRecentStatsAlgoName()` (scans stats history entries newest-first for the first entry with a real algorithm name) and rewrote `populateStatsAlgoSelect()` to auto-select it by default - but only until the user manually touches the dropdown themselves (tracked via a `dataset.userSet` flag set on the `change` listener), at which point their explicit choice (including "-All-" itself) is respected and preserved across re-renders. Switching to a different rig clears the `userSet` flag so auto-select kicks back in for the newly-selected rig.

**Verified:** `node --check` clean; a standalone functional test of the extracted `mostRecentStatsAlgoName()` logic against synthetic multi-entry stats histories confirmed correct newest-first algorithm selection.

## Status Log: entry-count badges, filtered rig dropdown, correct AUX tooltip

**What:** three related additions/fixes to the Status Log feature (distinct from Log Watcher). Rig cards in the main Workers table had no indication of how many status-log entries existed for a given rig. The Status Log modal's rig-select dropdown listed rig names with no entry counts at all. Separately, `landing.html`'s AUX-services stat panel tooltip always showed "unknown service" regardless of what was actually running.

**Fixed:**
- Backend: added a `status-log-counts` API route (Windows dashboard server) returning a per-rig count map.
- `app.js`: `fetchStatusLogCounts()`/`statusLogCounts` fetch and cache the map; a small circular badge renders next to each rig's name showing its count (99+ capped), clicking it opens the Status Log modal pre-filtered to that rig.
- `app.js`: `populateStatusLogRigSelect()` rewritten to show `"All Workers (N)"` and `"rigName (N)"` in the dropdown (was plain `"All Rigs"`/bare rig name - corrected to "Workers" to match the rest of the app's terminology, not "Rigs") using the same `statusLogCounts` map; kept live-refreshed via a new `refreshStatusLogRigSelectIfOpen()` helper called from the websocket event handler, the periodic count fetch, and after entry deletion.
- `landing.html`'s `getServiceStatus()` never actually returned a `name` field at all (only `state`/`isActive`) despite the AUX tooltip code reading `auxService.name` - meaning the tooltip's `"unknown service"` fallback fired unconditionally, 100% of the time, regardless of what was really running. Added `name: serviceData?.service || ""`, matching the field `app.js`'s own `DataHelper.getServiceStatus()` already correctly returns (that copy was never broken - only `landing.html`'s independent copy of the same function was missing the field).

**Verified:** `node --check`/syntax checks clean on both files; functional test of `populateStatusLogRigSelect()` against fabricated `statusLogCounts` data confirmed correct per-rig and total counts; functional test of `getServiceStatus()` confirmed the real service name now flows through instead of the fallback.

## Landing page: Services counts corrected + a real classification bug found underneath

**What:** `landing.html`'s CPU/GPU/AUX "Services" stat panels were being filtered by each rig's `exclude_from_totals` flag along with every other aggregate stat, hiding a rig's operational service status just because it's excluded from hashrate/watts totals for unrelated (usually financial) reasons. Fixing that surfaced a real, separate classification bug: the GPU services count came out 2 too high, and it took several rounds to pin down because the dashboard's own live status bar (`app.js`) and `landing.html` were showing *different* numbers for what looked like identical code.

**Root cause of the 2-high GPU count:** custom "keryx" miner telemetry collectors (`_collect_named_miner_api_stats`, `_collect_named_miner_block_log_stats`, `_collect_named_miner_generic_log_stats` in `rigcontrol_telemetry.sh`/`-exclude.sh`) never tagged `mining_type`, `cpu_hashrate_hs`, or `gpu_hashrate_hs` on their algo entries - only a bare `hashrate_hs`. Both `app.js` and `landing.html` fall back to `algo.mining_type || (cpu_hashrate_hs > 0 ? "CPU" : "GPU")` when `mining_type` is absent, which defaults every keryx-family miner to "GPU" the instant it reports any hashrate - including two rigs actually running keryxd on the AUX slot. Since the two pages read from different data-freshness paths (`app.js`'s continuously-updated live websocket state vs. `landing.html`'s own forced `/refresh` + single `/rigs` snapshot), the misclassification showed up inconsistently between them rather than as an identical wrong number on both, which is what made "same code, different result" look like a contradiction until the actual data gap was found.

**Fixed:**
- `landing.html`: split `renderStatPanels()`'s single filtered loop into two - an unfiltered pass (over all rigs) feeding the three Services counters, and the original `exclude_from_totals`-filtered pass for everything else (GPU count, docker, watts, algo hashrate totals). Went through one unnecessary revert-and-reapply cycle chasing what looked like a regression this change caused, before the real classification bug (below) was found and fixing that resolved it without needing to touch the exclude-filtering logic again.
- `rigcontrol_telemetry.sh`, `rigcontrol_telemetry-exclude.sh`: `collect_named_custom_miner_stats(slot)` now passes `slot` through to all three collector helpers, which tag each algo entry with `mining_type: "CPU"/"GPU"/"AUX"` (plus matching `cpu_hashrate_hs`/`gpu_hashrate_hs`) based on which slot the custom miner is actually registered to - removing the guesswork at the source instead of patching the frontend fallback.
- `app.js`, `landing.html`: the CPU/GPU rig-mining classification loops now explicitly check for `"CPU"`/`"GPU"` and skip anything else (i.e. `"AUX"`) instead of treating "not CPU" as "must be GPU" - so even if a future custom miner somehow still lacks a `mining_type`, it can no longer silently inflate the GPU count.

**Verified:** functional tests confirmed `miningGpuRigs` for a synthetic fleet (7 real GPU rigs + 2 AUX-slot keryxd rigs) settled at the correct 7 both before/after the `exclude_from_totals` split, once the classification fix was in place; separately confirmed AUX-services count correctly rose to include `exclude_from_totals` rigs' genuine AUX activity instead of showing 0. `bash -n`/`py_compile`/`node --check` clean across all touched files.

## Docker-Events monitors: fixed the keryx-miner log-extraction regex

**What:** the raw-terminal-output-to-clean-log-file extraction step in the `*keryx-miner*`-gated branch of the universal Docker-Events launcher (present identically in 6 files: `idle-image-docker_events_monitor.sh`, `no-container-docker_events_monitor--LATEST-log.sh`, the clore/vast/podman `platform-specific/` variants, and `no-docker_launcher.sh`) used a `grep -Pao` regex hardcoded to expect log lines shaped like `TIMESTAMP UTC [LEVEL] message`. keryx-miner-supr's actual log format is `[2026-08-24T18:28:24Z INFO  keryx_miner_supr::module] message` - a completely different shape (bracketed ISO8601-with-Z timestamp, module path inside the brackets, no literal "UTC"). Since the regex never matched anything, the filtered log file (the one log-scraping telemetry and the dashboard's Logs viewer actually read) came out permanently empty, even though the raw scrap-log capture behind it was working fine.

**Fixed:** replaced the regex in all 6 files with one built directly from the user's real pasted log output - matches `\[TIMESTAMP LEVEL module\]` through to the start of the next such bracketed record (or end of input), which correctly handles the newline-mangling `screen -Logfile` output can produce. Also narrowed the branch condition itself, per explicit follow-up direction, down to an exact, space-delimited match on `keryx-miner ` (i.e. `[[ "${START_CMD,,}" == *"keryx-miner "* ]]`) - matches only a command whose binary name is exactly `keryx-miner` followed by a space (its arguments), and does NOT match close/substring relatives: `keryx-miner-supr` (has a `-` immediately after `keryx-miner`, not a space) and `keryxd` both now fall through to the plain unfiltered log-capture path used by every other miner, with no regex applied to either.

**Verified:** ran the exact extraction pipeline (sed ANSI-strip + new grep + dedup awk) against the user's real pasted log sample - all 8 lines correctly extracted and deduplicated, both line-by-line and in a simulated mangled-newline worst case. Confirmed via grep that only these 6 files use this code path (no stragglers). Functional test on the final condition confirmed `keryx-miner --args` matches while `keryx-miner-supr --args` and `keryxd --args` do not. `bash -n` clean on all 6 files after every edit round (regex fix, then each round of condition narrowing).

## Whole-repo comment/blank-line cleanup pass (against the user's own 08-24 export)

**What:** the user uploaded their own current consolidated export (`RigControl-public-08-24.zip`, confirmed to already include every fix from this session up through the landing-page/mining_type work) and asked for a full pass stripping decorative/redundant comments and all blank lines everywhere, keeping only comments that explain a user-configurable variable/setting (rig-conf keys, env vars, systemd unit settings, etc. - explicitly including every comment in `Miner-scripts/rig-confs/*` example files, kept in full per direct instruction).

**Fixed:** delegated by subsystem (Fan-control/py-nvtool, Miner-scripts/Docker-Events, Miner-scripts core + the `"write - script files-LATEST.sh"` mirror, Overclocks/Notify, rigcontrol_agent core + rasp variant, dashboard servers, static HTML, static/js/app.js, static/css/app.css) plus the watchdog `.py`/`.sh` pair and the rigcontrol_agent telemetry variants handled directly to protect the `mining_type` fix above. Removed decorative section-divider comments, redundant restate-the-code comments, and commented-out dead code across the tree; kept every comment documenting a user-configurable value and every non-obvious "why" explanation (including the just-added `%URL%`/POOL-resolution comment block, the `exclude_from_totals`-ignoring note in `landing.html`, and the custom-miner `mining_type`-tagging docstrings).

**Verified:** syntax-checked every touched file (`bash -n` / `python3 -m py_compile` on extracted heredoc bodies where applicable / `node --check`); confirmed the `02-load_configs.sh` <-> `"write - script files-LATEST.sh"` embedded-section mirror stayed identical via diff; confirmed the watchdog `.py`/`.sh` heredoc body stayed byte-identical; confirmed the `mining_type` custom-miner classification fix's exact logic was untouched in both telemetry files after cleanup.

## Docker-Events keryx-miner log-extraction: final filter scope corrected to exact `keryx-miner ` only

**What:** after the earlier fix scoped the branch condition to `*keryx-miner-supr*`, further direction clarified the intended scope was the opposite - the regex/filtering treatment should apply only to a command whose binary name is exactly `keryx-miner` (space-delimited, i.e. followed immediately by its arguments), not `keryx-miner-supr` or `keryxd`.

**Fixed:** changed the branch condition in all 6 Docker-Events/launcher files from `[[ "${START_CMD,,}" == *keryx-miner-supr* ]]` to `[[ "${START_CMD,,}" == *"keryx-miner "* ]]` (exact, space-delimited match). `keryx-miner-supr` no longer matches (it has a `-` immediately after `keryx-miner`, not a space) and now falls through to the plain unfiltered log-capture path alongside `keryxd`, same as every other miner. No changes to the regex itself or the fallback path.

**Verified:** functional test confirmed `keryx-miner --args` matches, `keryx-miner-supr --args` and `keryxd --args` do not. `bash -n` clean on all 6 files.

## Custom-miner stats API never reachable: `check_api_health()` was a no-op stub, and `keryx-miner-supr` needs an explicit `--api-bind` flag

**What:** debugging "stats not loading" for a `keryx-miner-supr` GPU-slot custom miner led to two separate discoveries. First, the Docker-Events launcher's `check_api_health()` always returns success without ever actually testing the port - the "API is up and running" message it prints is meaningless, and was masking that nothing was listening on the configured `KERYX_MINER_SUPR_API_PORT` at all. Second, `keryx-miner-supr --help` confirmed its stats API is "Disabled if unset" and requires an explicit `--api-bind <host:port>` flag - the flightsheet's `user_config` args for this miner had no such flag, unlike some other keryx-family binaries that expose a default-enabled API.

**Fixed:** no code change for the stub health check (flagged, not patched, since it isn't broken for any other miner and no fix was requested for it). Resolved by adding `--api-bind 127.0.0.1:3338` (matching the miner's own `KERYX_MINER_SUPR_API_HOST`/`_PORT` in `rigcontrol-agent.conf`) to the miner's `user_config` args in the flightsheet.

**Verified:** confirmed via `ss`/`curl` before (connection refused) and via live telemetry after (`CUSTOM_LOG_GPU` collector returning `status: "ok"` with real hashrate) that the API came up and stats started flowing once the flag was added.

## Custom-miner version staleness: two real fixes plus one added observability gap-fill

**What:** after stats started flowing, the dashboard kept showing an old/wrong `miner_version` for `keryx-miner-supr` (e.g. `v0.9.10`) that survived code redeploys and full agent restarts. Root-caused through three layers:
1. `collect_full_stats()`'s "CURRENT MINER HASHRATES" debug block only ever printed successful (`status: "ok"`) miner entries - a failing custom-miner collector left zero clue in the log about why. Added a `Detected miner processes: [...]` line plus a `status=... - <error/reason>` line for any non-"ok" result, and included the actual `miner_version` value alongside each successful hashrate line, so the agent's own computed values are directly visible in `journalctl` instead of only inferable from the dashboard.
2. `_named_miner_version()`'s cache only force-refreshed on a detected API-reported uptime rollback - useless for any miner whose API was unreachable the whole time it would have needed to notice a restart (exactly the `keryx-miner-supr` case above). Added PID tracking per custom-miner slot (`_custom_miner_last_pid`) directly from `ps aux` output inside `detect_running_miners()`: whenever a slot's PID changes (crash-restart, reinstall to a new version), the version cache is force-refreshed immediately, independent of whether the miner's own API was ever reachable. Same query-once-until-actually-restarted caching behavior as before, just triggered by a signal that's always available instead of one that requires a working API.
3. The real bug: `_named_miner_bin()`'s fallback binary path was `CUSTOM_MINER_BASE_DIR/<name>/current/<name>` (e.g. `/opt/miners/keryx-miner-supr/current/keryx-miner-supr`), but `01-miner_install.sh`'s `install_custom_miner()` always installs under a `custom/` subdirectory (`$BASE_DIR/custom/$bin_name/current`, e.g. `/opt/miners/custom/keryx-miner-supr/current/keryx-miner-supr`). With no `<NAME>_BIN` override configured, every version query for this miner was silently resolving to the wrong, `custom`-less path - which happened to have an old, never-installed/never-updated binary (`0.9.10`) sitting at it, invisible to any of today's reinstalls (which correctly target the real `custom/` path). Added the missing `/custom/` segment to the fallback.

**Verified:** functional test confirming `_named_miner_bin("keryx-miner-supr")` now resolves to `/opt/miners/custom/keryx-miner-supr/current/keryx-miner-supr` (and that an explicit `<NAME>_BIN` override still takes priority when set); functional test confirming the PID-based force-refresh fires exactly once per actual PID change and not on repeated polls of the same PID. Live-confirmed on the affected rig: after deploying the path fix and restarting the agent, the debug log's `miner_version=` value and the dashboard both now show the correct `v0.11.8` instead of `v0.9.10`. `bash -n` / `py_compile` clean on both `rigcontrol_telemetry.sh` and `rigcontrol_telemetry-exclude.sh` after every round of this fix.

## Standardized every Windows and Linux miner collector to one shared result shape

**What:** every `collect_*_stats()` function (Windows `rigcontrol_telemetry.py` and Linux `rigcontrol_telemetry.sh`/`rigcontrol_telemetry-exclude.sh`/`copy-paste-update.sh`'s embedded copy) had grown its own ad-hoc return shape over time - some GPU lists keyed by `id`, others `index` or `gpu_id`; power/temp/clock under different field names per miner; `accepted_shares`/`rejected_shares` present on some GPU entries and not others. The dashboard's `DataHelper` had to special-case each miner instead of reading one consistent schema. Separately, `keryx-miner-supr` shipped real per-device `core_mhz`/`mem_mhz`/`fan_pct`/`power_w`/`temp_c`/`vram_total_mb`/`vram_used_mb` fields that were never being extracted, so its GPU tile showed no clocks/temps/fan/power at all.

**Fixed:** added three shared builders - `_build_algo_entry()`, `_build_gpu_entry()`, `_build_miner_result()` - to both telemetry files, and routed every collector's return value through them (`**extra` still carries any genuinely miner-specific field through untouched). Windows and Linux use the same canonical field names so both platforms feed the frontend the identical shape. Linux's `_build_miner_result()` additionally takes explicit `total_hashrate_hs`/`total_accepted_shares`/`total_rejected_shares` overrides (default: auto-sum across `algorithms[]`) so lolminer/onezerominer's dual-algo-on-the-same-GPU reporting doesn't get double-counted, matching their original behavior. `keryx-miner-supr`'s collector (`_collect_named_miner_api_stats()` / Windows `collect_keryx_stats()`) now extracts its real per-device fields into the standard `power`/`core_clock`/`mem_clock`/`temperature`/`fan_speed` keys, and attributes the miner's aggregate accepted/rejected share count to the single GPU entry when there's exactly one device (honest `None` on multi-GPU rigs, since there's no true per-device breakdown available). `rigcontrol_telemetry-exclude.sh` was regenerated directly from the fixed `rigcontrol_telemetry.sh` (confirmed byte-identical outside the `EXCLUDE_FROM_TOTALS` flag); `copy-paste-update.sh`'s embedded copy - found to be more stale than expected, missing an earlier VRAM-temp (`gputemps`) feature entirely - had its whole embedded telemetry heredoc replaced with the current canonical body rather than patched piecemeal.

**Verified:** `python3 -m py_compile` clean on the Windows module and on the extracted Python body of all 3 Linux `.sh` files; `bash -n` clean on all 3; functional tests (mocked `urlopen`/direct calls) against the exact user-provided `keryx-miner-supr 0.11.10` API payload confirmed `gpus[0].accepted_shares == 228`, `core_clock`/`mem_clock`/`temperature`/`fan_speed`/`power` all populated correctly, and the old-schema (`id`/top-level `accepted_blocks`) payload still parses correctly too; also re-tested the block-log and generic-log custom-miner fallback collectors after their migration.

## Docker-Events keryx-miner log-extraction regex: fixed for keryx-miner's real (non-supr) log format

**What:** the earlier "Docker-Events monitors: fixed the keryx-miner log-extraction regex" entry above built its regex from `keryx-miner-supr`'s real log format (`[2026-08-24T18:28:24Z INFO  keryx_miner_supr::module] message`), then a follow-up entry narrowed the branch condition to apply that same regex only to plain `keryx-miner` (exact, space-delimited `*"keryx-miner "*`) instead of `keryx-miner-supr` - correct scoping, but nobody had yet confirmed that plain `keryx-miner`'s actual log format is completely different from `keryx-miner-supr`'s. It turned out to be a full-screen TUI dashboard (live hashrate/device/stats panel) with a scrolling log pane underneath, and that pane's lines look like `2026-08-25 03:08:54 UTC [INFO] message` - space-separated date/time, literal `UTC` instead of `Z`, no module path, level bracket immediately after `UTC` rather than wrapping the whole timestamp. The regex left in place from the `-supr` fix never matched any of it, so `gpu_miner.log`/`cpu_miner.log`/`aux_miner.log` (whichever slot `keryx-miner` runs as) stayed empty even though the raw `*_miner.scrap.log` capture behind it was working. Caught via the user's own live rig - `gpu.log` tab in the dashboard was empty after switching that rig to `keryx-miner`.

**Fixed:** replaced the `grep -Pao` extraction pattern in all 6 Docker-Events/launcher files (`idle-image-docker_events_monitor.sh`, `no-container-docker_events_monitor--LATEST-log.sh`, the clore/vast/podman `platform-specific/` variants, and `no-docker_launcher.sh`) with one built from the user's real pasted `keryx-miner` scrap-log output: matches `TIMESTAMP UTC [LEVEL]` (space-separated date/time, literal `UTC`, bracketed level only) through to the start of the next such record or end of input - same non-greedy lookahead design as before, just matching the actual shape instead of the `-supr` one. No change to the branch condition (`*"keryx-miner "*` stays exactly scoped to plain `keryx-miner`, still excluding `keryx-miner-supr`/`keryxd`) or the ANSI-strip/dedup steps around it.

**Verified:** ran the exact pipeline (ANSI-strip sed + new grep + trailing-space sed + dedup awk) against the user's real pasted TUI capture, including the worst case of zero newlines between log entries (the TUI redraw mangles them) - all 6 real log lines extracted correctly and deduplicated. `bash -n` clean on all 6 files after the edit.

## Custom-miner API/BIN/LOG conf settings could still need an agent restart despite the PID-based version refresh

**What:** while testing the `keryx-miner` log-regex fix above, restarting just the miner (not the whole `rigcontrol-agent` service) wasn't enough to pick up a newly-added `KERYX_MINER_API_PORT` - an agent restart was still needed. This looked like it should've already been covered by the earlier PID-based force-refresh work (`_custom_miner_last_pid`), but that mechanism only ever force-refreshed `_named_miner_version()`'s cache; `_read_agent_conf_val()` (which every `<NAME>_API_HOST`/`_PORT`/`_BIN`/`_LOG_PATH` lookup goes through) has its own independent mtime-diff cache that isn't tied to PID changes at all - it only re-reads when the conf file's mtime itself has changed since the last read, which is usually true but isn't guaranteed to line up with the exact moment a miner restarts.

**Fixed:** `detect_running_miners()`'s PID-change branch now also resets `_agent_conf_cache["mtime"] = None` alongside the existing `_named_miner_version(..., force=True)` call, so the very next `_read_agent_conf_val()` call for that miner unconditionally re-reads the conf file from disk instead of trusting its cached mtime comparison. A miner restart (crash-restart, reinstall to a new version, or the Docker-Events launcher stopping/starting it) is exactly the moment a related conf edit is most likely to need to take effect immediately, rather than waiting on whatever the next incidental conf write happens to be.

**Verified:** functional test confirming the PID-change branch resets the cache mtime to `None` and that the following `_read_agent_conf_val()` call reflects a conf edit made between the two events, using a real `detect_running_miners()` call against a mocked `ps aux` line. `bash -n` clean on `rigcontrol_telemetry.sh`/`rigcontrol_telemetry-exclude.sh`/`copy-paste-update.sh`; `python3 -m py_compile` clean on all 3 extracted bodies; confirmed all 3 bodies are byte-identical to each other.

## Shortened accepted/rejected/stale/invalid share counts to K/M/B/T in the dashboard

**What:** raw share counts (e.g. `69059993440`) were being rendered unshortened in several places, most visibly the compact rig-list row's "CPU | GPU | AUX" column, even though the equivalent hashrate values already get unit-shortened.

**Fixed:** added `fmtShareCount(n)` to `static/js/app.js` (K/M/B/T threshold-based, `>= 1e6` before shortening, `.toFixed(2)` + suffix) and applied it everywhere a share count renders as a visible number: `fmtShares()`, `DataHelper.getFormattedShares()`, the miner-row-horizontal SHARES tile, and (found in a second pass, after the first round missed it) `DataHelper.getCpuColumnContent`/`getGpuColumnContent`/`getAuxColumnContent`'s compact-row HTML. Tooltips/`title` attributes were left showing the exact full number everywhere - only the visible text got shortened.

**Verified:** `node --check` clean; functional/sandbox tests confirming both the shortening math and that tooltips still carry exact values.

## Settings modal split into General / Agent Conf / Advanced Server Settings tabs

**What:** the Settings modal was one long unsegmented page (refresh intervals, SMS, notifications, Docker state change, Stats DB, then Advanced Server Settings tacked on at the bottom as a trailing full-width block). Requested: split it into tabs, move Advanced Server Settings into its own (last) tab, and add a new tab for editing a selected rig's `rigcontrol-agent.conf` remotely.

**How it works now:** `static/index.html`'s `#refresh-modal` body now opens with a `.settings-main-tabs` bar (General / Agent Conf / Advanced Server Settings, in that order) driving three `.settings-main-tab-panel` panels - General holds the original two-column body plus its existing footer unchanged, Advanced Server Settings holds the original WS-push/missed-refresh fields, and Agent Conf is new. `static/js/app.js` adds `initSettingsMainTabs()`/`switchSettingsMainTab()` (same wiring pattern as the existing `initWdconfigMainTabs()`/`switchWdconfigMainTab()` and `initColorSchemeTabs()`/`switchColorSchemeTab()` pairs); `openRefreshModal()` resets to the General tab every time it opens. Each tab ends in its own `.cmd-footer`-styled toolbar (status text on the left, action buttons on the right) rather than one shared footer for the whole modal, matching how the rest of the app already docks per-panel actions.

The Agent Conf tab reuses the exact read/write pattern already established for the Watchdog config editor (`autoLoadWdConfigForSelectedRig()`/`buildWdConfigCommand()`) rather than inventing a new one: "Reload from Worker" sends `cat /etc/rigcontrol/rigcontrol-agent.conf` through the existing generic `/command` MQTT channel (requires exactly one worker selected), the reply comes back through `handleCommandResponse()`'s existing dispatch (`pendingAgentConfFetchRig`, mirroring `pendingWdConfigFetchRig`), and "Send it !" builds a `sudo mkdir -p ... && sudo tee ... <<'EOF' ... EOF` heredoc (optionally followed by `sudo systemctl restart rigcontrol-agent.service` if "Restart agent after apply" is checked) and routes it through the same Confirm-checkbox-gated Send Cmd modal as Watchdog's "Send it !" does. A "Clear" button loads a blank, fully-commented example template (`AGENT_CONF_DEFAULT_TEMPLATE`) instead of emptying the box, for a rig that doesn't have a conf yet. `TEMPLATES_CONFIG.agentconf` (path/dir/restart command) is server-editable via `static/config/templates.json`, same as `TEMPLATES_CONFIG.watchdog` already was. `syncOpenModulesToSelection()` got a new Agent Conf branch (gated on the Settings modal being open AND the Agent Conf tab specifically being the active one) so switching the checkbox-selected rig while the tab is open auto-reloads it, matching the existing Watchdog-tab behavior.

**Verified:** `node --check` clean; div-open/close balance checked programmatically across the whole modified `#refresh-modal` block and across the whole file after every edit (caught and fixed one missing closing `</div>` from the Advanced tab's footer restructure before delivery); every new element `id` cross-checked between `index.html` and `app.js`'s `getElementById()` calls.

## Header 'x' close buttons: fixed alignment, added box styling, added to 6 dialogs that were missing one

**What:** three separate but related issues, found while adding the Agent Conf tab above and then auditing the rest of the app for consistency: (1) the Miner Configuration modal's header 'x' sat right next to its title instead of at the far right of the header, because `.cmd-header` is `justify-content: flex-start` and nothing pushed the button past the title. (2) The generic `.cmd-header-close` class (used by the Send Command and Logs modals' 'x' buttons) only got a visible box border on hover (`border: 1px solid transparent` by default) - inconsistent with the Send Command modal's 'x', which has its own themed always-visible box via a dedicated `#btn-close-cmd-modal` rule. (3) Six dialogs had no header close button at all - Remote Unlock, Manage Pools, Save to Wallets, Set Quick Actions, Themes, and Paste Theme JSON - even though five of the six already had a footer Cancel/Close button doing the same job.

**Fixed:** added `margin-left: auto` to `.fs-miner-config-close` (fixes #1, scoped to just that button so the shared `.cmd-header` layout isn't touched for anything else). Changed `.cmd-header-close`'s default border from `1px solid transparent` to `1px solid var(--border-modal)` so it reads as a clickable box even before hovering, and gave `.fs-miner-config-close` (previously `border: none`) the same treatment (fixes #2). Added a `.cmd-header-close`-styled 'x' button to all 6 dialogs from #3, each wired to call the exact same close function/logic its existing footer Cancel/Close button already used - no new close behavior invented, just a second way to trigger the same one.

**Verified:** `node --check` clean; CSS brace balance checked programmatically; confirmed every new button `id` exists in both `index.html` and has a matching `addEventListener` in `app.js`.

## Agent Conf added to DB Backups

**What:** the Backups module could already back up/restore/preview/delete Flightsheets, Overclocks, Saved Commands, Watchdog Profiles, Wallets, Status Log, Server Config, and Templates to/from DynamoDB, but had no way to include the per-rig `rigcontrol-agent.conf` content now viewable/editable through the new Agent Conf tab - a rig going offline for good meant losing whatever agent conf had been configured for it, with no local record anywhere.

**How it works now:** both dashboard servers (`rigcontrol_dashboard_server_windows`/`rigcontrol_dashboard_server_pi`) gained `_agentconf_cache_file_path()` (a new local JSON file, `rigcontrol_agentconf_cache.json`, next to `rigcontrol_config.json`) and a new `"agentconf"` `BACKUP_TARGETS` entry using the exact same whole-file-as-one-blob pattern already used for `server_config`/`templates` (`_JsonFileStub`/`_json_file_scan`/`_json_file_restore`/`_json_file_wipe` - no new backend abstraction needed). Unlike `server_config`/`templates`, this file isn't something the server boots its own behavior from, so it deliberately isn't added to the frontend's `BACKUP_SERVER_FILE_TARGET_IDS` set - no "this could break the running server" restore warning, and local delete stays allowed, consistent with Flightsheets/Wallets/etc. A new `POST /api/agent-conf/save` endpoint upserts one rig's `{content, saved_at}` into that file's per-rig dict. `static/js/app.js`'s Agent Conf tab calls it in two places: on a successful "Reload from Worker" (inside `handleCommandResponse()`'s existing `pendingAgentConfFetchRig` branch), and optimistically right before "Send it !" dispatches a write (since the Confirm-checked path hands off to the free-form Send Cmd modal, which has no structured success callback to hook a save onto). The Backups list itself needed no frontend changes - `renderBackupFilesList()` already renders whatever `/api/backups/files` returns, with no per-target-id hardcoding.

**Verified:** `python3 -m py_compile` clean on both dashboard servers; standalone round-trip test of the save/scan/restore logic (multiple rigs, an update-in-place, then a full backup-blob restore into a fresh file) confirming the restored file byte-matches the original; confirmed `BACKUP_SERVER_FILE_TARGET_IDS` correctly does not include `"agentconf"`.
