# bzminer container image ( OctaSpace idle job, NVIDIA / AMD / Intel )

> **Not tested.** This image was built from the wildrig-multi example and has not been run as an OctaSpace idle job.

[Main README](../../../README.md)

An image with bzminer and the GPU runtimes it needs for a custom [OctaSpace idle job](https://docs.octa.space/idle-jobs) ( the platform starts it when the node is idle and stops it when it is rented ). Based on the bzminer docker package, changed so the container updates itself to the latest bzminer on every start. [DOCKER.md](DOCKER.md) is the bzminer image documentation ( GPU flags per vendor, config, dashboard ). `%WORKER_NAME%` in the Command is replaced with the node's hostname ( or the `WORKER_NAME` environment variable if set ), so the same job and wallet setup works on every node and each node mines under its own worker name.

On every start `entrypoint.sh` looks up the latest release on GitHub and, when it differs from the installed one, downloads it and extracts it with `--strip-components=1`. If the lookup or download fails it runs the version already in the image ( v100.94, the `BZMINER_VERSION` build argument ).

## Create the image on Docker Hub

On an Ubuntu machine with Docker installed, a free Docker Hub account ( replace `YOUR_DOCKERHUB_USER` with your Docker Hub user name ):

```
mkdir bzminer-image
cd bzminer-image
curl -fsSLO https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Container-images/bzminer/Dockerfile
curl -fsSLO https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Container-images/bzminer/entrypoint.sh
curl -fsSLO https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Container-images/bzminer/DOCKER.md
sudo docker login -u YOUR_DOCKERHUB_USER
sudo docker build -t YOUR_DOCKERHUB_USER/bzminer:latest .
sudo docker push YOUR_DOCKERHUB_USER/bzminer:latest
```

`sudo docker login` asks for the password, or an access token ( Docker Hub > Account settings > Personal access tokens, Read & Write ). The repository must be public, the node pulls it without a login. `entrypoint.sh` must keep Unix ( LF ) line endings.

Another bzminer version baked in: `--build-arg BZMINER_VERSION=v100.95`. Run it again with the same tag to replace the image; the node keeps its local copy, so disable and enable the idle job or run `sudo docker pull YOUR_DOCKERHUB_USER/bzminer:latest` on the node.

## Idle job ( CUBE > Hosting > Idle Jobs > Custom )

| Field | Value |
|---|---|
| Container image | `YOUR_DOCKERHUB_USER/bzminer:latest` |
| Command | the bzminer arguments, e.g. `-a pearl -o stratum+tcp://pool:port -w WALLET.WORKER` |
| Port publishing | `4014` to `4014`, bzminer's API port. Without it the dashboard shows no stats |
| Network Host | on, as in the wildrig-ng job that works ( not tried with bzminer ) |
| Privileged | only for overclocking, MSR tuning and huge pages, see [DOCKER.md](DOCKER.md) |

Example Command ( replace `pool:port` and `WALLET` ), `%WORKER_NAME%` is the hostname:

```
-a pearl -o stratum+tcp://pool:port -w WALLET.%WORKER_NAME%
```

`%WORKER_NAME%` in the Command is replaced with the worker name: the `WORKER_NAME` environment variable if set, otherwise the container's hostname. The start log shows it ( `[bzminer] %WORKER_NAME% = <name>` ). A container's hostname is its own id unless the platform shares the host's hostname, so check that line on the node and set `WORKER_NAME` as an environment variable if it is not the name you want.

The agent on the node reads the miner API on port 4014, so that port has to be added to **Port publishing** for the dashboard to show stats. If the stats stay empty, add `--set http_address=0.0.0.0` to the Command ( see the dashboard section of [DOCKER.md](DOCKER.md) ). Arguments starting with `-` go straight to bzminer. With no command it runs `/data/config.txt` if there is one.

| Variable | Description |
|---|---|
| `BZMINER_VERSION` | run this version instead of the latest ( e.g. `v100.94` ) |
| `WORKER_NAME` | the name used for `%WORKER_NAME%`, default the container's hostname |
| `BZMINER_UPDATE` | `0` = no version check or download, run what is in the image |

The start log shows each step ( **Show Logs** of the job ):

```
[bzminer] checking github version...
[bzminer] github reports version v100.95
[bzminer] installing v100.95 ( installed: v100.94 )
[bzminer] downloading https://github.com/bzminer/bzminer/releases/download/v100.95/bzminer_v100.95_linux.tar.gz
[bzminer] extracting to /opt/bzminer ( --strip-components=1 )
[bzminer] installed v100.95
```

An update lives in the container's writable layer, so a new container ( a restarted idle job ) downloads it again; rebuild the image to bake a newer version in.

Test it on your own machine first: `sudo docker run --rm --gpus all YOUR_DOCKERHUB_USER/bzminer:latest -a ...`.

How to look at another image's entrypoint and variables: see the [wildrig-ng image readme](../wildrig-ng/README.md#inspect-any-docker-hub-image--entrypoint-command-variables-).
