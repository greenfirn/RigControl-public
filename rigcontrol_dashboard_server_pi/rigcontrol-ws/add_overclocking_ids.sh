sudo tee add_overclocking_ids.py > /dev/null <<'PYEOF'
"""
Standalone script: adds the missing "overclockingID" to existing overclock
profiles in the local SQLite overclocks DB (rigcontrol_overclocks.db), IN PLACE.

The dashboard now stamps every overclock it saves with a unique
"overclockingID" ("<overclock name>-<6 random digits>") written as a comment
line right after the "#!/bin/bash" line of /usr/local/bin/gpu_apply_ocs.sh:

    # overclockingID=<name>-<digits>

The agent reads that line and reports the active overclock to the dashboard.
Profiles saved before that have none. This script gives each of them one
without touching anything else in the saved script.

- An overclock that already has an id is left alone (safe to run repeatedly).
- Empty rows and rows with no script are skipped.
- ids are unique: checked against every id already in the DB.
- UpdatedAt is not changed.

Does NOT touch DynamoDB. With USE_AWS_DB=true this only updates the local copy,
re-save an overclock in the dashboard to push it to AWS.

Stop the dashboard server (or avoid saving overclocks) while this runs.

Usage:
    python3 add_overclocking_ids.py --db /path/to/rigcontrol_overclocks.db [options]

Options:
    --db PATH     Path to rigcontrol_overclocks.db (required)
    --apply       Actually write changes. Without it this is a dry run.
    --no-backup   Skip the timestamped .bak copy (a backup is made by default
                  whenever --apply changes anything)
    --id NAME     Only this overclock (repeatable)
    --list        List every overclock and its id status, then exit

Examples:
    python3 add_overclocking_ids.py --db ./rigcontrol_overclocks.db --list
    python3 add_overclocking_ids.py --db ./rigcontrol_overclocks.db
    python3 add_overclocking_ids.py --db ./rigcontrol_overclocks.db --apply
"""
import argparse
import random
import re
import shutil
import sqlite3
import sys
import time

KEY = "RAW_COMMAND"
ID_RE = re.compile(r"^[ \t]*#[ \t]*overclockingID[ \t]*[=:][ \t]*(\S+)", re.M)
SHEBANG_RE = re.compile(r"^#!/bin/bash[ \t]*\n", re.M)
HEREDOC_START_RE = re.compile(r"<<'EOF'\n")


def classify(raw):
    """('has-id', id) | ('missing', None) | ('empty', None)"""
    if not raw or not raw.strip():
        return "empty", None
    m = ID_RE.search(raw)
    if m:
        return "has-id", m.group(1)
    return "missing", None


def stamp(raw, oid):
    """Insert the id comment line right after the #!/bin/bash line."""
    line = "# overclockingID=%s\n" % oid
    m = SHEBANG_RE.search(raw)
    if m:
        return raw[:m.end()] + line + raw[m.end():]
    m = HEREDOC_START_RE.search(raw)
    if m:
        return raw[:m.end()] + line + raw[m.end():]
    return line + raw


def new_id(name, taken):
    for _ in range(100):
        oid = "%s-%d" % (name, random.randint(100000, 999999))
        if oid not in taken:
            return oid
    raise RuntimeError("could not generate a unique id for " + name)


def main():
    ap = argparse.ArgumentParser(description="Add missing overclockingID to overclocks in the local DB")
    ap.add_argument("--db", required=True)
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--no-backup", action="store_true")
    ap.add_argument("--id", action="append", dest="ids")
    ap.add_argument("--list", action="store_true")
    a = ap.parse_args()

    conn = sqlite3.connect(a.db)
    rows = conn.execute(
        "SELECT OverclockId, GpuId, Value FROM overclocks WHERE Key = ? ORDER BY OverclockId", (KEY,)
    ).fetchall()
    taken = set()
    for _name, _gpu, val in rows:
        st, oid = classify(val)
        if oid:
            taken.add(oid)

    todo = []
    for name, gpu, val in rows:
        if a.ids and name not in a.ids:
            continue
        st, oid = classify(val)
        if a.list:
            print("%-9s %-40s %s" % (st, name, oid or ""))
            continue
        if st == "missing":
            todo.append((name, gpu, val))
        elif st == "empty":
            print("skip (empty): %s" % name)
    if a.list:
        return 0

    changes = []
    for name, gpu, val in todo:
        oid = new_id(name, taken)
        taken.add(oid)
        changes.append((name, gpu, oid, stamp(val, oid)))
        print("%s: %s" % ("add" if a.apply else "would add", oid))

    print("\n%d overclock(s) %s, %d already had an id" % (
        len(changes), "updated" if a.apply else "to update (dry run, use --apply)",
        sum(1 for r in rows if classify(r[2])[0] == "has-id")))
    if not a.apply or not changes:
        return 0

    if not a.no_backup:
        bak = "%s.%s.bak" % (a.db, time.strftime("%Y%m%d-%H%M%S"))
        shutil.copy2(a.db, bak)
        print("backup: " + bak)
    with conn:
        for name, gpu, oid, newval in changes:
            conn.execute(
                "UPDATE overclocks SET Value = ? WHERE OverclockId = ? AND GpuId = ? AND Key = ?",
                (newval, name, gpu, KEY),
            )
    print("done")
    return 0


if __name__ == "__main__":
    sys.exit(main())
PYEOF
