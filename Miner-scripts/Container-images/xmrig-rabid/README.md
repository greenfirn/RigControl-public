# xmrig-rabid container image ( Rabid CPU miner, xmrig fork )

[Main README](../../../README.md)

An image for the Rabid CPU miner ( an xmrig fork, `rabid-miner-cpu` 6.27.3-rabid ) for a custom [OctaSpace idle job](https://docs.octa.space/idle-jobs) ( the platform starts it when the node is idle and stops it when it is rented ). CPU mining only.

The image is `octaspace/xmrig-cuda:1` ( or a small base, see below ) with a new `entrypoint.sh`. The miner is not baked into the image: on start `entrypoint.sh` downloads the tarball from `MINER_URL`, unpacks it, keeps the largest executable named `xmrig*` or `rabid*` as the miner and runs it. If the miner exits it is started again after `RESTART_DELAY` seconds. A download that is already there from the same `MINER_URL` is reused.

## Create the image on Docker Hub

Docker Desktop running, a free Docker Hub account ( replace `YOUR_DOCKERHUB_USER` with your Docker Hub user name ). Windows cmd, or a Linux shell ( add `sudo` before `docker` ):

```
mkdir xmrig-rabid-image
cd xmrig-rabid-image
curl -fsSLO https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Container-images/xmrig-rabid/Dockerfile
curl -fsSLO https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Container-images/xmrig-rabid/entrypoint.sh
docker login -u YOUR_DOCKERHUB_USER
docker build -t YOUR_DOCKERHUB_USER/xmrig-rabid:6.27.3 .
docker push YOUR_DOCKERHUB_USER/xmrig-rabid:6.27.3
```

`docker login` asks for the password, or an access token ( Docker Hub > Account settings > Personal access tokens, Read & Write ). The repository must be public, the node pulls it without a login. `entrypoint.sh` must keep Unix ( LF ) line endings.

A much smaller image without CUDA ( a CPU miner does not need it ): add `--build-arg BASE=debian:12-slim` to the `docker build` line. Run the commands again with the same tag to replace the image; the node keeps its local copy, so disable and enable the idle job or run `docker pull YOUR_DOCKERHUB_USER/xmrig-rabid:6.27.3` on the node.

## Huge pages ( on the node )

The miner is faster with huge pages and prints a warning without them. They are set on the host, not in the container. The command and what it does are in the [agent README, Recommended, 3. Huge pages](../../../rigcontrol_agent/README.md#3-huge-pages-for-cpu-mining). `HugePages_Total` should print `1280` ( about 2.5 GB of RAM ).

## Idle job ( CUBE > Hosting > Idle Jobs > Custom )

| Field | Value |
|---|---|
| Container image | `YOUR_DOCKERHUB_USER/xmrig-rabid:6.27.3` |
| Command | empty, the pool settings are set with the environment variables below |
| Environment | `ALGO`, `POOL`, `WALLET`, `WORKER` and `FLAGS` ( below ) |
| Port publishing | `18080` to `18080`, the miner API port. Without it ( or Network Host ) the dashboard shows no stats |
| Network Host | on, then `--http-host=127.0.0.1` reaches the agent on the node |

Environment variables, an example for `rx/zecnero2` ( replace `host:port` and `WALLET` ):

| Variable | Value |
|---|---|
| `ALGO` | `rx/zecnero2` |
| `POOL` | `host:port` |
| `WALLET` | `WALLET` |
| `WORKER` | the worker name, added to the wallet as `WALLET.WORKER` |
| `FLAGS` | `--http-host=127.0.0.1 --http-port=18080` |

The miner API needs its flags: `FLAGS` above makes xmrig answer on `127.0.0.1:18080`, the port the agent reads for a CPU xmrig ( with the Network Host option on; without it use `--http-host=0.0.0.0` and publish the port ). The agent detects the container by its image name ( `xmrig` in `xmrig-rabid` ) and reads the miner stats like for an xmrig on the node itself. If the node uses another port, set it in `/etc/rigcontrol/rigcontrol-agent.conf` ( `XMRIG_CPU_API_PORT`, see the agent README, Miner API ports ).

## Settings

| Variable | Description |
|---|---|
| `ALGO`, `POOL`, `WALLET` | set all three, or the container's arguments ( the Command ) are passed to the miner instead |
| `WORKER` | optional worker name, added as `WALLET.WORKER` |
| `FLAGS` | optional extra miner flags. Don't use `--cuda` or `--no-cpu` |
| `MINER_URL` | tarball to download, default the Rabid 6.27.3-rabid linux static x64 package |
| `MINER_SHA256` | optional. Refuses a tarball that doesn't match |
| `RESTART_DELAY` | seconds between restarts, default 10 |

## Pin the download ( recommended )

The start log prints the SHA-256 of the downloaded tarball ( **Show Logs** of the job, or `docker logs`, look for `SHA-256` ). Compare it with a hash published by Rabid, if there is one, then add it as the `MINER_SHA256` environment variable. Without it the log warns that the download is not verified.

## Another miner version

No rebuild needed. Set `MINER_URL` to the new tarball ( and change or remove `MINER_SHA256` at the same time ) and restart the idle job.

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
