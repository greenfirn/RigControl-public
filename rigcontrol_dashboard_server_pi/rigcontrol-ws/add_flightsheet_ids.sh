sudo tee add_flightsheet_ids.py > /dev/null <<'PYEOF'
"""
Standalone script: adds the missing "flightsheetID" to existing flightsheets in
the local SQLite flightsheets DB (rigcontrol_flightsheets.db), IN PLACE.

The dashboard now stamps every flightsheet it saves with a unique
"flightsheetID" ("<flightsheet name>-<6 random digits>") as the FIRST key of the
rig-gpu.json body. Flightsheets saved before that have none. This script gives
each of them one without touching anything else in the saved text.

- Only the JSON bodies ({"items": [...]}) inside the saved command are changed,
  the new key is inserted right after the opening "{" so it is the first key.
- Every JSON body of one flightsheet (gpu / cpu / aux blocks) gets the same id.
- A flightsheet that already has an id is left alone (safe to run repeatedly).
- Legacy KEY "value" flightsheets (no JSON body) are skipped: run
  migrate_flightsheets_to_json.py first, or just re-save them in the dashboard.
- ids are unique: checked against every id already in the DB.
- UpdatedAt is not changed.

Does NOT touch DynamoDB. With USE_AWS_DB=true this only updates the local copy,
re-save a flightsheet in the dashboard to push it to AWS.

Stop the dashboard server (or avoid saving flightsheets) while this runs.

Usage:
    python3 add_flightsheet_ids.py --db /path/to/rigcontrol_flightsheets.db [options]

Options:
    --db PATH     Path to rigcontrol_flightsheets.db (required)
    --apply       Actually write changes. Without it this is a dry run.
    --no-backup   Skip the timestamped .bak copy (a backup is made by default
                  whenever --apply changes anything)
    --id NAME     Only this flightsheet (repeatable)
    --list        List every flightsheet and its id status, then exit

Examples:
    python3 add_flightsheet_ids.py --db ./rigcontrol_flightsheets.db --list
    python3 add_flightsheet_ids.py --db ./rigcontrol_flightsheets.db
    python3 add_flightsheet_ids.py --db ./rigcontrol_flightsheets.db --apply
"""
import argparse
import json
import random
import re
import shutil
import sqlite3
import sys
import time

KEY = "RAW_COMMAND"
HEREDOC = re.compile(r"(<<'EOF'\n)([\s\S]*?)(\n[ \t]*EOF[ \t]*(?=\n|$))")
ID_RE = re.compile(r'"flightsheetID"\s*:\s*"([^"]*)"')


def json_body(text):
    """True if text is a JSON object with an items list."""
    t = text.strip()
    if not t.startswith("{"):
        return False
    try:
        data = json.loads(t)
    except ValueError:
        return False
    return isinstance(data, dict) and isinstance(data.get("items"), list)


def classify(raw):
    """('has-id', id) | ('missing', None) | ('legacy', None) | ('empty', None)"""
    if not raw or not raw.strip():
        return "empty", None
    m = ID_RE.search(raw)
    if m and m.group(1):
        return "has-id", m.group(1)
    bodies = [mt.group(2) for mt in HEREDOC.finditer(raw)]
    if any(json_body(b) for b in bodies):
        return "missing", None
    if json_body(raw):
        return "missing", None
    return "legacy", None


def stamp(raw, fid):
    """Insert "flightsheetID" as the first key of every JSON body. Returns new text."""
    def one(body):
        i = body.index("{")
        new = body[:i + 1] + '\n  "flightsheetID": ' + json.dumps(fid) + "," + body[i + 1:]
        data = json.loads(new.strip())
        assert next(iter(data)) == "flightsheetID"
        return new

    count = 0

    def repl(mt):
        nonlocal count
        body = mt.group(2)
        if not json_body(body):
            return mt.group(0)
        count += 1
        return mt.group(1) + one(body) + mt.group(3)

    out = HEREDOC.sub(repl, raw)
    if count == 0 and json_body(raw):
        lead = raw[:len(raw) - len(raw.lstrip())]
        out = lead + one(raw.lstrip())
    return out


def new_id(name, taken):
    for _ in range(100):
        fid = "%s-%d" % (name, random.randint(100000, 999999))
        if fid not in taken:
            return fid
    raise RuntimeError("could not generate a unique id for " + name)


def main():
    ap = argparse.ArgumentParser(description="Add missing flightsheetID to flightsheets in the local DB")
    ap.add_argument("--db", required=True)
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--no-backup", action="store_true")
    ap.add_argument("--id", action="append", dest="ids")
    ap.add_argument("--list", action="store_true")
    a = ap.parse_args()

    conn = sqlite3.connect(a.db)
    rows = conn.execute(
        "SELECT FlightsheetId, GpuId, Value FROM flightsheets WHERE Key = ? ORDER BY FlightsheetId", (KEY,)
    ).fetchall()
    taken = set()
    for _name, _gpu, val in rows:
        st, fid = classify(val)
        if fid:
            taken.add(fid)

    todo = []
    for name, gpu, val in rows:
        if a.ids and name not in a.ids:
            continue
        st, fid = classify(val)
        if a.list:
            print("%-9s %-40s %s" % (st, name, fid or ""))
            continue
        if st == "missing":
            todo.append((name, gpu, val))
        elif st == "legacy":
            print("skip (legacy format, run migrate_flightsheets_to_json.py or re-save in the dashboard): %s" % name)
        elif st == "empty":
            print("skip (empty): %s" % name)
    if a.list:
        return 0

    changes = []
    for name, gpu, val in todo:
        fid = new_id(name, taken)
        taken.add(fid)
        changes.append((name, gpu, fid, stamp(val, fid)))
        print("%s: %s" % ("add" if a.apply else "would add", fid))

    print("\n%d flightsheet(s) %s, %d already had an id" % (
        len(changes), "updated" if a.apply else "to update (dry run, use --apply)",
        sum(1 for r in rows if classify(r[2])[0] == "has-id")))
    if not a.apply or not changes:
        return 0

    if not a.no_backup:
        bak = "%s.%s.bak" % (a.db, time.strftime("%Y%m%d-%H%M%S"))
        shutil.copy2(a.db, bak)
        print("backup: " + bak)
    with conn:
        for name, gpu, fid, newval in changes:
            conn.execute(
                "UPDATE flightsheets SET Value = ? WHERE FlightsheetId = ? AND GpuId = ? AND Key = ?",
                (newval, name, gpu, KEY),
            )
    print("done")
    return 0


if __name__ == "__main__":
    sys.exit(main())
PYEOF
