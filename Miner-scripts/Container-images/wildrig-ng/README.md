# wildrig-ng container image ( OctaSpace idle job, NVIDIA )

[Main README](../../../README.md)

An image with wildrig-ng for a custom [OctaSpace idle job](https://docs.octa.space/idle-jobs) ( the platform starts it when the node is idle and stops it when it is rented ). `%WORKER_NAME%` in the Command is replaced with the node's hostname ( or the `WORKER_NAME` environment variable if set ), so the same job and wallet setup works on every node and each node mines under its own worker name.

The `latest` tag always runs the newest wildrig-ng: on every start `entrypoint.sh` looks up the latest release on GitHub and, when it differs from the installed one, downloads it and extracts it with `--strip-components=1`. If the lookup or download fails it runs the version already in the image ( 1.0.10, the `WILDRIG_NG_VERSION` build argument ).

## Create the image on Docker Hub

On an Ubuntu machine with Docker installed, a free Docker Hub account ( replace `YOUR_DOCKERHUB_USER` with your Docker Hub user name ):

```
mkdir wildrig-ng-image
cd wildrig-ng-image
curl -fsSLO https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Container-images/wildrig-ng/Dockerfile
curl -fsSLO https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Container-images/wildrig-ng/entrypoint.sh
sudo docker login -u YOUR_DOCKERHUB_USER
sudo docker build -t YOUR_DOCKERHUB_USER/wildrig-ng:latest .
sudo docker push YOUR_DOCKERHUB_USER/wildrig-ng:latest
```

`sudo docker login` asks for the password, or an access token ( Docker Hub > Account settings > Personal access tokens, Read & Write ). The repository must be public, the node pulls it without a login. `entrypoint.sh` must keep Unix ( LF ) line endings.

Another CUDA base: `--build-arg CUDA_IMAGE=nvidia/cuda:12.4.0-runtime-ubuntu22.04`. Another wildrig-ng version baked in: `--build-arg WILDRIG_NG_VERSION=1.0.11`. Run the commands again with the same tag to replace the image; the node keeps its local copy, so disable and enable the idle job or run `sudo docker pull YOUR_DOCKERHUB_USER/wildrig-ng:latest` on the node.

## Idle job ( CUBE > Hosting > Idle Jobs > Custom )

| Field | Value |
|---|---|
| Container image | `YOUR_DOCKERHUB_USER/wildrig-ng:latest` |
| Command | the miner arguments, e.g. `--algo pearlhash --url stratum+ssl://pearl-us-1.pearlhash.io:9443 --user WALLET.%WORKER_NAME%` |
| Port publishing | `4000` to `4000`, the miner API port. Without it the dashboard shows no stats |
| Network Host | on |
| Privileged | on, needed for the GPU clock settings in the Command ( `--gpu-core-clock` ... ) |

Example Command, pearlhash with an overclock on an RTX 5070 Ti ( replace `WALLET`, tune the clocks for your card ), `%WORKER_NAME%` is the hostname:

```
--ui-plain --algo pearlhash --url stratum+ssl://pearl-us-1.pearlhash.io:9443 --user WALLET.%WORKER_NAME% --gpu-reset-oc --gpu-delay-oc 5 --gpu-core-clock 2860 --gpu-core-offset 499 --gpu-memory-clock 405 --api-port 4000
```

`--gpu-reset-oc` starts from default clocks, `--gpu-delay-oc 5` delays applying the core offset and the core voltage ( `--gpu-vddc`, `--gpu-vddc-offset` ) until 5 seconds after start, `--gpu-core-clock` and `--gpu-memory-clock` lock the clocks ( MHz ), `--gpu-core-offset` is the core offset ( MHz ). The GPU clock settings need **Privileged**.

Example Command, pearlhash on an RTX 4070 Ti SUPER, with `%WORKER_NAME%` as the worker name ( replace `WALLET` ):

```
--ui-plain --algo pearlhash --url stratum+ssl://pearl-us-1.pearlhash.io:9443 --user WALLET.%WORKER_NAME% --gpu-reset-oc --gpu-delay-oc 5 --gpu-core-clock 2580 --gpu-core-offset 150 --gpu-memory-clock 405 --api-port 4000
```

`--ui-plain` is plain console output ( no status panel ), which reads better in the job's **Show Logs**.

`%WORKER_NAME%` in the Command ( and in `WALLET`, `WORKER`, `EXTRA` ) is replaced with the worker name: the `WORKER_NAME` environment variable if set, otherwise the container's hostname. The start log shows it ( `[wildrig-ng] %WORKER_NAME% = <name>` ). A container's hostname is its own id unless the platform shares the host's hostname, so check that line on the node and set `WORKER_NAME` as an environment variable if it is not the name you want.

The agent on the node reads the miner API on the API port ( `--api-port 4000` in the Command, or `API_PORT=4000` ), so that port has to be added to **Port publishing** for the dashboard to show stats.

The command can be left empty and set with environment variables instead:

| Variable | Description |
|---|---|
| `ALGO`, `POOL`, `WALLET` | required without a command |
| `WORKER` | added to the wallet as `WALLET.WORKER` |
| `PASS` | pool password, default `x` |
| `EXTRA` | extra miner arguments |
| `API_PORT` | adds `--api-port` ( with a command or without ) |
| `WILDRIG_NG_VERSION` | run this version instead of the latest |
| `WILDRIG_NG_UPDATE` | `0` = no version check or download, run what is in the image |

`ALGO`, `POOL`, `WALLET` and `WORKER` are the same variable names as `octaspace/wildrig-multi` ( entrypoint `/entrypoint.sh`, no default command, NVIDIA CUDA runtime base ), so a job set up for that image only needs the image name changed.

The start log shows each step ( **Show Logs** of the job ):

```
[wildrig-ng] checking github version...
[wildrig-ng] github reports version 1.0.11
[wildrig-ng] installing 1.0.11 ( installed: 1.0.10 )
[wildrig-ng] downloading https://github.com/andru-kun/wildrig-ng/releases/download/1.0.11/wildrig-ng-linux-1.0.11.tar.gz
[wildrig-ng] extracting to /opt/wildrig-ng ( --strip-components=1 )
[wildrig-ng] installed 1.0.11
```

An update lives in the container's writable layer, so a new container ( a restarted idle job ) downloads it again; rebuild the image to bake a newer version in.

Test it on your own machine first: `sudo docker run --rm --gpus all YOUR_DOCKERHUB_USER/wildrig-ng:latest --algo ...`.

## Inspect any Docker Hub image ( entrypoint, command, variables )

Replace `octaspace/wildrig-multi:latest` with the image, Linux ( without `sudo` in Windows cmd ):

```
sudo docker pull octaspace/wildrig-multi:latest
sudo docker inspect octaspace/wildrig-multi:latest --format '{{json .Config.Entrypoint}} {{json .Config.Cmd}} {{json .Config.Env}}'
sudo docker run --rm --entrypoint cat octaspace/wildrig-multi:latest /entrypoint.sh
```

The first line of output is the entrypoint, then the default command and the environment variables. The last command prints the entrypoint script itself, when the entrypoint is `/entrypoint.sh`. In Windows cmd use double quotes around the `--format` text: `--format "{{json .Config.Entrypoint}} {{json .Config.Cmd}} {{json .Config.Env}}"`.

## Miner log example

`%WORKER_NAME%` in the Command replaced with the host name, in the miner log of the idle job:

![wildrig-ng-worker-name](/images/wildrig-ng-worker-name.png)
