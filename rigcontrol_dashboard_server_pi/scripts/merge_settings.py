#!/usr/bin/env python3
"""add the options that are in the new file but missing in yours, never change a value you already have

usage: merge_settings.py env|json|compose OLD NEW [--dry]

prints the options that were added (with --dry: that would be added) on one line.
prints __REPLACED__ when the json file was empty or not valid json and the new default was written (--dry: would be written)
"""
import json
import re
import sys


def merge_env(old_p, new_p, dry):
    old_text = open(old_p).read()
    have = {m.group(1) for l in old_text.split("\n") for m in [re.match(r"^#?\s*([A-Z][A-Z0-9_]*)=", l)] if m}
    add = []
    for l in open(new_p).read().split("\n"):
        m = re.match(r"^([A-Z][A-Z0-9_]*)=", l)
        if m and m.group(1) not in have:
            add.append(l)
    if add and not dry:
        open(old_p, "w").write(old_text.rstrip("\n") + "\n" + "\n".join(add) + "\n")
    return [l.split("=")[0] for l in add]


def json_indent(path):
    try:
        for line in open(path).read().split("\n")[1:6]:
            n = len(line) - len(line.lstrip(" "))
            if n:
                return n
    except Exception:
        pass
    return 2


def merge_json(old_p, new_p, dry):
    new = json.load(open(new_p))
    ind = json_indent(old_p)
    try:
        old = json.load(open(old_p))
    except Exception:
        old = None
    if not isinstance(old, dict):
        if not dry:
            json.dump(new, open(old_p, "w"), indent=ind, ensure_ascii=False)
        return ["__REPLACED__"]
    added = []

    def merge(o, n, path):
        for k, v in n.items():
            if k == "last_updated":
                continue
            if k not in o:
                o[k] = v
                added.append(path + k)
            elif isinstance(o[k], dict) and isinstance(v, dict):
                merge(o[k], v, path + k + ".")

    merge(old, new, "")
    if added and not dry:
        json.dump(old, open(old_p, "w"), indent=ind, ensure_ascii=False)
    return added


# ---------- docker-compose.yml (line based, keeps your comments, order and values) ----------
def is_blank_or_comment(line):
    s = line.strip()
    return s == "" or s.startswith("#")


def indent_of(line):
    return len(line) - len(line.lstrip(" "))


def find_services(lines):
    start = next((i for i, l in enumerate(lines) if re.match(r"^services:\s*$", l)), None)
    if start is None:
        return None, None, []
    end = len(lines)
    for i in range(start + 1, len(lines)):
        if not is_blank_or_comment(lines[i]) and indent_of(lines[i]) == 0:
            end = i
            break
    heads = [i for i in range(start + 1, end) if re.match(r"^  [A-Za-z0-9_.-]+:\s*$", lines[i])]
    services = []
    for n, h in enumerate(heads):
        stop = heads[n + 1] if n + 1 < len(heads) else end
        services.append((lines[h].strip()[:-1], h, stop))
    return start, end, services


def parse_sections(lines, h, stop):
    """sections of one service: name -> dict(kind, first, last, items[(id, index)])"""
    sections = {}
    i = h + 1
    while i < stop:
        l = lines[i]
        m = re.match(r"^    ([A-Za-z0-9_.-]+):\s*(.*?)\s*$", l)
        if m and not l.lstrip().startswith("#"):
            name, rest = m.group(1), m.group(2)
            j = i + 1
            while j < stop and (is_blank_or_comment(lines[j]) or indent_of(lines[j]) > 4 or lines[j].startswith("    - ")):
                j += 1
            last = j - 1
            while last > i and is_blank_or_comment(lines[last]):
                last -= 1
            if rest and not rest.startswith("#"):
                kind, items = "scalar", []
            else:
                items = [(item_id(name, lines[k]), k) for k in range(i + 1, last + 1) if re.match(r"^\s*- ", lines[k])]
                kind = "list" if items else "block"
            sections[name] = {"kind": kind, "first": i, "last": last, "items": items}
            i = last + 1
        else:
            i += 1
    return sections


def item_id(section, line):
    v = re.sub(r"^\s*-\s*", "", line.rstrip("\r\n")).strip().strip("'\"")
    if section == "environment":
        return v.split("=", 1)[0]
    if section == "volumes":
        parts = v.split(":")
        return parts[1] if len(parts) >= 2 else v
    return v


def merge_compose(old_p, new_p, dry):
    old_raw = open(old_p, newline="").read()
    eol = "\r\n" if "\r\n" in old_raw else "\n"
    old = old_raw.splitlines()
    new = open(new_p, newline="").read().splitlines()
    ostart, oend, oserv = find_services(old)
    nstart, nend, nserv = find_services(new)
    if ostart is None or nstart is None:
        raise SystemExit("could not find 'services:' in the compose file")
    added = []
    inserts = []   # (index to insert after, [lines])  applied from the bottom up
    old_by_name = {n: (h, s) for n, h, s in oserv}
    for name, nh, nstop in nserv:
        nsec = parse_sections(new, nh, nstop)
        if name not in old_by_name:
            block = list(new[nh:nstop])
            while block and is_blank_or_comment(block[-1]):
                block.pop()
            last_old = oend - 1
            while last_old > ostart and is_blank_or_comment(old[last_old]):
                last_old -= 1
            inserts.append((last_old, [""] + block))
            added.append(name + " (new service)")
            continue
        oh, ostop = old_by_name[name]
        osec = parse_sections(old, oh, ostop)
        for sname, sec in nsec.items():
            if sname not in osec:
                block = new[sec["first"]:sec["last"] + 1]
                inserts.append((_service_last(old, oh, ostop), block))
                added.append(f"{name}.{sname}")
            elif sec["kind"] == "list" and osec[sname]["kind"] == "list":
                have = {i for i, _ in osec[sname]["items"]}
                missing = [(i, new[k]) for i, k in sec["items"] if i not in have]
                if missing:
                    inserts.append((osec[sname]["last"], [l for _, l in missing]))
                    added += [f"{name}.{sname}.{i}" for i, _ in missing]
    if inserts and not dry:
        for after, block in sorted(inserts, key=lambda x: x[0], reverse=True):
            old[after + 1:after + 1] = block
        open(old_p, "w", newline="").write(eol.join(old) + (eol if old_raw.endswith(("\n", "\r\n")) else ""))
    return added


def _service_last(lines, h, stop):
    last = stop - 1
    while last > h and is_blank_or_comment(lines[last]):
        last -= 1
    return last


def main(argv):
    dry = "--dry" in argv
    args = [a for a in argv if a != "--dry"]
    if len(args) != 4 or args[1] not in ("env", "json", "compose"):
        print(__doc__)
        return 2
    fn = {"env": merge_env, "json": merge_json, "compose": merge_compose}[args[1]]
    print(" ".join(fn(args[2], args[3], dry)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
