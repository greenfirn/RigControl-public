#!/bin/bash
# Downloads the Rabid xmrig fork at startup, then keeps it running.
#
#   ALGO, WALLET, POOL   pool settings (if any is missing, container args are used)
#   WORKER, FLAGS        optional worker name and extra miner flags
#   WORKER_NAME          what %WORKER_NAME% becomes (default: the hostname)
#   MINER_URL            tarball to download
#   MINER_SHA256         optional; refuse to run a tarball that doesn't match
#   RESTART_DELAY        seconds between restarts (default 10)
#   API_PORT, API_HOST   add --http-port / --http-host (host default 127.0.0.1) for the dashboard agent
set -uo pipefail

MINER_URL="${MINER_URL:-https://gitlab.com/api/v4/projects/81073769/packages/generic/rabid-miner-cpu/v6.27.3-rabid/rabid-miner-cpu-6.27.3-rabid-linux-static-x64.tar.gz}"
MINER_SHA256="${MINER_SHA256:-}"
RESTART_DELAY="${RESTART_DELAY:-10}"
MINER_DIR="${MINER_DIR:-/miner/rabid}"
MINER_BIN="$MINER_DIR/xmrig"

log() {  # log LEVEL text, INFO to stdout, WARN and ERROR to stderr, same [xmrig-rabid] prefix as the wildrig-ng image
    local lvl="$1"; shift
    if [ "$lvl" = INFO ]; then echo "[xmrig-rabid] $*"; else echo "[xmrig-rabid] $lvl: $*" >&2; fi
}

fetch_miner() {
    local tmp bin sum
    tmp=$(mktemp -d) || return 1
    log INFO "downloading $MINER_URL"
    if ! curl -fsSL --retry 3 --connect-timeout 20 -o "$tmp/miner.tgz" "$MINER_URL"; then
        log ERROR "download failed"; rm -rf "$tmp"; return 1
    fi
    sum=$(sha256sum "$tmp/miner.tgz" | cut -d' ' -f1)
    log INFO "SHA-256 $sum"
    if [ -z "$MINER_SHA256" ]; then
        log WARN "MINER_SHA256 is not set, this download is not verified"
    elif [ "$sum" != "$MINER_SHA256" ]; then
        log ERROR "SHA-256 mismatch, expected $MINER_SHA256"; rm -rf "$tmp"; return 1
    fi
    mkdir "$tmp/x"
    log INFO "extracting to $MINER_DIR"
    if ! tar -xzf "$tmp/miner.tgz" -C "$tmp/x" --no-same-owner; then
        log ERROR "could not unpack the tarball"; rm -rf "$tmp"; return 1
    fi
    # Largest matching executable, whatever the folder layout is
    bin=$(find "$tmp/x" -type f -perm /111 \( -name 'xmrig*' -o -name 'rabid*' \) ! -name '*.sh' \
          -printf '%s %p\n' | sort -rn | head -n1 | cut -d' ' -f2-)
    if [ -z "$bin" ]; then
        log ERROR "no miner binary in the tarball, contents:"; find "$tmp/x" -type f; rm -rf "$tmp"; return 1
    fi
    mkdir -p "$MINER_DIR" && install -m 0755 "$bin" "$MINER_BIN" && echo "$MINER_URL $sum" > "$MINER_DIR/.source"
    local rc=$?
    rm -rf "$tmp"
    [ "$rc" = 0 ] && log INFO "installed $(basename "$bin") as $MINER_BIN"
    return $rc
}

have_miner() {  # already downloaded from this URL (and matching the hash, if set)
    local url sum
    [ -x "$MINER_BIN" ] && read -r url sum < "$MINER_DIR/.source" 2>/dev/null || return 1
    [ "$url" = "$MINER_URL" ] && { [ -z "$MINER_SHA256" ] || [ "$sum" = "$MINER_SHA256" ]; }
}

# Make `docker stop` end the miner straight away
child=""
stop() { log INFO "stopping"; [ -n "$child" ] && kill "$child" 2>/dev/null && wait "$child"; exit 0; }
trap stop TERM INT

# %WORKER_NAME% in the arguments, WALLET, WORKER and FLAGS becomes WORKER_NAME, or the hostname
name="${WORKER_NAME:-$(hostname)}"
subst=0
cargs=()
for a in "$@"; do
    case "$a" in *%WORKER_NAME%*) subst=1 ;; esac
    cargs+=("${a//%WORKER_NAME%/$name}")
done
set -- "${cargs[@]}"
for v in WALLET WORKER FLAGS; do
    case "${!v:-}" in *%WORKER_NAME%*) subst=1; export "$v=${!v//%WORKER_NAME%/$name}" ;; esac
done
[ "$subst" = 1 ] && log INFO "%WORKER_NAME% = $name"

api=()
[ -n "${API_PORT:-}" ] && api=(--http-host "${API_HOST:-127.0.0.1}" --http-port "$API_PORT")
if [ -n "${ALGO:-}" ] && [ -n "${WALLET:-}" ] && [ -n "${POOL:-}" ]; then
    read -ra extra <<< "${FLAGS:-}"
    args=(-a "$ALGO" -o "$POOL" -u "$WALLET${WORKER:+.$WORKER}" "${extra[@]}")
else
    args=("$@")
fi
case " ${args[*]} " in *" --http-port"*) ;; *) args+=("${api[@]}") ;; esac

log INFO "checking the installed miner..."
if have_miner; then log INFO "$MINER_BIN is up to date ( from $MINER_URL )"; fi
until have_miner || fetch_miner; do
    log INFO "trying again in ${RESTART_DELAY}s"
    sleep "$RESTART_DELAY" & child=$!; wait "$child"
done

while true; do
    log INFO "launching $MINER_BIN ${args[*]} ( $(date) )"
    "$MINER_BIN" "${args[@]}" & child=$!
    wait "$child"; code=$?
    log WARN "miner exited with code $code at $(date), restarting in ${RESTART_DELAY}s"
    sleep "$RESTART_DELAY" & child=$!; wait "$child"
done
