#!/bin/bash
set -e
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
