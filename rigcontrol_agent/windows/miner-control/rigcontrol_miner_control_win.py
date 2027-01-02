import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import threading
import time
import urllib.parse
import urllib.request
import zipfile

MC_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(MC_DIR)
MINERS_DIR = os.environ.get("RIGCONTROL_MINERS_DIR") or os.path.join(ROOT, "miners")
LOGS_DIR = os.path.join(MC_DIR, "logs")
STATE_FILE = os.path.join(MC_DIR, "miner_control_state.json")
SLOTS = ("cpu", "gpu", "aux")
RESTART_DELAY_SECONDS = 10
GRACEFUL_WAIT_SECONDS = 10
PIDS_DIR = os.path.join(MC_DIR, "pids")
MINER_CONSOLE = os.environ.get("RIGCONTROL_MINER_CONSOLE", "1") != "0"
MINER_MINIMIZED = os.environ.get("RIGCONTROL_MINER_MINIMIZED", "1") != "0"
_lock = threading.RLock()
_procs = {}
_stop_flags = {}
_threads = {}
_log = print


def set_logger(fn):
    global _log
    _log = fn


MINER_LATEST_VERSIONS = True
GITHUB_TOKEN = ""
_latest_cache = {}


def set_latest(enabled, token=""):
    global MINER_LATEST_VERSIONS, GITHUB_TOKEN
    MINER_LATEST_VERSIONS = bool(enabled)
    GITHUB_TOKEN = str(token or "").strip()


def set_console(visible, minimized=True):
    global MINER_CONSOLE, MINER_MINIMIZED
    MINER_CONSOLE = bool(visible)
    MINER_MINIMIZED = bool(minimized)


def _migrate_old_layout():
    """Files of earlier versions lived in the agent folder: the flightsheets, the state, the OC script, the PID files and the
    miner logs are moved into the miner-control folder ( once, nothing is overwritten )"""
    import shutil
    pairs = [(os.path.join(ROOT, f"rig-{s}.json"), os.path.join(MC_DIR, f"rig-{s}.json")) for s in ("cpu", "gpu", "aux")]
    pairs += [(os.path.join(ROOT, "miner_control_state.json"), STATE_FILE), (os.path.join(ROOT, "gpu_apply_ocs.sh"), OC_SCRIPT)]
    for sub_dir, pat in (("pids", re.compile(r"^(cpu|gpu|aux)_miner\.pid$")), ("logs", re.compile(r"^miner-(cpu|gpu|aux)\.log$"))):
        old = os.path.join(ROOT, sub_dir)
        if os.path.isdir(old):
            for n in os.listdir(old):
                if pat.match(n):
                    pairs.append((os.path.join(old, n), os.path.join(MC_DIR, sub_dir, n)))
    for src, dst in pairs:
        try:
            if os.path.isfile(src) and not os.path.exists(dst):
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                shutil.move(src, dst)
        except OSError:
            pass


def rig_file(slot):
    return os.path.join(MC_DIR, f"rig-{slot}.json")


def slot_configured(slot):
    return os.path.exists(rig_file(slot))


def _load_state():
    try:
        with open(STATE_FILE, "r", encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def _save_state(state):
    tmp = STATE_FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(state, f, indent=2)
    os.replace(tmp, STATE_FILE)


def _set_desired(slot, running):
    with _lock:
        st = _load_state()
        st.setdefault("slots", {}).setdefault(slot, {})["desired"] = "running" if running else "stopped"
        _save_state(st)


def _set_reset_oc(slot, value, power_limit=""):
    with _lock:
        st = _load_state()
        sl = st.setdefault("slots", {}).setdefault(slot, {})
        sl["reset_oc"] = bool(value)
        sl["reset_power_limit"] = str(power_limit or "")
        _save_state(st)


def _slot_reset_power_limit(slot):
    return str(_load_state().get("slots", {}).get(slot, {}).get("reset_power_limit") or "")


def _slot_reset_oc(slot):
    return bool(_load_state().get("slots", {}).get(slot, {}).get("reset_oc"))


def _desired_running(slot):
    return _load_state().get("slots", {}).get(slot, {}).get("desired") == "running"


def _set_enabled(slot, enabled):
    """The requested state of a slot: what `systemctl enable / disable miner-control_<slot>` means on Ubuntu ( start at boot or not )"""
    with _lock:
        st = _load_state()
        st.setdefault("slots", {}).setdefault(slot, {})["enabled"] = bool(enabled)
        _save_state(st)


def _enabled(slot):
    """True / False as requested by the last enable / disable call, None when the dashboard never asked"""
    v = _load_state().get("slots", {}).get(slot, {}).get("enabled")
    return v if isinstance(v, bool) else None


def _set_requested(key, value, slot=None):
    """Remembers the id of the flightsheet ( per slot ) or of the overclock script ( key overclock_id ) that was applied"""
    with _lock:
        st = _load_state()
        if slot:
            st.setdefault("slots", {}).setdefault(slot, {})[key] = str(value or "")
        else:
            st[key] = str(value or "")
        _save_state(st)


def _boot_time():
    """Windows start time ( seconds, rounded ) or None when it cannot be read"""
    try:
        import ctypes
        ms = ctypes.windll.kernel32.GetTickCount64()
        return int((time.time() - ms / 1000.0) // 60 * 60)
    except Exception:
        return None


_TEE_RE = re.compile(
    r"tee\s+(?:-a\s+)?(?:\"|')?[^\s\"'<>]*rig-(cpu|gpu|aux)\.json(?:\"|')?\s*(?:>\s*/dev/null\s*)?<<\s*(?:'EOF'|\"EOF\"|EOF)[ \t]*\r?\n(.*?)\r?\n[ \t]*EOF[ \t]*(?:\r?\n|$)",
    re.S,
)
_RESTART_RE = re.compile(r"systemctl\s+restart\b[^\n]*?miner-control_(cpu|gpu|aux)", re.I)
_ENABLE_RE = re.compile(r"systemctl\s+(?:-\S+\s+)*(enable|disable)\b([^\n;&|]*?)miner-control_(cpu|gpu|aux)", re.I)


def parse_enable_disable(raw):
    """[ ( slot, True|False ) ] in the order of the `systemctl enable / disable miner-control_<slot>` lines of a command"""
    return [(m.group(3).lower(), m.group(1).lower() == "enable") for m in _ENABLE_RE.finditer(str(raw or ""))]


def parse_disable_now(raw):
    """slots of `systemctl [--no-block] disable --now miner-control_<slot>` ( disable and stop )"""
    out = []
    for line in re.split(r"[;\n]+", str(raw or "")):
        for m in _ENABLE_RE.finditer(line):
            if m.group(1).lower() == "disable" and re.search(r"--now\b", line):
                out.append(m.group(3).lower())
    return out


def parse_flightsheet_command(raw):
    """( blocks, restarts ): blocks = [ ( slot, json_text ) ] from the tee ... rig-<slot>.json heredocs, restarts = the slots a
    systemctl restart line names. blocks is empty when the text is not a flightsheet command"""
    text = str(raw or "")
    blocks = [(m.group(1).lower(), m.group(2)) for m in _TEE_RE.finditer(text)]
    restarts = []
    for m in _RESTART_RE.finditer(text):
        s = m.group(1).lower()
        if s not in restarts:
            restarts.append(s)
    return blocks, restarts


def handles_service_calls(raw):
    """A command with `systemctl enable / disable miner-control_<slot>` lines and no flightsheet in it"""
    return not parse_flightsheet_command(raw)[0] and bool(parse_enable_disable(raw))


def apply_service_calls(raw, worker_name):
    """Saves the enable / disable requests ( and does the restarts the command names ). ( returncode, text )"""
    out = []
    code = 0
    for slot, en in parse_enable_disable(raw):
        _set_enabled(slot, en)
        out.append(f"{slot}: {'enabled' if en else 'disabled'} ( {'starts' if en else 'does not start'} when Windows boots )")
    for slot in parse_disable_now(raw):
        try:
            out.append(f"{slot}: {stop_slot(slot, keep_desired=False)}")
        except Exception as e:
            out.append(f"{slot}: {e}")
            code = 1
    for slot in parse_flightsheet_command(raw)[1]:
        if slot_configured(slot):
            try:
                out.append(f"{slot}: {restart_slot(slot, worker_name)}")
            except Exception as e:
                out.append(f"{slot}: {e}")
                code = 1
    return code, "\n".join(out)


def handles_flightsheet(raw):
    return bool(parse_flightsheet_command(raw)[0])


def _safe_name(name):
    s = re.sub(r"[^A-Za-z0-9._-]", "_", str(name or "").strip())
    return s.strip(".") or "miner"


def _item_of(doc):
    items = doc.get("items") if isinstance(doc, dict) else None
    if not isinstance(items, list) or not items or not isinstance(items[0], dict):
        raise ValueError("the flightsheet has no items[0]")
    return items[0]


def _latest_release_tag(repo, asset=""):
    """Latest release tag of a GitHub repo ( cached 10 minutes ), "" when it can not be looked up. asset = the file name of the install link ( %VERSION% in it ):
    the newest release that has that file ( a Windows build can be released later than the others )"""
    ckey = repo + ("|" + asset if asset else "")
    hit = _latest_cache.get(ckey)
    if hit and time.time() - hit[0] < 600:
        return hit[1]
    tag = ""
    base, ctx = _miner_mirror()
    if base:
        # miner downloads from the dashboard server: it looks up the latest release
        try:
            req = urllib.request.Request(f"{base}/mirror/latest?repo={urllib.parse.quote(repo, safe='/')}" + (f"&asset={urllib.parse.quote(asset, safe='')}" if asset else ""), headers={"User-Agent": "RigControl-miner-control"})
            with urllib.request.urlopen(req, timeout=30, context=ctx) as r:
                tag = str(json.loads(r.read(100_000).decode("utf-8", "replace")).get("tag") or "")
        except Exception as e:
            _log(f"[MinerControl] latest version lookup for {repo} through the dashboard server failed ( {e} )")
        if tag:
            _latest_cache[ckey] = (time.time(), tag)
        return tag
    try:
        hdr = {"User-Agent": "RigControl-miner-control", "Accept": "application/vnd.github+json"}
        if GITHUB_TOKEN:
            hdr["Authorization"] = "Bearer " + GITHUB_TOKEN
        if asset:
            req = urllib.request.Request(f"https://api.github.com/repos/{repo}/releases?per_page=10", headers=hdr)
            with urllib.request.urlopen(req, timeout=20) as r:
                rels = json.loads(r.read(5_000_000).decode("utf-8", "replace"))
            for rel in rels if isinstance(rels, list) else []:
                t = str(rel.get("tag_name") or "")
                want = urllib.parse.unquote(asset).replace("%VERSION%", re.sub(r"^[vV]", "", t))
                if t and not rel.get("draft") and any(isinstance(a, dict) and a.get("name") == want for a in (rel.get("assets") or [])):
                    tag = t
                    break
        else:
            req = urllib.request.Request(f"https://api.github.com/repos/{repo}/releases/latest", headers=hdr)
            with urllib.request.urlopen(req, timeout=20) as r:
                tag = str(json.loads(r.read(1_000_000).decode("utf-8", "replace")).get("tag_name") or "")
    except Exception as e:
        _log(f"[MinerControl] latest version lookup for {repo} failed ( {e} )")
    if tag:
        _latest_cache[ckey] = (time.time(), tag)
    return tag


def _installed_version(name):
    """Newest installed version folder of a miner ( the one with an .installed marker ), "" when none"""
    base = os.path.join(MINERS_DIR, _safe_name(name))
    best, best_t = "", 0
    try:
        for d in os.listdir(base):
            m = os.path.join(base, d, ".installed")
            if os.path.exists(m) and os.path.getmtime(m) >= best_t:
                best, best_t = d, os.path.getmtime(m)
    except OSError:
        pass
    return best


def resolve_miner(doc):
    """Name, download url, checksum url, exe name, version and command line of a flightsheet"""
    it = _item_of(doc)
    mc = it.get("miner_config") if isinstance(it.get("miner_config"), dict) else {}
    name = str(mc.get("tpl_miner") or it.get("miner_alt") or mc.get("miner") or it.get("miner") or "").strip()
    if not name or name.lower() == "custom":
        raise ValueError("the flightsheet names no miner")
    version = str(it.get("version") or "").strip()
    fallback = str(it.get("version_fallback") or "").strip()
    url = str(mc.get("install_url_windows") or "").strip()
    sha_url = str(mc.get("install_sha256_url_windows") or "").strip()
    if (not version or version == "0") and "%VERSION%" in url:
        version = ""
        gh = re.match(r"^https://github\.com/([^/]+/[^/]+)/releases/download/", url)
        if MINER_LATEST_VERSIONS and gh:
            tag = _latest_release_tag(gh.group(1), os.path.basename(url.split("?")[0]))
            if tag:
                if "v%VERSION%" in url:
                    tag = re.sub(r"^[vV]", "", tag)
                version = tag
                had = _installed_version(name)
                _log(f"[MinerControl] latest version check: {name} installed {had or 'none'}, latest on GitHub {tag}" + ( ": up to date" if had == tag else ": installing the latest" ))
            else:
                version = _installed_version(name) or fallback
                _log(f"[MinerControl] latest version check: {name} GitHub not reachable, using {version or 'nothing'}" )
        else:
            version = fallback
    elif (not version or version == "0") and MINER_LATEST_VERSIONS:
        fixed = re.match(r"^https://github\.com/([^/]+/[^/]+)/releases/download/([^/]+)/", url)
        if fixed:
            old_tag = urllib.parse.unquote(fixed.group(2))
            tag = _latest_release_tag(fixed.group(1))
            old_ver = re.sub(r"^[vV]", "", old_tag)
            new_ver = re.sub(r"^[vV]", "", tag)
            if not tag:
                _log(f"[MinerControl] latest version check: {name} GitHub not reachable, keeping {old_tag} from the install link")
            elif new_ver == old_ver:
                _log(f"[MinerControl] latest version check: {name} install link {old_tag}, latest on GitHub {tag}: up to date")
            elif old_ver:
                url = url.replace(old_ver, new_ver)
                sha_url = sha_url.replace(old_ver, new_ver)
                version = new_ver
                had = _installed_version(name)
                _log(f"[MinerControl] latest version check: {name} install link {old_tag}, installed {had or 'none'}, latest on GitHub {tag}" + ( ": up to date" if had == new_ver else ": installing the latest" ))
    if version:
        url = url.replace("%VERSION%", version)
        sha_url = sha_url.replace("%VERSION%", version)
    sha_url = sha_url.replace("%INSTALL_URL%", url)
    exe = str(mc.get("bin_windows") or name).strip()
    if not os.path.splitext(exe)[1]:
        exe += ".exe"
    return {
        "name": name,
        "url": url,
        "sha_url": sha_url,
        "exe": exe,
        "version": version,
        "command": str(it.get("miner_command") or "").strip(),
        "reset_oc": str(it.get("reset_oc") or "").strip().lower() in ("true", "1", "yes"),
        "reset_power_limit": str(it.get("mc_reset_power_limit") or "").strip(),
        "api_host": str(it.get("api_host") or "").strip(),
        "api_port": str(it.get("api_port") or "").strip(),
        "flightsheet_id": str(doc.get("flightsheetID") or ""),
        "apply_oc": str(it.get("apply_oc") or "").strip().lower() in ("true", "1", "yes"),
        "oc_algo": str(it.get("mc_oc_algo") or "").strip(),
        "apply_fans": str(it.get("apply_fans") or "").strip().lower() in ("true", "1", "yes"),
        "fan_algo": str(it.get("mc_fan_algo") or "").strip(),
        "algo": str(mc.get("algo") or ""),
        "pass": str(mc.get("pass") or ""),
        "pool": str(mc.get("url") or ""),
        "pool_urls": [str(u) for u in (it.get("pool_urls") or []) if str(u)],
        "template": str(mc.get("template") or ""),
        "wallet_address": str(mc.get("wallet_address") or ""),
    }


def _http_get(url, dest=None, timeout=60):
    req = urllib.request.Request(url, headers={"User-Agent": "RigControl-miner-control"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        if dest is None:
            return r.read(1_000_000)
        with open(dest, "wb") as f:
            shutil.copyfileobj(r, f)
    return None


def _is_github_release(url):
    return bool(re.match(r"^https://github\.com/[^/]+/[^/]+/releases/download/[^/]+/[^/?#]+", url))


def _github_digest(url):
    """sha256 of a GitHub release asset from the releases api ( asset "digest": "sha256:<hex>" )"""
    m = re.match(r"^https://github\.com/([^/]+)/([^/]+)/releases/download/([^/]+)/([^/?#]+)", url)
    if not m:
        raise ValueError("not a GitHub release download link")
    owner, repo, tag, fname = (urllib.parse.unquote(x) for x in m.groups())
    api = f"https://api.github.com/repos/{owner}/{repo}/releases/tags/{urllib.parse.quote(tag)}"
    doc = json.loads(_http_get(api).decode("utf-8", "replace"))
    for a in doc.get("assets") or []:
        if a.get("name") == fname:
            d = str(a.get("digest") or "")
            if d.lower().startswith("sha256:") and re.fullmatch(r"[0-9a-fA-F]{64}", d[7:]):
                return d[7:].lower()
            raise ValueError(f"{fname} has no sha256 digest")
    raise ValueError(f"{fname} not found in release {tag}")


_MIRROR = {"checked": False, "base": "", "ctx": None, "verify": False}


def _conf_value(key):
    try:
        with open(os.path.join(ROOT, "rigcontrol_agent.conf"), "r", encoding="utf-8", errors="replace") as f:
            val = ""
            for line in f:
                line = line.strip()
                if line.startswith(key + "="):
                    val = line.split("=", 1)[1].strip().strip("\"'")
            return val
    except OSError:
        return ""


def _miner_mirror():
    """( base, ssl context ) when Settings > Workers > Updates > miner downloads is on at the dashboard server, else ( "", None ). Asked once"""
    if _MIRROR["checked"]:
        return _MIRROR["base"], _MIRROR["ctx"]
    _MIRROR["checked"] = True
    import ssl
    host = _conf_value("BROKER_HOST")
    ca = _conf_value("MQTT_CA_FILE") or r"C:\rigcontrol\ca.crt"
    port = _conf_value("MIRROR_PORT") or "8081"
    mpath = _conf_value("MIRROR_PATH") or "/dashboard"
    if not host or not os.path.isfile(ca):
        return "", None
    try:
        ctx = ssl.create_default_context(cafile=ca)
        base = f"https://{host}:{port}{mpath}"
        with urllib.request.urlopen(urllib.request.Request(base + "/mirror/status"), timeout=8, context=ctx) as r:
            st = r.read(2000).decode("utf-8", "replace").replace(" ", "")
            if '"miners":true' in st:
                _MIRROR["base"], _MIRROR["ctx"] = base, ctx
                _MIRROR["verify"] = '"verify":true' in st
                _log(f"[MinerControl] miner downloads come from the dashboard server ( {host} )")
    except Exception as e:
        _log(f"[MinerControl] dashboard server miner mirror not used ( {e} )")
    return _MIRROR["base"], _MIRROR["ctx"]


def _download(url, dest, sha_url=""):
    """True when the dashboard server provided the file ( it has checked its sha256 ), None for a direct download"""
    base, ctx = _miner_mirror()
    if base:
        # no fallback to the miner's host: if the server can not provide it the install stops
        link = f"{base}/mirror/miner?u={urllib.parse.quote(url, safe='')}&s={urllib.parse.quote(sha_url or '', safe='')}&r=0"
        last = None
        for attempt in (1, 2, 3):
            try:
                _log(f"[MinerControl] Downloading from the dashboard server: {url} (attempt {attempt})")
                req = urllib.request.Request(link, headers={"User-Agent": "RigControl-miner-control"})
                with urllib.request.urlopen(req, timeout=600, context=ctx) as r, open(dest, "wb") as f:
                    shutil.copyfileobj(r, f)
                if os.path.getsize(dest) > 0:
                    return not _MIRROR["verify"]
            except Exception as e:
                last = e
                _log(f"[MinerControl] Download from the server failed: {e}")
            time.sleep(3)
        raise RuntimeError(f"the dashboard server could not provide {url} ( see the dashboard Action Output ): {last}")
    last = None
    for attempt in (1, 2, 3):
        try:
            _log(f"[MinerControl] Downloading {url} (attempt {attempt})")
            _http_get(url, dest)
            if os.path.getsize(dest) > 0:
                return
        except Exception as e:
            last = e
            _log(f"[MinerControl] Download failed: {e}")
        time.sleep(2)
    raise RuntimeError(f"could not download {url}: {last}")


def _sha256_of(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def _expected_sha256(sha_url, filename):
    text = _http_get(sha_url).decode("utf-8", "replace")
    lines = [ln.strip() for ln in text.splitlines() if ln.strip()]
    for ln in lines:
        m = re.match(r"^([A-Fa-f0-9]{64})\s+\*?(\S+)\s*$", ln)
        if m and os.path.basename(m.group(2)) == filename:
            return m.group(1).lower()
    for ln in lines:
        m = re.search(r"\b([A-Fa-f0-9]{64})\b", ln)
        if m:
            return m.group(1).lower()
    raise RuntimeError(f"no sha256 found in {sha_url}")


def _safe_extract_zip(zf, dest):
    base = os.path.realpath(dest)
    for info in zf.infolist():
        target = os.path.realpath(os.path.join(dest, info.filename))
        if target != base and not target.startswith(base + os.sep):
            raise RuntimeError(f"unsafe path in the archive: {info.filename}")
    zf.extractall(dest)


def _safe_extract_tar(tf, dest):
    base = os.path.realpath(dest)
    for m in tf.getmembers():
        target = os.path.realpath(os.path.join(dest, m.name))
        if target != base and not target.startswith(base + os.sep):
            raise RuntimeError(f"unsafe path in the archive: {m.name}")
        if m.issym() or m.islnk():
            raise RuntimeError(f"link in the archive: {m.name}")
    tf.extractall(dest)


def _find_exe(folder, exe):
    want = exe.lower()
    for dirpath, _dirs, files in os.walk(folder):
        for fn in files:
            if fn.lower() == want:
                return os.path.join(dirpath, fn)
    return None


def install_miner(info):
    """Downloads and verifies the miner into <agent root>\\miners\\<name>\\<version>, returns the path of its exe. Nothing is
    downloaded when that version is already there"""
    if not info["url"]:
        raise ValueError(f"{info['name']}: the flightsheet has no install_url_windows ( set it in the miner template )")
    ver = info["version"] or hashlib.sha1(info["url"].encode()).hexdigest()[:10]
    folder = os.path.join(MINERS_DIR, _safe_name(info["name"]), _safe_name(ver))
    marker = os.path.join(folder, ".installed")
    if os.path.exists(marker):
        try:
            with open(marker, "r", encoding="utf-8") as f:
                if f.read().strip() == info["url"]:
                    found = _find_exe(folder, info["exe"])
                    if found:
                        _log(f"[MinerControl] {info['name']} {ver} already installed")
                        return found
        except Exception:
            pass
    os.makedirs(MINERS_DIR, exist_ok=True)
    fname = os.path.basename(info["url"].split("?")[0]) or "miner.download"
    tmpdir = tempfile.mkdtemp(prefix="rcdl_", dir=MINERS_DIR)
    try:
        archive = os.path.join(tmpdir, fname)
        from_server = _download(info["url"], archive, info["sha_url"])
        expected = ""
        if from_server:
            _log(f"[MinerControl] sha256 of {fname} was checked by the dashboard server")
        elif _is_github_release(info["url"]):
            try:
                expected = _github_digest(info["url"])
            except Exception as e:
                _log(f"[MinerControl] GitHub digest not available ( {e} )" + ( ", using the checksum link" if info["sha_url"] else "" ))
        if not from_server and not expected and info["sha_url"]:
            expected = _expected_sha256(info["sha_url"], fname)
        if from_server:
            pass
        elif expected:
            got = _sha256_of(archive)
            if expected != got:
                raise RuntimeError(f">> FAILED SHA << {fname}: expected {expected}, got {got}")
            _log(f"[MinerControl] sha256 OK for {fname}")
        else:
            _log(f"[MinerControl] No checksum link in the flightsheet, {fname} is not verified")
        staging = os.path.join(tmpdir, "x")
        os.makedirs(staging)
        low = fname.lower()
        if low.endswith(".zip"):
            with zipfile.ZipFile(archive) as zf:
                _safe_extract_zip(zf, staging)
        elif low.endswith((".tar.gz", ".tgz", ".tar.xz", ".tar.bz2", ".tar")):
            with tarfile.open(archive) as tf:
                _safe_extract_tar(tf, staging)
        elif low.endswith(".exe"):
            shutil.copy2(archive, os.path.join(staging, info["exe"]))
        else:
            raise RuntimeError(f"{fname}: only .zip, .tar.gz and .exe downloads are supported")
        if not _find_exe(staging, info["exe"]):
            raise RuntimeError(f"{info['exe']} not found in {fname} ( set bin_windows in the miner template )")
        if os.path.isdir(folder):
            shutil.rmtree(folder, ignore_errors=True)
        os.makedirs(os.path.dirname(folder), exist_ok=True)
        shutil.move(staging, folder)
        with open(os.path.join(folder, ".installed"), "w", encoding="utf-8") as f:
            f.write(info["url"])
        _log(f"[MinerControl] Installed {info['name']} {ver} in {folder}")
        return _find_exe(folder, info["exe"])
    finally:
        shutil.rmtree(tmpdir, ignore_errors=True)


def _split_command(cmd):
    if not cmd:
        return []
    import shlex
    if sys.platform == "win32":
        parts = shlex.split(cmd, posix=False)
        return [p[1:-1] if len(p) > 1 and p[0] == p[-1] and p[0] in "\"'" else p for p in parts]
    return shlex.split(cmd)


def cpu_threads_and_affinity(miner_name):
    """Same as miner-control on Ubuntu ( lib/03-cpu_threads.sh ): %CPU_THREADS% is all threads minus one; %CPU_AFFINITY% is only set
    for xmrig / rabid-miner-cpu on a 32 or 24 thread CPU: --cpu-affinity=<mask> with core 1 left out, empty otherwise"""
    total = os.cpu_count() or 1
    threads = max(1, total - 1)
    affinity = ""
    if str(miner_name).lower() in ("xmrig", "rabid-miner-cpu") and total in (32, 24):
        cores = [0] + list(range(2, total))
        affinity = "--cpu-affinity=0x%X" % sum(1 << c for c in cores)
    return threads, affinity


def resolve_tokens(cmd, info, worker_name):
    """Same tokens as miner-control on Ubuntu ( lib/00-get_rig_conf.sh resolve_tokens ): %WORKER_NAME%, %WALLET% ( the wallet template with
    %WALLET%/%WAL% replaced by the wallet address ), %WAL%, %PASS%, %URL%, %URL%[n], %ALGO%"""
    addr = info.get("wallet_address", "")
    tpl = (info.get("template", "") or "").replace("%WORKER_NAME%", worker_name)
    wallet = tpl.replace("%WALLET%", addr).replace("%WAL%", addr)
    pool = info.get("pool", "").replace("%WORKER_NAME%", worker_name).replace("%WALLET%", wallet)
    pw = info.get("pass", "").replace("%WORKER_NAME%", worker_name).replace("%WALLET%", wallet)
    urls = info.get("pool_urls") or []
    for _ in range(5):
        before = cmd
        cmd = cmd.replace("%WORKER_NAME%", worker_name).replace("%WALLET%", wallet).replace("%WAL%", addr).replace("%PASS%", pw)
        cmd = re.sub(r"%URL%\[(\d+)\]", lambda m: urls[int(m.group(1))] if int(m.group(1)) < len(urls) else "", cmd)
        cmd = cmd.replace("%URL%", pool).replace("%ALGO%", info.get("algo", ""))
        if cmd == before:
            break
    return cmd


def build_args(exe_path, info, worker_name):
    cmd = resolve_tokens(info["command"], info, worker_name)
    if "%CPU_THREADS%" in cmd or "%CPU_AFFINITY%" in cmd:
        threads, affinity = cpu_threads_and_affinity(info["name"])
        cmd = cmd.replace("%CPU_THREADS%", str(threads)).replace("%CPU_AFFINITY%", affinity)
    return [exe_path] + _split_command(cmd)


def _find_tool(names, env_key=None, extra=()):
    if env_key and os.environ.get(env_key) and os.path.isfile(os.environ[env_key]):
        return os.environ[env_key]
    for n in names:
        p = shutil.which(n)
        if p:
            return p
    for p in extra:
        if os.path.isfile(p):
            return p
    return None


_NVT_ERROR_RE = re.compile(r"^\s*SET .*\[[^\]]+\]\s*$")


def _run_tool(label, cmd, timeout=15, nvtool=False, tag="GPU-RESET"):
    """One reset call: a time limit, a failure is logged and ignored. True when it worked. py-nvtool prints a driver error as
    `SET ... [error]` and still exits 0, so for it the output is checked too, and what it printed is logged"""
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout,
                           creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0) if sys.platform == "win32" else 0)
        lines = [ln.rstrip() for ln in (r.stdout or "").splitlines() if ln.strip()]
        if nvtool:
            for ln in lines:
                _log(f"[{tag}]   {ln.strip()}")
        if r.returncode != 0:
            _log(f"[{tag}] WARNING: {label} failed ( exit {r.returncode} ) {' | '.join(lines)} {(r.stderr or '').strip()}, continuing")
            return False
        if nvtool and any(_NVT_ERROR_RE.match(ln) for ln in lines):
            _log(f"[{tag}] WARNING: {label} was refused by the driver ( see the line above ), continuing")
            return False
        return True
    except Exception as e:
        _log(f"[{tag}] WARNING: {label} failed or timed out ( {e} ), continuing")
        return False


OC_SCRIPT = os.path.join(MC_DIR, "gpu_apply_ocs.sh")
_migrate_old_layout()
_OC_TEE_RE = re.compile(r"tee\s+/usr/local/bin/gpu_apply_ocs\.sh\s*>\s*/dev/null\s*<<\s*'?EOF'?[ \t]*\r?\n(.*?)\r?\n[ \t]*EOF[ \t]*(?:\r?\n|$)", re.S)


def handles_oc_script(raw):
    return bool(_OC_TEE_RE.search(raw or ""))


def save_oc_script(raw):
    """The overclock profiles the dashboard sends as gpu_apply_ocs.sh ( the same command Ubuntu workers get ) are kept as
    gpu_apply_ocs.sh in the agent folder. ( returncode, text )"""
    m = _OC_TEE_RE.search(raw or "")
    if not m:
        return 1, "no overclock script found in the command"
    body = m.group(1).replace("\r\n", "\n").strip("\n") + "\n"
    if len(body) > 500_000:
        return 1, "the overclock script is too large"
    tmp = OC_SCRIPT + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        f.write(body)
    os.replace(tmp, OC_SCRIPT)
    try:
        mid = re.search(r"^#\s*overclockingID\s*=\s*(\S+)", body, re.M)
        _set_requested("overclock_id", mid.group(1) if mid else "")
    except Exception:
        pass
    algos = sorted(oc_profiles(body))
    return 0, f"overclock profiles saved ( {len(algos)} algo patterns: {', '.join(algos) if algos else 'none found'} )"


RESET_SCRIPT = os.path.join(MC_DIR, "gpu_reset_poststop.sh")
_RESET_TEE_RE = re.compile(r"tee\s+/usr/local/bin/gpu_reset_poststop\.sh\s*>\s*/dev/null\s*<<\s*'?EOF'?[ \t]*\r?\n(.*?)\r?\n[ \t]*EOF[ \t]*(?:\r?\n|$)", re.S)


def handles_reset_script(raw):
    return bool(_RESET_TEE_RE.search(raw or ""))


def _reset_method_of(body):
    """The tool a GPU reset script uses ( from the lines that are not comments ): rigtune-reset ( one `rigtune reset` per GPU, "rigtune (reset)" in the
    Reset tab ), rigtune ( step by step, "rigtune (manual)" ), py-nvtool, nvidia-smi or "" """
    code = "\n".join(ln for ln in (body or "").splitlines() if not ln.lstrip().startswith("#"))
    for name in ("rigtune", "py-nvtool", "nvidia-smi"):
        if re.search(r"(?<![\w-])" + re.escape(name) + r"(?![\w-])", code):
            if name == "rigtune" and re.search(r"(?<![\w-])rigtune\s+reset\b", code):
                return "rigtune-reset"
            return name
    return ""


def _reset_method():
    try:
        with open(RESET_SCRIPT, "r", encoding="utf-8", errors="replace") as f:
            return _reset_method_of(f.read())
    except Exception:
        return ""


def save_reset_script(raw):
    """The GPU reset script of the Overclocking > Reset tab ( the same command Ubuntu workers get ) is not run here: it is kept as
    gpu_reset_poststop.sh in the agent folder and its tool ( rigtune, py-nvtool or nvidia-smi ) is the one the GPU reset after a miner stop uses. ( returncode, text )"""
    m = _RESET_TEE_RE.search(raw or "")
    if not m:
        return 1, "no GPU reset script found in the command"
    body = m.group(1).replace("\r\n", "\n").strip("\n") + "\n"
    if len(body) > 500_000:
        return 1, "the GPU reset script is too large"
    tmp = RESET_SCRIPT + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        f.write(body)
    os.replace(tmp, RESET_SCRIPT)
    method = _reset_method_of(body)
    label = {"rigtune-reset": "rigtune (reset)", "rigtune": "rigtune (manual)"}.get(method, method)
    return 0, f"GPU reset method saved: {label or 'unknown, the tool of the overclock profile is used'}"


_OC_KEYS = ("CORE", "CORE_OFFSET", "MEM", "MEM_OFFSET", "POWER_LIMIT", "XBAR_RATIO", "VOLTAGE_OFFSET", "DELAY_OC")


def oc_profiles(text):
    """{algo ( lower case ): {CORE, CORE_OFFSET, MEM, MEM_OFFSET, POWER_LIMIT}} from the case block of the dashboard generated
    gpu_apply_ocs.sh: `algo1|algo2)` then KEY=value lines up to `;;`"""
    out = {}
    names = None
    vals = {}
    for ln in (text or "").splitlines():
        t = ln.strip()
        if names is None:
            m = re.match(r"^([A-Za-z0-9_.|-]+)\)\s*$", t)
            if m:
                names, vals = [n.lower() for n in m.group(1).split("|") if n], {}
            continue
        if t.startswith(";;"):
            for n in names:
                out[n] = vals
            names = None
            continue
        m = re.match(r"^(CORE|CORE_OFFSET|MEM|MEM_OFFSET|POWER_LIMIT|XBAR_RATIO|VOLTAGE_OFFSET|DELAY_OC)=(.*)$", t)
        if m:
            v = m.group(2).split("#")[0].strip().strip("\"'").strip()
            vals[m.group(1)] = v
    return out


_OC_RIGTUNE_RE = re.compile(r"^[ \t]*#[ \t]*OC_TOOL[ \t]*=[ \t]*rigtune\b", re.M)


def _oc_script_text():
    try:
        with open(OC_SCRIPT, "r", encoding="utf-8", errors="replace") as f:
            return f.read()
    except Exception:
        return ""


def _oc_uses_rigtune(text=None):
    """The profile saved from the dashboard names its tool in the script ( `# OC_TOOL=rigtune`, the Tool dropdown of the Overclock editor ), py-nvtool when it does not"""
    return bool(_OC_RIGTUNE_RE.search(_oc_script_text() if text is None else text))


def _find_rigtune():
    """( command list, path ) of rigtune: rigtune.py in the agent folder, or RIGTUNE_PATH, or on the PATH ( rigtune.py is plain Python like py-nvtool.py )"""
    rt = _find_tool(["rigtune", "rigtune.py"], "RIGTUNE_PATH", [os.path.join(ROOT, "rigtune.py")])
    if not rt:
        return None
    return ([rt] if rt.lower().endswith(".exe") else [sys.executable, rt])


def _rt_list(value, zero):
    """A setting of the profile for rigtune: one value, or a comma list ( one per GPU ). 0 = auto / default, - leaves that GPU alone"""
    out = []
    for part in str(value).split(","):
        t = part.strip()
        out.append("-" if t == "-" else t if (t.isdigit() and int(t) > 0) else zero)
    return ",".join(out)


_OC_DELAY_PROC = None


def _oc_delay_cancel():
    """Stops a delayed rigtune job that is still waiting ( a new apply, or a GPU reset, must not be followed by an old one )"""
    global _OC_DELAY_PROC
    p, _OC_DELAY_PROC = _OC_DELAY_PROC, None
    if p is not None and p.poll() is None:
        try:
            p.terminate()
        except Exception:
            pass
        _log("[OC] the core offset that was waiting for its delay_oc is cancelled")


def _oc_delay_parse(prof):
    v = str(prof.get("DELAY_OC", "") or "").strip()
    return min(int(v), 600) if v.isdigit() else 0   # rigtune's longest core-offset-delay


def _oc_delay_job(rt_cmd, args, seconds):
    """delay_oc: a background job runs rigtune with all the settings and core-offset-delay=SECONDS ( rigtune itself waits, then raises the core offset ),
    so apply_oc returns and the miner can start meanwhile"""
    import threading
    global _OC_DELAY_PROC
    _oc_delay_cancel()
    cmd = rt_cmd + ["set"] + args + [f"core-offset-delay={seconds}"]
    try:
        proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0) if sys.platform == "win32" else 0)
    except Exception as e:
        _log(f"[OC] delay_oc: could not start rigtune ( {e} )")
        return
    _OC_DELAY_PROC = proc
    def watch():
        out = proc.communicate()[0] or ""
        for ln in out.splitlines():
            if ln.strip():
                _log(f"[OC]   {ln.strip()}")
        if proc.returncode not in (0, None) and _OC_DELAY_PROC is proc:
            _log(f"[OC] WARNING: delayed rigtune set failed ( exit {proc.returncode} )")
    threading.Thread(target=watch, daemon=True).start()
    _log(f"[OC] rigtune set {' '.join(args)} core-offset-delay={seconds} started in the background ( delay_oc )")


def apply_oc_rigtune(algo, prof, rt_cmd):
    """The profile applied with rigtune: ONE call for all GPUs ( lists per GPU work ), rigtune orders the settings and waits between them. True when it worked"""
    g = lambda k: str(prof.get(k, "")).strip()
    delay = _oc_delay_parse(prof)
    args = [f"core={_rt_list(g('CORE'), 'auto')}", f"core-offset={g('CORE_OFFSET') or '0'}", f"mem={_rt_list(g('MEM'), 'auto')}", f"mem-offset={g('MEM_OFFSET') or '0'}"]
    if g("POWER_LIMIT") != "":
        args.append(f"power={_rt_list(g('POWER_LIMIT'), 'default')}")
    _log(f"[OC] Setting GPU OC with rigtune for algo '{algo}': core={g('CORE')} (+{g('CORE_OFFSET')}) mem={g('MEM')} (+{g('MEM_OFFSET')}) power_limit={g('POWER_LIMIT')}")
    if g("XBAR_RATIO") != "":
        _log(f"[OC] XBAR ratio {g('XBAR_RATIO')} not applied: rigtune sets the XBAR on Linux only")
    if g("VOLTAGE_OFFSET") != "":
        _log(f"[OC] voltage offset {g('VOLTAGE_OFFSET')} not applied: rigtune sets the core voltage offset on Linux only")
    if delay > 0:
        _oc_delay_job(rt_cmd, args, delay)
        return True
    ok = _run_tool("rigtune set " + " ".join(args), rt_cmd + ["set"] + args, timeout=90, nvtool=True, tag="OC")
    _log(f"[OC] Done, {0 if ok else 1} warning(s)")
    return ok


def apply_oc(algo):
    """Flightsheet apply_oc: before the miner starts, the overclock profile of the algo ( gpu_apply_ocs.sh <algo> on Ubuntu ) is applied to
    every NVIDIA GPU with ONE py-nvtool call per GPU ( py-nvtool orders the settings: core offset 0, core lock, mem offset 0, mem lock, new mem offset,
    core offset last, 1 second between the steps, same as rigtune ). A GPU that fails is logged and the rest still runs. True when everything worked"""
    algo = str(algo or "").strip()
    if not algo or algo == "0":
        _log("[OC] Applying GPU clocks skipped - no algo name available")
        return False
    if not os.path.isfile(OC_SCRIPT):
        _log(f"[OC] No overclock script ( gpu_apply_ocs.sh ) in the agent folder yet - send it from the Overclocking tab, '{algo}' not applied")
        return False
    try:
        with open(OC_SCRIPT, "r", encoding="utf-8", errors="replace") as f:
            profiles = oc_profiles(f.read())
    except Exception as e:
        _log(f"[OC] Could not read gpu_apply_ocs.sh: {e}")
        return False
    _oc_delay_cancel()
    prof = profiles.get(algo.lower())
    if prof is None:
        _log(f"[OC] No OC profile defined for algo '{algo}' - add a row for it in the dashboard's Overclock module")
        return False
    if _oc_uses_rigtune():
        rt_cmd = _find_rigtune()
        if not rt_cmd:
            _log(f"[OC] rigtune not found ( rigtune.py in the agent folder, or RIGTUNE_PATH ) - '{algo}' not applied")
            return False
        return apply_oc_rigtune(algo, prof, rt_cmd)
    nvt = _find_tool(["py-nvtool", "py-nvtool.py"], "PY_NVTOOL_PATH", [os.path.join(ROOT, "py-nvtool.py")])
    smi = _find_tool(["nvidia-smi", "nvidia-smi.exe"], None, [
        os.path.join(os.environ.get("WINDIR", "C:\\Windows"), "System32", "nvidia-smi.exe"),
        os.path.join(os.environ.get("ProgramFiles", "C:\\Program Files"), "NVIDIA Corporation", "NVSMI", "nvidia-smi.exe")])
    if not nvt or not smi:
        _log(f"[OC] {'py-nvtool' if not nvt else 'nvidia-smi'} not found - '{algo}' not applied")
        return False
    nvt_cmd = [nvt] if nvt.lower().endswith(".exe") else [sys.executable, nvt]
    try:
        r = subprocess.run([smi, "--query-gpu=index", "--format=csv,noheader"], capture_output=True, text=True, timeout=15)
        ids = [ln.strip() for ln in (r.stdout or "").splitlines() if ln.strip().isdigit()]
    except Exception as e:
        _log(f"[OC] Could not list the GPUs: {e}")
        return False
    if not ids:
        _log("[OC] No GPU detected")
        return False
    g = lambda k: str(prof.get(k, "")).strip()
    _log(f"[OC] Setting GPU OC for algo '{algo}': core={g('CORE')} (+{g('CORE_OFFSET')}) mem={g('MEM')} (+{g('MEM_OFFSET')}) power_limit={g('POWER_LIMIT')}")
    if str(prof.get("DELAY_OC", "") or "").strip() not in ("", "0"):
        _log("[OC] Delay OC ignored: only the rigtune tool does that")
    steps = [("--setmem", g("MEM")), ("--setmemoffset", g("MEM_OFFSET")), ("--setcore", g("CORE")), ("--setcoreoffset", g("CORE_OFFSET")), ("--setpl", g("POWER_LIMIT"))]
    opts = [x for opt, val in steps if val != "" for x in (opt, val)]
    warnings = 0
    for gid in ids:
        # ONE call per GPU: py-nvtool orders the settings itself ( core offset 0, core lock, mem offset 0, mem lock, mem offset, core offset last ) with 1 second between the steps
        if opts and not _run_tool(f"py-nvtool {' '.join(opts)}", nvt_cmd + ["-i", gid] + opts, timeout=45, nvtool=True, tag="OC"):
            warnings += 1
            time.sleep(0.5)
    _log(f"[OC] Done, {warnings} warning(s)")
    return warnings == 0


def gpu_reset(power_limit=""):
    """Flightsheet reset_oc true: after the miner has stopped every NVIDIA GPU is reset in a fixed order, each step never fatal:
    1. - 2. ONE py-nvtool call: core offset 0, mem offset 0, unlock mem, unlock core ( 1 second between the steps, same as rigtune ), 3. fans are left alone, 4. the power limit ( the card's default, or power_limit watts when the flightsheet has mc_reset_power_limit ). Offsets need py-nvtool or rigtune ( py-nvtool.py in the agent folder, or PY_NVTOOL_PATH, or on the PATH ), without
    it only the locked clocks are reset ( nvidia-smi -rgc / -rmc ). Runs as administrator or not at all, a refusal is logged"""
    _oc_delay_cancel()
    try:
        smi = _find_tool(["nvidia-smi", "nvidia-smi.exe"], None, [
            os.path.join(os.environ.get("WINDIR", "C:\\Windows"), "System32", "nvidia-smi.exe"),
            os.path.join(os.environ.get("ProgramFiles", "C:\\Program Files"), "NVIDIA Corporation", "NVSMI", "nvidia-smi.exe")])
        if not smi:
            _log("[GPU-RESET] nvidia-smi not found - nothing reset")
            return
        nvt = _find_tool(["py-nvtool", "py-nvtool.py"], "PY_NVTOOL_PATH", [os.path.join(ROOT, "py-nvtool.py")])
        if nvt:
            nvt_cmd = [nvt] if nvt.lower().endswith(".exe") else [sys.executable, nvt]
        else:
            nvt_cmd = None
            _log("[GPU-RESET] py-nvtool not found: clock offsets and fans can not be reset, only the locked clocks")
        method = _reset_method()
        if method == "py-nvtool":
            rt_cmd = None
            _log("[GPU-RESET] reset method from the Reset tab: py-nvtool")
        elif method == "nvidia-smi":
            rt_cmd = None
            nvt_cmd = None
            _log("[GPU-RESET] reset method from the Reset tab: nvidia-smi ( locked clocks only )")
        else:
            want_rt = method in ("rigtune", "rigtune-reset") or (not method and _oc_uses_rigtune())
            rt_cmd = _find_rigtune() if want_rt else None
            src = "reset method from the Reset tab" if method else "the overclock profile uses"
            if rt_cmd:
                _log(f"[GPU-RESET] {src} rigtune{' ( reset )' if method == 'rigtune-reset' else ''}: the reset is made with rigtune")
            elif want_rt:
                _log(f"[GPU-RESET] {src} rigtune but rigtune was not found ( rigtune.py in the agent folder, or RIGTUNE_PATH ), py-nvtool is used")
        _log("[GPU-RESET] Starting GPU reset sequence...")
        ids = []
        for _ in range(10):
            r = subprocess.run([smi, "--query-gpu=index", "--format=csv,noheader"], capture_output=True, text=True, timeout=15)
            ids = [ln.strip() for ln in (r.stdout or "").splitlines() if ln.strip().isdigit()]
            if r.returncode == 0:
                break
            time.sleep(1)
        if not ids:
            _log("[GPU-RESET] No GPU detected")
            return
        warnings = 0
        for gid in ids:
            _log(f"[GPU-RESET] Resetting NVIDIA GPU {gid}")
            if rt_cmd and method == "rigtune-reset":
                # rigtune (reset): one `rigtune reset` per GPU, rigtune orders the steps itself ( the power limit too: the card's default, or power_limit watts )
                watts = str(power_limit).strip()
                extra = ["--power", watts] if watts.isdigit() and int(watts) > 1 else []
                _log(f"[GPU-RESET] GPU {gid}: rigtune reset{' --power ' + watts if extra else ''}")
                warnings += 0 if _run_tool("rigtune reset" + (" --power " + watts if extra else ""), rt_cmd + ["reset", "-g", gid] + extra, timeout=90, nvtool=True) else 1
                continue
            if rt_cmd:
                # one rigtune call per step, 1 second between them ( the order of rigtune reset ): core offset, mem offset, unlock mem, unlock core
                _log(f"[GPU-RESET] GPU {gid} steps 1-2/4: core offset, mem offset, unlock mem, unlock core ( rigtune )")
                for opt in ("core-offset=0", "mem-offset=0", "mem=auto", "core=auto"):
                    warnings += 0 if _run_tool(f"rigtune set {opt}", rt_cmd + ["set", "-g", gid, opt], timeout=30, nvtool=True) else 1
                    time.sleep(1)
                _log(f"[GPU-RESET] GPU {gid} XBAR and core voltage offset are not reset: rigtune sets them on Linux only")
            elif nvt_cmd:
                # ONE call: py-nvtool resets in the order core offset, mem offset, unlock mem, unlock core, 1 second between the steps ( same as rigtune )
                _log(f"[GPU-RESET] GPU {gid} steps 1-2/4: core offset, mem offset, unlock mem, unlock core ( one py-nvtool call )")
                warnings += 0 if _run_tool("py-nvtool --setcoreoffset 0 --setmemoffset 0 --setmem 0 --setcore 0", nvt_cmd + ["-i", gid, "--setcoreoffset", "0", "--setmemoffset", "0", "--setmem", "0", "--setcore", "0"], timeout=45, nvtool=True) else 1
            else:
                _log(f"[GPU-RESET] GPU {gid} steps 1-2/4: unlock mem, unlock core ( no py-nvtool: offsets are not reset )")
                warnings += 0 if _run_tool("nvidia-smi -rmc", [smi, "-i", gid, "-rmc"]) else 1
                time.sleep(1)
                warnings += 0 if _run_tool("nvidia-smi -rgc", [smi, "-i", gid, "-rgc"]) else 1
            time.sleep(1)
            _log(f"[GPU-RESET] GPU {gid} step 3/4: fans left alone ( the fan service or fan curve owns them )")
            _log(f"[GPU-RESET] GPU {gid} step 4/4: power limit")
            watts = str(power_limit).strip()
            if watts.isdigit() and int(watts) > 1:
                _log(f"[GPU-RESET] GPU {gid} power limit -> {watts}W ( from the flightsheet )")
                warnings += 0 if _run_tool(f"nvidia-smi -pl {watts}", [smi, "-i", gid, "-pl", watts]) else 1
            elif rt_cmd:
                _log(f"[GPU-RESET] GPU {gid} power limit -> default")
                warnings += 0 if _run_tool("rigtune set power=default", rt_cmd + ["set", "-g", gid, "power=default"], timeout=30, nvtool=True) else 1
            elif nvt_cmd:
                _log(f"[GPU-RESET] GPU {gid} power limit -> default")
                warnings += 0 if _run_tool("py-nvtool --setpl 0", nvt_cmd + ["-i", gid, "--setpl", "0"], nvtool=True) else 1
            else:
                r = subprocess.run([smi, "-i", gid, "--query-gpu=power.default_limit", "--format=csv,noheader,nounits"], capture_output=True, text=True, timeout=15)
                dflt = (r.stdout or "").strip().splitlines()[0].strip() if (r.stdout or "").strip() else ""
                try:
                    dflt = str(int(round(float(dflt))))
                except ValueError:
                    dflt = ""
                if dflt:
                    _log(f"[GPU-RESET] GPU {gid} power limit -> {dflt}W ( default )")
                    warnings += 0 if _run_tool(f"nvidia-smi -pl {dflt}", [smi, "-i", gid, "-pl", dflt]) else 1
                else:
                    _log(f"[GPU-RESET] GPU {gid} power limit skipped ( no usable default )")
        _log(f"[GPU-RESET] Complete ({warnings} warning(s)).")
    except Exception as e:
        _log(f"[GPU-RESET] WARNING: reset stopped by an error: {e}")


def pid_file(slot):
    return os.path.join(PIDS_DIR, f"{slot}_miner.pid")


def _write_pid(slot, pid):
    os.makedirs(PIDS_DIR, exist_ok=True)
    with open(pid_file(slot), "w", encoding="ascii") as f:
        f.write(str(pid))


def _read_pid(slot):
    try:
        with open(pid_file(slot), "r", encoding="ascii") as f:
            return int(f.read().strip())
    except Exception:
        return 0


def _remove_pid(slot):
    try:
        os.remove(pid_file(slot))
    except OSError:
        pass


def _pid_alive(pid, proc=None):
    if proc is not None and proc.pid == pid:
        return proc.poll() is None
    try:
        import psutil
        if not psutil.pid_exists(pid):
            return False
        return psutil.Process(pid).status() != psutil.STATUS_ZOMBIE
    except ImportError:
        pass
    except Exception:
        return False
    if sys.platform == "win32":
        out = subprocess.run(["tasklist", "/FI", f"PID eq {pid}", "/NH"], capture_output=True, text=True).stdout
        return str(pid) in out
    try:
        os.kill(pid, 0)
        return True
    except OSError:
        return False


_CTRL_C_HELPER = (
    "import ctypes,sys,time\n"
    "k=ctypes.windll.kernel32\n"
    "k.FreeConsole()\n"
    "if not k.AttachConsole(int(sys.argv[1])): sys.exit(2)\n"
    "k.SetConsoleCtrlHandler(None, True)\n"
    "k.GenerateConsoleCtrlEvent(0, 0)\n"
    "time.sleep(1)\n"
    "k.FreeConsole()\n"
)


def _send_ctrl_c(pid):
    """Ctrl+C to the miner: on Windows a short helper process attaches to the console of the miner and sends CTRL_C_EVENT ( the
    agent's own console is not touched ), elsewhere SIGINT"""
    try:
        if sys.platform == "win32":
            subprocess.run([sys.executable, "-c", _CTRL_C_HELPER, str(pid)], capture_output=True, timeout=10,
                           creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0x08000000))
        else:
            import signal
            os.kill(pid, signal.SIGINT)
    except Exception as e:
        _log(f"[MinerControl] Could not send Ctrl+C to pid {pid}: {e}")


_CONSOLE_READ_HELPER = (
    "import ctypes,sys\n"
    "from ctypes import wintypes\n"
    "k=ctypes.windll.kernel32\n"
    "k.FreeConsole()\n"
    "if not k.AttachConsole(int(sys.argv[1])): sys.exit(2)\n"
    "class C(ctypes.Structure): _fields_=[('X',ctypes.c_short),('Y',ctypes.c_short)]\n"
    "class R(ctypes.Structure): _fields_=[('L',ctypes.c_short),('T',ctypes.c_short),('R',ctypes.c_short),('B',ctypes.c_short)]\n"
    "class I(ctypes.Structure): _fields_=[('size',C),('cur',C),('attr',wintypes.WORD),('win',R),('maxsize',C)]\n"
    "h=k.CreateFileW('CONOUT$',0xC0000000,3,None,3,0,None)\n"
    "i=I()\n"
    "if not k.GetConsoleScreenBufferInfo(h,ctypes.byref(i)): sys.exit(3)\n"
    "w=i.size.X; last=i.cur.Y; first=max(0,last-int(sys.argv[2])-200)\n"
    "out=[]\n"
    "for y in range(first,last+1):\n"
    "    b=ctypes.create_unicode_buffer(w); n=wintypes.DWORD(0)\n"
    "    if k.ReadConsoleOutputCharacterW(h,b,w,C(0,y),ctypes.byref(n)): out.append(b.value[:n.value].rstrip())\n"
    "k.FreeConsole()\n"
    "sys.stdout.buffer.write(chr(10).join(out).encode('utf-8','replace'))\n"
)


def console_tail(slot, n):
    """The last n lines on the console screen buffer of the slot's miner ( the window can stay minimized ). None = not running or
    not readable. Windows only"""
    pid = _read_pid(slot)
    if not pid or sys.platform != "win32":
        return None
    try:
        r = subprocess.run([sys.executable, "-c", _CONSOLE_READ_HELPER, str(pid), str(int(n))], capture_output=True, timeout=15,
                           creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0x08000000))
    except Exception as e:
        _log(f"[MinerControl] Could not read the console of pid {pid}: {e}")
        return None
    if r.returncode != 0:
        return None
    lines = r.stdout.decode("utf-8", "replace").split("\n")
    while lines and not lines[-1].strip():
        lines.pop()
    return "\n".join(lines[-int(n):])


def _force_kill(pid):
    """The miner and its child processes"""
    try:
        if sys.platform == "win32":
            subprocess.run(["taskkill", "/PID", str(pid), "/T", "/F"], capture_output=True)
            return
        import signal
        try:
            import psutil
            for c in psutil.Process(pid).children(recursive=True):
                try:
                    c.kill()
                except Exception:
                    pass
        except Exception:
            pass
        os.kill(pid, signal.SIGKILL)
    except Exception as e:
        _log(f"[MinerControl] Could not kill pid {pid}: {e}")


def _graceful_stop_pid(slot, pid, proc=None):
    """Same order as miner-control on Ubuntu: Ctrl+C, wait up to GRACEFUL_WAIT_SECONDS for the miner to close on its own, then
    kill it ( and its children ) if it is still there"""
    if not _pid_alive(pid, proc):
        return True
    _log(f"[MinerControl] {slot}: sending Ctrl+C to the miner (PID: {pid})...")
    _send_ctrl_c(pid)
    waited = 0
    while waited < GRACEFUL_WAIT_SECONDS:
        if not _pid_alive(pid, proc):
            _log(f"[MinerControl] {slot}: miner exited gracefully after {waited}s")
            return True
        time.sleep(1)
        waited += 1
    if _pid_alive(pid, proc):
        _log(f"[MinerControl] {slot}: miner not responding to Ctrl+C after {GRACEFUL_WAIT_SECONDS}s - killing it...")
        _force_kill(pid)
        time.sleep(1)
        _log(f"[MinerControl] {slot}: miner process {pid} terminated (forcefully)")
    return not _pid_alive(pid, proc)


def _stop_miner_process(slot, proc=None):
    pid = proc.pid if proc is not None else _read_pid(slot)
    if not pid or not _pid_alive(pid, proc):
        _log(f"[MinerControl] {slot}: no running miner process found - nothing to stop")
        _remove_pid(slot)
        return False
    if not _graceful_stop_pid(slot, pid, proc):
        _log(f"[MinerControl] {slot}: miner process still exists, waiting 5s before retrying")
        time.sleep(5)
        if not _graceful_stop_pid(slot, pid, proc):
            _log(f"[MinerControl] {slot}: WARNING: miner process still exists after retry")
            return True
    _log(f"[MinerControl] {slot}: miner process cleaned up successfully")
    _remove_pid(slot)
    time.sleep(2)
    return True


def _cleanup_stale(slot):
    """A miner of an earlier agent run that is still alive ( the PID file ) is stopped the same way before a new one starts, only
    when it really is a program from the miners folder"""
    pid = _read_pid(slot)
    if not pid:
        return
    if _pid_alive(pid):
        try:
            import psutil
            exe = psutil.Process(pid).exe()
            ours = os.path.realpath(exe).lower().startswith(os.path.realpath(MINERS_DIR).lower())
        except Exception:
            ours = False
        if ours:
            _log(f"[MinerControl] {slot}: miner from an earlier run found (PID: {pid})")
            _stop_miner_process(slot)
            return
    _remove_pid(slot)


class _AdoptedProc:
    """A miner of an earlier agent run that is still running: the same poll / pid / returncode as a subprocess.Popen"""
    def __init__(self, pid):
        self.pid = pid
        self.returncode = None

    def poll(self):
        if self.returncode is None and not _pid_alive(self.pid):
            self.returncode = 0
        return self.returncode


def _adoptable_pid(slot):
    """PID of a still running miner of an earlier agent run ( PID file ), only when it really is a program from the miners folder"""
    pid = _read_pid(slot)
    if not pid or not _pid_alive(pid):
        return 0
    try:
        import psutil
        exe = psutil.Process(pid).exe()
        if os.path.realpath(exe).lower().startswith(os.path.realpath(MINERS_DIR).lower()):
            return pid
    except Exception:
        pass
    return 0


def _launch(slot, args, title):
    """The miner runs in its own console window ( MINER_CONSOLE, default on ), started minimized without taking the focus
    ( MINER_MINIMIZED, default on ) so its output can be watched, its output is then not written to a log file. With MINER_CONSOLE off it runs hidden and writes logs\\miner-<slot>.log"""
    kwargs = {"cwd": os.path.dirname(args[0])}
    if sys.platform == "win32":
        if MINER_CONSOLE:
            kwargs["creationflags"] = getattr(subprocess, "CREATE_NEW_CONSOLE", 0x10)
            si = subprocess.STARTUPINFO()
            si.lpTitle = title
            if MINER_MINIMIZED:
                si.dwFlags |= getattr(subprocess, "STARTF_USESHOWWINDOW", 1)
                si.wShowWindow = 7
            kwargs["startupinfo"] = si
        else:
            kwargs["creationflags"] = getattr(subprocess, "CREATE_NO_WINDOW", 0x08000000) | getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0x200)
    if sys.platform != "win32" or not MINER_CONSOLE:
        os.makedirs(LOGS_DIR, exist_ok=True)
        kwargs["stdout"] = open(os.path.join(LOGS_DIR, f"miner-{slot}.log"), "ab")
        kwargs["stderr"] = subprocess.STDOUT
    proc = subprocess.Popen(args, **kwargs)
    _write_pid(slot, proc.pid)
    _log(f"[MinerControl] {slot}: started pid {proc.pid}: {' '.join(args)}")
    return proc


def export_api_env(slot, info):
    """The agent's telemetry reads <MINER>_API_HOST / _API_PORT from its environment: the miner's api host / port of the
    flightsheet are exported there ( XMRIG also per slot ), so the stats of a miner this agent started are picked up"""
    prefix = re.sub(r"[^A-Za-z0-9]", "_", info["name"]).upper()
    names = [prefix] + ([f"XMRIG_{slot.upper()}"] if prefix == "XMRIG" else [])
    for p in names:
        if info["api_host"]:
            os.environ[f"{p}_API_HOST"] = info["api_host"]
        if info["api_port"]:
            os.environ[f"{p}_API_PORT"] = info["api_port"]


def _supervise(slot, worker_name, adopt=False):
    """Keeps the slot's miner running like a service with Restart=always, until stop_slot sets the stop flag"""
    flag = _stop_flags[slot]
    while not flag.is_set():
        try:
            with open(rig_file(slot), "r", encoding="utf-8") as f:
                doc = json.load(f)
            info = resolve_miner(doc)
            export_api_env(slot, info)
            _set_reset_oc(slot, info["reset_oc"], info["reset_power_limit"])
            proc = None
            if adopt:
                adopt = False
                apid = _adoptable_pid(slot)
                if apid:
                    _log(f"[MinerControl] {slot}: the miner of the earlier agent run is still running (PID: {apid}), keeping it")
                    proc = _AdoptedProc(apid)
            if proc is None:
                exe_path = install_miner(info)
                args = build_args(exe_path, info, worker_name)
                _cleanup_stale(slot)
                if info["apply_oc"] and slot in ("gpu", "aux"):
                    apply_oc(info["oc_algo"] or info["algo"] or (info["name"] if str(info["name"]).lower() != "custom" else ""))
                if info["apply_fans"] and slot in ("gpu", "aux"):
                    try:
                        sys.path.insert(0, os.path.join(ROOT, "fan"))
                        import rigcontrol_fan_control_win as fan_control
                        fan_control.apply_fans(info["fan_algo"] or info["algo"] or (info["name"] if str(info["name"]).lower() != "custom" else ""))
                    except ImportError:
                        _log("[Fan] APPLY_FANS is on but fan\\rigcontrol_fan_control_win.py is missing, run update.bat")
                proc = _launch(slot, args, f"RigControl {slot}: {info['name']}")
            with _lock:
                _procs[slot] = proc
            while proc.poll() is None and not flag.is_set():
                time.sleep(1)
            if flag.is_set():
                break
            _remove_pid(slot)
            _log(f"[MinerControl] {slot}: the miner exited with {proc.returncode}, restarting in {RESTART_DELAY_SECONDS}s")
        except Exception as e:
            _log(f"[MinerControl] {slot}: {e}")
        flag.wait(RESTART_DELAY_SECONDS)
    with _lock:
        _procs.pop(slot, None)


def slot_running(slot):
    with _lock:
        t = _threads.get(slot)
        flag = _stop_flags.get(slot)
        return bool(t and t.is_alive() and flag and not flag.is_set())


def start_slot(slot, worker_name, adopt=False):
    if slot not in SLOTS:
        raise ValueError(f"unknown slot {slot}")
    if not slot_configured(slot):
        raise ValueError(f"no flightsheet has been applied to {slot} yet")
    with _lock:
        if slot_running(slot):
            return "already running"
        _stop_flags[slot] = threading.Event()
        t = threading.Thread(target=_supervise, args=(slot, worker_name, adopt), daemon=True, name=f"miner-control-{slot}")
        _threads[slot] = t
        _set_desired(slot, True)
        t.start()
    return "started"


def stop_slot(slot, keep_desired=False):
    with _lock:
        flag = _stop_flags.get(slot)
        proc = _procs.get(slot)
        if not keep_desired:
            _set_desired(slot, False)
        if flag:
            flag.set()
        t = _threads.get(slot)
    stopped = _stop_miner_process(slot, proc)
    if t and t.is_alive():
        t.join(10)
    if stopped and slot in ("gpu", "aux") and _slot_reset_oc(slot):
        gpu_reset(_slot_reset_power_limit(slot))
    return "stopped"


def shutdown_all():
    """Stops every running miner gracefully ( Ctrl+C, then kill after the wait ) in parallel and runs the GPU reset of the flightsheets
    that ask for it. The slots stay "should run", so they are started again when the agent starts. Used by stop.request = miners"""
    slots = [x for x in SLOTS if slot_configured(x) and (slot_running(x) or _read_pid(x))]
    ts = []
    for x in slots:
        t = threading.Thread(target=lambda sl=x: stop_slot(sl, keep_desired=True), daemon=True)
        t.start()
        ts.append(t)
    for t in ts:
        t.join(60)
    return slots


def update_miners(worker_name, restart=False, only=None):
    """Auto miner update from the dashboard server: for every slot with a flightsheet, resolves the miner ( the latest version when the flightsheet
    VERSION is empty ) and installs it when it is not installed yet. With restart, a running slot is restarted only when a new version was installed.
    only = miner names that are behind ( None = all ). Returns ( returncode, text ), the last line is RESULT: updated=n current=n skipped=n failed=n"""
    upd = cur = skp = bad = 0
    lines = []
    want = {re.sub(r"[^a-z0-9]", "", str(n).lower()) for n in (only or []) if str(n).strip()}
    for slot in SLOTS:
        if not slot_configured(slot):
            continue
        try:
            with open(rig_file(slot), "r", encoding="utf-8") as f:
                doc = json.load(f)
            info = resolve_miner(doc)
            nm = re.sub(r"[^a-z0-9]", "", str(info["name"]).lower())
            if want and not any(nm == w or nm.startswith(w) or w.startswith(nm) for w in want):
                skp += 1
                lines.append(f"{slot}: {info['name']} is not behind, skipped")
                continue
            before = _installed_version(info["name"])
            install_miner(info)
            after = _installed_version(info["name"])
            if after != before or not before:
                upd += 1
                lines.append(f"{slot}: {info['name']} {before or 'none'} -> {after}")
                if restart:
                    if slot_running(slot):
                        restart_slot(slot, worker_name)
                        lines.append(f"{slot}: restarted")
                    else:
                        lines.append(f"{slot}: not running, not restarted")
            else:
                cur += 1
                lines.append(f"{slot}: {info['name']} {after} up to date")
        except Exception as e:
            bad += 1
            lines.append(f"{slot}: {e}")
    lines.append(f"RESULT: updated={upd} current={cur} skipped={skp} failed={bad}")
    return (1 if bad else 0), "\n".join(lines)


def restart_slot(slot, worker_name):
    stop_slot(slot)
    time.sleep(1)
    return start_slot(slot, worker_name)


def control(slot, action, worker_name):
    """cpu / gpu / aux .start .stop .restart. None when the slot has no flightsheet from this agent"""
    if slot not in SLOTS or not slot_configured(slot):
        return None
    if action == "start":
        return start_slot(slot, worker_name)
    if action == "stop":
        return stop_slot(slot)
    if action == "restart":
        return restart_slot(slot, worker_name)
    return None


def apply_flightsheet_command(raw, worker_name):
    """Saves the flightsheets of a flightsheet command as rig-<slot>.json and restarts the slots it names. ( returncode, text )"""
    blocks, restarts = parse_flightsheet_command(raw)
    if not blocks:
        return 1, "no flightsheet found in the command"
    out = []
    code = 0
    for slot, body in blocks:
        try:
            doc = json.loads(body)
            info = resolve_miner(doc)
        except Exception as e:
            out.append(f"{slot}: flightsheet not saved ( {e} )")
            code = 1
            continue
        tmp = rig_file(slot) + ".tmp"
        with open(tmp, "w", encoding="utf-8", newline="\n") as f:
            f.write(body.strip() + "\n")
        os.replace(tmp, rig_file(slot))
        out.append(f"{slot}: flightsheet {info['flightsheet_id'] or '(no id)'} saved, miner {info['name']}")
        try:
            _set_requested("flightsheet_id", info["flightsheet_id"], slot)
        except Exception:
            pass
    for slot, en in parse_enable_disable(raw):
        try:
            _set_enabled(slot, en)
            out.append(f"{slot}: {'enabled' if en else 'disabled'} ( {'starts' if en else 'does not start'} when Windows boots )")
        except Exception as e:
            out.append(f"{slot}: enable / disable not saved ( {e} )")
            code = 1
    for slot in restarts:
        if slot_configured(slot):
            try:
                out.append(f"{slot}: {restart_slot(slot, worker_name)}")
            except Exception as e:
                out.append(f"{slot}: {e}")
                code = 1
    return code, "\n".join(out)


def slot_state(slot):
    """'active' / 'inactive', or None when the slot has no flightsheet from this agent"""
    if not slot_configured(slot):
        return None
    return "active" if slot_running(slot) else "inactive"


def active_flightsheets():
    """{slot: flightsheetID of the saved rig-<slot>.json, '' when it has none, None when the slot has no file}, what the Ubuntu agent reports"""
    out = {}
    for slot in SLOTS:
        out[slot] = applied_flightsheet_id(slot) if slot_configured(slot) else None
    return out


def active_overclocking():
    """overclockingID of the saved overclock script, '' when it has none, None when there is no script"""
    try:
        with open(OC_SCRIPT, "r", encoding="utf-8") as f:
            m = re.search(r"^[ \t]*#[ \t]*overclockingID[ \t]*[=:][ \t]*(\S+)", f.read(), re.M)
        return m.group(1) if m else ""
    except Exception:
        return None


def service_enabled(slot):
    """'enabled' / 'disabled' as requested by the dashboard, 'unknown' when it never asked"""
    e = _enabled(slot)
    return "unknown" if e is None else ("enabled" if e else "disabled")


_API_PATHS = {"bzminer": "/status", "gminer": "/stat", "xmrig": "/2/summary", "rabid-miner-cpu": "/2/summary", "trex": "/summary", "t-rex": "/summary", "nbminer": "/api/v1/status"}


def api_call(slot):
    """cpu.api / gpu.api / aux.api: the miner's stats API of the slot ( host and port from the flightsheet ), pretty printed JSON. ( returncode, text )"""
    if slot not in SLOTS:
        return 1, f"unknown slot {slot}"
    if not slot_configured(slot):
        return 1, f"No active miner API available for {slot.upper()}.\nno flightsheet has been applied to {slot} yet"
    try:
        with open(rig_file(slot), "r", encoding="utf-8") as f:
            doc = json.load(f)
        it = (doc.get("items") or [{}])[0]
    except Exception as e:
        return 1, f"No active miner API available for {slot.upper()}.\nthe flightsheet could not be read ( {e} )"
    name = str(it.get("miner") or "").strip().lower()
    mc = it.get("miner_config") if isinstance(it.get("miner_config"), dict) else {}
    host = str(it.get("api_host") or "127.0.0.1").strip() or "127.0.0.1"
    port = str(it.get("api_port") or "").strip()
    head = f"[{slot.upper()}] miner: {name}"
    if not port.isdigit():
        return 1, head + f"\nNo active miner API available for {slot.upper()}.\nthe flightsheet has no api_port"
    body = ""
    try:
        if name == "teamredminer":
            import socket
            with socket.create_connection((host, int(port)), timeout=4) as c:
                c.sendall(b'{"command":"summary"}')
                c.settimeout(4)
                chunks = []
                try:
                    while True:
                        d = c.recv(65536)
                        if not d:
                            break
                        chunks.append(d)
                except Exception:
                    pass
            body = b"".join(chunks).decode("utf-8", "replace").strip("\x00 \r\n")
        else:
            url = f"http://{host}:{port}{_API_PATHS.get(name, '/')}"
            with urllib.request.urlopen(url, timeout=4) as r:
                body = r.read().decode("utf-8", "replace")
    except Exception as e:
        return 1, head + f"\nNo response from the miner's API ( {e} )."
    if not body.strip():
        return 1, head + "\nNo response from the miner's API."
    try:
        body = json.dumps(json.loads(body), indent=2)
    except Exception:
        pass
    return 0, head + "\n" + body


def applied_flightsheet_id(slot):
    try:
        with open(rig_file(slot), "r", encoding="utf-8") as f:
            return str(json.load(f).get("flightsheetID") or "")
    except Exception:
        return ""


def autostart(worker_name):
    """At agent start: after a Windows boot the slots that were enabled ( systemctl enable ) are started, a slot that was never
    enabled or disabled follows what ran before. When only the agent restarted, the slots that were running are started again"""
    st = _load_state()
    bt = _boot_time()
    booted = bt is not None and abs(int(st.get("boot_time") or 0) - bt) > 120
    try:
        with _lock:
            st = _load_state()
            if bt is not None:
                st["boot_time"] = bt
            _save_state(st)
    except Exception:
        pass
    for slot in SLOTS:
        if not slot_configured(slot):
            continue
        en = _enabled(slot)
        want = (en if en is not None else _desired_running(slot)) if booted else _desired_running(slot)
        if want:
            try:
                _log(f"[MinerControl] {slot}: {start_slot(slot, worker_name, adopt=True)} ( at {'Windows boot' if booted else 'agent start'} )")
            except Exception as e:
                _log(f"[MinerControl] {slot}: {e}")