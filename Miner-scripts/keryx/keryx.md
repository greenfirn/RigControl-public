[Miner-scripts](../README.md)

# Keryx

## keryx-miner

version change overwrites any files in miner folder '/opt/miners/custom/keryx-miner/current'

save escrow file/models/etc outside of current:

```
--models-dir /opt/miners/models --escrow-cert-file /opt/miners/escrow.cert --escrow-key-file /opt/miners/escrow.key --escrow-state-file /opt/miners/escrow_state.json
```

copy/move models before updating

```
sudo systemctl stop miner-control_gpu.service
sudo mv -v /opt/miners/custom/keryx-miner/current/models /opt/miners/
sudo systemctl start miner-control_gpu.service
```

add to args/cmd to save escrow file outside of current:

```
--escrow-key-file /opt/miners/escrow.key
```

## keryxd logs

Sums the "via submit block" numbers:

```
grep -oP '\d+(?=\s+via\s+submit\s+blocks?)' /run/rigcontrol/aux_miner.log | awk '{s+=$1} END {print s+0}'
```

all accepted blocks including relayed:

```
grep -oP '(?<=Accepted\s)\d+(?=\s+blocks?)' /run/rigcontrol/aux_miner.log | awk '{s+=$1} END {print s+0}'
```

## with screen session and logs

best for keryx-miner with screen session and logs:

- [miner-control.sh](../Miner-control/miner-control.sh) ( `SCREEN_SESSION=true` )

## moving an existing install to the custom folder

redesigned install paths... use binary short names

```
sudo mkdir -p /opt/miners/custom
sudo cp -a /opt/miners/keryx-miner /opt/miners/custom/keryx-miner
```

## agent settings ( keryxd node, keryx miner api )

[rigcontrol-agent-local.sh](../../rigcontrol_agent/ubuntu/rigcontrol-agent-local.sh)... keryxd node: aux service name,binary location,log,log type

```
AUX_SERVICE_NAME=keryxd.service
CUSTOM_MINER_BIN_AUX=/opt/miners/keryx-node/keryxd
KERYXD_LOG_PATH=/run/rigcontrol/aux_miner.log
KERYXD_LOG_STYLE=blocks
```

the keryx-miner api ( host 127.0.0.1, port 3338, `--api-bind`, and the install link ) is in the `keryx-miner` known miner template ( Settings > Server > Templates ), the flightsheet carries it to the worker, so the two `KERYX_MINER_*` api lines below are only needed to override it.

[rigcontrol-agent-local.sh](../../rigcontrol_agent/ubuntu/rigcontrol-agent-local.sh)... KERYX_MINER_API

```
KERYX_MINER_API_HOST=127.0.0.1
KERYX_MINER_API_PORT=3338
KERYX_MINER_SUPR_API_HOST=127.0.0.1
KERYX_MINER_SUPR_API_PORT=3338
```

## files

- [keryx-miner.service.sh](keryx-miner.service.sh)
- [keryx-miner-update.sh](keryx-miner-update.sh)
- [keryx-miner-update.txt](keryx-miner-update.txt)
- [keryx-miner --help.txt](keryx-miner%20--help.txt)
- [keryx-node-update.sh](keryx-node-update.sh)
- [keryxd.service.txt](keryxd.service.txt)
- [keryxd.service-log-output.txt](keryxd.service-log-output.txt)
