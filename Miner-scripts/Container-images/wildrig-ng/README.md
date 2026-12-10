# wildrig-ng container image ( OctaSpace idle job, NVIDIA )

[Main README](../../../README.md)

An image with wildrig-ng for a custom [OctaSpace idle job](https://docs.octa.space/idle-jobs) ( the platform starts it when the node is idle and stops it when it is rented ).

## Build and push

```
docker build -t crossedwires/wildrig-ng:1.0.10 .
docker push crossedwires/wildrig-ng:1.0.10
```

Another version: `--build-arg WILDRIG_NG_VERSION=1.0.11`. Another CUDA base: `--build-arg CUDA_IMAGE=nvidia/cuda:12.8.1-runtime-ubuntu22.04`.

## Idle job ( CUBE > Hosting > Idle Jobs > Custom )

| Field | Value |
|---|---|
| Container image | `crossedwires/wildrig-ng:1.0.10` |
| Command | the miner arguments, e.g. `--algo pearlhash --url stratum+ssl://pearl-us-1.pearlhash.io:9443 --user WALLET.WORKER` |
| Network Host | on, to reach the miner API from the host ( the agent reads it ) |

The command can be left empty and set with environment variables instead:

| Variable | Description |
|---|---|
| `ALGO`, `POOL`, `WALLET` | required without a command |
| `WORKER` | added to the wallet as `WALLET.WORKER` |
| `PASS` | pool password, default `x` |
| `EXTRA` | extra miner arguments |
| `API_PORT` | adds `--api-port` ( with a command or without ) |

`ALGO`, `POOL`, `WALLET` and `WORKER` are the same variable names as `octaspace/wildrig-multi` ( entrypoint `/entrypoint.sh`, no default command, NVIDIA CUDA runtime base ), so a job set up for that image only needs the image name changed.

Test it on your own machine first: `docker run --rm --gpus all crossedwires/wildrig-ng:1.0.10 --algo ...`.
