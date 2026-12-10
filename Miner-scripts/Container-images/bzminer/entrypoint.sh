#!/bin/sh
# bzminer container entrypoint.
#
# Three jobs, in order of how often they matter:
#   1. pass the user's arguments to bzminer unchanged;
#   2. run /data/config.txt when there are no arguments at all;
#   3. when there is neither, say what to do next instead of exiting silently.
#
# `exec` throughout, and never a shell wrapper around the miner: bzminer is PID 1
# in this container and that has to stay true. The watchdog installs its own
# SIGTERM handler (bzcore/src/watchdog.cpp) which asks the worker to stop
# cleanly - shares in flight get submitted, the log gets its shutdown lines. A
# shell sitting at PID 1 would swallow `docker stop`'s SIGTERM, bzminer would
# never hear it, and ten seconds later Docker would SIGKILL the whole thing.
set -e

BZMINER=/opt/bzminer/bzminer
DIR=/opt/bzminer
REPO=https://github.com/bzminer/bzminer/releases

# Checks GitHub for the latest release on every start and updates in place when it
# differs from the installed one ( .installed_version ). BZMINER_VERSION pins a
# version, BZMINER_UPDATE=0 skips the check. A failed lookup, download or extract
# runs the version already in the image. Runs before the exec below, so bzminer is
# still PID 1.
update_bzminer() {
    [ "${BZMINER_UPDATE:-1}" = "0" ] && return 0
    ver="${BZMINER_VERSION:-}"
    if [ -n "$ver" ]; then
        echo "[bzminer] version set to $ver"
    else
        echo "[bzminer] checking github version..."
        ver="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "$REPO/latest" 2>/dev/null | sed 's|.*/||')" || ver=""
        case "$ver" in v[0-9]*) echo "[bzminer] github reports version $ver" ;; *) ver="" ;; esac
    fi
    have="$(cat "$DIR/.installed_version" 2>/dev/null || true)"
    if [ -z "$ver" ]; then
        echo "[bzminer] latest version lookup failed, using ${have:-the installed version}"
        return 0
    fi
    if [ "$ver" = "$have" ] && [ -x "$BZMINER" ]; then
        echo "[bzminer] $ver is up to date"
        return 0
    fi
    echo "[bzminer] installing $ver ( installed: ${have:-none} )"
    url="$REPO/download/$ver/bzminer_${ver}_linux.tar.gz"
    tmp="$(mktemp -d /tmp/bzminer.XXXXXX)"
    echo "[bzminer] downloading $url"
    if curl -fsSL -o "$tmp/bz.tar.gz" "$url"; then
        echo "[bzminer] extracting to $DIR ( --strip-components=1 )"
        mkdir "$tmp/x"
        if tar -xzf "$tmp/bz.tar.gz" --strip-components=1 -C "$tmp/x" && [ -f "$tmp/x/bzminer" ]; then
            install -m 0755 "$tmp/x/bzminer" "$BZMINER"
            mkdir -p "$DIR/docs"
            for d in config.txt env-vars.txt README.txt BC250.md CMP100.md CMP90.md THIRD_PARTY_NOTICES.txt; do
                if [ -f "$tmp/x/$d" ]; then cp "$tmp/x/$d" "$DIR/docs/$d"; fi
            done
            echo "$ver" > "$DIR/.installed_version"
            echo "[bzminer] installed $ver"
        else
            echo "[bzminer] extracting $ver failed, using ${have:-the installed version}" >&2
        fi
    else
        echo "[bzminer] download of $ver failed, using ${have:-the installed version}" >&2
    fi
    rm -rf "$tmp"
    return 0
}
update_bzminer

# %WORKER_NAME% in the arguments is replaced with WORKER_NAME if set, otherwise the
# container's hostname ( a container's hostname is its own id unless the platform
# shares the host's ).
name="${WORKER_NAME:-$(hostname)}"
esc="$(printf '%s' "$name" | sed 's/[\\&|]/\\&/g')"
subst=0
n=$#
i=0
while [ "$i" -lt "$n" ]; do
    a="$1"
    shift
    case "$a" in
        *%WORKER_NAME%*) subst=1; a="$(printf '%s' "$a" | sed "s|%WORKER_NAME%|$esc|g")" ;;
    esac
    set -- "$@" "$a"
    i=$((i + 1))
done
[ "$subst" = 1 ] && echo "[bzminer] %WORKER_NAME% = $name"

quickstart() {
    cat <<'EOF'
bzminer - no arguments, and no config.txt in /data.

Give it a pool on the command line:

    docker run --rm -it --gpus all \
        bzminer/bzminer -a pearl -o stratum+tcp://pool:port -w <wallet>

or mount a directory containing config.txt (this also keeps the log and any
plugins/ folder on your disk, not inside the container):

    docker run --rm -it --gpus all -v /opt/bzminer:/data bzminer/bzminer

A commented reference config and the full option list are in this image:

    docker run --rm bzminer/bzminer cat /opt/bzminer/docs/config.txt
    docker run --rm bzminer/bzminer cat /opt/bzminer/docs/env-vars.txt
    docker run --rm bzminer/bzminer --help

GPU access is not automatic - the flags differ per vendor:

    NVIDIA   --gpus all                       (needs nvidia-container-toolkit)
    AMD      --device /dev/kfd --device /dev/dri --group-add video --group-add render
    Intel    --device /dev/dri

Overclocking, MSR tuning and huge pages additionally need --privileged, because
all three write to /sys or /dev/cpu/*/msr, which are read-only in a container.

The container checks GitHub for a newer bzminer on every start and updates
itself ( BZMINER_VERSION=<tag> pins a version, BZMINER_UPDATE=0 turns it off ).
Leave the miner's own auto_update off.
EOF
}

# A hint, not a refusal: CPU-only algorithms (RandomX, verus) are a legitimate
# reason to have no GPU device node at all, so this must not exit. It exists
# because "bzminer says 0 devices" is nearly always a forgotten --gpus/--device
# flag, and the message costs one stat per vendor.
#
# NVIDIA is detected by the injected libcuda.so.1 and NOT by /dev/nvidiactl,
# which was the first version of this check and was WRONG: under Docker Desktop
# on WSL2 there is no /dev/nvidiactl at all - the GPU arrives through /dev/dxg -
# so `--gpus all` printed "no GPU is visible" on a host that then went on to
# enumerate an RTX 5090 with full NVML telemetry two lines later. A warning that
# fires on a working setup is worse than no warning. The library is the thing
# bzcuda actually opens, so its presence is the same question the miner asks.
if [ ! -e /usr/lib/x86_64-linux-gnu/libcuda.so.1 ] \
   && [ ! -e /dev/dxg ] && [ ! -e /dev/kfd ] && [ ! -e /dev/dri ]; then
    echo "bzminer: no GPU is visible in this container - no NVIDIA driver was" >&2
    echo "         injected and there is no /dev/kfd or /dev/dri. CPU algorithms" >&2
    echo "         will still run; for GPUs re-run with --gpus all (NVIDIA) or" >&2
    echo "         --device /dev/kfd --device /dev/dri --group-add video" >&2
    echo "         --group-add render (AMD/Intel)." >&2
fi

if [ "$#" -eq 0 ]; then
    # bzcore/src/settings.cpp resolves "config.txt" against the CWD, and WORKDIR
    # is /data - so there is nothing to pass here. Just start.
    [ -f config.txt ] && exec "$BZMINER"
    quickstart
    exit 1
fi

# An option: the overwhelmingly common case.
case "$1" in
    -*) exec "$BZMINER" "$@" ;;
esac

# Not an option. If it names something executable, run THAT - this is what makes
# `docker run ... bzminer/bzminer clinfo` and `docker run -it ... bash` work
# without --entrypoint, which matters because those two commands are most of
# diagnosing a container that cannot see a card. Anything else is handed to
# bzminer, so a future non-flag argument does not need this file edited.
if command -v "$1" >/dev/null 2>&1; then
    exec "$@"
fi
exec "$BZMINER" "$@"
