#!/bin/bash
set -e
DIR="${WILDRIG_NG_DIR:-/opt/wildrig-ng}"
REPO="https://github.com/andru-kun/wildrig-ng/releases"
if [ "${WILDRIG_NG_UPDATE:-1}" != "0" ]; then
    ver="${WILDRIG_NG_VERSION:-}"
    if [ -n "$ver" ]; then
        echo "[wildrig-ng] version set to $ver"
    else
        echo "[wildrig-ng] checking github version..."
        ver="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "$REPO/latest" 2>/dev/null | sed 's|.*/||')" || ver=""
        [ -n "$ver" ] && echo "[wildrig-ng] github reports version $ver"
    fi
    have="$(cat "$DIR/.installed_version" 2>/dev/null || true)"
    if [ -z "$ver" ]; then
        echo "[wildrig-ng] latest version lookup failed, using ${have:-the installed version}"
    elif [ "$ver" = "$have" ] && [ -x "$DIR/wildrig-ng" ]; then
        echo "[wildrig-ng] $ver is up to date"
    else
        echo "[wildrig-ng] installing $ver ( installed: ${have:-none} )"
        url="$REPO/download/$ver/wildrig-ng-linux-$ver.tar.gz"
        tmp="$(mktemp /tmp/wildrig-ng.XXXXXX.tar.gz)"
        echo "[wildrig-ng] downloading $url"
        if curl -fsSL -o "$tmp" "$url"; then
            echo "[wildrig-ng] extracting to $DIR ( --strip-components=1 )"
            if tar -xzf "$tmp" --strip-components=1 -C "$DIR" && [ -x "$DIR/wildrig-ng" ]; then
                echo "$ver" > "$DIR/.installed_version"
                echo "[wildrig-ng] installed $ver"
            else
                echo "[wildrig-ng] extracting $ver failed, using ${have:-the installed version}" >&2
            fi
        else
            echo "[wildrig-ng] download of $ver failed, using ${have:-the installed version}" >&2
        fi
        rm -f "$tmp"
    fi
fi
[ -x "$DIR/wildrig-ng" ] || { echo "ERROR: $DIR/wildrig-ng not found" >&2; exit 1; }
export PATH="$DIR:$PATH"
name="${WORKER_NAME:-$(hostname)}"
args=()
subst=0
for a in "$@"; do
    case "$a" in *%WORKER_NAME%*) subst=1 ;; esac
    args+=("${a//%WORKER_NAME%/$name}")
done
set -- "${args[@]}"
for v in WALLET WORKER EXTRA; do
    case "${!v:-}" in *%WORKER_NAME%*) subst=1; export "$v=${!v//%WORKER_NAME%/$name}" ;; esac
done
[ "$subst" = 1 ] && echo "[wildrig-ng] %WORKER_NAME% = $name"
api=()
[ -n "${API_PORT:-}" ] && api=(--api-port "$API_PORT")
if [ "$#" -gt 0 ]; then
    case "$1" in
        -*) exec wildrig-ng "$@" "${api[@]}" ;;
        *)  exec "$@" ;;
    esac
fi
for v in ALGO POOL WALLET; do
    [ -n "${!v:-}" ] || { echo "ERROR: set $v, or pass the miner arguments as the command" >&2; exit 1; }
done
user="$WALLET"
[ -n "${WORKER:-}" ] && user="$WALLET.$WORKER"
exec wildrig-ng --algo "$ALGO" --url "$POOL" --user "$user" --pass "${PASS:-x}" "${api[@]}" ${EXTRA:-}
