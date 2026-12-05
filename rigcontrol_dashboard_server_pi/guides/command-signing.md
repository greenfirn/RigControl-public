# signed commands ( optional )

the next step after [require certificates](../README.md#6-require-certificates) and the [advanced TLS guide](mosquitto-tls-advanced.md). TLS and client certificates prove who is connected to the broker, they do not prove who wrote a command. with signed commands the dashboard server signs every command it sends with a private Ed25519 key that only it holds, and a worker only runs a command whose signature checks out. a stolen MQTT login, or someone on the broker, can no longer make a worker run a command.

everything the server sends to a worker is signed: commands, settings (the `server` topic), `refresh`, `check` (the offline ping) and stats history requests. what the worker checks for each message (when it has the public key):

* the signature matches the rig name, the message id and the message itself, so nothing in it can be changed
* the message is signed for this worker, or for `all` when it came on a broadcast topic (`rigcontrol/all/cmd`, `rigcontrol/all/check`), so a message for one worker cannot be sent to another
* the message id is newer than the last one of the same kind the worker accepted, so an old message cannot be replayed (the ids contain the time in milliseconds). commands keep their last id on disk, the other kinds in memory, so an agent restart forgets them

the topics: `rigcontrol/<worker>/cmd` (commands and refresh), `rigcontrol/all/cmd` (refresh only, any other command sent there is ignored, so a broadcast can never run a command), `rigcontrol/<worker>/check` and `rigcontrol/all/check`, `rigcontrol/<worker>/stats_request` and `rigcontrol/<worker>/server`, the one topic for settings. a server message is `{id, type, settings, rig, sig}`, for now the only type is `stats_control` (stats history on / off, sample interval, days kept), later settings go through the same topic and the same check.

the old `stats_control` topic is gone: the server no longer sends it and the Ubuntu agent no longer listens on it. the Windows agent needs the updated `rigcontrol_agent_win.py` to receive stats settings on the `server` topic.

the Send Cmd window still runs any shell command, signing proves it came from your dashboard, it does not limit what the command does. the Pi agent (`rasp`) does not check signatures yet, it runs the commands as before, so do not turn on `COMMAND_SIGN_REQUIRE` for it. the Windows agent checks signatures after its update, see [Windows worker - signed commands](../../rigcontrol_agent/README.md#windows-worker---signed-commands).

with `COMMAND_SIGN_REQUIRE=1` a worker refuses every unsigned message, also `refresh` and `check`. if the server stops signing (the key file is moved away), the workers stop answering and show offline, put the key back, or run the `--optional` command on each worker over ssh (it cannot be sent from the dashboard while the server is not signing). the log only shows a refused `refresh` / `check` once a minute.

## 1. update the workers first

the workers need to understand the signature before the server sends one. update the Ubuntu agents (from the dashboard: the orange update agent button, or [update an installed agent](../../rigcontrol_agent/README.md#1-install-the-agent)). the update installs the python package `cryptography` in the agent's environment.

## 2. update the server

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh | sudo bash -s -- --update --all
```

`--all` is needed this once: it brings the new `requirements.txt` (with `cryptography`) and rebuilds the server container.

## 3. create the signing key

run on the dashboard server, use the command it prints to set the public key on the workers:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/command-signing-keys.sh | sudo bash
```

the private key (`mosquitto/config/certs/command-signing.key`) never leaves the server. print the command again with `... | sudo bash -s -- --show`.

## 4. test, then enforce

with Send Cmd on one worker:

1. send `date`, it should run
2. send this, it makes the worker refuse unsigned messages:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/command-signing-set.sh | sudo bash -s -- --require
```

3. send `date` again, it must still run

when it works, do step 2 on all the workers. to go back, use `--optional` instead of `--require`.

a refused server message is only written to the worker's log (`Server message REJECTED`, same reasons). a refused command is acknowledged and answered with return code 126 and the reason, so it shows in the Send Cmd output, and the worker's log has `Command REJECTED`. the reasons:

* `unsigned command, COMMAND_SIGN_REQUIRE is on`: the server has no signing key yet, or the command came from somewhere else
* `bad signature`: the key or the command is different, usually the worker has the public key of an old key
* `command is signed for ... not for this worker`
* `older than the last command`: the command id is not newer than the last one. this also happens when the server clock was wrong and has been corrected. delete `/var/lib/rigcontrol/last_cmd_id` on the worker to reset it
* `the python package cryptography is not installed`: run the agent update on that worker

## the key

keep a copy of `command-signing.key` somewhere safe. to replace it run ``... | sudo bash -s -- --new` on the key script` (the old key is kept as `.bak-<date>`), then give every worker the new public key, until then they refuse the commands (when enforcing). to stop signing, move the key file away, and send `--optional` to the workers.

the Windows dashboard server signs too: install `cryptography` (it is in `requirements.txt`) and set the environment variable `COMMAND_SIGN_KEY_FILE` to the path of the key file.
