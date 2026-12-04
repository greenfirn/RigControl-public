# signed commands ( optional )

the next step after [require certificates](../README.md#6-require-certificates) and the [advanced TLS guide](mosquitto-tls-advanced.md). TLS and client certificates prove who is connected to the broker, they do not prove who wrote a command. with signed commands the dashboard server signs every command it sends with a private Ed25519 key that only it holds, and a worker only runs a command whose signature checks out. a stolen MQTT login, or someone on the broker, can no longer make a worker run a command.

what the worker checks for each command (when it has the public key):

* the signature matches the rig name, the command id and the command, so nothing in it can be changed
* the command is signed for this worker, so a command for one worker cannot be sent to another
* the command id is newer than the last command the worker ran, so an old command cannot be replayed (the ids contain the time in milliseconds)

two topics carry signatures: the command topic (`rigcontrol/<worker>/cmd`) and the server topic (`rigcontrol/<worker>/server`), the one topic for everything the server sends that is not a command. a server message is `{id, type, settings, rig, sig}`, for now the only type is `stats_control` (stats history on / off, sample interval, days kept), later settings go through the same topic and the same check. the signature covers the rig, the id, the type and the settings, and the id has to be newer than the last server message the agent applied (that last id is kept in memory only, so an agent restart forgets it).

the old `stats_control` topic is gone: the server no longer sends it and the Ubuntu agent no longer listens on it. the Windows agent only knows the old topic, so stats settings from the dashboard do not reach Windows workers until that agent is updated.

the `all` topics: the worker only listens on `rigcontrol/all/cmd` (for `refresh` only, any other command sent there is ignored, so a broadcast can never run a command) and `rigcontrol/all/check` (the offline ping). there are no `all` topics for stats settings, stats requests or server messages, so every change to a worker goes to its own topic and is signed for that worker.

what is not covered: the `refresh` message is not signed (it only asks the worker to report its stats), stats history requests are not signed (they only read the worker's own stats history), and the Send Cmd window still runs any shell command, signing proves it came from your dashboard, it does not limit what the command does. the Pi agent (`rasp`) and the Windows agent do not check signatures yet, they run the commands as before, so do not turn on `COMMAND_SIGN_REQUIRE` for them.

## 1. update the workers first

the workers need to understand the signature before the server sends one. update the Ubuntu agents (from the dashboard: the orange update agent button, or [update an installed agent](../../rigcontrol_agent/README.md#1-install-the-agent)). the update installs the python package `cryptography` in the agent's environment.

## 2. update the server

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh | sudo bash -s -- --update --all
```

`--all` is needed this once: it brings the new `requirements.txt` (with `cryptography`) and rebuilds the server container.

## 3. create the signing key

run on the dashboard server:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/command-signing-keys.sh | sudo bash
```

it creates `mosquitto/config/certs/command-signing.key` in the install folder (the private key, never copy it to a worker) and prints the finished command for the workers:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/command-signing-set.sh | sudo bash -s -- --key PASTE_KEY
```

the server starts signing as soon as the key exists, no restart. workers that do not have the public key yet just run the commands as before. print the command again with `... | sudo bash -s -- --show`.

## 4. give the workers the public key

send the command the script printed to the selected workers with send cmd, including the agent on the server itself. it looks like:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/command-signing-set.sh | sudo bash -s -- --key PASTE_KEY
```

it sets `COMMAND_SIGN_PUBKEY` in `/etc/rigcontrol/rigcontrol-agent.conf`. the agent reads the conf for every command, no restart needed. from now on a worker with the key refuses a signed command that does not verify, and still accepts unsigned ones.

## 5. test, then enforce

send a harmless command (for example `date`) to a worker, it should run. then turn on enforcing on that worker:

```
curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/command-signing-set.sh | sudo bash -s -- --require
```

with `COMMAND_SIGN_REQUIRE=1` the worker only runs commands with a valid signature (`refresh` excepted). send `date` again, it must still run. when every worker works, turn it on everywhere.

a refused server message is only written to the worker's log (`Server message REJECTED`, same reasons). a refused command is acknowledged and answered with return code 126 and the reason, so it shows in the Send Cmd output, and the worker's log has `Command REJECTED`. the reasons:

* `unsigned command, COMMAND_SIGN_REQUIRE is on`: the server has no signing key yet, or the command came from somewhere else
* `bad signature`: the key or the command is different, usually the worker has the public key of an old key
* `command is signed for ... not for this worker`
* `older than the last command`: the command id is not newer than the last one. this also happens when the server clock was wrong and has been corrected. delete `/var/lib/rigcontrol/last_cmd_id` on the worker to reset it
* `the python package cryptography is not installed`: run the agent update on that worker

## the key

keep a copy of `command-signing.key` somewhere safe. to replace it run ``... | sudo bash -s -- --new` on the key script` (the old key is kept as `.bak-<date>`), then give every worker the new public key, until then they refuse the commands (when enforcing). to stop signing, move the key file away, and send `--optional` to the workers.

the Windows dashboard server signs too: install `cryptography` (it is in `requirements.txt`) and set the environment variable `COMMAND_SIGN_KEY_FILE` to the path of the key file.
