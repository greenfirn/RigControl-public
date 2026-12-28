#!/usr/bin/env python3
import argparse
import json
import os
import re
import sys
import urllib.error
import urllib.request

BUILTIN_REPO = {
    "xmrig": "xmrig/xmrig",
    "bzminer": "bzminer/bzminer",
    "wildrig-multi": "andru-kun/wildrig-multi",
    "wildrig-ng": "andru-kun/wildrig-ng",
    "srbminer": "doktor83/SRBMiner-Multi",
    "srbminer-multi": "doktor83/SRBMiner-Multi",
    "srbminer-gpu": "doktor83/SRBMiner-Multi",
    "srbminer-cpu": "doktor83/SRBMiner-Multi",
    "srbminer-multi-cpu": "doktor83/SRBMiner-Multi",
    "rigel": "rigelminer/rigel",
    "lolminer": "Lolliedieb/lolMiner-releases",
    "onezerominer": "OneZeroMiner/OneZeroMiner",
    "gminer": "develsoftware/GMinerRelease",
    "teamredminer": "todxx/teamredminer",
    "trex": "trexminer/T-Rex",
    "t-rex": "trexminer/T-Rex",
}
BUILTIN_STRIP_V = {"xmrig", "onezerominer", "teamredminer"}
DEFAULT_PATH = "static/config/miners.json"


def api_get(url, token):
    req = urllib.request.Request(url, headers={
        "Accept": "application/vnd.github+json",
        "User-Agent": "rigcontrol-template-version-updater",
    })
    if token:
        req.add_header("Authorization", "Bearer " + token)
    with urllib.request.urlopen(req, timeout=20) as r:
        return json.loads(r.read().decode("utf-8"))


def latest_tag(repo, token):
    try:
        tag = (api_get(f"https://api.github.com/repos/{repo}/releases/latest", token) or {}).get("tag_name")
        if tag:
            return tag
    except urllib.error.HTTPError as e:
        if e.code != 404:
            raise
    for rel in api_get(f"https://api.github.com/repos/{repo}/releases?per_page=10", token) or []:
        if not rel.get("draft") and rel.get("tag_name"):
            return rel["tag_name"]
    return None


def repo_for(name, miner):
    url = str(miner.get("install_url") or "")
    m = re.match(r"https://github\.com/([^/]+/[^/]+)/releases/download/", url)
    if m:
        return m.group(1), "v%VERSION%" in url
    if name in BUILTIN_REPO:
        return BUILTIN_REPO[name], name in BUILTIN_STRIP_V
    return None, False


def main():
    ap = argparse.ArgumentParser(description="Set the version tag of known miner templates from the latest GitHub release.")
    ap.add_argument("templates", nargs="?", default=DEFAULT_PATH, help=f"miners.json to update ( default {DEFAULT_PATH} ), an older templates.json with known_miners works too")
    ap.add_argument("-m", "--miner", action="append", default=[], help="only this miner template ( repeatable ), default all")
    ap.add_argument("--write", action="store_true", help="write the changes ( default: only show them )")
    a = ap.parse_args()
    token = os.environ.get("GITHUB_TOKEN", "")
    with open(a.templates, encoding="utf-8") as f:
        cfg = json.load(f)
    known = cfg.get("known_miners") if isinstance(cfg, dict) and isinstance(cfg.get("known_miners"), dict) else cfg
    if not isinstance(known, dict) or not all(isinstance(v, dict) for v in known.values()):
        print("no miners found in " + a.templates, file=sys.stderr)
        return 1
    wanted = set(a.miner)
    unknown = wanted - set(known)
    if unknown:
        print("unknown miner template: " + ", ".join(sorted(unknown)), file=sys.stderr)
        return 1
    cache, changed, failed = {}, 0, 0
    for name, miner in known.items():
        if wanted and name not in wanted:
            continue
        repo, strip_v = repo_for(name, miner)
        old = miner.get("version", "")
        if not repo:
            print(f"[skip] {name}: no GitHub repo ( no GitHub install_url, not a built-in miner )")
            continue
        if repo not in cache:
            try:
                cache[repo] = latest_tag(repo, token)
            except Exception as e:
                cache[repo] = None
                print(f"[warn] {repo}: {e}", file=sys.stderr)
        tag = cache[repo]
        if not tag:
            failed += 1
            print(f"[fail] {name} ( {repo} ): no release found, kept {old or '<unset>'}")
            continue
        new = tag[1:] if strip_v and tag[:1] in "vV" else tag
        if new == old:
            print(f"[ok]   {name} ( {repo} ): {old} up to date")
        else:
            changed += 1
            miner["version"] = new
            print(f"[new]  {name} ( {repo} ): {old or '<unset>'} -> {new}")
    if not changed:
        print("No changes." + (f" {failed} could not be checked." if failed else ""))
        return 0 if not failed else 2
    if not a.write:
        print(f"{changed} change(s) found, {a.templates} NOT written ( add --write ).")
        return 0
    with open(a.templates, "w", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(cfg, indent=4, ensure_ascii=False) + "\n")
    print(f"{changed} change(s) written to {a.templates}. Dashboard: reload it ( Ctrl+F5 ), or Settings > Miners > Templates > Load from server, then Apply.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
