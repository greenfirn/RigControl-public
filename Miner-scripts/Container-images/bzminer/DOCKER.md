# bzminer in Docker

`bzminer/bzminer` is the miner plus the GPU userspace it needs, so a rig needs a
kernel driver and Docker and nothing else — no ROCm install, no libc++, no
hunting for the OpenCL ICD loader.

```bash
docker pull bzminer/bzminer
docker run --rm -it --gpus all bzminer/bzminer -a pearl -o stratum+tcp://pool:port -w <wallet>
```

Tags are `bzminer/bzminer:v100.23` (exact release, never moves) and
`bzminer/bzminer:latest` (the current public release). Betas and release
candidates are published under their own version tag only — `latest` never
points at a pre-release.

The same image is on GitHub as `ghcr.io/bzminer/bzminer`, pushed from the same
build, so the two registries are interchangeable — pull from whichever you
prefer, or from ghcr.io if Docker Hub's rate limits are in your way:

```bash
docker pull ghcr.io/bzminer/bzminer
```

## GPU access is not automatic

Docker hides devices by default, and each vendor is exposed differently:

| | flags | host needs |
|---|---|---|
| NVIDIA | `--gpus all` | [nvidia-container-toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html) |
| AMD | `--device /dev/kfd --device /dev/dri --group-add video --group-add render` | the `amdgpu` kernel driver (any modern distro) |
| Intel | `--device /dev/dri --group-add render` | the `i915`/`xe` kernel driver |

The asymmetry is worth understanding, because it explains what this image does
and does not carry. **NVIDIA's** userspace (`libcuda.so.1`, `libnvidia-ml.so.1`)
is versioned against the host's kernel module, so it cannot be baked in — the
container toolkit injects the host's own copy at run time, which is why the
NVIDIA row is one flag and no package. **AMD's and Intel's** userspace has no
such injection mechanism: the host provides only the kernel driver, so the whole
OpenCL runtime has to be *in the image*. It is, which is most of the image's
size and the reason AMD works here with nothing installed on the host.

Mixed-vendor rigs: pass both sets of flags.

## Configuration

`/data` is the working directory. `config.txt`, the log and an optional
`plugins/` folder all live there, so mount it and everything survives the
container:

```bash
docker run -d --name bzminer --restart unless-stopped --gpus all \
    -v /opt/bzminer:/data bzminer/bzminer
```

With no arguments, the container runs `/data/config.txt`. Any arguments you
pass go straight to bzminer instead, so every command line from the docs works
unchanged. A commented reference config and the full option list ship inside the
image:

```bash
docker run --rm bzminer/bzminer cat /opt/bzminer/docs/config.txt   > /opt/bzminer/config.txt
docker run --rm bzminer/bzminer cat /opt/bzminer/docs/env-vars.txt
docker run --rm bzminer/bzminer --help
```

## The dashboard

Two things, and it does not work with only one of them:

```bash
docker run -d --gpus all -v /opt/bzminer:/data \
    -p 127.0.0.1:4014:4014 bzminer/bzminer --set http_address=0.0.0.0
```

`0.0.0.0` is bzminer's default; it is spelled out so a `config.txt` that pins
`127.0.0.1` cannot override it. Inside a container `127.0.0.1` is the
*container's* loopback — no port publish can reach it, and the dashboard looks
dead. `0.0.0.0` binds the container's network instead, and the `127.0.0.1:`
prefix on `-p` is what then keeps it off the LAN.

Keep that prefix. **The dashboard and its JSON API have no authentication** —
there is no password setting — and the API can change a device's overclock, so
anything that can reach the port can reconfigure the rig. If other machines need
it, put it behind something that does authenticate (a reverse proxy, a VPN, an
SSH tunnel) rather than publishing the port to the LAN.

## Updating

The container updates itself. On every start `entrypoint.sh` checks GitHub for the
latest bzminer release and, when it differs from the installed one, downloads it
and extracts it with `--strip-components=1`, logging each step:

```
[bzminer] checking github version...
[bzminer] github reports version v100.95
[bzminer] installing v100.95 ( installed: v100.94 )
[bzminer] downloading https://github.com/bzminer/bzminer/releases/download/v100.95/bzminer_v100.95_linux.tar.gz
[bzminer] extracting to /opt/bzminer ( --strip-components=1 )
[bzminer] installed v100.95
```

If the lookup, download or extract fails it runs the version already in the image.
`BZMINER_VERSION=<tag>` pins a version, `BZMINER_UPDATE=0` turns the check off.
Leave the miner's own `auto_update` off. An update lives in the container's
writable layer, so a new container ( `docker rm`, a restarted idle job ) downloads
it again; rebuild the image to bake a newer version in.

## Overclocking, MSR tuning and huge pages

These need `--privileged`, and only these do. Mining itself does not:

| | writes to | without it |
|---|---|---|
| fan / clock / power control | `/sys/class/drm/*/device/…` | stock clocks, telemetry still reads fine |
| RandomX + xelis MSR profiles | `/dev/cpu/*/msr` | a few percent slower on CPU algorithms |
| huge pages | `/sys/kernel/mm/hugepages/…` | RandomX loses roughly a tenth of its hashrate |

```bash
docker run -d --privileged --cap-add IPC_LOCK --ulimit memlock=-1 \
    --gpus all -v /opt/bzminer:/data bzminer/bzminer
```

`--privileged` is genuinely privileged — the container can reconfigure the host.
If you only want huge pages, reserve them on the host instead and skip it:
`sysctl vm.nr_hugepages=1280`.

An **AMD BC-250** needs `--privileged` too; see `/opt/bzminer/docs/BC250.md` in
the image.

## When a card is not detected

In order, because each answers a different question:

```bash
docker run --rm --gpus all bzminer/bzminer --gpu-info   # what bzminer sees
docker run --rm --gpus all bzminer/bzminer clinfo       # what OpenCL sees
docker run --rm --gpus all bzminer/bzminer --cpu-info   # MSR / huge page status
```

If `clinfo` lists your platform but `--gpu-info` does not, it is a bzminer
question. If neither does, it is a container-access question — recheck the flags
in the table above.

One trap worth naming: bzminer opens the driver by absolute path and refuses any
library that is not a root-owned, non-group-writable file. That is deliberate
(it stops a same-user shim collecting decrypted GPU kernels), and it means a
driver bind-mounted into an unusual path is ignored *silently*. Mount over
`/usr/lib/x86_64-linux-gnu` or let the toolkit do it.

## What is in the image

| | |
|---|---|
| base | `ubuntu:24.04` |
| NVIDIA | nothing — injected from the host by `--gpus` |
| AMD | ROCm OpenCL runtime (`rocm-opencl-runtime`), pinned in the Dockerfile |
| Intel | NEO compute runtime + Level Zero loader |
| also | the Khronos ICD loader, `clinfo`, CA certificates |
| miner | the same `bzminer` binary as `bzminer_<version>_linux.tar.gz`, byte for byte |

x86_64 only, matching the Linux release.

The binary is the *released* one, not a rebuild: the image is assembled from
`dist/linux/`, so its SHA-256 matches the tarball on the download page and the
executable's integrity seal is the one verified at release time.

## Building it yourself

See the [bzminer image readme](README.md) in this folder.
