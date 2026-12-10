# wildrig-ng container image ( OctaSpace idle job, NVIDIA )

Two builds: this folder is the simple example, the version is fixed when the image is built ( below ). [1](1) is the same image that updates itself to the latest wildrig-ng on every start ( `:1` tag, build steps in its readme ).

An image with wildrig-ng for a custom [OctaSpace idle job](https://docs.octa.space/idle-jobs) ( the platform starts it when the node is idle and stops it when it is rented ).

## Build the fixed version example

Docker Desktop running, in this folder ( `Dockerfile` and `entrypoint.sh` ), replace `YOUR_DOCKERHUB_USER` with your Docker Hub user name:

```
docker login -u YOUR_DOCKERHUB_USER
docker build -t YOUR_DOCKERHUB_USER/wildrig-ng:1.0.10 .
docker push YOUR_DOCKERHUB_USER/wildrig-ng:1.0.10
```

The repository must be public. Another wildrig-ng version: `--build-arg WILDRIG_NG_VERSION=1.0.11`. `entrypoint.sh` must keep Unix ( LF ) line endings.

## Idle job ( CUBE > Hosting > Idle Jobs > Custom )

| Field | Value |
|---|---|
| Container image | `YOUR_DOCKERHUB_USER/wildrig-ng:1.0.10` ( or `:1` from the [1](1) folder ) |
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

## Inspect any Docker Hub image ( entrypoint, command, variables )

Replace `octaspace/wildrig-multi:latest` with the image, Linux ( without `sudo` in Windows cmd ):

```
sudo docker pull octaspace/wildrig-multi:latest
sudo docker inspect octaspace/wildrig-multi:latest --format '{{json .Config.Entrypoint}} {{json .Config.Cmd}} {{json .Config.Env}}'
sudo docker run --rm --entrypoint cat octaspace/wildrig-multi:latest /entrypoint.sh
```

The first line of output is the entrypoint, then the default command and the environment variables. The last command prints the entrypoint script itself, when the entrypoint is `/entrypoint.sh`. In Windows cmd use double quotes around the `--format` text: `--format "{{json .Config.Entrypoint}} {{json .Config.Cmd}} {{json .Config.Env}}"`.
