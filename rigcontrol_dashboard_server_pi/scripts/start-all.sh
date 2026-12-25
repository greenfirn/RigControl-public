#!/usr/bin/env bash
# Starts everything again after a restore on a new drive: the server related containers first ( mosquitto, caddy ), then the ha-docker
# containers when that folder is there, then the dashboard server ( rigcontrol-ws ) last.
#   sudo bash ~/start-all.sh        ( run from the folder the backup zip was extracted in; --dry-run only prints the commands )
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DRY=0; [ "${1:-}" = "--dry-run" ] && DRY=1
if [ "$DRY" -eq 0 ] && [ "$(id -u)" -ne 0 ]; then exec sudo -E bash "$0" "$@"; fi
run() { echo "  \$ $*"; [ "$DRY" -eq 1 ] || "$@"; }
SRV=""
for d in "$HERE/rigcontrol-server" "$HERE/.."; do [ -f "$d/docker-compose.yml" ] && { SRV="$(cd "$d" && pwd)"; break; }; done
[ -n "$SRV" ] || { echo "no rigcontrol-server folder with docker-compose.yml next to this script" >&2; exit 1; }
command -v docker >/dev/null 2>&1 || { echo "docker is not installed" >&2; exit 1; }
echo "== server related containers ( $SRV ) =="
cd "$SRV" || exit 1
run docker compose up -d mosquitto
run docker compose up -d caddy
if [ -f "$HERE/ha-docker/docker-compose.yml" ] || [ -f "$HERE/ha-docker/compose.yml" ]; then
    echo "== ha-docker =="
    ( cd "$HERE/ha-docker" && run docker compose up -d )
fi
echo "== dashboard server =="
run docker compose up -d --build rigcontrol-ws
echo
[ "$DRY" -eq 1 ] || docker ps --format 'table {{.Names}}\t{{.Status}}'
