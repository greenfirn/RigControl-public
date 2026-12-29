#!/usr/bin/env bash
# Backup of everything needed to move the server to a new drive, as ONE zip named backup-current.zip ( no number, replaced by each run, the
# old one is only replaced when the new one is complete and tested ) in the home folder of the user that owns the rigcontrol-server folder:
# the folder itself, /etc/rigcontrol, the rigcontrol-backup systemd units, and with the ha-docker choice the ~/ha-docker folder.
# In the root of the zip: restore-permissions.sh + start-all.sh + permissions.manifest ( built from the real owners and modes before the zip is made ) and
# README-RESTORE.txt. On the new drive: cd ~ && unzip backup-current.zip && sudo bash ~/restore-permissions.sh
#   sudo bash ~/rigcontrol-server/scripts/backup-to-zip.sh
# The dashboard's "Backup to zip" button starts it too (a systemd path unit, installed by install.sh --update --all, runs it as root
# when the dashboard writes backup-request/request).
# The rigcontrol-ws/mirror folder ( the server cache of worker update files and miner downloads ) and rigcontrol-ws/themes are not included, only the empty folders.
# Steps: note the running docker containers -> stop the rigcontrol ones ( rigcontrol-ws, caddy, mosquitto: nothing is written while the folder is
# zipped ), and when the ha-docker folder is included, every other running container too -> list the files and check that each one can be
# read -> zip the checked list -> test the zip -> start exactly the containers that were stopped, whatever happened. The result is written to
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
INCLUDE_HA="${INCLUDE_HA_DOCKER:-1}"     # run by hand: everything ( INCLUDE_HA_DOCKER=0 leaves ha-docker and the other containers alone ). the dashboard button writes include_ha_docker=0 / 1 into the request file
if [ -f "$REQ/request" ]; then
    if grep -q '^include_ha_docker=1' "$REQ/request"; then INCLUDE_HA=1; else INCLUDE_HA=0; fi
fi
rm -f "$REQ/request"     # first thing: the systemd path unit watches this file, a run must not start itself again

exec 9>"$REQ/.lock"
flock -n 9 || { echo "a backup is already running" >&2; exit 1; }
exec >>"$LOG" 2>&1
say() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*"; }

OWNER="$(stat -c %U "$DIR")"
HOME_DIR="$(getent passwd "$OWNER" | cut -d: -f6)"
[ -n "$HOME_DIR" ] && [ -d "$HOME_DIR" ] || HOME_DIR="/root"
ZIP="$HOME_DIR/backup-current.zip"
ZIPPART="$ZIP.part"
ETC_DIR="${RC_ETC_DIR:-/etc/rigcontrol}"
SYSTEMD_DIR="${RC_SYSTEMD_DIR:-/etc/systemd/system}"
LIST="$(mktemp /tmp/rc-backup-list.XXXXXX)"
MANIFEST="$(mktemp /tmp/rc-backup-manifest.XXXXXX)"
STOPPED=0
STOPPED_LIST=""
STATUS="failed"
DETAIL="unknown error"
COPYLINE=""

finish() {
    if [ "$STOPPED" -eq 1 ]; then start_stopped; fi
    rm -f "$LIST" "$MANIFEST" "$ZIPPART"
    { echo "$STATUS $DETAIL"; [ -n "${COPYLINE:-}" ] && echo "$COPYLINE"; } > "$RESULT"
    chown "$OWNER" "$RESULT" "$LOG" 2>/dev/null || true
    say "$STATUS: $DETAIL"
}
trap finish EXIT

say "backup of $DIR to $ZIP ( ha-docker folder: $([ "$INCLUDE_HA" = 1 ] && echo included || echo left out) )"
command -v python3 >/dev/null 2>&1 || { DETAIL="python3 is not installed"; exit 1; }

# the containers that are running now are noted, exactly those are started again at the end
RUNNING_ALL="$(docker ps --format '{{.Names}}')"
PROJECT=""
for id in $(cd "$DIR" && docker compose ps -q 2>/dev/null); do
    n="$(docker inspect -f '{{.Name}}' "$id" 2>/dev/null)"; PROJECT="$PROJECT ${n#/}"
done
if [ -z "${PROJECT// /}" ]; then PROJECT="$(printf '%s\n' "$RUNNING_ALL" | grep -x -E 'rigcontrol-ws|caddy|mosquitto' | tr '\n' ' ')"; fi
TO_STOP=""
for n in $PROJECT; do printf '%s\n' "$RUNNING_ALL" | grep -qx "$n" && TO_STOP="$TO_STOP $n"; done
if [ "$INCLUDE_HA" = 1 ]; then
    for n in $RUNNING_ALL; do case " $TO_STOP " in *" $n "*) ;; *) TO_STOP="$TO_STOP $n" ;; esac; done   # ha-docker included: anything else running too
fi
printf '%s\n' "$TO_STOP" | grep -qw 'rigcontrol-ws' || say "note: rigcontrol-ws is not running"
say "running containers: $(echo $RUNNING_ALL)"
say "stopping:$TO_STOP"

# stop order: rigcontrol-ws and caddy first, the rest after. start order: mosquitto, the others, rigcontrol-ws, caddy, Home Assistant last
ordered() { for n in rigcontrol-ws caddy $TO_STOP; do case " $TO_STOP " in *" $n "*) echo "$n" ;; esac; done | awk '!seen[$0]++'; }
start_stopped() {
    local n
    local ha='home-?assistant|hass'
    for n in mosquitto $(ordered | grep -v -x -E 'mosquitto|rigcontrol-ws|caddy' | grep -v -i -E "$ha") rigcontrol-ws caddy $(ordered | grep -i -E "$ha"); do
        printf '%s\n' "$STOPPED_LIST" | grep -qx "$n" || continue
        say "starting $n"
        docker start "$n" >/dev/null || say "WARNING: could not start $n, start it by hand ( docker start $n )"
    done
}
for n in $(ordered); do
    say "stopping $n"
    if docker stop "$n" >/dev/null; then STOPPED_LIST="$STOPPED_LIST
$n"; STOPPED=1; else say "WARNING: could not stop $n"; fi
done
for n in $TO_STOP; do
    if [ "$(docker inspect -f '{{.State.Running}}' "$n" 2>/dev/null)" = "true" ]; then DETAIL="$n is still running"; exit 1; fi
done

# the lists: every regular file that can really be read right now, of the server folder, /etc/rigcontrol, the rigcontrol-backup systemd units and,
# when included, ~/ha-docker. the owners and modes of all of them ( and of the folders ) go into permissions.manifest
say "checking the files and reading the owners and permissions"
[ -f "$DIR/scripts/start-all.sh" ] || { DETAIL="scripts/start-all.sh is missing in $DIR, run the server update with --update --all"; exit 1; }
[ -f "$DIR/scripts/restore-permissions.sh" ] || { DETAIL="scripts/restore-permissions.sh is missing in $DIR, run the server update with --update --all"; exit 1; }
python3 - "$DIR" "$LIST" "$MANIFEST" "$INCLUDE_HA" "$HOME_DIR" "$ZIP" "$ETC_DIR" "$SYSTEMD_DIR" "$OWNER" <<'PY' || { DETAIL="the file check failed"; exit 1; }
import grp, os, pwd, socket, sys, time
root, out, man, include_ha, home, dest, etc, sysd, owner = sys.argv[1:10]
include_ha = include_ha == "1"
skip_abs = {dest, dest + ".part"}
roots = [(root, os.path.basename(os.path.abspath(root)))]
if include_ha and os.path.isdir(os.path.join(home, "ha-docker")):
    roots.append((os.path.join(home, "ha-docker"), "ha-docker"))
if os.path.isdir(etc):
    roots.append((etc, "etc-rigcontrol"))
singles = []
for u in ("rigcontrol-backup.service", "rigcontrol-backup.path"):
    p = os.path.join(sysd, u)
    if os.path.isfile(p):
        singles.append((p, "systemd/" + u))

def names(st):
    try: u = pwd.getpwuid(st.st_uid).pw_name
    except KeyError: u = ""
    try: g = grp.getgrgid(st.st_gid).gr_name
    except KeyError: g = ""
    return u, g

def entry(t, st, arc, m):
    u, g = names(st)
    m.write("%s\t%04o\t%d\t%d\t%s\t%s\t%s\n" % (t, st.st_mode & 0o7777, st.st_uid, st.st_gid, u, g, arc))

ok = bad = 0
rst = os.stat(root)
mu, mg = names(rst)
with open(out, "wb") as lst, open(man, "w") as m:
    m.write("#MAIN_USER=%s\n#MAIN_GROUP=%s\n#DIR=%s\n#HOME=%s\n#HOST=%s\n#CREATED=%s\n" % (mu, mg, os.path.abspath(root), home, socket.gethostname(), time.strftime("%Y-%m-%d %H:%M:%S")))
    for base_dir, arc_top in roots:
        for base, dirs, files in os.walk(base_dir, followlinks=False):
            rel = os.path.relpath(base, base_dir)
            arc_base = arc_top if rel == "." else arc_top + "/" + rel.replace(os.sep, "/")
            if base_dir == root and os.path.abspath(base) == os.path.join(root, "backup-request"):
                dirs[:] = []
                continue
            try:
                entry("d", os.lstat(base), arc_base, m)
            except OSError:
                pass
            if base_dir == root and os.path.abspath(base) in (os.path.join(root, "rigcontrol-ws", "mirror"), os.path.join(root, "rigcontrol-ws", "themes")):
                # the worker update / miner download cache ( big, downloaded again by the next sync ) and the themes ( a lot of files, come back with
                # --update --themes ): only the empty folders are kept
                dirs[:] = []
                files = []
            for name in files:
                p = os.path.join(base, name)
                if os.path.abspath(p) in skip_abs:
                    continue
                if os.path.islink(p) or not os.path.isfile(p):
                    print("  skipped (not a regular file):", p)
                    bad += 1
                    continue
                try:
                    with open(p, "rb") as f:
                        f.read(1)
                    st = os.stat(p)
                except OSError as e:
                    print("  skipped (cannot be read: %s): %s" % (e.strerror, p))
                    bad += 1
                    continue
                arc = arc_base + "/" + name
                lst.write(p.encode() + b"\0" + arc.encode() + b"\0")
                entry("f", st, arc, m)
                ok += 1
    for p, arc in singles:
        try:
            with open(p, "rb") as f:
                f.read(1)
            lst.write(p.encode() + b"\0" + arc.encode() + b"\0")
            entry("f", os.stat(p), arc, m)
            ok += 1
        except OSError as e:
            print("  skipped (cannot be read: %s): %s" % (e.strerror, p))
            bad += 1
print("  %d file(s) can be read, %d skipped ( %s )" % (ok, bad, ", ".join(a for _, a in roots)))
PY

say "zipping"
python3 - "$DIR" "$LIST" "$MANIFEST" "$ZIPPART" "$ETC_DIR" <<'PY' || { DETAIL="could not make the zip"; rm -f "$ZIPPART"; exit 1; }
import os, sys, time, zipfile
root, lst, man, dest, etc = sys.argv[1:6]
pairs = []
parts = [x for x in open(lst, "rb").read().split(b"\0")]
for i in range(0, len(parts) - 1, 2):
    pairs.append((parts[i].decode(), parts[i + 1].decode()))
top = os.path.basename(os.path.abspath(root))
readme = """RigControl server backup, made %s
Contents: %s/ ( the whole server folder ), etc-rigcontrol/ ( /etc/rigcontrol ), systemd/ ( the rigcontrol-backup units ), ha-docker/ ( only when it was included ).

Move to a new drive:
  1. install Ubuntu and create the same user ( keep the name "user": the compose files use /home/user/... paths ), then install docker:
       sudo apt update && sudo apt install -y ca-certificates curl unzip
       curl -fsSL https://get.docker.com | sudo sh
       sudo usermod -aG docker $USER        ( log out and in again )
       docker compose version               ( must print a version )
     set the same timezone ( sudo timedatectl set-timezone Your/Zone ) and give the machine the same IP as before ( router DHCP reservation ),
     the MQTT certificates are tied to it
  2. copy this zip to the new machine ( Windows PC: scp user@server-ip:/home/user/backup-current.zip C:\\Users\\you\\Downloads\\ ,
     and back to the new machine the same way )
  3. cd ~ && unzip backup-current.zip
  4. sudo bash ~/restore-permissions.sh     ( --dry-run first to see what it does, --user NAME for a different user )
  5. sudo bash ~/start-all.sh      ( starts mosquitto and caddy, then ha-docker if it is there, then the dashboard server last; --dry-run only prints )
""" % (time.strftime("%Y-%m-%d %H:%M:%S"), top)
added = skipped = 0
with zipfile.ZipFile(dest, "w", zipfile.ZIP_DEFLATED, allowZip64=True) as z:
    z.write(os.path.join(root, "scripts", "restore-permissions.sh"), "restore-permissions.sh")
    z.write(os.path.join(root, "scripts", "start-all.sh"), "start-all.sh")
    z.write(man, "permissions.manifest")
    z.writestr("README-RESTORE.txt", readme)
    for src, arc in pairs:
        try:
            z.write(src, arc)
            added += 1
        except OSError as e:
            print("  skipped while zipping (%s): %s" % (e.strerror, src))
            skipped += 1
print("  %d file(s) zipped, %d skipped" % (added, skipped))
with open(dest + ".count", "w") as f:
    f.write("%d %d" % (added, skipped))
PY

COUNTS="$(cat "$ZIPPART.count" 2>/dev/null)"; rm -f "$ZIPPART.count"
python3 - "$ZIPPART" <<'PY' || { DETAIL="the zip failed its test"; rm -f "$ZIPPART"; exit 1; }
import sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
bad = z.testzip()
if bad:
    print("  bad entry:", bad); sys.exit(1)
names = z.namelist()
for need in ("restore-permissions.sh", "start-all.sh", "permissions.manifest"):
    if need not in names:
        print("  missing in the zip:", need); sys.exit(1)
PY
chown "$OWNER" "$ZIPPART" 2>/dev/null || true
chmod 600 "$ZIPPART"
mv -f "$ZIPPART" "$ZIP" || { DETAIL="could not replace $ZIP"; exit 1; }
SIZE="$(du -h "$ZIP" | cut -f1)"
IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
[ -n "$IP" ] || IP="$(hostname)"
COPYLINE="Copy it to a Windows PC ( PowerShell ): scp $OWNER@$IP:$ZIP C:\\Users\\YOURNAME\\Downloads\\"
STATUS="ok"
DETAIL="$ZIP ( $SIZE, ${COUNTS% *} files, ${COUNTS#* } skipped, containers stopped and started again:$TO_STOP )"
exit 0
