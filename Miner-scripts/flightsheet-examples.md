# Flightsheet examples

Note: copy the json ( the part between the `EOF2` lines ) into the raw content of an empty flightsheet in the dashboard, then replace the masked values with your own pools, wallet, etc.

* [CPU, template miner, no thread settings in the command](#cpu-template-miner--rabid-miner-cpu-)
* [CPU, template miner, threads and affinity](#cpu-template-miner-with-threads-and-affinity)

Flightsheets sent from the dashboard ( Send-Cmd ) as a script. Wallets and pools are masked: replace `WALLET`, `POOL_EAST` and `POOL_WEST` with your own, and `APPLY_TO` with your worker names.

## CPU, template miner ( `rabid-miner-cpu` )

CPU flightsheet for the template miner `rabid-miner-cpu`, ZMR ( `rx/zecnero2` ), two pool urls ( east and west ).

```bash
# APPLY_TO=worker-1,worker-2
tee /etc/rigcontrol/rig-cpu.json > /dev/null <<'EOF2'
{
  "flightsheetID": "cpu-zecnero-no-threads-rabid-n1-868560",
  "items": [
    {
      "coin": "ZMR",
      "pool_ssl": false,
      "miner": "custom",
      "pool": "POOL",
      "reset_oc": "false",
      "apply_oc": "false",
      "disable": "false",
      "enable": "false",
      "restart": "true",
      "pool_urls": [
        "POOL_EAST:9033",
        "POOL_WEST:9033"
      ],
      "miner_config": {
        "url": "%URL%",
        "algo": "rx/zecnero2",
        "pass": "",
        "template": "%WAL%.%WORKER_NAME%",
        "wallet_address": "WALLET",
        "miner": "rabid-miner-cpu",
        "install_url": "https://gitlab.com/api/v4/projects/81073769/packages/generic/rabid-miner-cpu/v6.27.3-rabid/rabid-miner-cpu-6.27.3-rabid-linux-static-x64.tar.gz",
        "tpl_args": "-t %CPU_THREADS% %CPU_AFFINITY%",
        "tpl_miner": "rabid-miner-cpu",
        "install_sha256_url": "https://gitlab.com/api/v4/projects/81073769/packages/generic/rabid-miner-cpu/v6.27.3-rabid/rabid-miner-cpu-6.27.3-rabid-linux-static-x64.tar.gz.sha256"
      },
      "miner_alt": "rabid-miner-cpu",
      "api_host": "127.0.0.1",
      "api_port": 18080,
      "miner_command": "-a rx/zecnero2 -o POOL_EAST:9033 -u WALLET.%WORKER_NAME% -o POOL_WEST:9033 -u WALLET.%WORKER_NAME% --http-host=127.0.0.1 --http-port=18080"
    }
  ]
}
EOF2
sudo systemctl restart "${CPU_SERVICE_NAME:-miner-control_cpu.service}"
```

Notes:

* `tee ... rig-cpu.json` writes the flightsheet the CPU service reads, then the service is restarted to start the new one. The heredoc end marker is `EOF2` here so it does not clash with this page; any marker works if it matches.
* `tpl_miner` / `miner_alt` select the template miner, `tpl_args` are its arguments ( `%CPU_THREADS%` and `%CPU_AFFINITY%` are filled in from the worker's CPU settings, so no thread count is hard coded ).
* `miner_command` is the argument line the launcher runs. `%WORKER_NAME%` is replaced with the worker's name.
* `install_url` is the miner download, `install_sha256_url` its checksum file.
* `api_host` / `api_port` must match the `--http-host` / `--http-port` in `miner_command` so the dashboard can read the miner stats.

## CPU, template miner with threads and affinity

Same miner and pools, but the thread count and affinity are part of the command: `-t %CPU_THREADS% %CPU_AFFINITY%` is in `miner_command` and `user_config`, and the values come from the worker's CPU settings. Different workers can run different thread counts with the same flightsheet.

```bash
# APPLY_TO=worker-1,worker-2,worker-3
tee /etc/rigcontrol/rig-cpu.json > /dev/null <<'EOF2'
{
  "flightsheetID": "cpu-zecnero-threads-rabid-n1-580582",
  "items": [
    {
      "coin": "ZMR",
      "pool_ssl": false,
      "miner": "custom",
      "pool": "POOL",
      "reset_oc": "false",
      "apply_oc": "false",
      "disable": "false",
      "enable": "false",
      "restart": "true",
      "pool_urls": [
        "POOL_EAST:9033",
        "POOL_WEST:9033"
      ],
      "miner_config": {
        "url": "%URL%",
        "algo": "rx/zecnero2",
        "pass": "",
        "template": "%WAL%.%WORKER_NAME%",
        "wallet_address": "WALLET",
        "miner": "rabid-miner-cpu",
        "install_url": "https://gitlab.com/api/v4/projects/81073769/packages/generic/rabid-miner-cpu/v6.27.3-rabid/rabid-miner-cpu-6.27.3-rabid-linux-static-x64.tar.gz",
        "user_config": "-t %CPU_THREADS% %CPU_AFFINITY%",
        "tpl_args": "-t %CPU_THREADS% %CPU_AFFINITY%",
        "tpl_miner": "rabid-miner-cpu",
        "install_sha256_url": "https://gitlab.com/api/v4/projects/81073769/packages/generic/rabid-miner-cpu/v6.27.3-rabid/rabid-miner-cpu-6.27.3-rabid-linux-static-x64.tar.gz.sha256"
      },
      "miner_alt": "rabid-miner-cpu",
      "api_host": "127.0.0.1",
      "api_port": "18080",
      "miner_command": "-a rx/zecnero2 -o POOL_EAST:9033 -u WALLET.%WORKER_NAME% -o POOL_WEST:9033 -u WALLET.%WORKER_NAME% -t %CPU_THREADS% %CPU_AFFINITY% --http-host=127.0.0.1 --http-port=18080"
    }
  ]
}
EOF2
sudo systemctl restart "${CPU_SERVICE_NAME:-miner-control_cpu.service}"
```
