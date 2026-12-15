# xmrig-rabid container image ( Rabid CPU miner, xmrig fork )

[Main README](../../../README.md)

An image for the Rabid CPU miner ( an xmrig fork, `rabid-miner-cpu` 6.27.3-rabid, [releases on GitLab](https://gitlab.com/rabidmining/xmrig-rabid/-/releases) ) for a custom [OctaSpace idle job](https://docs.octa.space/idle-jobs) ( the platform starts it when the node is idle and stops it when it is rented ). CPU mining only. `%WORKER_NAME%` in the Command is replaced with the node's hostname ( or the `WORKER_NAME` environment variable if set ), so the same job and wallet setup works on every node and each node mines under its own worker name.

The image is `octaspace/xmrig-cuda:1` ( or a small base, see below ) with a new `entrypoint.sh`. The miner is not baked into the image: on start `entrypoint.sh` downloads the tarball from `MINER_URL`, unpacks it, keeps the largest executable named `xmrig*` or `rabid*` as the miner and runs it. If the miner exits it is started again after `RESTART_DELAY` seconds. A download that is already there from the same `MINER_URL` is reused.

## Create the image on Docker Hub

On an Ubuntu machine with Docker installed, a free Docker Hub account ( replace `YOUR_DOCKERHUB_USER` with your Docker Hub user name ):

```
mkdir xmrig-rabid-image
cd xmrig-rabid-image
curl -fsSLO https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Container-images/xmrig-rabid/Dockerfile
curl -fsSLO https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Container-images/xmrig-rabid/entrypoint.sh
sudo docker login -u YOUR_DOCKERHUB_USER
sudo docker build -t YOUR_DOCKERHUB_USER/xmrig-rabid:6.27.3 .
sudo docker push YOUR_DOCKERHUB_USER/xmrig-rabid:6.27.3
```

`sudo docker login` asks for the password, or an access token ( Docker Hub > Account settings > Personal access tokens, Read & Write ). The repository must be public, the node pulls it without a login. `entrypoint.sh` must keep Unix ( LF ) line endings.

A much smaller image without CUDA ( a CPU miner does not need it ): add `--build-arg BASE=debian:12-slim` to the `sudo docker build` line. Run the commands again with the same tag to replace the image; the node keeps its local copy, so disable and enable the idle job or run `sudo docker pull YOUR_DOCKERHUB_USER/xmrig-rabid:6.27.3` on the node.

## Huge pages ( on the node )

The miner is faster with huge pages and prints a warning without them. They are set on the host, not in the container. The command and what it does are in the [agent README, Recommended, 3. Huge pages](../../../rigcontrol_agent/README.md#3-huge-pages-for-cpu-mining). `HugePages_Total` should print `1280` ( about 2.5 GB of RAM ).

## Idle job ( CUBE > Hosting > Idle Jobs > Custom )

| Field | Value |
|---|---|
| Container image | `YOUR_DOCKERHUB_USER/xmrig-rabid:6.27.3` |
| Command | the miner arguments, see the example below |
| Port publishing | `18080` to `18080`, the miner API port. Without it ( or Network Host ) the dashboard shows no stats |
| Network Host | on, then `--http-host=127.0.0.1` reaches the agent on the node |

Example Command, `rx/zecnero2` with 23 threads and the miner API for the dashboard agent ( replace `host:port` and `WALLET` ), `%WORKER_NAME%` is the hostname:

```
-a rx/zecnero2 -o host:port -u WALLET.%WORKER_NAME% -p x -t 23 --http-host=127.0.0.1 --http-port=18080
```

`-t 23` is the number of threads ( the node's threads minus one is a good start ), `--http-host` and `--http-port` start the miner API the agent reads ( see below ).

The Command can be left empty and set with environment variables instead ( replace `host:port` and `WALLET` ):

| Variable | Value |
|---|---|
| `ALGO` | `rx/zecnero2` |
| `POOL` | `host:port` |
| `WALLET` | `WALLET` |
| `WORKER` | the worker name, added to the wallet as `WALLET.WORKER` |
| `API_PORT` | `18080` |

The miner API needs its flags: `API_PORT` above adds `--http-host 127.0.0.1 --http-port 18080` to the miner, xmrig then answers on `127.0.0.1:18080`, the port the agent reads for a CPU xmrig ( with the Network Host option on; without it set `API_HOST` to `0.0.0.0` and publish the port ). Nothing is added when the Command already has `--http-port`. The agent detects the container by its image name ( `xmrig-rabid` ) and reports it as its own miner, `rabid-miner-cpu`, reading the stats through the same api call as xmrig. A container is not started by a flightsheet, so give the agent the api address in `/etc/rigcontrol/rigcontrol-agent.conf`: `RABID_MINER_CPU_API_HOST=127.0.0.1` and `RABID_MINER_CPU_API_PORT=18080` ( the `API_PORT` of the container, see the agent README, Miner API ports ).

`%WORKER_NAME%` in the Command ( and in `WALLET`, `WORKER`, `FLAGS` ) is replaced with the worker name: the `WORKER_NAME` environment variable if set, otherwise the container's hostname. The start log shows it ( `[xmrig-rabid] %WORKER_NAME% = <name>` ). A container's hostname is its own id unless the platform shares the host's hostname, so check that line on the node and set `WORKER_NAME` as an environment variable if it is not the name you want. Example: `WORKER` = `%WORKER_NAME%`.

## Settings

| Variable | Description |
|---|---|
| `ALGO`, `POOL`, `WALLET` | set all three, or the container's arguments ( the Command ) are passed to the miner instead |
| `WORKER` | optional worker name, added as `WALLET.WORKER` |
| `WORKER_NAME` | what `%WORKER_NAME%` becomes, default the container's hostname |
| `FLAGS` | optional extra miner flags. Don't use `--cuda` or `--no-cpu` |
| `API_PORT`, `API_HOST` | adds `--http-port` and `--http-host` ( host default `127.0.0.1` ), with a Command or without |
| `MINER_URL` | tarball to download, default the Rabid 6.27.3-rabid linux static x64 package |
| `MINER_SHA256` | optional. Refuses a tarball that doesn't match |
| `RESTART_DELAY` | seconds between restarts, default 10 |

The start log shows each step ( **Show Logs** of the job ):

```
[xmrig-rabid] %WORKER_NAME% = 5950x-2-5070ti
[xmrig-rabid] checking the installed miner...
[xmrig-rabid] downloading https://gitlab.com/api/v4/projects/81073769/packages/generic/rabid-miner-cpu/v6.27.3-rabid/rabid-miner-cpu-6.27.3-rabid-linux-static-x64.tar.gz
[xmrig-rabid] SHA-256 ...
[xmrig-rabid] WARN: MINER_SHA256 is not set, this download is not verified
[xmrig-rabid] extracting to /miner/rabid
[xmrig-rabid] installed rabid-miner-cpu as /miner/rabid/xmrig
[xmrig-rabid] launching /miner/rabid/xmrig -a rx/zecnero2 -o host:port -u WALLET.5950x-2-5070ti --http-host 127.0.0.1 --http-port 18080 ( date )
```

The download is kept in the container, a restart of the miner process does not download it again; a new container ( a restarted idle job ) does.

## Pin the download ( recommended )

The start log prints the SHA-256 of the downloaded tarball ( **Show Logs** of the job, or `sudo docker logs`, look for `SHA-256` ). Compare it with a hash published by Rabid, if there is one, then add it as the `MINER_SHA256` environment variable. Without it the log warns that the download is not verified.

## Another miner version

New versions are on the [Rabid Mining xmrig-rabid releases page](https://gitlab.com/rabidmining/xmrig-rabid/-/releases). No rebuild needed. Set `MINER_URL` to the new tarball ( and change or remove `MINER_SHA256` at the same time ) and restart the idle job.

## Test it on your own machine

Linux with huge pages set ( replace the values ):

```
sudo docker run -d --name rabid --restart unless-stopped \
  -e ALGO=rx/zecnero2 -e POOL=host:port -e WALLET=your_wallet -e WORKER=5950x \
  YOUR_DOCKERHUB_USER/xmrig-rabid:6.27.3
sudo docker logs -f rabid
sudo docker stats rabid
```

`Ctrl+C` stops watching the log, not the miner. Look for huge pages at 100 % and accepted shares. The MSR tweak will probably fail inside the container, mining still works but the hashrate may be lower. Stop with `sudo docker stop rabid`, start again with `sudo docker start rabid`, remove with `sudo docker rm -f rabid` ( needed before running the `docker run` again ).
