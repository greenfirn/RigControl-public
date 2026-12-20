sudo tee /usr/local/bin/rigcontrol_telemetry.py > /dev/null <<'EOF'
import os
import subprocess
import datetime
import json
import time
import socket
import re
RIG_NAME = socket.gethostname()
# ===== USER FLAG DESCRIPTION =====
# EXCLUDE_FROM_TOTALS: True: leave this rig out of the dashboard totals ( default True on the Pi )
# ===== END USER FLAG DESCRIPTION =====
# ===== USER FLAGS =====
EXCLUDE_FROM_TOTALS = True
# ===== END USER FLAGS =====
def run(cmd: str):
    proc = subprocess.run(
        cmd,
        shell=True,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE
    )
    return proc.returncode, proc.stdout.strip(), proc.stderr.strip()
def service_status(service):
    rc, out, _ = run(f"systemctl is-active {service}")
    return out.strip() if rc == 0 else "unknown"
def collect_gpu_stats():
    """Collect GPU statistics - empty for Pi"""
    return []
def has_nvidia_gpu():
    """Check if NVIDIA GPU is present - always false for Pi"""
    return False
def collect_system_uptime():
    try:
        with open("/proc/uptime", "r") as f:
            return int(float(f.read().split()[0]))
    except:
        return 0
def collect_cpu_temp():
    try:
        with open('/sys/class/thermal/thermal_zone0/temp', 'r') as f:
            temp = int(f.read().strip())
            return temp / 1000.0
    except:
        return None
def collect_cpu_usage():
    with open("/proc/stat") as f:
        s1 = f.readline().split()
    idle1 = int(s1[4])
    total1 = sum(map(int, s1[1:]))
    time.sleep(0.1)
    with open("/proc/stat") as f:
        s2 = f.readline().split()
    idle2 = int(s2[4])
    total2 = sum(map(int, s2[1:]))
    if total2 == total1:
        return 0.0
    return round(100 * (1 - (idle2 - idle1) / (total2 - total1)), 1)
def collect_load():
    with open("/proc/loadavg") as f:
        l1, l5, l15, *_ = f.read().split()
    return {"1m": float(l1), "5m": float(l5), "15m": float(l15)}
def collect_memory():
    mem = {}
    with open("/proc/meminfo") as f:
        for line in f:
            k, v = line.split(":")
            mem[k] = int(v.strip().split()[0])
    total = mem.get("MemTotal", 0)
    avail = mem.get("MemAvailable", 0)
    used = total - avail if total and avail else 0
    return {
        "total_mb": total // 1024,
        "used_mb": used // 1024,
        "free_mb": avail // 1024,
        "percent": round((used / total * 100), 1) if total else 0.0
    }
_NETWORK_IGNORE_PREFIXES = ("lo", "docker", "veth", "br-", "virbr", "tun", "tap", "wg", "podman")
def _read_network_bytes():
    """Sums RX/TX byte counters from /proc/net/dev across all non-virtual interfaces at this instant
    - same shape and interface-filtering as the main rig telemetry collector."""
    rx_total = 0
    tx_total = 0
    try:
        with open("/proc/net/dev") as f:
            lines = f.readlines()[2:]  # first two lines are headers
        for line in lines:
            if ":" not in line:
                continue
            iface, rest = line.split(":", 1)
            iface = iface.strip()
            if any(iface.startswith(p) for p in _NETWORK_IGNORE_PREFIXES):
                continue
            fields = rest.split()
            if len(fields) < 9:
                continue
            rx_total += int(fields[0])  # bytes column
            tx_total += int(fields[8])  # bytes column
    except Exception:
        pass
    return rx_total, tx_total
def collect_network():
    """rx_bytes/tx_bytes are raw cumulative counters; rx_mbps/tx_mbps are a live throughput figure
    measured over a short window right now (read, sleep briefly, read again) rather than averaged
    across the gap since the previous stored history sample - same approach as the main rig
    telemetry collector, so the Stats page network chart works identically for a Pi controller."""
    rx1, tx1 = _read_network_bytes()
    sample_window_s = 0.5
    time.sleep(sample_window_s)
    rx2, tx2 = _read_network_bytes()
    rx_mbps = max(0.0, (rx2 - rx1) * 8 / (sample_window_s * 1_000_000))
    tx_mbps = max(0.0, (tx2 - tx1) * 8 / (sample_window_s * 1_000_000))
    return {
        "rx_bytes": rx2, "tx_bytes": tx2,
        "rx_mbps": round(rx_mbps, 3), "tx_mbps": round(tx_mbps, 3),
    }
def collect_lan_ip():
    s = None
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("10.255.255.255", 1))
        ip = s.getsockname()[0]
        if ip and not ip.startswith("127."):
            return ip
    except Exception:
        pass
    finally:
        if s is not None:
            try:
                s.close()
            except Exception:
                pass
    try:
        for ip in socket.gethostbyname_ex(socket.gethostname())[2]:
            if not ip.startswith("127."):
                return ip
    except Exception:
        pass
    return None
def collect_cpu_info():
    model = ""
    threads = 0
    phys = set()
    sockets = set()
    flags = set()
    try:
        cur_phys = None
        with open("/proc/cpuinfo", "r") as fh:
            for line in fh:
                if ":" not in line:
                    continue
                k, v = [x.strip() for x in line.split(":", 1)]
                if k == "model name" and not model:
                    model = v
                elif k == "Model" and not model:
                    model = v
                elif k == "processor":
                    threads += 1
                elif k in ("flags", "Features") and not flags:
                    flags = set(v.split())
                elif k == "physical id":
                    cur_phys = v
                    sockets.add(v)
                elif k == "core id":
                    phys.add((cur_phys, v))
    except Exception:
        pass
    cores = len(phys) if phys else threads
    features = []
    for label, flag in (("AES", "aes"), ("AVX", "avx"), ("AVX2", "avx2"), ("AVX512", "avx512f"), ("SHA", "sha_ni"), ("SHA", "sha2")):
        if flag in flags and label not in features:
            features.append(label)
    return {"model": model, "cores": cores, "threads": threads, "sockets": max(1, len(sockets)), "features": features}
AGENT_CONF_PATH = "/etc/rigcontrol/rigcontrol-agent.conf"
_agent_conf_cache = {"mtime": None, "data": {}}
def _read_agent_conf_val(key):
    """Reads a KEY=value from rigcontrol-agent.conf ( re-read when the file changes )"""
    try:
        mtime = os.path.getmtime(AGENT_CONF_PATH)
    except OSError:
        return ""
    if _agent_conf_cache["mtime"] != mtime:
        data = {}
        try:
            with open(AGENT_CONF_PATH) as f:
                for line in f:
                    line = line.strip()
                    if not line or line.startswith("#") or "=" not in line:
                        continue
                    k, v = line.split("=", 1)
                    data[k.strip()] = v.strip()
        except Exception:
            data = {}
        _agent_conf_cache["mtime"] = mtime
        _agent_conf_cache["data"] = data
    return _agent_conf_cache["data"].get(key, "")
_docker_stats_cache = {"ts": 0.0, "data": {}}
_SIZE_UNITS = {"b": 1, "kb": 1000, "mb": 1000 ** 2, "gb": 1000 ** 3, "tb": 1000 ** 4, "kib": 1024, "mib": 1024 ** 2, "gib": 1024 ** 3, "tib": 1024 ** 4}
def _docker_stats_seconds():
    """DOCKER_STATS ( agent conf or env, default on, 0 = off ): None = off, else DOCKER_STATS_SECONDS ( default 30 ) = how long one `docker stats` read is reused"""
    v = (_read_agent_conf_val("DOCKER_STATS") or os.environ.get("DOCKER_STATS", "")).strip().strip("\"'").lower()
    if v in ("0", "false", "no", "off"):
        return None
    s = (_read_agent_conf_val("DOCKER_STATS_SECONDS") or os.environ.get("DOCKER_STATS_SECONDS", "")).strip().strip("\"'")
    try:
        return max(int(s), 0)
    except Exception:
        return 30
def _parse_size(txt):
    m = re.match(r"^\s*([0-9.]+)\s*([A-Za-z]*)\s*$", txt or "")
    if not m:
        return None
    u = _SIZE_UNITS.get(m.group(2).lower())
    if u is None:
        return None
    try:
        return int(float(m.group(1)) * u)
    except Exception:
        return None
def _parse_size_pair(txt):
    a, _, b = (txt or "").partition("/")
    return _parse_size(a), _parse_size(b)
def collect_docker_stats():
    """Per container name: cpu_percent, mem_bytes, mem_limit_bytes, net_rx_bytes, net_tx_bytes, block_read_bytes, block_write_bytes ( from one `docker stats --no-stream`, unless DOCKER_STATS is 0 )"""
    secs = _docker_stats_seconds()
    if secs is None:
        return {}
    c = _docker_stats_cache
    now = time.time()
    if now - c["ts"] < secs:
        return c["data"]
    data = {}
    rc, out, _ = run('timeout 20 docker stats --no-stream --format "{{.Name}}|{{.CPUPerc}}|{{.MemUsage}}|{{.NetIO}}|{{.BlockIO}}"')
    if rc == 0:
        for line in out.splitlines():
            parts = line.split("|")
            if len(parts) < 5:
                continue
            name, cpu, mem, net, blk = [p.strip() for p in parts[:5]]
            d = {}
            try:
                d["cpu_percent"] = round(float(cpu.rstrip("%")), 2)
            except Exception:
                pass
            mu, ml = _parse_size_pair(mem)
            rx, tx = _parse_size_pair(net)
            br, bw = _parse_size_pair(blk)
            for k, v in (("mem_bytes", mu), ("mem_limit_bytes", ml), ("net_rx_bytes", rx), ("net_tx_bytes", tx), ("block_read_bytes", br), ("block_write_bytes", bw)):
                if v is not None:
                    d[k] = v
            data[name] = d
    c["ts"] = now
    c["data"] = data
    return data
def collect_docker_containers():
    containers = []
    rc, out, err = run(
        'docker ps --filter "status=running" --filter "status=paused" '
        '--format "{{.Names}}|{{.Image}}|{{.ID}}|{{.Status}}"'
    )
    if rc != 0 or not out.strip():
        return containers
    for line in out.strip().splitlines():
        try:
            name, image, cid, status = line.split("|", 3)
            state = "paused" if "Paused" in status else "running"
            rc2, started_raw, _ = run(
                f'docker inspect -f "{{{{.State.StartedAt}}}}" {cid}'
            )
            uptime_seconds = None
            if rc2 == 0 and started_raw.strip():
                ts = started_raw.strip()
                clean = ts.replace("Z", "")
                if "." in clean:
                    base, frac = clean.split(".", 1)
                    frac = (frac + "000000")[:6]
                    clean = f"{base}.{frac}"
                clean += "+00:00"
                try:
                    dt = datetime.datetime.fromisoformat(clean)
                    now = datetime.datetime.now(datetime.timezone.utc)
                    uptime_seconds = int((now - dt).total_seconds())
                except:
                    uptime_seconds = None
            containers.append({
                "name": name,
                "image": image,
                "state": state,
                "uptime_seconds": uptime_seconds
            })
        except:
            continue
    if containers:
        try:
            _ds = collect_docker_stats()
            for c in containers:
                if c["name"] in _ds:
                    c.update(_ds[c["name"]])
        except Exception as e:
            print(f"[Telemetry] docker stats failed: {e}")
    return containers
def service_enabled(service):
    try:
        rc, out, _ = run(f"systemctl is-enabled {service}")
        return out.strip().lower() or "unknown"
    except Exception:
        return "unknown"
def collect_service_uptime(service):
    try:
        rc, out, _ = run(f"systemctl is-active {service}")
        state = out.strip().lower()
        enabled = service_enabled(service)
        if state != "active":
            return {"state": state, "enabled": enabled, "uptime_seconds": 0}
        rc, ts, _ = run(
            f"systemctl show {service} -p ExecMainStartTimestamp --value"
        )
        ts = ts.strip()
        if not ts:
            return {"state": state, "enabled": enabled, "uptime_seconds": 0}
        rc2, start_unix_txt, _ = run(f"date -u -d \"{ts}\" +\"%s\"")
        start_unix = int(start_unix_txt.strip())
        rc3, now_txt, _ = run("date -u +\"%s\"")
        now_unix = int(now_txt.strip())
        return {
            "state": state,
            "enabled": enabled,
            "uptime_seconds": max(0, now_unix - start_unix)
        }
    except:
        return {"state": "unknown", "enabled": "unknown", "uptime_seconds": 0}
def with_mc_mode(sv, kind):
    """miner-control writes /run/rigcontrol/<cpu|gpu|aux>_mc_mode: mining, or waiting ( its miner is stopped while it waits for a container to stop ); added to the service dict as mc_mode"""
    try:
        if isinstance(sv, dict) and sv.get("state") == "active":
            with open(f"/run/rigcontrol/{kind}_mc_mode") as f:
                m = f.read().strip()
            if m in ("mining", "waiting"):
                sv["mc_mode"] = m
    except Exception:
        pass
    return sv
def collect_watchdog_service(service):
    """Service state plus what the watchdog's mining check is doing ( wd_mode / wd_note ), read from the state file the watchdog writes"""
    sv = collect_service_uptime(service)
    try:
        if isinstance(sv, dict) and sv.get("state") == "active":
            with open("/run/rigcontrol/watchdog_state.json") as f:
                st = json.load(f)
            age = time.time() - float(st.get("ts", 0))
            if 0 <= age <= max(90, 3 * float(st.get("interval", 30))):
                sv["wd_mode"] = str(st.get("mode", ""))
                sv["wd_note"] = str(st.get("note", ""))[:200]
    except Exception:
        pass
    return sv
def collect_bzminer_stats():
    return {"status": "offline"}
def collect_rigel_stats():
    return {"status": "offline"}
def collect_srbminer_stats():
    return {"status": "offline"}
def collect_wildrig_stats():
    return {"status": "offline"}
def collect_lolminer_stats():
    return {"status": "offline"}
def collect_onezerominer_stats():
    return {"status": "offline"}
def collect_gminer_stats():
    return {"status": "offline"}
def collect_xmrig_stats():
    return {"status": "offline"}
OVERRIDE_LIST = []
CPU_SERVICE_NAME = os.environ.get("CPU_SERVICE_NAME", "miner-control_cpu.service")
GPU_SERVICE_NAME = os.environ.get("GPU_SERVICE_NAME", "miner-control_gpu.service")
WATCHDOG_SERVICE_NAME = os.environ.get("WATCHDOG_SERVICE_NAME", "rigcontrol_watchdog.service")
AUX_SERVICE_NAME = os.environ.get("AUX_SERVICE_NAME", "miner-control_aux.service")
_BUILTIN_MINER_PROCESS_MAP = {}
def set_custom_miner_process_name(slot, name):
    pass
def _sanitize_miner_key(name):
    base = (name or "").strip()
    base = re.sub(r"-linux-x86_64$", "", base, flags=re.IGNORECASE)
    base = re.sub(r"-[0-9][0-9A-Za-z_.]*$", "", base)
    return re.sub(r"[^A-Za-z0-9]+", "_", base).strip("_").upper()
def resolve_active_miner_api(slot):
    return {"method": "none", "reason": "no miner telemetry on this worker"}
def collect_active_flightsheets():
    out = {}
    for svc in ("gpu", "cpu", "aux"):
        try:
            with open(f"/etc/rigcontrol/rig-{svc}.json", "r") as fh:
                m = re.search(r'"flightsheetID"\s*:\s*"([^"]*)"', fh.read())
            out[svc] = m.group(1) if m else ""
        except Exception:
            out[svc] = None
    return out
def collect_active_overclocking():
    try:
        with open("/usr/local/bin/gpu_apply_ocs.sh", "r") as fh:
            m = re.search(r'^[ \t]*#[ \t]*overclockingID[ \t]*[=:][ \t]*(\S+)', fh.read(), re.M)
        return m.group(1) if m else ""
    except Exception:
        return None
def collect_full_stats(visible_groups=None):
    gpu_present = has_nvidia_gpu()
    stats = {
        "rig": RIG_NAME,
        "timestamp": int(time.time()),
        "exclude_from_totals": EXCLUDE_FROM_TOTALS,
        "system_uptime_seconds": collect_system_uptime(),
        "cpu_temp": collect_cpu_temp(),
        "cpu_usage": collect_cpu_usage(),
        "load": collect_load(),
        "memory": collect_memory(),
        "network": collect_network(),
        "gpu_present": gpu_present,
        "gpus": collect_gpu_stats() if gpu_present else [],
    }
    stats.update({
        "miner_rigel": collect_rigel_stats(),
        "miner_bzminer": collect_bzminer_stats(),
        "miner_lolminer": collect_lolminer_stats(),
        "miner_srbminer": collect_srbminer_stats(),
        "miner_wildrig": collect_wildrig_stats(),
        "miner_onezerominer": collect_onezerominer_stats(),
        "miner_gminer": collect_gminer_stats(),
        "miner_xmrig": collect_xmrig_stats(),
        "docker": collect_docker_containers(),
        "lan_ip": collect_lan_ip(),
        "cpu_info": collect_cpu_info(),
        "cpu_service": with_mc_mode(collect_service_uptime(CPU_SERVICE_NAME), "cpu"),
        "gpu_service": with_mc_mode(collect_service_uptime(GPU_SERVICE_NAME), "gpu"),
        "aux_service": with_mc_mode(collect_service_uptime(AUX_SERVICE_NAME), "aux"),
        "watchdog_service": collect_watchdog_service(WATCHDOG_SERVICE_NAME),
        "telemetry_filtered": False,
    })
    return stats
if __name__ == "__main__":
    import json
    stats = collect_full_stats()
    print(json.dumps(stats, indent=2))
EOF
sudo chmod +x /usr/local/bin/rigcontrol_telemetry.py
if [ -n "${RIGCONTROL_SKIP_AGENT_RESTART:-}" ]; then
    echo "the agent is not restarted here, the caller restarts it"
else
    sudo systemctl restart rigcontrol-agent 2>/dev/null || true
fi
sudo systemctl is-active rigcontrol-agent 2>/dev/null || echo "Service not found"
