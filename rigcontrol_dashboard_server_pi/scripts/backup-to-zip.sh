#!/usr/bin/env bash
# Backup of the whole rigcontrol-server folder to one zip in the home folder of the user that owns it.
#   sudo bash ~/rigcontrol-server/scripts/backup-to-zip.sh
# The dashboard's "Backup to zip" button starts it too (a systemd path unit, installed by install.sh --update --all, runs it as root
# when the dashboard writes backup-request/request).
# Steps: stop rigcontrol-ws (no database is written while it is zipped) -> list the files and check that each one can be read ->
# zip the checked list -> test the zip -> start rigcontrol-ws again, whatever happened. The result is written to
# backup-request/result.txt and the dashboard shows it in Action Output when the server is back.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIR="${RIGCONTROL_DIR:-$(dirname "$HERE")}"
REQ="$DIR/backup-request"
LOG="$REQ/backup.log"
RESULT="$REQ/result.txt"

if [ "$(id -u)" -ne 0 ]; then exec sudo -E bash "$0" "$@"; fi
[ -f "$DIR/docker-compose.yml" ] || { echo "no docker-compose.yml in $DIR, not the rigcontrol-server folder" >&2; exit 1; }
mkdir -p "$REQ"
rm -f "$REQ/request"     # first thing: the systemd path unit watches this file, a run must not start itself again

exec 9>"$REQ/.lock"
flock -n 9 || { echo "a backup is already running" >&2; exit 1; }
exec >>"$LOG" 2>&1
say() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*"; }

OWNER="$(stat -c %U "$DIR")"
HOME_DIR="$(getent passwd "$OWNER" | cut -d: -f6)"
[ -n "$HOME_DIR" ] && [ -d "$HOME_DIR" ] || HOME_DIR="/root"
STAMP="$(date +%Y%m%d-%H%M%S)"
ZIP="$HOME_DIR/rigcontrol-server-backup-$STAMP.zip"
LIST="$(mktemp /tmp/rc-backup-list.XXXXXX)"
STOPPED=0
STATUS="failed"
DETAIL="unknown error"

finish() {
    if [ "$STOPPED" -eq 1 ]; then
        say "starting rigcontrol-ws again"
        ( cd "$DIR" && docker compose up -d rigcontrol-ws ) || say "WARNING: docker compose up -d rigcontrol-ws failed, start it by hand"
    fi
    rm -f "$LIST"
    echo "$STATUS $DETAIL" > "$RESULT"
    chown "$OWNER" "$RESULT" "$LOG" 2>/dev/null || true
    say "$STATUS: $DETAIL"
}
trap finish EXIT

say "backup of $DIR to $ZIP"
command -v python3 >/dev/null 2>&1 || { DETAIL="python3 is not installed"; exit 1; }

say "stopping rigcontrol-ws"
( cd "$DIR" && docker compose stop rigcontrol-ws ) || { DETAIL="could not stop rigcontrol-ws"; exit 1; }
STOPPED=1
for _ in 1 2 3 4 5 6 7 8 9 10; do
    [ "$(docker inspect -f '{{.State.Running}}' rigcontrol-ws 2>/dev/null)" = "true" ] || break
    sleep 1
done
if [ "$(docker inspect -f '{{.State.Running}}' rigcontrol-ws 2>/dev/null)" = "true" ]; then DETAIL="rigcontrol-ws is still running"; exit 1; fi

# the list: every regular file of the folder ( not this script's own request folder, not zips ) that can really be read right now
say "checking the files"
python3 - "$DIR" "$LIST" <<'PY' || { DETAIL="the file check failed"; exit 1; }
import os, sys
root, out = sys.argv[1], sys.argv[2]
ok = bad = 0
with open(out, "wb") as lst:
    for base, dirs, files in os.walk(root, followlinks=False):
        if os.path.abspath(base) == os.path.join(root, "backup-request"):
            dirs[:] = []
            continue
        for name in files:
            p = os.path.join(base, name)
            if name.endswith(".zip"):
                continue
            if os.path.islink(p) or not os.path.isfile(p):
                print("  skipped (not a regular file):", os.path.relpath(p, root))
                bad += 1
                continue
            try:
                with open(p, "rb") as f:
                    f.read(1)
            except OSError as e:
                print("  skipped (cannot be read: %s): %s" % (e.strerror, os.path.relpath(p, root)))
                bad += 1
                continue
            lst.write(os.path.relpath(p, root).encode() + b"\0")
            ok += 1
print("  %d file(s) can be read, %d skipped" % (ok, bad))
PY

say "zipping"
python3 - "$DIR" "$LIST" "$ZIP" <<'PY' || { DETAIL="could not make the zip"; rm -f "$ZIP"; exit 1; }
import os, sys, zipfile
root, lst, dest = sys.argv[1], sys.argv[2], sys.argv[3]
top = os.path.basename(os.path.abspath(root))
names = [n for n in open(lst, "rb").read().split(b"\0") if n]
added = skipped = 0
with zipfile.ZipFile(dest, "w", zipfile.ZIP_DEFLATED, allowZip64=True) as z:
    for raw in names:
        rel = raw.decode()
        try:
            z.write(os.path.join(root, rel), top + "/" + rel)
            added += 1
        except OSError as e:
            print("  skipped while zipping (%s): %s" % (e.strerror, rel))
            skipped += 1
print("  %d file(s) zipped, %d skipped" % (added, skipped))
with open(dest + ".count", "w") as f:
    f.write("%d %d" % (added, skipped))
PY

COUNTS="$(cat "$ZIP.count" 2>/dev/null)"; rm -f "$ZIP.count"
python3 - "$ZIP" <<'PY' || { DETAIL="the zip failed its test"; rm -f "$ZIP"; exit 1; }
import sys, zipfile
bad = zipfile.ZipFile(sys.argv[1]).testzip()
if bad:
    print("  bad entry:", bad); sys.exit(1)
PY
chown "$OWNER" "$ZIP" 2>/dev/null || true
chmod 600 "$ZIP"
SIZE="$(du -h "$ZIP" | cut -f1)"
STATUS="ok"
DETAIL="$ZIP ( $SIZE, ${COUNTS% *} files, ${COUNTS#* } skipped )"
exit 0
