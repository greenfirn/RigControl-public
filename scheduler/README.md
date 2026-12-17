# Scheduler

Runs a flightsheet on a worker between a start and a stop time, on chosen days of the week. At the stop time the flightsheet that was running before is put back.

The schedule is edited in the dashboard's **Scheduler** tab and saved on each worker in `/etc/rigcontrol/rigcontrol-scheduler.json`. A small service on the worker ( `rigcontrol_scheduler.service` ) runs it with the worker's local time, so it keeps working if the dashboard server is offline.

## Install the service on a worker

The agent install and update ( `rigcontrol_agent/install.sh` ) write the scheduler program and `rigcontrol_scheduler.service` on every worker. The service is **not enabled and not started** there, **Save and start scheduler** in the Scheduler tab does that when you send a schedule ( or `sudo systemctl enable --now rigcontrol_scheduler.service` on the worker ).

**Install service** in the Scheduler tab writes just the service on the workers in Apply to, without a full agent update ( also not enabled or started, a service that is already running is restarted to load the new program ). The same command on a worker:

```bash
f=$(mktemp) && curl -fsSL "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/ubuntu/rigcontrol_scheduler.sh" -o "$f" \
  && echo "$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2=="rigcontrol_agent/ubuntu/rigcontrol_scheduler.sh" {print $1}')  $f" | sha256sum -c - \
  && sudo bash "$f"; rc=$?; rm -f "$f"; (exit $rc)
```

**Remove service** in the Scheduler tab stops, disables and removes it on the workers in Apply to ( asks first ). The same from the install command: add `--remove` after `bash "$f"`. The schedule file and the state file are kept.

## Using the tab

* **Apply to** picks the workers ( on Workers it uses the workers selected in the main list ), **Load from worker** shows the schedule saved on one worker.
* **Scheduler Name**, **Save**, **Delete** and the list under the toolbar keep named schedules ( the Apply to workers and all the rows ) on the dashboard server, in `rigcontrol_config.json` under `scheduler_profiles`. Click an entry to load it into the editor. The list shows the flightsheet, slot, start, stop and days of every row ( several rows are joined with | ). A saved schedule is only stored on the server, it is not on a worker until you **Send it !**. The same name overwrites. Overlapping rows can't be saved.
* Each row: on / off, a flightsheet, start, stop, days and the slot ( cpu, gpu or aux, taken from the flightsheet ). A flightsheet that writes more than one slot runs all of them.
* A stop time earlier than the start time runs overnight into the next day.
* Rows that overlap in the same slot are marked in red with a warning under the table, and **Send it !** refuses to send until they are fixed. Switched off rows are not checked.
* **Send it !** with **Save only** writes the schedule, the scheduler service is not touched ( a running service picks the change up within about 20 seconds ). **Save and start scheduler** also enables and starts the service.
* A flightsheet is copied to the worker when you Send it !, send again to update saved flightsheets.

## What the service does

* Every 10 seconds it works out which row is active per slot. When one starts it saves the current `/etc/rigcontrol/rig-<slot>.json`, writes the schedule's flightsheet there and restarts the slot's miner service ( `CPU_SERVICE_NAME` / `GPU_SERVICE_NAME` / `AUX_SERVICE_NAME` from `rigcontrol-agent.conf`, else `miner-control_<slot>.service` ).
* When the row ends it writes the saved flightsheet back and restarts the service. If there was no flightsheet before, it is left as it is and a line is logged.
* What is applied is kept in `/var/lib/rigcontrol/scheduler-state.json`, so a reboot inside a window does not apply it twice.
* Log: `journalctl -u rigcontrol_scheduler -f`.
