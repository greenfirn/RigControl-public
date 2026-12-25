#!/usr/bin/env bash
# Run this on the NEW drive after backup-current.zip was extracted ( this file is in the zip, next to permissions.manifest ):
#   cd ~ && unzip backup-current.zip && sudo bash ~/restore-permissions.sh
# It puts the file owners and permissions back as they were when the backup was made ( permissions.manifest ), copies the rigcontrol
# system files back ( etc-rigcontrol -> /etc/rigcontrol, the rigcontrol-backup systemd units ) and prints what to start next.
#   --user NAME   the user that should own the files ( default: the user that ran sudo, else the user of the old server )
#   --dry-run     only print what would be done
#   --no-system   do not touch /etc ( only the folders next to this file )
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MANIFEST="$HERE/permissions.manifest"
ETC_DIR="${RC_ETC_DIR:-/etc/rigcontrol}"
SYSTEMD_DIR="${RC_SYSTEMD_DIR:-/etc/systemd/system}"
TARGET_USER=""; DRY=0; SYSTEM=1
while [ $# -gt 0 ]; do
    case "$1" in
        --user) TARGET_USER="${2:-}"; shift 2 ;;
        --dry-run) DRY=1; shift ;;
        --no-system) SYSTEM=0; shift ;;
        *) echo "unknown option $1" >&2; exit 1 ;;
    esac
done
[ -f "$MANIFEST" ] || { echo "permissions.manifest is not next to this script ( $HERE )" >&2; exit 1; }
if [ "$DRY" -eq 0 ] && [ "$(id -u)" -ne 0 ]; then exec sudo -E bash "$0" "$@"; fi

hdr() { grep -m1 "^#$1=" "$MANIFEST" | cut -d= -f2-; }
MAIN_USER="$(hdr MAIN_USER)"; MAIN_GROUP="$(hdr MAIN_GROUP)"; OLD_DIR="$(hdr DIR)"
[ -n "$TARGET_USER" ] || TARGET_USER="${SUDO_USER:-}"
[ -n "$TARGET_USER" ] && [ "$TARGET_USER" != "root" ] || TARGET_USER="$MAIN_USER"
id "$TARGET_USER" >/dev/null 2>&1 || { echo "user $TARGET_USER does not exist on this machine, create it first ( or use --user NAME )" >&2; exit 1; }
TARGET_GROUP="$(id -gn "$TARGET_USER")"
NEW_DIR="$HERE/$(basename "$OLD_DIR")"
echo "owner of the old files: $MAIN_USER:$MAIN_GROUP -> $TARGET_USER:$TARGET_GROUP"
echo "extracted in: $HERE"

run() { if [ "$DRY" -eq 1 ]; then echo "  would: $*"; else "$@"; fi; }
target_path() {   # the place of a manifest path on this machine
    case "$1" in
        etc-rigcontrol|etc-rigcontrol/*) echo "$ETC_DIR${1#etc-rigcontrol}" ;;
        systemd/*) echo "$SYSTEMD_DIR/${1#systemd/}" ;;
        *) echo "$HERE/$1" ;;
    esac
}
owner_of() {   # owner_of NAME UID MAIN -> the name or number to chown to
    local name="$1" uid="$2"
    if [ "$name" = "$MAIN_USER" ] && [ -n "$MAIN_USER" ]; then echo "$TARGET_USER"
    elif [ -n "$name" ] && id "$name" >/dev/null 2>&1; then echo "$name"
    else echo "$uid"; fi
}
group_of() {
    local name="$1" gid="$2"
    if [ "$name" = "$MAIN_GROUP" ] && [ -n "$MAIN_GROUP" ]; then echo "$TARGET_GROUP"
    elif [ -n "$name" ] && getent group "$name" >/dev/null 2>&1; then echo "$name"
    else echo "$gid"; fi
}

if [ "$SYSTEM" -eq 1 ]; then
    echo "== system files =="
    if [ -d "$HERE/etc-rigcontrol" ]; then run mkdir -p "$ETC_DIR"; run cp -a "$HERE/etc-rigcontrol/." "$ETC_DIR/"; echo "  $ETC_DIR restored"; fi
    if [ -d "$HERE/systemd" ]; then
        for u in "$HERE"/systemd/*; do
            [ -f "$u" ] || continue
            if [ "$DRY" -eq 1 ]; then echo "  would: install $(basename "$u") into $SYSTEMD_DIR ( folder $OLD_DIR -> $NEW_DIR )"
            else sed "s#$OLD_DIR#$NEW_DIR#g" "$u" > "$SYSTEMD_DIR/$(basename "$u")"; echo "  $(basename "$u") installed ( folder $NEW_DIR )"; fi
        done
        if [ "$DRY" -eq 0 ] && command -v systemctl >/dev/null 2>&1 && [ -f "$SYSTEMD_DIR/rigcontrol-backup.path" ]; then
            systemctl daemon-reload && systemctl enable --now rigcontrol-backup.path >/dev/null 2>&1 && echo "  rigcontrol-backup.path enabled"
        fi
    fi
fi

echo "== owners and permissions =="
n=0
while IFS=$'\t' read -r type mode uid gid user group rel; do
    case "$type" in "#"*|"") continue ;; esac
    p="$(target_path "$rel")"
    if [ "$SYSTEM" -eq 0 ]; then case "$rel" in etc-rigcontrol*|systemd/*) continue ;; esac; fi
    [ "$type" = d ] && run mkdir -p "$p"
    [ -e "$p" ] || { echo "  missing: $p"; continue; }
    run chown -h "$(owner_of "$user" "$uid"):$(group_of "$group" "$gid")" "$p"
    run chmod "$mode" "$p"
    n=$((n + 1))
done < "$MANIFEST"
echo "  $n entries done"

echo
echo "Next steps ( docker has to be installed on the new drive ):"
echo "  cd $NEW_DIR && sudo docker compose up -d --build"
[ -d "$HERE/ha-docker" ] && echo "  cd $HERE/ha-docker && sudo docker compose up -d"
echo "Then open the dashboard and check the workers report in."
