# wildrig-ng:1 ( always the latest wildrig-ng )

[wildrig-ng image](../README.md)

On every start `entrypoint.sh` looks up the latest wildrig-ng release on GitHub and, when it differs from the installed one, downloads it and extracts it with `--strip-components=1`. If the lookup or download fails it runs the version already in the image ( 1.0.10, the `WILDRIG_NG_VERSION` build argument ).

## Create the image on Docker Hub

Docker Desktop running, a free Docker Hub account ( replace `YOUR_DOCKERHUB_USER` with your Docker Hub user name ). Windows cmd, or a Linux shell ( add `sudo` before `docker` ):

```
mkdir wildrig-ng-1
cd wildrig-ng-1
curl -fsSLO https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Container-images/wildrig-ng/1/Dockerfile
curl -fsSLO https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Container-images/wildrig-ng/1/entrypoint.sh
docker login -u YOUR_DOCKERHUB_USER
docker build -t YOUR_DOCKERHUB_USER/wildrig-ng:1 .
docker push YOUR_DOCKERHUB_USER/wildrig-ng:1
```

`docker login` asks for the password, or an access token ( Docker Hub > Account settings > Personal access tokens, Read & Write ). The repository must be public, the node pulls it without a login. `entrypoint.sh` must keep Unix ( LF ) line endings.

Another CUDA base: `--build-arg CUDA_IMAGE=nvidia/cuda:12.4.0-runtime-ubuntu22.04`.

Use `YOUR_DOCKERHUB_USER/wildrig-ng:1` as the container image of the idle job, the job fields and variables are in the [wildrig-ng image](../README.md) readme.

## Variables

| Variable | Description |
|---|---|
| `WILDRIG_NG_VERSION` | run this version instead of the latest |
| `WILDRIG_NG_UPDATE` | `0` = no version check or download, run what is in the image |
