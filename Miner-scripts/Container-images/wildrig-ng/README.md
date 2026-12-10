# wildrig-ng container image ( OctaSpace idle job, NVIDIA )

[Main README](../../../README.md)

An image with wildrig-ng for a custom [OctaSpace idle job](https://docs.octa.space/idle-jobs) ( the platform starts it when the node is idle and stops it when it is rented ).

## Create the image on Docker Hub

Docker Desktop running, a free Docker Hub account ( replace `YOUR_DOCKERHUB_USER` with your Docker Hub user name ). Windows cmd, or a Linux shell ( add `sudo` before `docker` ):

```
mkdir wildrig-ng
cd wildrig-ng
curl -fsSLO https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Container-images/wildrig-ng/Dockerfile
curl -fsSLO https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Container-images/wildrig-ng/entrypoint.sh
docker login -u YOUR_DOCKERHUB_USER
docker build -t YOUR_DOCKERHUB_USER/wildrig-ng:1.0.10 -t YOUR_DOCKERHUB_USER/wildrig-ng:latest .
docker push YOUR_DOCKERHUB_USER/wildrig-ng:1.0.10
docker push YOUR_DOCKERHUB_USER/wildrig-ng:latest
```

`docker login` asks for the password, or an access token ( Docker Hub > Account settings > Personal access tokens, Read & Write ). The repository must be public, the node pulls it without a login. `entrypoint.sh` must keep Unix ( LF ) line endings.

Another wildrig-ng version: add `--build-arg WILDRIG_NG_VERSION=1.0.11` to the build. Another CUDA base: `--build-arg CUDA_IMAGE=nvidia/cuda:12.4.0-runtime-ubuntu22.04`.

## Idle job ( CUBE > Hosting > Idle Jobs > Custom )

| Field | Value |
|---|---|
| Container image | `YOUR_DOCKERHUB_USER/wildrig-ng:1.0.10` |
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

Test it on your own machine first: `docker run --rm --gpus all YOUR_DOCKERHUB_USER/wildrig-ng:1.0.10 --algo ...`.
