sudo mkdir -p /etc/rigcontrol /var/lib/rigcontrol /run/rigcontrol
sudo tee /etc/rigcontrol/rigcontrol-agent.conf > /dev/null <<'EOF'
# ===== SERVER SETTINGS (dashboard server MQTT broker) =====
BROKER_HOST=10.10.0.10
BROKER_PORT=8883
BROKER_USER=admin
BROKER_PASS=CHANGE_ME
# --- BASIC TLS: encrypted connection on the broker's TLS port. for verified TLS copy ca.crt to the worker and uncomment MQTT_CA_FILE (mosquitto-tls-setup.md) ---
MQTT_TLS=1
#MQTT_CA_FILE=/etc/rigcontrol/ca.crt
# --- END BASIC TLS ---
# --- ADVANCED TLS: client certificate (mutual TLS), uncomment when the broker has require_certificate true (mosquitto-tls-advanced.md) ---
#MQTT_CLIENT_CERT=/etc/rigcontrol/client.crt
#MQTT_CLIENT_KEY=/etc/rigcontrol/client.key
# --- END ADVANCED TLS ---
# --- TEST TLS: skip certificate and hostname verification, no ca.crt needed on the worker. set to 0 when verified TLS is used ---
MQTT_TLS_INSECURE=1
# --- END TEST TLS ---
# ===== END SERVER SETTINGS =====
# --- boot wait ---
MQTT_READY_WAIT_SECONDS=30
MQTT_CONNECT_WAIT_SECONDS=300
# --- command signing ---
#COMMAND_SIGN_PUBKEY=
COMMAND_SIGN_REQUIRE=0
# --- telemetry ---
MIN_TELEMETRY_PULL_INTERVAL_SECONDS=5
API_DISCOVERY=0
#MINER_CONTAINER_CONTAINS=
#MINER_CONTAINER_STARTS_WITH=octa_idle_job
OSN_PRIMARY=0
#OSN_ALLOW_MISSING_GPU_STATS=1
#DOCKER_SKIP_GPU_STATS=0
DOCKER_STATS=1
DOCKER_STATS_SECONDS=30
OVERRIDE_LIST=""
BLOCK_LIST=""
# --- local stats history ---
STATS_DB_ENABLED=true
STATS_DB_MAX_HISTORY_DAYS=7
STATS_DB_INTERVAL_SECONDS=30
# --- miner downloads ---
#GITHUB_TOKEN=
#MINER_SHA256_REQUIRE=xmrig,srbminer,onezerominer,lolminer,wildrig-multi,rigel
MINER_LATEST_VERSIONS=1
# --- services ---
#CPU_SERVICE_NAME=miner-control_cpu.service
#GPU_SERVICE_NAME=miner-control_gpu.service
#AUX_SERVICE_NAME=keryxd.service
#WATCHDOG_SERVICE_NAME=rigcontrol_watchdog.service
# --- custom miners ---
#CUSTOM_MINER_BIN_GPU=/opt/miners/my-custom-miner/current/my-custom-miner
#CUSTOM_MINER_BIN_CPU=/opt/miners/my-custom-miner/current/my-custom-miner
#CUSTOM_MINER_BIN_AUX=/opt/miners/my-custom-miner/current/my-custom-miner
# --- per-miner api / binary / log ---
KERYX_MINER_API_HOST=127.0.0.1
KERYX_MINER_API_PORT=3338
KERYX_MINER_SUPR_API_HOST=127.0.0.1
KERYX_MINER_SUPR_API_PORT=3338
# ===== USER FLAG DESCRIPTION (rigcontrol-agent.conf, read live) =====
# --- connection ---
# BROKER_HOST: MQTT broker (dashboard server) address the agent connects to
# BROKER_PORT: broker port (8883 = TLS, 1883 = plain MQTT)
# BROKER_USER: MQTT user
# BROKER_PASS: MQTT password
# MQTT_TLS: (default 1) 1 = encrypted connection to the broker (BROKER_PORT = broker TLS port, 8883), 0 = plain MQTT (BROKER_PORT 1883)
# MQTT_CA_FILE: CA certificate that signed the broker certificate (copy the broker's ca.crt to this path once; empty = /etc/rigcontrol/ca.crt if present, else system CAs)
# MQTT_CLIENT_CERT: client certificate, only if the broker requires one
# MQTT_CLIENT_KEY: client key, only if the broker requires a client certificate
# MQTT_TLS_INSECURE: (default 0) 1 = skip certificate/hostname verification (testing only)
# --- boot wait ---
# MQTT_READY_WAIT_SECONDS: (default 30, max 90) seconds after connecting on boot that the agent waits for a missed command re-send to finish before the miner services start, 0 = no wait
# MQTT_CONNECT_WAIT_SECONDS: (default 300, max 600) most seconds after the agent starts on boot that the miner services wait for the MQTT connection and the re-send wait, after that they start anyway, 0 = no wait
# --- command signing ---
# COMMAND_SIGN_PUBKEY: public key (base64) of the dashboard server's command signing key, see rigcontrol_dashboard_server_pi/guides/command-signing.md. signed messages must then verify
# COMMAND_SIGN_REQUIRE: (default 0) 1 = only act on messages that carry a valid signature (commands, refresh, check, stats requests, settings), unsigned ones are refused. turn it on after every worker has the public key
# --- telemetry ---
# MIN_TELEMETRY_PULL_INTERVAL_SECONDS: minimum seconds between telemetry pulls
# API_DISCOVERY: (default 0) 1 = when a custom miner or unknown binary has no api port set (or the set port gives no stats), look at the TCP ports the miner listens on, use the first JSON api with a hashrate; 0 = only the ports from the flightsheet / rigcontrol-agent.conf
# MINER_CONTAINER_CONTAINS / MINER_CONTAINER_STARTS_WITH: (default empty = every container) words ( comma separated, no case ) in the name of the container the miner runs in, e.g. octa_idle_job. When set, the agent only treats a running container whose name contains / starts with one of them as a mining container ( api calls, container miner detection ), no matching container = no miner is looked for in docker
# OSN_PRIMARY: (default 0) 1 = GPU + CPU/memory from OctaSpace osn only, no local GPU fallback; 0 = ignore osn, collect locally
# OSN_ALLOW_MISSING_GPU_STATS: (default 1) with osn, also fetch what it leaves out without nvidia-smi (mem temp, lspci/proc); the start-up read happens regardless
# DOCKER_SKIP_GPU_STATS: (default 0) 1 = skip GPU stats while a non-miner docker container is running
# DOCKER_STATS: (default 1) 1 = add cpu %, memory, network io and block io ( disk read / write since the container started ) of each docker container to the telemetry, shown in the docker details, 0 = off
# DOCKER_STATS_SECONDS: (default 30) seconds one `docker stats` read ( 1-2 s ) is reused, 0 = read at every telemetry collection
# OVERRIDE_LIST: docker image keywords that are GPU-stats safe (keyword match anywhere in the image name)
# BLOCK_LIST: docker image keywords that ALWAYS skip GPU stats while running (same match, values report 0)
# --- local stats history ---
# STATS_DB_ENABLED: (default true) local stats history on/off
# STATS_DB_MAX_HISTORY_DAYS: (default 7) days of local stats history kept
# STATS_DB_INTERVAL_SECONDS: (default 30) seconds between local stats samples
# --- miner downloads ---
# GITHUB_TOKEN: (optional, not set = no token) a GitHub personal access token ( no scopes needed, a fine-grained token with public read only is enough ). the installer sends it with its GitHub lookups ( latest version, sha256 ), without one GitHub allows about 60 lookups an hour per IP and a worker that restarts miners or shares an IP can hit that. create one at github.com > Settings > Developer settings > Personal access tokens
# MINER_SHA256_REQUIRE: (default none, not set = none) comma separated miners whose download must match the sha256 GitHub lists for the release file, one in the list is refused and the install stops on a mismatch or a missing sha256 ( >> FAILED SHA << in the log ), a miner not in the list is installed anyway and a failure is only logged. suggested: xmrig,srbminer,onezerominer,lolminer,wildrig-multi,rigel ( the miners whose current releases carry a sha256 ). names: xmrig, wildrig-multi, bzminer, srbminer, srbminer-cpu, rigel, lolminer, onezerominer, gminer, teamredminer, trexminer, custom ( every custom / template miner ) or the name of one custom / template miner ( the binary name in the flightsheet, for example rabid-miner-cpu ). all = every miner, none = no miner.
# MINER_LATEST_VERSIONS: (default 1, not set = 1) every time a miner service starts the latest GitHub release of that miner is compared with the installed version and installed when different. the version set in the flightsheet always wins, miner.conf is only a fallback ( lookup fails and the miner is not installed yet ). 0 = do not look up, use the version in miner.conf. a lookup that fails ( rate limit, no network ) keeps the installed version. if a new release renames its Linux file the install fails, set it to 0 or fix miner.conf
# --- services ---
# CPU_SERVICE_NAME: service the dashboard controls as the CPU miner
# GPU_SERVICE_NAME: service the dashboard controls as the GPU miner
# AUX_SERVICE_NAME: service the dashboard controls as the AUX miner
# WATCHDOG_SERVICE_NAME: service the dashboard controls as the watchdog
# --- custom miners ---
# CUSTOM_MINER_BIN_GPU: custom miner binary for the GPU slot
# CUSTOM_MINER_BIN_CPU: custom miner binary for the CPU slot
# CUSTOM_MINER_BIN_AUX: custom miner binary for the AUX slot
# --- per-miner api / binary / log ---
# KERYX_MINER_API_HOST: keryx-miner stats api host (must match its --api-bind)
# KERYX_MINER_API_PORT: keryx-miner stats api port
# KERYX_MINER_SUPR_API_HOST: keryx-miner-supr stats api host (must match its --api-bind)
# KERYX_MINER_SUPR_API_PORT: keryx-miner-supr stats api port
# <NAME>_BIN / _API_HOST / _API_PORT / _LOG_PATH / _LOG_STYLE: any other custom miner, NAME = miner name as A-Z0-9_
# ===== END USER FLAG DESCRIPTION =====
EOF
sudo chown root:root /etc/rigcontrol/rigcontrol-agent.conf
sudo chmod 600 /etc/rigcontrol/rigcontrol-agent.conf
sudo tee /usr/local/bin/rigcontrol_telemetry.py > /dev/null <<'EOF'
import os
import subprocess
import datetime
import urllib.request
import json
import time
import socket
import re
import shlex
import requests
import threading
import shutil
# ===== USER FLAG DESCRIPTION (defaults; most are overridden live from /etc/rigcontrol/rigcontrol-agent.conf) =====
# EXCLUDE_FROM_TOTALS: True: leave this rig out of the dashboard totals
# OVERRIDE_LIST: docker image keywords that are GPU-stats safe (keyword match anywhere in the image name)
# CUSTOM_MINER_BASE_DIR: where custom miners are installed (miner_paths.env lives here)
# CPU_SERVICE_NAME: CPU service name the dashboard controls
# GPU_SERVICE_NAME: GPU service name the dashboard controls
# WATCHDOG_SERVICE_NAME: watchdog service name the dashboard controls
# AUX_SERVICE_NAME: AUX service name the dashboard controls
# GPU_TOOL_PAUSE_SECONDS: pause after a failed GPU tool call
# GPU_TOOL_TIMEOUT_SECONDS: max seconds per GPU tool call; a timeout blocks the tool until restart
# AGENT_CONF_PATH: agent config file, read live
# OSN_URL: OctaSpace osn metrics endpoint (env OSN_METRICS_URL)
# OSN_UNIT: OctaSpace osn service name (env OSN_SERVICE_NAME)
# Conf keys (rigcontrol-agent.conf, read live):
# BROKER_HOST / BROKER_PORT / BROKER_USER / BROKER_PASS: MQTT broker the agent connects to
# MIN_TELEMETRY_PULL_INTERVAL_SECONDS: minimum seconds between telemetry pulls
# MQTT_TLS (default 1): 1 = encrypted broker connection (BROKER_PORT = broker TLS port, 8883), 0 = plain MQTT (BROKER_PORT 1883); MQTT_CA_FILE, MQTT_CLIENT_CERT / MQTT_CLIENT_KEY, MQTT_TLS_INSECURE
# API_DISCOVERY (default 0): 1 = when a custom miner or unknown binary has no api port set (or the set port gives no stats), look at the TCP ports the miner listens on, use the first JSON api with a hashrate; 0 = only the ports from the flightsheet / rigcontrol-agent.conf
# MINER_CONTAINER_CONTAINS / MINER_CONTAINER_STARTS_WITH (default empty = every container): comma separated words (no case) in the name of the container the miner runs in, e.g. octa_idle_job; when set, only a running container whose name contains / starts with one of them is treated as a mining container (api calls, container miner detection), no match = no miner is looked for in docker
# OSN_PRIMARY (default 0): 1 = GPU + CPU/memory from OctaSpace osn only, no local GPU fallback; 0 = ignore osn, collect locally
# TELEMETRY_SHARE_SECONDS (default 5, 0 = off): the agent and the watchdog share one telemetry collection newer than this many seconds ( one lock, one GPU tool call at a time )
# OSN_ALLOW_MISSING_GPU_STATS (default 1): with osn, also fetch what it leaves out without nvidia-smi (mem temp, lspci/proc); the start-up read happens regardless
# GPU_SUPPORTED_CLOCKS (default 1): 0 = off; on = read each GPU's supported clocks once ( nvidia-smi -q / amd sysfs; 50-series / Blackwell cards only report their max clocks; not while osn is primary ), cache them in /var/lib/rigcontrol/gpu_supported_clocks.json and send them with every refresh
# DOCKER_SKIP_GPU_STATS (default 0): 1 = skip GPU stats while a non-miner docker container is running
# DOCKER_STATS (default 1): 0 = off, 1 = add cpu %, memory, network and block io of each docker container to the telemetry ( one `docker stats` read, reused for DOCKER_STATS_SECONDS, default 30 )
# BLOCK_LIST: docker image keywords that ALWAYS skip GPU stats while running (same match, values report 0)
# STATS_DB_ENABLED / STATS_DB_MAX_HISTORY_DAYS / STATS_DB_INTERVAL_SECONDS: local stats history on/off, days kept, seconds between samples
# CUSTOM_MINER_BIN_GPU / _CPU / _AUX: custom miner binary per slot
# <NAME>_BIN / _API_HOST / _API_PORT / _LOG_PATH / _LOG_STYLE: per custom miner, NAME = miner name as A-Z0-9_ (LOG_STYLE=blocks counts "Accepted N blocks")
# Env: OSN_METRICS_URL / OSN_SERVICE_NAME override the osn endpoint and unit
# ===== END USER FLAG DESCRIPTION =====
# ===== USER FLAGS =====
EXCLUDE_FROM_TOTALS = False
OVERRIDE_LIST = []
CUSTOM_MINER_BASE_DIR = "/opt/miners"
CPU_SERVICE_NAME = os.environ.get("CPU_SERVICE_NAME", "miner-control_cpu.service")
GPU_SERVICE_NAME = os.environ.get("GPU_SERVICE_NAME", "miner-control_gpu.service")
WATCHDOG_SERVICE_NAME = os.environ.get("WATCHDOG_SERVICE_NAME", "rigcontrol_watchdog.service")
AUX_SERVICE_NAME = os.environ.get("AUX_SERVICE_NAME", "miner-control_aux.service")
GPU_TOOL_PAUSE_SECONDS = 30
GPU_TOOL_TIMEOUT_SECONDS = 5
AGENT_CONF_PATH = "/etc/rigcontrol/rigcontrol-agent.conf"
OSN_URL = os.environ.get("OSN_METRICS_URL", "http://127.0.0.1:18888/metrics")
OSN_UNIT = os.environ.get("OSN_SERVICE_NAME", "osn")
# ===== END USER FLAGS =====
gpu_present  = False
gpu_type     = "None"
_gpu_detected = False
_gpu_detect_retry_at = 0.0
_last_gpu_count = 0
def _read_miner_paths_env(key):
    """Reads <key>='...' from CUSTOM_MINER_BASE_DIR/miner_paths.env (written by 01-miner_install.sh for"""
    path = f"{CUSTOM_MINER_BASE_DIR}/miner_paths.env"
    try:
        with open(path) as f:
            for line in f:
                m = re.match(rf'^{re.escape(key)}="(.*)"$', line.strip())
                if m:
                    return m.group(1).replace("$BASE_DIR", CUSTOM_MINER_BASE_DIR)
    except Exception:
        pass
    return ""
RIG_NAME = socket.gethostname()
def run(cmd: str):
    proc = subprocess.run(
        cmd,
        shell=True,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE
    )
    return proc.returncode, proc.stdout.strip(), proc.stderr.strip()
def extract_pool_host(pool_str: str) -> str:
    """Extract the bare host:port from any pool URL string (strips only the scheme prefix, e.g"""
    if not pool_str:
        return ""
    if "://" in pool_str:
        return pool_str.split("://")[1]
    return pool_str
def normalize_to_hs(value, unit=None):
    """Convert any hash-rate unit to H/s"""
    if value is None:
        return None
    try:
        val = float(value)
        if unit is None:
            if val >= 1e12:
                return val
            elif val >= 1e9:
                return val * 1e9
            elif val >= 1e6:
                return val * 1e6
            elif val >= 1e3:
                return val * 1e3
            return val
        unit = unit.lower().strip()
        multipliers = {
            'h/s': 1, 'hs': 1, 'hash': 1, 'hashes': 1,
            'kh/s': 1e3, 'khs': 1e3, 'kilo': 1e3,
            'mh/s': 1e6, 'mhs': 1e6, 'mega': 1e6,
            'gh/s': 1e9, 'ghs': 1e9, 'giga': 1e9,
            'th/s': 1e12, 'ths': 1e12, 'tera': 1e12,
            'ph/s': 1e15, 'phs': 1e15, 'peta': 1e15,
        }
        return val * multipliers.get(unit, 1)
    except (ValueError, TypeError):
        return None
def service_status(service):
    rc, out, _ = run(f"systemctl is-active {service}")
    return out.strip() if rc == 0 else "unknown"
_gpu_tool_state = {}
def _gpu_tool_allowed(tool):
    """Safety guard shared by every local GPU tool call (nvidia-smi, rocm-smi, gputemps)"""
    st = _gpu_tool_state.get(tool)
    if not st:
        return True
    if st["blocked"]:
        return False
    return time.time() >= st["paused_until"]
def _gpu_tool_record(tool, ok, why="", timed_out=False):
    st = _gpu_tool_state.setdefault(tool, {"fails": 0, "paused_until": 0.0, "blocked": False})
    if ok:
        st["fails"] = 0
        return
    if timed_out:
        st["fails"] += 1
        st["blocked"] = True
        print(f"[Telemetry] GPU tool guard: {tool} call TIMED OUT ({why or 'no detail'}) - driver assumed stuck, BLOCKED until the agent restarts")
        return
    st["fails"] += 1
    if st["fails"] == 1:
        st["paused_until"] = time.time() + GPU_TOOL_PAUSE_SECONDS
        print(f"[Telemetry] GPU tool guard: {tool} call failed ({why or 'no detail'}) - paused for {GPU_TOOL_PAUSE_SECONDS}s")
    else:
        st["blocked"] = True
        print(f"[Telemetry] GPU tool guard: {tool} failed again ({why or 'no detail'}) - BLOCKED until the agent restarts")
def _gpu_failure_placeholders(reason):
    """When a GPU stats source FAILS (tool paused/blocked/failed/timed out, or osn unreachable) report"""
    idxs = sorted(_gpu_static_cache["by_index"]) or list(range(_last_gpu_count or 0))
    out = []
    for i in idxs:
        st = _gpu_static_cache["by_index"].get(i, {})
        out.append({
            "index": i, "name": st.get("name") or f"GPU {i}", "vendor": st.get("vendor") or "NVIDIA",
            "uuid": st.get("uuid"),
            "temp": -1, "mem_temp": -1, "util": -1, "mem_util": -1, "power_watts": -1, "fan_percent": -1,
            "sm_clock": -1, "mem_clock": -1, "vram_used": -1, "vram_total": -1,
            "stats_failed": True, "stats_error": reason,
        })
    return out
def _gpu_passthrough_zeros(reason, pci_list=()):
    """GPU passthrough (GPUs belong to a VM): nothing is read, every known GPU reports 0 in all numeric"""
    idxs = sorted(_gpu_static_cache["by_index"]) or list(range(_last_gpu_count or 0)) or list(range(len(pci_list)))
    out = []
    for i in idxs:
        st = _gpu_static_cache["by_index"].get(i, {})
        out.append({
            "index": i, "name": st.get("name") or f"GPU {i}", "vendor": st.get("vendor") or "NVIDIA",
            "uuid": st.get("uuid"),
            "temp": 0, "mem_temp": 0, "util": 0, "mem_util": 0, "power_watts": 0, "fan_percent": 0,
            "sm_clock": 0, "mem_clock": 0, "vram_used": 0, "vram_total": 0,
            "passthrough": True, "stats_skipped": reason,
        })
    return out
def detect_gpu_once():
    """Detect GPU vendor once; cache result in module globals"""
    global gpu_present, gpu_type, _gpu_detected, _gpu_detect_retry_at
    if _gpu_detected:
        if gpu_type in ("NVIDIA", "AMD") or time.time() < _gpu_detect_retry_at:
            return gpu_present, gpu_type
        _gpu_detected = False
    try:
        if _gpu_tool_allowed("nvidia-smi"):
            rc = subprocess.run(
                ["nvidia-smi", "-L"],
                capture_output=True, text=True, timeout=1.0
            )
            if rc.returncode == 0:
                _gpu_tool_record("nvidia-smi", True)
            if rc.returncode == 0 and "GPU" in rc.stdout:
                gpu_present, gpu_type, _gpu_detected = True, "NVIDIA", True
                return gpu_present, gpu_type
    except Exception as e:
        _gpu_tool_record("nvidia-smi", False, f"nvidia-smi -L {type(e).__name__}", timed_out=isinstance(e, subprocess.TimeoutExpired))
    try:
        if _gpu_tool_allowed("rocm-smi"):
            rc = subprocess.run(
                ["rocm-smi", "--showuniqueid"],
                capture_output=True, text=True, timeout=1.0
            )
            if rc.returncode == 0:
                _gpu_tool_record("rocm-smi", True)
            if rc.returncode == 0:
                gpu_present, gpu_type, _gpu_detected = True, "AMD", True
                return gpu_present, gpu_type
    except Exception as e:
        _gpu_tool_record("rocm-smi", False, f"rocm-smi --showuniqueid {type(e).__name__}", timed_out=isinstance(e, subprocess.TimeoutExpired))
    try:
        rc = subprocess.run(
            "lspci | grep -iE 'VGA.*(NVIDIA|AMD|Radeon)'",
            shell=True, capture_output=True, text=True, timeout=1.0
        )
        if rc.returncode == 0 and rc.stdout.strip():
            output = rc.stdout.upper()
            if "NVIDIA" in output:
                gpu_present, gpu_type = True, "NVIDIA_NO_DRIVER"
            elif "AMD" in output or "RADEON" in output:
                gpu_present, gpu_type = True, "AMD_NO_DRIVER"
    except Exception:
        pass
    _gpu_detected = True
    _gpu_detect_retry_at = time.time() + 60
    if gpu_type not in ("NVIDIA", "AMD"):
        print("[Telemetry] GPU detection: nvidia-smi / rocm-smi found no GPU, checking again in 60s")
    return gpu_present, gpu_type
def collect_gpu_stats(skip=False):
    """Top-level dispatcher; returns list of GPU dicts"""
    global gpu_present, gpu_type, _last_gpu_count
    if skip:
        return []
    detect_gpu_once()
    if not gpu_present:
        _last_gpu_count = 0
        return []
    tool = "nvidia-smi" if gpu_type == "NVIDIA" else ("rocm-smi" if gpu_type == "AMD" else "")
    if tool and not _gpu_tool_allowed(tool):
        return _gpu_failure_placeholders(f"{tool} paused/blocked by the GPU tool guard")
    if gpu_type == "NVIDIA":
        try:
            gpus = collect_nvidia_gpu_stats()
        except Exception as e:
            _gpu_tool_record(tool, False, f"{type(e).__name__}: {e}", timed_out=isinstance(e, subprocess.TimeoutExpired))
            return _gpu_failure_placeholders(f"{tool} {type(e).__name__}")
    elif gpu_type == "AMD":
        try:
            gpus = collect_amd_gpu_stats()
        except Exception as e:
            _gpu_tool_record(tool, False, f"{type(e).__name__}: {e}", timed_out=isinstance(e, subprocess.TimeoutExpired))
            return _gpu_failure_placeholders(f"{tool} {type(e).__name__}")
    else:
        gpus = collect_basic_gpu_info()
    if tool:
        _gpu_tool_record(tool, bool(gpus), "no GPU data returned")
        if not gpus:
            return _gpu_failure_placeholders(f"{tool} returned no GPU data")
    _last_gpu_count = len(gpus)
    return gpus
def collect_basic_gpu_info():
    """Minimal GPU record from lspci when no driver is installed"""
    try:
        rc = subprocess.run(
            "lspci | grep -i 'VGA\\|3D' | head -1",
            shell=True, capture_output=True, text=True, timeout=2.0
        )
        if rc.returncode != 0 or not rc.stdout.strip():
            return []
        line = rc.stdout.strip()
        vendor = "Unknown"
        if "nvidia" in line.lower():
            vendor = "NVIDIA"
        elif "amd" in line.lower() or "radeon" in line.lower():
            vendor = "AMD"
        elif "intel" in line.lower():
            vendor = "Intel"
        pci_match = re.match(r'^(\S+)', line)
        pci_id    = pci_match.group(1) if pci_match else "unknown"
        pci_bus   = f"0000:{pci_id}" if ":" in pci_id else f"0000:00:{pci_id}"
        gpu_name = re.sub(r'^.*VGA compatible controller:\s*', '', line)
        gpu_name = re.sub(r'^.*3D controller:\s*', '', gpu_name)
        return [{
            "index": 0, "uuid": f"{vendor.upper()}-{pci_id}",
            "name": gpu_name.strip() or f"{vendor} Graphics",
            "board_partner": "", "vendor": vendor, "architecture": "Unknown",
            "temp": 0, "mem_temp": 0, "util": 0, "mem_util": 0,
            "power_watts": 0.0, "fan_percent": 0,
            "sm_clock": 0, "mem_clock": 0,
            "vram_used": 0, "vram_total": 0,
            "driver_version": "none", "vbios_version": "none",
            "power_limit_min": None, "power_limit_default": None, "power_limit_max": None,
            "pci_bus_id": pci_bus, "pci_slot": pci_id,
        }]
    except Exception:
        return []
def _parse_float_or_none(raw):
    """nvidia-smi prints '[Not Supported]' for some fields on some GPUs/drivers; treat that as unknown"""
    try:
        return float(raw)
    except ValueError:
        return None
def _smi_int(raw, default=None):
    """nvidia-smi prints [N/A] / [Not Supported] for fields a card or driver does not report; a missing field must not drop the whole GPU"""
    try:
        return int(float(raw))
    except (ValueError, TypeError):
        return default
def _smi_float(raw, default=None):
    try:
        return float(raw)
    except (ValueError, TypeError):
        return default
def _gpu_architecture_from_name(name):
    """Best-effort NVIDIA architecture guess from the GPU name string"""
    n = name.upper()
    if re.search(r"RTX\s?50\d{2}", n):
        return "Blackwell"
    if re.search(r"RTX\s?40\d{2}", n):
        return "Ada Lovelace"
    if re.search(r"RTX\s?30\d{2}", n) or re.search(r"\bA[2456]000\b", n) or "A100" in n:
        return "Ampere"
    if re.search(r"RTX\s?20\d{2}", n) or re.search(r"GTX\s?16\d{2}", n):
        return "Turing"
    if re.search(r"GTX\s?10\d{2}", n) or "TITAN X" in n or "TITAN XP" in n:
        return "Pascal"
    if re.search(r"GTX\s?9\d{2}", n):
        return "Maxwell"
    if re.search(r"GTX\s?7\d{2}", n) or re.search(r"GTX\s?6\d{2}", n):
        return "Kepler"
    if "TITAN V" in n or "V100" in n:
        return "Volta"
    if "H100" in n or "H200" in n:
        return "Hopper"
    return "Unknown"
_GPUTEMPS_BIN = None
_GPUTEMPS_CHECKED = False
def _find_gputemps_binary():
    """Locates the optional 'gputemps' binary (github.com/ThomasBaruzier/gddr6-core-junction-vram-temps)"""
    global _GPUTEMPS_BIN, _GPUTEMPS_CHECKED
    if _GPUTEMPS_CHECKED:
        return _GPUTEMPS_BIN
    _GPUTEMPS_CHECKED = True
    _GPUTEMPS_BIN = None
    for path in (shutil.which("gputemps"), "/usr/local/bin/gputemps", "/usr/local/sbin/gputemps"):
        if path and os.path.isfile(path) and os.access(path, os.X_OK):
            _GPUTEMPS_BIN = path
            break
    return _GPUTEMPS_BIN
def _collect_gputemps_vram(indexes):
    """Batch-reads VRAM temps for the given NVML device indexes via gputemps --json"""
    binpath = _find_gputemps_binary()
    if not binpath or not indexes or not _gpu_tool_allowed("gputemps"):
        return {}
    try:
        proc = subprocess.run(
            [binpath, "--once", "--json", "--device", ",".join(str(i) for i in indexes)],
            capture_output=True, text=True, timeout=5,
        )
    except (OSError, subprocess.TimeoutExpired) as e:
        _gpu_tool_record("gputemps", False, type(e).__name__, timed_out=isinstance(e, subprocess.TimeoutExpired))
        return {}
    _gpu_tool_record("gputemps", proc.returncode == 0, f"gputemps rc={proc.returncode}")
    if proc.returncode != 0:
        return {}
    results = {}
    for line in proc.stdout.splitlines():
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            data = json.loads(line)
        except ValueError:
            continue
        for gpu in data.get("gpus", []):
            vram = gpu.get("vram")
            if isinstance(vram, (int, float)):
                results[gpu.get("index")] = vram
    return results
def collect_nvidia_gpu_stats():
    """Collect NVIDIA GPU stats via a single nvidia-smi call"""
    cmd = (
        "nvidia-smi --query-gpu=index,uuid,temperature.gpu,temperature.memory,"
        "utilization.gpu,utilization.memory,power.draw,"
        "clocks.sm,clocks.mem,fan.speed,"
        "memory.total,memory.used,driver_version,"
        "name,pci.bus_id,vbios_version,"
        "power.min_limit,power.default_limit,power.max_limit,power.limit"
        " --format=csv,noheader,nounits"
    )
    rc = subprocess.run(shlex.split(cmd), capture_output=True, text=True, timeout=GPU_TOOL_TIMEOUT_SECONDS)
    if rc.returncode != 0:
        return []
    gpus = []
    for line in rc.stdout.strip().split("\n"):
        fields = [x.strip() for x in line.split(",")]
        if len(fields) < 14:
            continue
        try:
            (idx, uuid, temp, memtemp, util, memutil, watts,
             smclk, memclk, fan, memtotal, memused,
             driver_version, name) = fields[:14]
            pci_bus = fields[14] if len(fields) > 14 else ""
            vbios_version = fields[15] if len(fields) > 15 else ""
            pwr_min_raw = fields[16] if len(fields) > 16 else ""
            pwr_default_raw = fields[17] if len(fields) > 17 else ""
            pwr_max_raw = fields[18] if len(fields) > 18 else ""
            pwr_cur_raw = fields[19] if len(fields) > 19 else ""
            try:
                mem_temp_val = int(memtemp)
            except ValueError:
                mem_temp_val = None
            power_limit_min = _parse_float_or_none(pwr_min_raw)
            power_limit_default = _parse_float_or_none(pwr_default_raw)
            power_limit_max = _parse_float_or_none(pwr_max_raw)
            board_partner = ""
            pci_slot = ""
            if pci_bus:
                pci_slot = ":".join(pci_bus.split(":")[-2:]).lower()
                try:
                    rc2 = subprocess.run(
                        f"lspci -nnv -s {pci_slot}",
                        shell=True, capture_output=True, text=True, timeout=1.0
                    )
                    if rc2.returncode == 0:
                        subsystem_line = ""
                        for line in rc2.stdout.splitlines():
                            if "subsystem:" in line.lower():
                                subsystem_line = line.lower()
                                break
                        subsys_id_match = re.search(r"\[([0-9a-f]{4}):([0-9a-f]{4})\]", subsystem_line)
                        if subsys_id_match:
                            board_partner = {
                                "1043": "ASUS", "3842": "EVGA", "1462": "MSI",
                                "1458": "Gigabyte", "19da": "Zotac", "196e": "PNY",
                                "10b0": "Palit", "19f1": "Gainward", "1b4c": "Galax",
                                "196d": "Colorful", "1c5c": "Inno3D",
                                "10de": "NVIDIA Founders Edition",
                            }.get(subsys_id_match.group(1), "")
                        if not board_partner and subsystem_line:
                            for pattern, partner in [
                                ("asus", "ASUS"), ("evga", "EVGA"), ("msi", "MSI"),
                                ("gigabyte", "Gigabyte"), ("zotac", "Zotac"),
                                ("pny", "PNY"), ("galax", "Galax"),
                                ("colorful", "Colorful"), ("inno3d", "Inno3D"),
                                ("palit", "Palit"), ("gainward", "Gainward"),
                            ]:
                                if pattern in subsystem_line:
                                    board_partner = partner
                                    break
                except Exception:
                    pass
            if not board_partner:
                for pattern, partner in [
                    ("asus", "ASUS"), ("rog ", "ASUS ROG"), ("strix", "ASUS ROG Strix"),
                    ("tuf", "ASUS TUF"), ("evga", "EVGA"), ("ftw", "EVGA FTW"),
                    ("xc3", "EVGA XC3"), ("msi", "MSI"), ("gaming x", "MSI Gaming X"),
                    ("ventus", "MSI Ventus"), ("gigabyte", "Gigabyte"),
                    ("aorus", "Gigabyte AORUS"), ("eagle", "Gigabyte Eagle"),
                    ("zotac", "Zotac"), ("amp", "Zotac AMP"),
                    ("trinity", "Zotac Trinity"), ("founder", "NVIDIA Founders Edition"),
                    ("fe ", "NVIDIA Founders Edition"),
                ]:
                    if pattern in name.lower():
                        board_partner = partner
                        break
            gpus.append({
                "index": int(idx), "uuid": uuid,
                "name": name, "board_partner": board_partner,
                "vendor": "NVIDIA", "architecture": _gpu_architecture_from_name(name),
                "temp": _smi_int(temp), "mem_temp": mem_temp_val, "util": _smi_int(util),
                "mem_util": _smi_int(memutil), "power_watts": _smi_float(watts),
                "fan_percent": _smi_int(fan),
                "sm_clock": _smi_int(smclk), "mem_clock": _smi_int(memclk),
                "vram_used": _smi_int(memused), "vram_total": _smi_int(memtotal),
                "driver_version": driver_version, "vbios_version": vbios_version,
                "power_limit_min": power_limit_min,
                "power_limit_default": power_limit_default,
                "power_limit_max": power_limit_max,
                "power_limit": _parse_float_or_none(pwr_cur_raw),
                "pci_bus_id": pci_bus, "pci_slot": pci_slot,
            })
        except (ValueError, IndexError):
            continue
    missing_mem_temp = [g["index"] for g in gpus if g.get("mem_temp") is None]
    if missing_mem_temp:
        vram_fallback = _collect_gputemps_vram(missing_mem_temp)
        for g in gpus:
            if g["index"] in vram_fallback:
                g["mem_temp"] = vram_fallback[g["index"]]
    return gpus
def collect_amd_gpu_stats():
    """Collects AMD GPU stats via a single 'rocm-smi --json' call, falling back to the text-parsing path"""
    try:
        rc = subprocess.run(
            ["rocm-smi", "--json"],
            capture_output=True, text=True, timeout=3.0
        )
        if rc.returncode != 0 or not rc.stdout.strip():
            raise RuntimeError("rocm-smi --json failed")
        data = json.loads(rc.stdout)
        gpus = []
        for card_key, card in data.items():
            if not card_key.startswith("card"):
                continue
            idx_str = card_key.replace("card", "")
            idx = int(idx_str) if idx_str.isdigit() else 0
            def fval(key, default=0.0):
                v = card.get(key, default)
                try:
                    return float(str(v).replace("°C", "").replace("W", "")
                                       .replace("MHz", "").replace("Mhz", "")
                                       .replace("%", "").strip())
                except (ValueError, TypeError):
                    return default
            temp         = fval("Temperature (Sensor edge) (C)")
            power        = fval("Current Socket Graphics Package Power (W)")
            gpu_util     = fval("GPU use (%)")
            vram_util    = fval("GPU memory use (%)")
            fan          = fval("Fan speed (%)")
            core_clock   = fval("Current Clock Speed (MHz)")
            mem_clock    = fval("Current Memory Clock Speed (MHz)")
            vram_total   = fval("VRAM Total Memory (B)", 0)
            vram_used    = fval("VRAM Total Used Memory (B)", 0)
            driver_ver   = str(card.get("Driver version", "")).strip()
            gpu_name     = str(card.get("Card series",
                            card.get("Card model", "AMD GPU"))).strip()
            pci_bus      = str(card.get("PCI Bus", "")).strip()
            if vram_total > 1024 * 1024:
                vram_total = int(vram_total / (1024 * 1024))
                vram_used  = int(vram_used  / (1024 * 1024))
            else:
                vram_total = int(vram_total)
                vram_used  = int(vram_used)
            board_partner = determine_amd_board_partner(pci_bus, gpu_name)
            gpus.append({
                "index": idx,
                "uuid": f"AMD-{pci_bus}" if pci_bus else f"AMD-GPU-{idx}",
                "name": gpu_name[:50],
                "board_partner": board_partner,
                "vendor": "AMD",
                "temp": int(temp),
                "util": int(gpu_util),
                "mem_util": int(vram_util),
                "power_watts": power,
                "fan_percent": int(fan),
                "sm_clock": int(core_clock),
                "mem_clock": int(mem_clock),
                "vram_used": vram_used,
                "vram_total": vram_total,
                "driver_version": driver_ver,
                "pci_bus_id": pci_bus,
                "pci_slot": pci_bus,
            })
        return gpus
    except Exception:
        return _collect_amd_gpu_stats_text_fallback()
def _collect_amd_gpu_stats_text_fallback():
    """Text-format fallback for ROCm versions without --json support, using a single 'rocm-smi' call"""
    try:
        rc = subprocess.run(
            ["rocm-smi"], capture_output=True, text=True, timeout=3.0
        )
        if rc.returncode != 0 or not rc.stdout.strip():
            return []
        lines = rc.stdout.strip().split('\n')
        data_line = None
        name_line = ""
        for i, line in enumerate(lines):
            stripped = line.strip()
            if re.match(r'^\d+\s+\[', stripped):
                data_line = stripped
                if i + 1 < len(lines):
                    nxt = lines[i + 1].strip()
                    if nxt and not nxt.startswith('='):
                        name_line = nxt
                break
        if not data_line:
            return []
        parts = re.split(r'\s{2,}', data_line)
        temp = power = core_clock = mem_clock = fan = vram_percent = gpu_percent = 0.0
        for part in parts:
            if '°C' in part:
                temp = float(part.replace('°C', ''))
            elif 'W' in part and 'Mhz' not in part and 'PwrCap' not in part:
                if power == 0:
                    power = float(part.replace('W', ''))
            elif 'Mhz' in part:
                if core_clock == 0:
                    core_clock = float(part.replace('Mhz', ''))
                else:
                    mem_clock = float(part.replace('Mhz', ''))
            elif '%' in part:
                if fan == 0:
                    fan = float(part.replace('%', ''))
                elif vram_percent == 0:
                    vram_percent = float(part.replace('%', ''))
                elif gpu_percent == 0:
                    gpu_percent = float(part.replace('%', ''))
        gpu_name = name_line.strip() if name_line else "AMD GPU"
        vram_total = _amd_vram_mb_from_name(gpu_name)
        vram_used  = int(vram_total * (vram_percent / 100))
        pci_id = _get_amd_pci_id_via_lspci()
        board_partner = determine_amd_board_partner(pci_id, gpu_name)
        driver_ver = _read_amdgpu_driver_version()
        return [{
            "index": 0,
            "uuid": f"AMD-{pci_id}" if pci_id else "AMD-GPU-0",
            "name": gpu_name[:50],
            "board_partner": board_partner,
            "vendor": "AMD",
            "temp": int(temp),
            "util": int(gpu_percent),
            "mem_util": int(vram_percent),
            "power_watts": power,
            "fan_percent": int(fan),
            "sm_clock": int(core_clock),
            "mem_clock": int(mem_clock),
            "vram_used": vram_used,
            "vram_total": vram_total,
            "driver_version": driver_ver,
            "pci_bus_id": f"0000:{pci_id}" if pci_id else "",
            "pci_slot": pci_id,
        }]
    except Exception:
        return []
def _amd_vram_mb_from_name(name: str) -> int:
    """Return VRAM in MB for common AMD RDNA cards; default 8 GB"""
    n = name.upper()
    for model, mb in [
        ("6950 XT", 16384), ("6900 XT", 16384), ("6900", 16384),
        ("6800 XT", 16384), ("6800", 16384),
        ("6750 XT", 12288), ("6700 XT", 12288), ("6700", 12288),
        ("6650 XT", 8192),  ("6600 XT", 8192),  ("6600", 8192),
        ("7900 XTX", 24576),("7900 XT", 20480), ("7900", 20480),
        ("7800 XT", 16384), ("7700 XT", 12288), ("7600 XT", 16384),
        ("7600", 8192),
    ]:
        if model in n:
            return mb
    return 8192
def _get_amd_pci_id_via_lspci() -> str:
    """Single lspci call to find AMD GPU PCI slot"""
    try:
        rc = subprocess.run(
            "lspci | grep -iE 'VGA.*AMD|VGA.*Radeon|3D.*AMD' | head -1",
            shell=True, capture_output=True, text=True, timeout=1.0
        )
        if rc.returncode == 0 and rc.stdout.strip():
            m = re.match(r'^([0-9a-f:\.]+)', rc.stdout.strip())
            if m:
                return m.group(1)
    except Exception:
        pass
    return ""
def _read_amdgpu_driver_version() -> str:
    """Read amdgpu driver version from sysfs — no subprocess needed"""
    try:
        with open("/sys/module/amdgpu/version") as f:
            return f.read().strip()
    except Exception:
        pass
    return "unknown"
def get_amd_driver_version() -> str:
    """Public wrapper around _read_amdgpu_driver_version()"""
    return _read_amdgpu_driver_version()
def determine_amd_board_partner(pci_id: str, gpu_name: str) -> str:
    """Identify AIB partner from lspci subsystem info, then GPU name"""
    board_partner = ""
    if pci_id:
        try:
            rc = subprocess.run(
                f"lspci -v -s {pci_id}",
                shell=True, capture_output=True, text=True, timeout=1.0
            )
            if rc.returncode == 0:
                subsystem_line = ""
                for line in rc.stdout.splitlines():
                    if "subsystem:" in line.lower():
                        subsystem_line = line.lower()
                        break
                for pattern, name in [
                    ("asus", "ASUS"), ("msi", "MSI"),
                    ("gigabyte", "Gigabyte"), ("sapphire", "Sapphire"),
                    ("xfx", "XFX"), ("powercolor", "PowerColor"),
                    ("his", "HIS"), ("visiontek", "VisionTek"),
                    ("club 3d", "Club 3D"), ("biostar", "Biostar"),
                    ("asrock", "ASRock"),
                ]:
                    if pattern in subsystem_line:
                        board_partner = name
                        break
                if not board_partner and "advanced micro devices" in subsystem_line:
                    board_partner = "AMD (Reference)"
        except Exception:
            pass
    if not board_partner:
        for pattern, name in [
            ("asus", "ASUS"), ("rog ", "ASUS ROG"), ("strix", "ASUS ROG Strix"),
            ("tuf", "ASUS TUF"), ("msi", "MSI"), ("gaming x", "MSI Gaming X"),
            ("mech", "MSI Mech"), ("gigabyte", "Gigabyte"),
            ("aorus", "Gigabyte AORUS"), ("eagle", "Gigabyte Eagle"),
            ("sapphire", "Sapphire"), ("nitro+", "Sapphire Nitro+"),
            ("pulse", "Sapphire Pulse"), ("xfx", "XFX"),
            ("merc", "XFX MERC"), ("swft", "XFX SWFT"),
            ("powercolor", "PowerColor"), ("red devil", "PowerColor Red Devil"),
            ("red dragon", "PowerColor Red Dragon"),
            ("asrock", "ASRock"), ("phantom gaming", "ASRock Phantom Gaming"),
            ("taichi", "ASRock Taichi"),
        ]:
            if pattern in gpu_name.lower():
                board_partner = name
                break
    return board_partner
def collect_cpu_temp():
    """Single-pass hwmon scan checking AMD k10temp first, then Intel coretemp/pch"""
    hwmon_base = "/sys/class/hwmon"
    try:
        for hw in os.listdir(hwmon_base):
            name_path = os.path.join(hwmon_base, hw, "name")
            if not os.path.isfile(name_path):
                continue
            with open(name_path) as f:
                sensor_name = f.read().strip().lower()
            if sensor_name == "k10temp":
                temp_path = os.path.join(hwmon_base, hw, "temp1_input")
                if os.path.isfile(temp_path):
                    with open(temp_path) as t:
                        return int(t.read().strip()) / 1000.0
            if "coretemp" in sensor_name or "pch" in sensor_name:
                for fname in os.listdir(os.path.join(hwmon_base, hw)):
                    if fname.startswith("temp") and fname.endswith("_input"):
                        try:
                            with open(os.path.join(hwmon_base, hw, fname)) as t:
                                return int(t.read().strip()) / 1000.0
                        except Exception:
                            continue
    except Exception:
        pass
    return None
def collect_cpu_usage():
    with open("/proc/stat") as f:
        s1 = f.readline().split()
    idle1  = int(s1[4])
    total1 = sum(map(int, s1[1:]))
    time.sleep(0.1)
    with open("/proc/stat") as f:
        s2 = f.readline().split()
    idle2  = int(s2[4])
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
    used  = total - avail if total and avail else 0
    return {
        "total_mb": total // 1024,
        "used_mb":  used  // 1024,
        "free_mb":  avail // 1024,
        "percent":  round((used / total * 100), 1) if total else 0.0,
    }
def collect_system_uptime():
    """Reads uptime from /proc/uptime"""
    with open("/proc/uptime") as f:
        return float(f.read().split()[0])
_NETWORK_IGNORE_PREFIXES = ("lo", "docker", "veth", "br-", "virbr", "tun", "tap", "wg", "podman")
def _read_network_bytes():
    """Sums RX/TX byte counters from /proc/net/dev across all non-virtual interfaces at this instant"""
    rx_total = 0
    tx_total = 0
    try:
        with open("/proc/net/dev") as f:
            lines = f.readlines()[2:]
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
            rx_total += int(fields[0])
            tx_total += int(fields[8])
    except Exception:
        pass
    return rx_total, tx_total
def collect_network():
    """rx_bytes/tx_bytes are the raw cumulative counters (reset on reboot/link reset) - used for the Stats"""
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
    rc, out, _ = run(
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
                ts    = started_raw.strip().replace("Z", "")
                base, frac = (ts.split(".", 1) + [""])[:2]
                frac  = (frac + "000000")[:6]
                clean = f"{base}.{frac}+00:00"
                try:
                    dt = datetime.datetime.fromisoformat(clean)
                    uptime_seconds = int(
                        (datetime.datetime.now(datetime.timezone.utc) - dt).total_seconds()
                    )
                except Exception:
                    pass
            containers.append({
                "name": name, "image": image,
                "state": state, "uptime_seconds": uptime_seconds,
            })
        except Exception:
            continue
    if containers:
        try:
            _ds = collect_docker_stats()
            for c in containers:
                if c["name"] in _ds:
                    c.update(_ds[c["name"]])
        except Exception as e:
            print(f"[Telemetry] docker stats failed: {e}")
    podman_exists = any(c["name"] == "podman" for c in containers)
    if podman_exists:
        rc3, podman_out, _ = run(
            'docker exec podman podman ps '
            '--format "{{.Names}}|{{.Image}}|{{.ID}}|{{.Status}}" 2>/dev/null || echo ""'
        )
        if rc3 == 0 and podman_out.strip():
            for line in podman_out.strip().splitlines():
                try:
                    name, image, cid, status = line.split("|", 3)
                    state = "paused" if "Paused" in status else "running"
                    rc4, started_raw, _ = run(
                        f'docker exec podman podman inspect -f '
                        f'"{{{{.State.StartedAt}}}}" {cid} 2>/dev/null || echo ""'
                    )
                    uptime_seconds = None
                    if rc4 == 0 and started_raw.strip():
                        ts    = started_raw.strip().replace("Z", "")
                        base, frac = (ts.split(".", 1) + [""])[:2]
                        frac  = (frac + "000000")[:6]
                        clean = f"{base}.{frac}+00:00"
                        try:
                            dt = datetime.datetime.fromisoformat(clean)
                            uptime_seconds = int(
                                (datetime.datetime.now(datetime.timezone.utc) - dt).total_seconds()
                            )
                        except Exception:
                            pass
                    containers.append({
                        "name": f"podman-{name}", "image": image,
                        "state": state, "uptime_seconds": uptime_seconds,
                    })
                except Exception:
                    continue
    return containers
def service_enabled(service):
    try:
        rc, out, _ = run(f"systemctl is-enabled {service}")
        return out.strip().lower() or "unknown"
    except Exception:
        return "unknown"
def collect_service_uptime(service):
    """Checks systemd unit `service` and echoes that same name back as 'service' in the returned dict so"""
    try:
        rc, out, _ = run(f"systemctl is-active {service}")
        state = out.strip().lower()
        enabled = service_enabled(service)
        if state != "active":
            return {"state": state, "enabled": enabled, "uptime_seconds": 0, "service": service}
        rc, ts, _ = run(
            f"systemctl show {service} -p ExecMainStartTimestamp --value"
        )
        ts = ts.strip()
        if not ts:
            return {"state": state, "enabled": enabled, "uptime_seconds": 0, "service": service}
        rc2, start_txt, _ = run(f'date -u -d "{ts}" +"%s"')
        rc3, now_txt,   _ = run('date -u +"%s"')
        return {
            "state": state,
            "enabled": enabled,
            "uptime_seconds": max(0, int(now_txt) - int(start_txt)),
            "service": service,
        }
    except Exception:
        return {"state": "unknown", "enabled": "unknown", "uptime_seconds": 0, "service": service}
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
_BUILTIN_MINER_PROCESS_MAP = {
    "xmrig":        "xmrig",
    "lolminer":     "lolminer",
    "bzminer":      "bzminer",
    "rigel":        "rigel",
    "srbminer":     "srbminer",
    "SRBMiner":     "srbminer",
    "gminer":       "gminer",
    "onezerominer": "onezerominer",
    "wildrig-ng":   "wildrig_ng",
    "wildrig":      "wildrig",
    "teamredminer": "teamredminer",
    "t-rex":        "trex",
    "peakminer":    "peakminer",
    "rabid-miner-cpu": "rabid_miner_cpu",
}
_custom_miner_lock = threading.Lock()
_CUSTOM_MINER_PROCESS_NAMES = {"cpu": "", "gpu": "", "aux": ""}
def set_custom_miner_process_name(slot, name):
    """Sets/replaces the currently-registered custom-miner process name for one slot ('cpu'/'gpu'/'aux')"""
    global _CUSTOM_MINER_PROCESS_NAMES
    with _custom_miner_lock:
        _CUSTOM_MINER_PROCESS_NAMES[slot] = (name or "").strip().lower()
_MINER_DOCKER_MAP = {
    "xmrig-rabid":  "rabid_miner_cpu",
    "rabid-miner-cpu": "rabid_miner_cpu",
    "xmrig":        "xmrig",
    "lolminer":     "lolminer",
    "bzminer":      "bzminer",
    "rigel":        "rigel",
    "srbminer":     "srbminer",
    "srbminer-multi":"srbminer",
    "gminer":       "gminer",
    "onezerominer": "onezerominer",
    "wildrig-ng":   "wildrig_ng",
    "wildrig":      "wildrig",
    "teamredminer": "teamredminer",
    "team-red-miner":"teamredminer",
    "t-rex":        "trex",
    "trex":         "trex",
    "peakminer":    "peakminer",

}
def _docker_miner_for(image, name):
    """Miner key for a container: _MINER_DOCKER_MAP is walked in order ( xmrig-rabid / rabid-miner-cpu before xmrig ) and each pattern is looked for in the image name, then in the container name"""
    image_l, name_l = (image or "").lower(), (name or "").lower()
    for pattern, miner_name in _MINER_DOCKER_MAP.items():
        if pattern in image_l or pattern in name_l:
            return miner_name
    return None
def _miner_container_filter_text():
    parts = []
    for key in ("MINER_CONTAINER_CONTAINS", "MINER_CONTAINER_STARTS_WITH"):
        v = _read_agent_conf_val(key).strip().strip("\"'").strip()
        if v:
            parts.append(f"{key}={v}")
    return " ".join(parts)
def _miner_container_name_ok(name):
    """MINER_CONTAINER_CONTAINS / MINER_CONTAINER_STARTS_WITH ( rigcontrol-agent.conf, comma separated, no case ): when set, only a container whose name matches counts as a mining container, empty = every container"""
    def _words(key):
        return [w.lower() for w in re.split(r"[,\s]+", _read_agent_conf_val(key).strip().strip("\"'")) if w]
    contains = _words("MINER_CONTAINER_CONTAINS")
    starts = _words("MINER_CONTAINER_STARTS_WITH")
    if not contains and not starts:
        return True
    n = (name or "").lower()
    return any(w in n for w in contains) or any(n.startswith(w) for w in starts)
def _docker_published_miners():
    """Returns {miner_name: True} for running Docker containers matching a known miner image that publish"""
    found = {}
    try:
        result = subprocess.run(
            'docker ps --format "{{.Image}}|{{.Names}}|{{.Ports}}"',
            shell=True, capture_output=True, text=True, timeout=3
        )
        if result.returncode == 0 and result.stdout.strip():
            for line in result.stdout.strip().split('\n'):
                parts = line.split('|', 2)
                if len(parts) < 3:
                    continue
                image, name, ports = parts
                if not ports.strip() or '->' not in ports:
                    continue
                if not _miner_container_name_ok(name):
                    continue
                miner_name = _docker_miner_for(image, name)
                if miner_name:
                    found[miner_name] = True
    except Exception as e:
        print(f"Error detecting Docker miner containers: {e}")
    return found
def _docker_known_miner_running():
    """True if any running Docker container's image/name matches a known miner name in _MINER_DOCKER_MAP -"""
    try:
        result = subprocess.run(
            'docker ps --format "{{.Image}}|{{.Names}}"',
            shell=True, capture_output=True, text=True, timeout=3
        )
        if result.returncode == 0 and result.stdout.strip():
            for line in result.stdout.strip().split('\n'):
                if not _miner_container_name_ok(line.partition("|")[2]):
                    continue
                line_lower = line.lower()
                for image_pattern in _MINER_DOCKER_MAP:
                    if image_pattern in line_lower:
                        return True
    except Exception as e:
        print(f"Error detecting Docker miner containers: {e}")
    return False
_DEFAULT_IGNORED_DOCKER_IMAGES = (
    "cloreai/monitoring",
    "vastai/test:bandwidth-test-nvidia",
    "vastai/test:speedtest",
    "vastai/test:common",
)
def _is_ignored_docker_image(image):
    """True if `image` is a 'gpu stats safe' sidecar - a platform rental/monitoring container (the"""
    image_lower = (image or "").strip().lower()
    if not image_lower:
        return False
    for prefix in _DEFAULT_IGNORED_DOCKER_IMAGES:
        if image_lower.startswith(prefix.lower()):
            return True
    for prefix in OVERRIDE_LIST:
        if prefix and prefix.strip().lower() in image_lower:
            return True
    return False
def docker_containers_running():
    """True if any Docker container is currently running whose image isn't a known 'gpu stats safe'"""
    rc, out, _ = run('docker ps --format "{{.Image}}"')
    if rc != 0 or not out.strip():
        return False
    for image in out.strip().splitlines():
        if not _is_ignored_docker_image(image):
            return True
    return False
_last_detected_miners_set = frozenset()
_wildrig_actual = [None]
_miners_set_changed_flag = False
_custom_miner_last_pid = {}
_miner_pid_changed_this_poll = set()
_RIG_CONF_SLOT_PATHS = (
    ("cpu", "/etc/rigcontrol/rig-cpu.conf"),
    ("gpu", "/etc/rigcontrol/rig-gpu.conf"),
    ("aux", "/etc/rigcontrol/rig-aux.conf"),
)
def _read_conf_key(path, *keys, gpu_id="0"):
    """Reads a KEY GPU_ID 'value' row from rig-gpu.conf/rig-cpu.conf's 3-column format (or a 2-column KEY"""
    if not os.path.isfile(path):
        return ""
    def _strip_quotes(v):
        v = v.strip()
        if len(v) >= 2 and v[0] == v[-1] and v[0] in ('"', "'"):
            v = v[1:-1]
        return v
    try:
        rows = {}
        with open(path, "r") as f:
            for line in f:
                stripped = line.strip()
                if not stripped or stripped.startswith("#"):
                    continue
                parts = line.split(None, 2)
                if len(parts) < 2:
                    continue
                file_key = parts[0]
                if len(parts) == 2:
                    rows.setdefault(file_key, {})["ALL"] = _strip_quotes(parts[1])
                else:
                    file_gpu = parts[1]
                    value = _strip_quotes(parts[2])
                    rows.setdefault(file_key, {})[file_gpu] = value
        for key in keys:
            entry = rows.get(key, {})
            val = entry.get(gpu_id)
            if not val:
                val = entry.get("ALL")
            if val:
                return val
    except Exception as e:
        print(f"Error reading {path}: {e}")
    return ""
def _read_conf_key_json(path, *keys):
    """JSON counterpart to _read_conf_key() - see that function's docstring for why this is duplicated"""
    if not os.path.isfile(path):
        return ""
    try:
        with open(path, "r") as f:
            data = json.load(f)
        items = data.get("items") or []
        if not items:
            return ""
        it = items[0]
        miner = (it.get("miner") or "").strip()
        miner_alt = (it.get("miner_alt") or "").strip()
        mc = it.get("miner_config") or {}
        mc_miner = (mc.get("miner") or "").strip()
        is_custom = miner.lower() == "custom"
        resolved = {
            "CUSTOM_MINER": (miner_alt or mc_miner) if is_custom else "",
            "MINER": "" if is_custom else (miner_alt or miner),
        }
        for key in keys:
            val = resolved.get(key, "")
            if val:
                return val
    except Exception as e:
        print(f"Error reading {path}: {e}")
    return ""
_rig_slot_conf_cache = {"cpu": {"mtime": None, "name": ""}, "gpu": {"mtime": None, "name": ""}, "aux": {"mtime": None, "name": ""}}
def _resolve_custom_name_for_slot(slot, conf_path):
    """Returns the flightsheet-configured custom-miner process name for one slot ('cpu'/'gpu'/'aux'), or"""
    override_bin = _read_agent_conf_val(f"CUSTOM_MINER_BIN_{slot.upper()}").strip()
    if override_bin:
        return os.path.basename(override_bin.rstrip("/"))
    json_path = conf_path[:-len(".conf")] + ".json"
    try:
        mtime = max(
            os.path.getmtime(json_path) if os.path.isfile(json_path) else 0,
            os.path.getmtime(conf_path) if os.path.isfile(conf_path) else 0,
        )
    except OSError:
        mtime = 0
    cache = _rig_slot_conf_cache[slot]
    if mtime and cache["mtime"] == mtime:
        return cache["name"]
    resolved = _read_conf_key_json(json_path, "CUSTOM_MINER", "MINER") or _read_conf_key(conf_path, "CUSTOM_MINER", "MINER")
    resolved_lower = resolved.strip().lower()
    if resolved_lower in _BUILTIN_MINER_PROCESS_MAP or resolved_lower in set(_BUILTIN_MINER_PROCESS_MAP.values()):
        resolved = ""
    cache["mtime"] = mtime
    cache["name"] = resolved
    return resolved
def consume_miners_changed_flag():
    """Returns True if detect_running_miners() has observed the running-miner set change since this was"""
    global _miners_set_changed_flag
    changed = _miners_set_changed_flag
    _miners_set_changed_flag = False
    return changed
def _pid_container_id(pid):
    """12 char docker container id a process runs in ( from /proc/<pid>/cgroup ), empty string if it is not in a container"""
    try:
        with open(f"/proc/{pid}/cgroup") as fh:
            m = re.search(r"([0-9a-f]{64})", fh.read())
        return m.group(1)[:12] if m else ""
    except Exception:
        return ""
def detect_running_miners():
    """Returns a deduplicated list of currently-running miner identifiers, checking native processes via"""
    global _last_detected_miners_set, _miners_set_changed_flag
    found = {}
    _miner_pid_changed_this_poll.clear()
    try:
        _container_ids = {c.split("@")[0] for _ids in _container_miner_families().values() for c in _ids}
    except Exception:
        _container_ids = set()
    try:
        custom_names = {}
        for _slot, _path in _RIG_CONF_SLOT_PATHS:
            _cname = _resolve_custom_name_for_slot(_slot, _path)
            custom_names[_slot] = _cname
            with _custom_miner_lock:
                if _CUSTOM_MINER_PROCESS_NAMES.get(_slot) != _cname:
                    _CUSTOM_MINER_PROCESS_NAMES[_slot] = _cname
        name_pattern = re.compile("(xmrig|lolminer|bzminer|rigel|srbminer|"
                                   "gminer|onezerominer|wildrig|teamredminer|t-rex|keryx-miner|keryxd|peakminer|rabid-miner-cpu"
                                   + "".join(f"|{re.escape(_cname)}" for _cname in custom_names.values() if _cname)
                                   + ")", re.IGNORECASE)
        result = subprocess.run(
            ["bash", "-c", "ps -eo pid=,args="],
            capture_output=True, text=True, timeout=2
        )
        if result.returncode == 0 and result.stdout.strip():
            for line in result.stdout.strip().split('\n'):
                line = line.strip()
                if not line:
                    continue
                _pid, _, _args = line.partition(' ')
                if not _pid.isdigit() or not _args:
                    continue
                _exe_token = _args.split(None, 1)[0]
                _exe_name = os.path.basename(_exe_token).lower()
                if not name_pattern.search(_exe_name):
                    continue
                if _container_ids and _pid_container_id(_pid) in _container_ids:
                    continue
                if "rabid-miner-cpu" in _exe_name or ("xmrig" in _exe_name and "rabid" in _exe_token.lower()):
                    found["rabid_miner_cpu"] = True
                    continue
                _matched_slot = None
                _matched_name = None
                for _slot, _cname in custom_names.items():
                    if _cname and _cname in _exe_name:
                        _matched_slot = _slot
                        _matched_name = _cname
                        break
                if _matched_name is None:
                    for _hint_name in ("keryx-miner", "keryxd"):
                        if _hint_name in _exe_name:
                            _matched_name = _hint_name
                            break
                if _matched_name:
                    if _matched_slot:
                        found[f"custom_log_{_matched_slot}"] = True
                    if _custom_miner_last_pid.get(_matched_name) != _pid:
                        _custom_miner_last_pid[_matched_name] = _pid
                        _miner_pid_changed_this_poll.add(_matched_name)
                        _agent_conf_cache["mtime"] = None
                        for _c in _rig_slot_conf_cache.values():
                            _c["mtime"] = None
                        _named_miner_version(_matched_name, force=True)
                    continue
                for proc_name, miner_name in _BUILTIN_MINER_PROCESS_MAP.items():
                    if proc_name in _exe_name:
                        found[miner_name] = True
                        break
    except Exception as e:
        print(f"Error detecting native miner processes: {e}")
    found.update(_docker_published_miners())
    for _fam in _container_miner_families():
        found[_fam.lower()] = True
    if _wildrig_actual[0] and ("wildrig" in found) != ("wildrig_ng" in found):
        found.pop("wildrig", None)
        found.pop("wildrig_ng", None)
        found[_wildrig_actual[0]] = True
    _container_miner_families()
    new_set = frozenset(found.keys())
    if new_set != _last_detected_miners_set:
        _last_detected_miners_set = new_set
        _miners_set_changed_flag = True
    return list(found.keys())
def collect_miner_stats_based_on_processes():
    """Collect stats only for miners currently running"""
    collectors = {
        "xmrig":        collect_xmrig_stats,
        "rabid_miner_cpu": collect_rabid_miner_cpu_stats,
        "lolminer":     collect_lolminer_stats,
        "bzminer":      collect_bzminer_stats,
        "rigel":        collect_rigel_stats,
        "srbminer":     collect_srbminer_stats,
        "gminer":       collect_gminer_stats,
        "onezerominer": collect_onezerominer_stats,
        "wildrig":      collect_wildrig_stats,
        "wildrig_ng":   collect_wildrig_ng_stats,
        "teamredminer": collect_teamredminer_stats,
        "trex":         collect_trex_stats,
        "peakminer":    collect_peakminer_stats,
        "custom_log_cpu": lambda: collect_named_custom_miner_stats("cpu"),
        "custom_log_gpu": lambda: collect_named_custom_miner_stats("gpu"),
        "custom_log_aux": lambda: collect_named_custom_miner_stats("aux"),
    }
    stats = {}
    running = detect_running_miners()
    if _container_miner_cache["msg"]:
        print(_container_miner_cache["msg"])
    for miner in running:
        if miner in collectors:
            sig = _container_api_signature(miner) if not miner.startswith("custom_log_") else None
            failed = _container_api_failed.get(miner)
            if sig and failed and failed["sig"] == sig and failed["given_up"]:
                stats[f"miner_{miner}"] = failed["result"]
                continue
            try:
                res = collectors[miner]()
            except Exception as e:
                res = {"status": "error", "error": str(e)}
            if sig:
                if isinstance(res, dict) and res.get("status") == "ok":
                    _container_api_failed.pop(miner, None)
                else:
                    now = time.time()
                    if not failed or failed["sig"] != sig:
                        failed = {"sig": sig, "first": now, "given_up": False, "result": res}
                        _container_api_failed[miner] = failed
                    if now - failed["first"] >= _CONTAINER_API_GRACE_SECONDS:
                        failed["given_up"] = True
                        res = dict(res) if isinstance(res, dict) else {"status": "error"}
                        res["error"] = f"{res.get('error') or 'api failed'} - not asking again until the container changes, restarts or rigcontrol-agent.conf is edited"
                        failed["result"] = res
                        print(f"[Telemetry] {miner}: api in the container failed for {_CONTAINER_API_GRACE_SECONDS}s, not retried until the container changes, restarts or rigcontrol-agent.conf is edited")
            key = miner
            if miner in ("wildrig", "wildrig_ng") and isinstance(res, dict) and res.get("miner") in ("wildrig", "wildrig-ng"):
                key = "wildrig_ng" if res["miner"] == "wildrig-ng" else "wildrig"
            stats[f"miner_{key}"] = res
    return stats
def _build_algo_entry(algorithm, hashrate_hs=None, accepted_shares=None, rejected_shares=None,
                       stale_shares=None, invalid_shares=None, cpu_hashrate_hs=None,
                       gpu_hashrate_hs=None, mining_type=None, pool=None, pool_url=None,
                       pool_latency_ms=None, difficulty=None, workers=None, thread_hashrates=None,
                       **extra):
    """Canonical per-algorithm entry - every key below is present on every miner's algorithms[] entries"""
    entry = {
        "algorithm":        algorithm,
        "hashrate_hs":      hashrate_hs,
        "cpu_hashrate_hs":  cpu_hashrate_hs,
        "gpu_hashrate_hs":  gpu_hashrate_hs,
        "mining_type":      mining_type,
        "accepted_shares":  accepted_shares,
        "rejected_shares":  rejected_shares,
        "stale_shares":     stale_shares,
        "invalid_shares":   invalid_shares,
        "pool":             pool,
        "pool_url":         pool_url,
        "pool_latency_ms":  pool_latency_ms,
        "difficulty":       difficulty,
        "workers":          workers,
        "thread_hashrates": thread_hashrates,
    }
    entry.update(extra)
    return entry
def _build_gpu_entry(index, name=None, hashrate_hs=None, accepted_shares=None, rejected_shares=None,
                      stale_shares=None, invalid_shares=None, power=None, core_clock=None,
                      mem_clock=None, temperature=None, mem_temp=None, fan_speed=None, **extra):
    """Canonical per-GPU entry"""
    entry = {
        "gpu_id":          index,
        "index":           index,
        "name":            name if name else f"GPU {index}",
        "hashrate_hs":     hashrate_hs if hashrate_hs is not None else 0,
        "accepted_shares": accepted_shares,
        "rejected_shares": rejected_shares,
        "stale_shares":    stale_shares,
        "invalid_shares":  invalid_shares,
        "power":           power,
        "core_clock":      core_clock,
        "mem_clock":       mem_clock,
        "temperature":     temperature,
        "mem_temp":        mem_temp,
        "fan_speed":       fan_speed,
    }
    entry.update(extra)
    return entry
def _build_miner_result(status, miner, miner_version=None, uptime_s=None, algorithms=None, gpus=None,
                         error=None, total_hashrate_hs=None, total_accepted_shares=None,
                         total_rejected_shares=None, **extra):
    """Canonical top-level shape for every collect_*_stats() return value"""
    algorithms = algorithms or []
    result = {
        "status":        status,
        "miner":         miner,
        "miner_version": miner_version or "unknown",
        "uptime_s":      uptime_s if uptime_s is not None else 0,
        "algorithms":    algorithms,
        "gpus":          gpus if gpus is not None else [],
        "total_hashrate_hs":     total_hashrate_hs if total_hashrate_hs is not None
                                  else sum((a.get("hashrate_hs") or 0) for a in algorithms),
        "total_accepted_shares": total_accepted_shares if total_accepted_shares is not None
                                  else sum((a.get("accepted_shares") or 0) for a in algorithms),
        "total_rejected_shares": total_rejected_shares if total_rejected_shares is not None
                                  else sum((a.get("rejected_shares") or 0) for a in algorithms),
    }
    if error is not None:
        result["error"] = error
    result.update(extra)
    return result
def collect_bzminer_stats():
    host = _api_setting("BZMINER_API_HOST")
    port = _api_port("BZMINER_API_PORT")
    if not (host and port):
        return _build_miner_result("offline", "bzminer", error="BZMINER_API_HOST / BZMINER_API_PORT not set in the flightsheet or rigcontrol-agent.conf")
    try:
        with urllib.request.urlopen(
            f"http://{host}:{port}/status", timeout=2.0
        ) as resp:
            data = json.loads(resp.read().decode())
    except Exception as e:
        return _build_miner_result("offline", "bzminer", error=str(e))
    if data.get("method") != "fullstatus":
        return _build_miner_result("unexpected_format", "bzminer", error="unexpected API response shape", data=data)
    pools   = data.get("pools", [])
    devices = data.get("devices", [])
    algorithms = []
    for pool in pools:
        if pool.get("status", 0) <= 0:
            continue
        pool_id = pool.get("id", -1)
        gpu_hr = 0.0
        cpu_hr = 0.0
        for dev in devices:
            dev_pools = dev.get("pool", [])
            dev_hrs   = dev.get("hashrate", [])
            for i, p_id in enumerate(dev_pools):
                if p_id == pool_id and i < len(dev_hrs) and dev_hrs[i] is not None:
                    hr = float(dev_hrs[i])
                    if dev.get("vendor") == 1:
                        gpu_hr += hr
                    else:
                        cpu_hr += hr
        total_hr = gpu_hr + cpu_hr
        def _bz_algo_entry(hr, mtype):
            return _build_algo_entry(
                pool.get("algorithm", "unknown").lower(),
                hashrate_hs=hr,
                gpu_hashrate_hs=hr if mtype == "GPU" else 0,
                cpu_hashrate_hs=hr if mtype == "CPU" else 0,
                mining_type=mtype,
                accepted_shares=pool.get("valid_solutions", 0),
                rejected_shares=pool.get("rejected_solutions", 0),
                stale_shares=pool.get("stale_solutions", 0),
                difficulty=pool.get("difficulty", 0),
                pool=extract_pool_host(pool.get("current_url", "")),
                invalid_solutions=pool.get("invalid_solutions", 0),
                pool_status=pool.get("status", 0),
                uptime_s=pool.get("uptime_s", 0),
            )
        if gpu_hr > 0 and cpu_hr > 0:
            total = gpu_hr + cpu_hr
            gpu_ratio = gpu_hr / total
            cpu_ratio = cpu_hr / total
            valid = pool.get("valid_solutions", 0)
            rejected = pool.get("rejected_solutions", 0)
            gpu_entry = _bz_algo_entry(gpu_hr, "GPU")
            gpu_entry["accepted_shares"] = round(valid    * gpu_ratio)
            gpu_entry["rejected_shares"] = round(rejected * gpu_ratio)
            cpu_entry = _bz_algo_entry(cpu_hr, "CPU")
            cpu_entry["accepted_shares"] = round(valid    * cpu_ratio)
            cpu_entry["rejected_shares"] = round(rejected * cpu_ratio)
            algorithms.append(gpu_entry)
            algorithms.append(cpu_entry)
        elif gpu_hr > 0:
            algorithms.append(_bz_algo_entry(gpu_hr, "GPU"))
        elif cpu_hr > 0:
            algorithms.append(_bz_algo_entry(cpu_hr, "CPU"))
        else:
            algorithms.append(_bz_algo_entry(total_hr, "GPU"))
    cpu_devices, gpu_devices = [], []
    for i, dev in enumerate(devices):
        dev_hr_list = dev.get("hashrate", []) or []
        hashrate_hs = sum(float(h) for h in dev_hr_list if isinstance(h, (int, float)))
        entry = _build_gpu_entry(
            i, name=dev.get("name", "Unknown"), hashrate_hs=hashrate_hs,
            power=dev.get("power", 0), temperature=dev.get("core_temp", 0),
            mem_temp=dev.get("mem_temp", 0), fan_speed=dev.get("fan", 0),
            core_clock=dev.get("clock_rate", 0), mem_clock=dev.get("memory_rate", 0),
            vendor=dev.get("vendor", 0), status=dev.get("status", [0])[0] if dev.get("status") else 0,
        )
        (gpu_devices if dev.get("vendor") == 1 else cpu_devices).append(entry)
    return _build_miner_result(
        "ok", "bzminer",
        miner_version=data.get("bzminer_version", "unknown"),
        uptime_s=data.get("uptime_s", 0),
        algorithms=algorithms,
        gpus=gpu_devices,
        rig_name=data.get("rig_name", RIG_NAME),
        cuda_driver_version=data.get("cuda_driver_version", 0),
        cpu_devices=cpu_devices,
        total_devices=len(devices),
        watchdog_enabled=data.get("watchdog_enabled", False),
    )
def collect_rigel_stats():
    host = _api_setting("RIGEL_API_HOST")
    port = _api_port("RIGEL_API_PORT")
    if not (host and port):
        return _build_miner_result("offline", "rigel", error="RIGEL_API_HOST / RIGEL_API_PORT not set in the flightsheet or rigcontrol-agent.conf")
    try:
        with urllib.request.urlopen(
            f"http://{host}:{port}", timeout=2.0
        ) as resp:
            data = json.loads(resp.read().decode())
    except Exception as e:
        return _build_miner_result("offline", "rigel", error=str(e))
    algo             = data.get("algorithm", "unknown")
    hashrate_data    = data.get("hashrate", {})
    hashrate_hs      = hashrate_data.get(algo, 0) if isinstance(hashrate_data, dict) else 0
    pool_hashrate_hs = (data.get("pool_hashrate", {}) or {}).get(algo, 0)
    sol = (data.get("solution_stat") or {}).get(algo, {})
    accepted, rejected, invalid = sol.get("accepted", 0), sol.get("rejected", 0), sol.get("invalid", 0)
    pools       = data.get("pools", {})
    pool_host   = ""
    pool_latency= None
    pool_state  = "unknown"
    if isinstance(pools, dict) and algo in pools:
        for p in pools[algo]:
            if not isinstance(p, dict):
                continue
            pool_state = "connected" if p.get("state") != "disconnected" else "disconnected"
            cd = p.get("connection_details", {})
            if cd:
                pool_host    = cd.get("hostname", "")
                pool_latency = p.get("average_latency_ms")
            if pool_state == "connected":
                break
    gpus = []
    for device in data.get("devices", []):
        mon = device.get("monitoring_info", {})
        dhr = device.get("hashrate", {})
        ds  = (device.get("solution_stat") or {}).get(algo, {})
        gpus.append(_build_gpu_entry(
            device.get("id", 0), name=device.get("name", "Unknown GPU"),
            hashrate_hs=dhr.get(algo, 0) if isinstance(dhr, dict) else 0,
            accepted_shares=ds.get("accepted", 0), rejected_shares=ds.get("rejected", 0),
            temperature=mon.get("core_temperature", 0), mem_temp=mon.get("memory_temperature", 0),
            fan_speed=mon.get("fan_speed", 0), power=mon.get("power_usage", 0),
            core_clock=mon.get("core_clock", 0), mem_clock=mon.get("memory_clock", 0),
            state=device.get("state", "unknown"), pci_address=device.get("pci_address", ""),
            total_memory=device.get("total_mem", 0),
        ))
    return _build_miner_result(
        "ok", "rigel",
        miner_version=data.get("version", "unknown"),
        uptime_s=data.get("uptime", 0),
        algorithms=[_build_algo_entry(
            algo.lower(),
            hashrate_hs=hashrate_hs,
            accepted_shares=accepted,
            rejected_shares=rejected,
            invalid_shares=invalid,
            pool=pool_host,
            pool_latency_ms=pool_latency,
            pool_hashrate_hs=pool_hashrate_hs,
            pool_state=pool_state,
        )],
        gpus=gpus,
        cuda_driver=data.get("cuda_driver", "unknown"),
        algorithm=algo,
        power_usage=data.get("power_usage", 0),
        watchdog=data.get("watchdog", "off"),
        total_pool_hashrate_hs=pool_hashrate_hs,
    )
def collect_srbminer_stats():
    gpu_host = _api_setting("SRBMINER_MULTI_API_HOST", "SRBMINER_API_HOST", "SRBMINER_GPU_API_HOST")
    gpu_port = _api_port("SRBMINER_MULTI_API_PORT", "SRBMINER_API_PORT", "SRBMINER_GPU_API_PORT")
    cpu_host = _api_setting("SRBMINER_CPU_API_HOST")
    cpu_port = _api_port("SRBMINER_CPU_API_PORT")
    gpu_data, cpu_data = {}, {}
    gpu_status = cpu_status = "offline"
    try:
        with urllib.request.urlopen(f"http://{gpu_host}:{gpu_port}", timeout=2.0) as r:
            gpu_data   = json.loads(r.read().decode())
        gpu_status = "ok"
    except Exception:
        pass
    try:
        with urllib.request.urlopen(f"http://{cpu_host}:{cpu_port}", timeout=2.0) as r:
            cpu_data   = json.loads(r.read().decode())
        cpu_status = "ok"
    except Exception:
        pass
    if gpu_status == "offline" and cpu_status == "offline":
        return _build_miner_result("offline", "srbminer", error="Both GPU and CPU ports unavailable")
    _MIN_HS = 1.0
    algorithms = []
    def _parse_srbminer_algo(algo_data, mining_type, source_port):
        name = algo_data.get("name")
        if not name:
            return
        hr    = algo_data.get("hashrate", {}) if isinstance(algo_data.get("hashrate"), dict) else {}
        block = hr.get(mining_type.lower(), {}) if isinstance(hr, dict) else {}
        try:
            hs = float(block.get("total") or 0)
        except (TypeError, ValueError):
            hs = 0.0
        if hs < _MIN_HS and mining_type == "GPU":
            cpu_blk = hr.get("cpu", {}) if isinstance(hr.get("cpu"), dict) else {}
            try:
                cpu_hs = float(cpu_blk.get("total") or 0)
            except (TypeError, ValueError):
                cpu_hs = 0.0
            if cpu_hs < _MIN_HS:
                for k in ("1min", "15min", "1hr", "6hr"):
                    try:
                        v = float(hr.get(k) or 0)
                    except (TypeError, ValueError):
                        v = 0.0
                    if v >= _MIN_HS:
                        hs = v
                        break
        if hs < _MIN_HS:
            return
        pool_info = algo_data.get("pool") or {}
        pool_str  = pool_info.get("pool", "")
        shares    = algo_data.get("shares", {})
        if mining_type == "GPU":
            gpu_accepted_map = algo_data.get("gpu_accepted_shares", {})
            gpu_rejected_map = algo_data.get("gpu_rejected_shares", {})
            accepted = sum(v for v in gpu_accepted_map.values() if isinstance(v, (int, float)))
            rejected = sum(v for v in gpu_rejected_map.values() if isinstance(v, (int, float)))
            gpu_hashrates      = {k: v for k, v in block.items()
                                  if k != "total" and isinstance(v, (int, float))}
            gpu_compute_errors = algo_data.get("gpu_compute_errors", {})
            gpu_efficiency     = algo_data.get("gpu_efficiency", {})
            algorithms.append(_build_algo_entry(
                name.lower(),
                hashrate_hs=hs, gpu_hashrate_hs=hs, cpu_hashrate_hs=0,
                accepted_shares=accepted, rejected_shares=rejected,
                pool=extract_pool_host(pool_str), difficulty=pool_info.get("difficulty", 0),
                pool_latency_ms=pool_info.get("latency", 0), mining_type="GPU",
                avg_find_time=shares.get("avg_find_time", 0), pool_uptime=pool_info.get("uptime", 0),
                source_port=source_port, gpu_hashrates=gpu_hashrates or None,
                gpu_accepted_shares=gpu_accepted_map or None, gpu_rejected_shares=gpu_rejected_map or None,
                gpu_compute_errors=gpu_compute_errors or None, gpu_efficiency=gpu_efficiency or None,
            ))
        else:
            threads = {k: v for k, v in block.items()
                       if k.startswith("thread") and isinstance(v, (int, float))}
            algorithms.append(_build_algo_entry(
                name.lower(),
                hashrate_hs=hs, cpu_hashrate_hs=hs, gpu_hashrate_hs=0,
                accepted_shares=shares.get("accepted", 0), rejected_shares=shares.get("rejected", 0),
                pool=extract_pool_host(pool_str), difficulty=pool_info.get("difficulty", 0),
                pool_latency_ms=pool_info.get("latency", 0), mining_type="CPU",
                thread_hashrates=threads or None,
                avg_find_time=shares.get("avg_find_time", 0), pool_uptime=pool_info.get("uptime", 0),
                source_port=source_port,
            ))
    if gpu_status == "ok":
        has_cpu_workers = int(gpu_data.get("total_cpu_workers", 0)) > 0
        for algo_data in gpu_data.get("algorithms", []):
            _parse_srbminer_algo(algo_data, "GPU", gpu_port)
            if has_cpu_workers:
                _parse_srbminer_algo(algo_data, "CPU", gpu_port)
    cpu_is_separate = (cpu_host != gpu_host or cpu_port != gpu_port)
    if cpu_status == "ok" and cpu_is_separate:
        for algo_data in cpu_data.get("algorithms", []):
            _parse_srbminer_algo(algo_data, "CPU", cpu_port)
    source = gpu_data if gpu_status == "ok" else cpu_data
    gpu_algos = [a for a in algorithms if a.get("mining_type") == "GPU"]
    cpu_algos = [a for a in algorithms if a.get("mining_type") == "CPU"]
    total_hashrate_hs     = sum(a["hashrate_hs"]    for a in algorithms)
    total_accepted_shares = (sum(a["accepted_shares"] for a in gpu_algos)
                             or sum(a["accepted_shares"] for a in algorithms))
    total_rejected_shares = (sum(a["rejected_shares"] for a in gpu_algos)
                             or sum(a["rejected_shares"] for a in algorithms))
    gpus = []
    def _has_gpu_rate(a):
        gh = a.get("gpu_hashrates") or {}
        return any(isinstance(v, (int, float)) and v > 0 for v in gh.values())
    gpu_pick = (next((a for a in gpu_algos if _has_gpu_rate(a)), None)
                or next((a for a in gpu_algos if a.get("gpu_hashrates")), None))
    if gpu_pick:
        acc_by_idx, rej_by_idx = {}, {}
        for a in gpu_algos:
            for src, dst in ((a.get("gpu_accepted_shares"), acc_by_idx), (a.get("gpu_rejected_shares"), rej_by_idx)):
                for k, v in (src or {}).items():
                    m = re.search(r"(\d+)", k)
                    if m and isinstance(v, (int, float)):
                        dst[int(m.group(1))] = dst.get(int(m.group(1)), 0) + v
        algo_hr_by_idx = {}
        for a in gpu_algos:
            for k, v in (a.get("gpu_hashrates") or {}).items():
                m = re.search(r"(\d+)", k)
                if m and isinstance(v, (int, float)):
                    algo_hr_by_idx.setdefault(int(m.group(1)), {})[a.get("algorithm")] = v
        for k, v in gpu_pick["gpu_hashrates"].items():
            m = re.search(r"(\d+)", k)
            idx = int(m.group(1)) if m else len(gpus)
            gpus.append(_build_gpu_entry(idx, hashrate_hs=v,
                                         accepted_shares=acc_by_idx.get(idx),
                                         rejected_shares=rej_by_idx.get(idx),
                                         algo_hashrates=algo_hr_by_idx.get(idx) or None))
    return _build_miner_result(
        "ok" if algorithms else "offline", "srbminer",
        miner_version=source.get("miner_version", "unknown"),
        uptime_s=source.get("mining_time", 0),
        algorithms=algorithms,
        gpus=gpus,
        rig_name=source.get("rig_name", RIG_NAME),
        cpu_port_active=cpu_status == "ok",
        gpu_port_active=gpu_status == "ok",
        total_gpu_workers=source.get("total_gpu_workers", 0),
        total_cpu_workers=source.get("total_cpu_workers", 0),
    )
def _collect_wildrig_family(prefix, miner_name):
    fallback = ("WILDRIG_API_HOST",) if prefix != "WILDRIG" else ()
    host = _api_setting(f"{prefix}_API_HOST", *fallback)
    port = _api_port(f"{prefix}_API_PORT", *(("WILDRIG_API_PORT",) if prefix != "WILDRIG" else ()))
    if not (host and port):
        return _build_miner_result("offline", miner_name, error=f"{prefix}_API_HOST / {prefix}_API_PORT not set in the flightsheet or rigcontrol-agent.conf")
    try:
        with urllib.request.urlopen(f"http://{host}:{port}", timeout=2.0) as r:
            data = json.loads(r.read().decode())
    except Exception as e:
        return _build_miner_result("offline", miner_name, error=str(e))
    if "wildrig-ng" in str(data.get("kind") or "").lower():
        miner_name = "wildrig-ng"
    _wildrig_actual[0] = "wildrig_ng" if miner_name == "wildrig-ng" else "wildrig"
    algo         = data.get("algo", "unknown")
    hr_info      = data.get("hashrate", {})
    total_list   = hr_info.get("total", [0])
    hashrate_hs  = total_list[0] if isinstance(total_list, list) and total_list else 0
    threads_hr   = hr_info.get("threads", [])
    thread_hr    = {f"thread_{i}": t[0] for i, t in enumerate(threads_hr)
                    if isinstance(t, list) and t}
    results      = data.get("results", {})
    acc_list     = results.get("shares_accepted", [0])
    rej_list     = results.get("shares_rejected", [0])
    ign_list     = results.get("shares_ignored", [0])
    def _sum_list(lst):
        return sum(v for v in lst if isinstance(v, (int, float))) if isinstance(lst, list) else (lst or 0)
    accepted     = _sum_list(acc_list)
    rejected     = _sum_list(rej_list)
    ignored      = _sum_list(ign_list)
    connection   = data.get("connection", {})
    hwmon        = data.get("hwmon", {})
    bus_ids      = hwmon.get("busID", [])
    temps        = hwmon.get("temp", [])
    fans         = hwmon.get("fan", [])
    powers       = hwmon.get("power", [])
    cclks        = hwmon.get("cclk", [])
    mclks        = hwmon.get("mclk", [])
    gpus = [
        _build_gpu_entry(
            i, hashrate_hs=thread_hr.get(f"thread_{i}", 0),
            accepted_shares=acc_list[i] if i < len(acc_list) else 0,
            rejected_shares=rej_list[i] if i < len(rej_list) else 0,
            invalid_shares=ign_list[i] if i < len(ign_list) else 0,
            power=powers[i] if i < len(powers) else 0,
            core_clock=cclks[i] if i < len(cclks) else 0,
            mem_clock=mclks[i] if i < len(mclks) else 0,
            temperature=temps[i] if i < len(temps) else 0,
            fan_speed=fans[i] if i < len(fans) else 0,
            bus_id=bus_ids[i] if i < len(bus_ids) else 0,
        )
        for i in range(max(len(bus_ids), 1))
    ]
    return _build_miner_result(
        "ok", miner_name,
        miner_version=data.get("version", "unknown"),
        uptime_s=data.get("uptime", 0),
        algorithms=[_build_algo_entry(
            algo.lower(),
            hashrate_hs=hashrate_hs,
            accepted_shares=accepted,
            rejected_shares=rejected,
            difficulty=results.get("diff_current", 0),
            pool=extract_pool_host(connection.get("pool", "")),
            pool_latency_ms=connection.get("ping", 0),
            thread_hashrates=thread_hr or None,
            ignored_shares=ignored, shares_good=results.get("shares_good", 0),
            total_shares=results.get("shares_total", 0), avg_time=results.get("avg_time", 0),
            pool_uptime=connection.get("uptime", 0),
        )],
        gpus=gpus,
        worker_id=data.get("worker_id", RIG_NAME),
        algo=algo,
        connection_failures=connection.get("failures", 0),
    )
def collect_wildrig_stats():
    return _collect_wildrig_family("WILDRIG", "wildrig")
def collect_wildrig_ng_stats():
    return _collect_wildrig_family("WILDRIG_NG", "wildrig-ng")
def collect_lolminer_stats():
    host = _api_setting("LOLMINER_API_HOST")
    port = _api_port("LOLMINER_API_PORT")
    if not (host and port):
        return _build_miner_result("offline", "lolminer", error="LOLMINER_API_HOST / LOLMINER_API_PORT not set in the flightsheet or rigcontrol-agent.conf")
    try:
        with urllib.request.urlopen(f"http://{host}:{port}", timeout=2.0) as r:
            data = json.loads(r.read().decode())
    except Exception as e:
        return _build_miner_result("offline", "lolminer", error=str(e))
    algorithms = []
    combined_gpu_hr = {}
    algo_gpu_hr = {}
    for algo_data in data.get("Algorithms", []):
        name   = algo_data.get("Algorithm", "unknown")
        appendix = algo_data.get("Algorithm_Appendix", "")
        if appendix:
            name = f"{name} {appendix}"
        factor = algo_data.get("Performance_Factor", 1_000_000)
        total  = algo_data.get("Total_Performance", 0)
        hr_hs  = total * factor
        worker_perf = algo_data.get("Worker_Performance", [])
        thread_hr   = {
            f"gpu_{i}": p * factor
            for i, p in enumerate(worker_perf)
            if isinstance(p, (int, float))
        }
        combined_gpu_hr.update(thread_hr)
        algo_gpu_hr[name.lower()] = thread_hr
        algorithms.append(_build_algo_entry(
            name.lower(),
            hashrate_hs=hr_hs,
            accepted_shares=algo_data.get("Total_Accepted", 0),
            rejected_shares=algo_data.get("Total_Rejected", 0),
            stale_shares=algo_data.get("Total_Stales", 0),
            pool=extract_pool_host(algo_data.get("Pool", "")),
            workers=algo_data.get("Worker", ""),
            thread_hashrates=thread_hr or None,
            error_shares=algo_data.get("Total_Errors", 0), user=algo_data.get("User", ""),
            performance_unit=algo_data.get("Performance_Unit", "Mh/s"), performance_factor=factor,
            worker_accepted=algo_data.get("Worker_Accepted", []), worker_rejected=algo_data.get("Worker_Rejected", []),
            worker_stales=algo_data.get("Worker_Stales", []), worker_errors=algo_data.get("Worker_Errors", []),
        ))
    gpus = [
        _build_gpu_entry(
            w.get("Index", 0), name=w.get("Name", "Unknown GPU"),
            hashrate_hs=combined_gpu_hr.get(f"gpu_{w.get('Index', 0)}", 0),
            algo_hashrates={an: m[f"gpu_{w.get('Index', 0)}"] for an, m in algo_gpu_hr.items() if f"gpu_{w.get('Index', 0)}" in m} or None,
            power=w.get("Power", 0), core_clock=w.get("CCLK", 0), mem_clock=w.get("MCLK", 0),
            temperature=w.get("Core_Temp", 0), mem_temp=w.get("Mem_Temp", 0), fan_speed=w.get("Fan_Speed", 0),
            junction_temp=w.get("Juc_Temp", 0), lhr_unlock=w.get("LHR_Unlock_Pct", 0),
            dual_factor=w.get("Dual_Factor", 0), pci_address=w.get("PCIE_Address", ""),
        )
        for w in data.get("Workers", [])
    ]
    session = data.get("Session", {})
    return _build_miner_result(
        "ok", "lolminer",
        miner_version=data.get("Software", "unknown"),
        uptime_s=session.get("Uptime", 0),
        algorithms=algorithms,
        gpus=gpus,
        total_hashrate_hs=algorithms[0]["hashrate_hs"] if algorithms else 0,
        total_accepted_shares=algorithms[0]["accepted_shares"] if algorithms else 0,
        total_rejected_shares=algorithms[0]["rejected_shares"] if algorithms else 0,
        rig_name=RIG_NAME,
        start_time=session.get("Startup", 0), start_time_str=session.get("Startup_String", ""),
        last_update=session.get("Last_Update", 0), num_workers=data.get("Num_Workers", 0),
        num_algorithms=data.get("Num_Algorithms", 0),
    )
def collect_onezerominer_stats():
    host = _api_setting("ONEZEROMINER_API_HOST")
    port = _api_port("ONEZEROMINER_API_PORT")
    if not (host and port):
        return _build_miner_result("offline", "onezerominer", error="ONEZEROMINER_API_HOST / ONEZEROMINER_API_PORT not set in the flightsheet or rigcontrol-agent.conf")
    try:
        with urllib.request.urlopen(f"http://{host}:{port}", timeout=2.0) as r:
            data = json.loads(r.read().decode())
    except Exception as e:
        return _build_miner_result("offline", "onezerominer", error=str(e))
    algorithms = []
    combined_gpu_hr = {}
    dev_accepted, dev_rejected, dev_invalid = {}, {}, {}
    def _add_dev_shares(target, values):
        for i, v in enumerate(values or []):
            if isinstance(v, (int, float)):
                target[i] = target.get(i, 0) + v
    for algo_data in data.get("algos", []):
        _add_dev_shares(dev_accepted, algo_data.get("devices_accepted_shares"))
        _add_dev_shares(dev_rejected, algo_data.get("devices_rejected_shares"))
        _add_dev_shares(dev_invalid,  algo_data.get("devices_invalid_shares"))
        name        = algo_data.get("name", "unknown")
        total_hr    = algo_data.get("total_hashrate", 0)
        device_hr   = algo_data.get("hashrates", [])
        thread_hr   = {f"gpu_{i}": v for i, v in enumerate(device_hr)
                       if isinstance(v, (int, float))}
        combined_gpu_hr.update(thread_hr)
        pool_str    = algo_data.get("pool", "")
        session     = algo_data.get("session", {})
        algorithms.append(_build_algo_entry(
            name.lower(),
            hashrate_hs=total_hr,
            accepted_shares=algo_data.get("total_accepted_shares", 0),
            rejected_shares=algo_data.get("total_rejected_shares", 0),
            invalid_shares=algo_data.get("total_invalid_shares", 0),
            pool=extract_pool_host(pool_str), pool_url=pool_str,
            thread_hashrates=thread_hr or None,
            pool_status=algo_data.get("pool_status", "unknown"), split=algo_data.get("split", False),
            session_active=session.get("active", False), next_session=session.get("next_session", 0),
            devices_accepted_shares=algo_data.get("devices_accepted_shares", []),
            devices_rejected_shares=algo_data.get("devices_rejected_shares", []),
            devices_invalid_shares=algo_data.get("devices_invalid_shares", []),
        ))
    gpus = [
        _build_gpu_entry(
            d.get("id", i), name=d.get("name", "Unknown GPU"),
            hashrate_hs=combined_gpu_hr.get(f"gpu_{i}", 0),
            accepted_shares=dev_accepted.get(i, 0), rejected_shares=dev_rejected.get(i, 0),
            invalid_shares=dev_invalid.get(i, 0),
            power=d.get("power", 0), core_clock=d.get("cclk", 0), mem_clock=d.get("mclk", 0),
            temperature=d.get("temp", 0), mem_temp=d.get("mem_temp"), fan_speed=d.get("fan", 0),
            bus_id=d.get("bus_id", 0),
        )
        for i, d in enumerate(data.get("devices", []))
    ]
    return _build_miner_result(
        "ok", "onezerominer",
        miner_version=data.get("version", "unknown"),
        uptime_s=data.get("uptime_seconds", 0),
        algorithms=algorithms,
        gpus=gpus,
        total_hashrate_hs=algorithms[0]["hashrate_hs"] if algorithms else 0,
        total_accepted_shares=algorithms[0]["accepted_shares"] if algorithms else 0,
        total_rejected_shares=algorithms[0]["rejected_shares"] if algorithms else 0,
        name=data.get("name", "OneZeroMiner"), start_time=data.get("start_time", 0),
        last_update=data.get("last_update", 0),
    )
def collect_gminer_stats():
    host = _api_setting("GMINER_API_HOST")
    port = _api_port("GMINER_API_PORT")
    if not (host and port):
        return _build_miner_result("offline", "gminer", error="GMINER_API_HOST / GMINER_API_PORT not set in the flightsheet or rigcontrol-agent.conf")
    try:
        with urllib.request.urlopen(f"http://{host}:{port}/stat", timeout=2.0) as r:
            data = json.loads(r.read().decode())
    except Exception as e:
        return _build_miner_result("offline", "gminer", error=str(e))
    algo     = data.get("algorithm", "unknown")
    devices  = data.get("devices", [])
    total_hs = 0
    thread_hr, device_details = {}, []
    for i, d in enumerate(devices):
        speed = d.get("speed", 0)
        if isinstance(speed, (int, float)):
            total_hs += speed
            thread_hr[f"gpu_{i}"] = speed
        device_details.append({
            "gpu_id":                    d.get("gpu_id", i),
            "bus_id":                    d.get("bus_id", ""),
            "name":                      d.get("name", f"GPU {i}"),
            "speed":                     speed,
            "accepted_shares":           d.get("accepted_shares", 0),
            "rejected_shares":           d.get("rejected_shares", 0),
            "stale_shares":              d.get("stale_shares", 0),
            "invalid_shares":            d.get("invalid_shares", 0),
            "fan":                       d.get("fan", 0),
            "temperature":               d.get("temperature", 0),
            "temperature_limit":         d.get("temperature_limit", 0),
            "memory_temperature":        d.get("memory_temperature", 0),
            "memory_temperature_limit":  d.get("memory_temperature_limit", 0),
            "core_clock":                d.get("core_clock", 0),
            "memory_clock":              d.get("memory_clock", 0),
            "power_usage":               d.get("power_usage", 0),
        })
    algorithms = [_build_algo_entry(
        algo.lower(),
        hashrate_hs=total_hs,
        accepted_shares=data.get("total_accepted_shares", 0),
        rejected_shares=data.get("total_rejected_shares", 0),
        stale_shares=data.get("total_stale_shares", 0),
        invalid_shares=data.get("total_invalid_shares", 0),
        pool=extract_pool_host(data.get("server", "")), pool_url=data.get("server", ""),
        thread_hashrates=thread_hr or None,
        user=data.get("user", ""), shares_per_minute=data.get("shares_per_minute", 0),
        pool_speed=data.get("pool_speed", 0), device_details=device_details,
    )]
    gpus = [
        _build_gpu_entry(
            i, name=d.get("name", "Unknown GPU"), hashrate_hs=d.get("speed", 0),
            accepted_shares=d.get("accepted_shares", 0), rejected_shares=d.get("rejected_shares", 0),
            stale_shares=d.get("stale_shares", 0), invalid_shares=d.get("invalid_shares", 0),
            temperature=d.get("temperature", 0), mem_temp=d.get("memory_temperature", 0),
            fan_speed=d.get("fan", 0), power=d.get("power_usage", 0),
            core_clock=d.get("core_clock", 0), mem_clock=d.get("memory_clock", 0),
            bus_id=d.get("bus_id", ""),
        )
        for i, d in enumerate(devices)
    ]
    return _build_miner_result(
        "ok", "gminer",
        miner_version=data.get("miner", "unknown"),
        uptime_s=data.get("uptime", 0),
        algorithms=algorithms,
        gpus=gpus,
        total_stale_shares=data.get("total_stale_shares", 0),
        shares_per_minute=data.get("shares_per_minute", 0),
        pool_speed=data.get("pool_speed", 0),
    )
def collect_rabid_miner_cpu_stats():
    """rabid-miner-cpu has the xmrig api: same call and reply layout, reported as its own miner ( miner_rabid_miner_cpu )"""
    return collect_xmrig_stats("rabid-miner-cpu", ("RABID_MINER_CPU_API_HOST", "RABID_CPU_API_HOST", "RABID_API_HOST"), ("RABID_MINER_CPU_API_PORT", "RABID_CPU_API_PORT", "RABID_API_PORT"), False)
def collect_xmrig_stats(miner_name="xmrig", cpu_hosts=("XMRIG_CPU_API_HOST", "XMRIG_API_HOST"), cpu_ports=("XMRIG_CPU_API_PORT", "XMRIG_API_PORT"), with_gpu=True):
    """Collect XMRig stats from CPU and/or GPU instances"""
    cpu_host = _api_setting(*cpu_hosts)
    cpu_port = _api_port(*cpu_ports)
    gpu_host = _api_setting("XMRIG_GPU_API_HOST") if with_gpu else ""
    gpu_port = _api_port("XMRIG_GPU_API_PORT") if with_gpu else 0
    cpu_data, gpu_data = {}, {}
    cpu_status = gpu_status = "offline"
    try:
        with urllib.request.urlopen(
            f"http://{cpu_host}:{cpu_port}/2/summary", timeout=2.0
        ) as r:
            cpu_data   = json.loads(r.read().decode())
        cpu_status = "ok"
    except Exception:
        pass
    if with_gpu:
        try:
            with urllib.request.urlopen(
                f"http://{gpu_host}:{gpu_port}/2/summary", timeout=2.0
            ) as r:
                gpu_data   = json.loads(r.read().decode())
            gpu_status = "ok"
        except Exception:
            pass
    if cpu_status == "offline" and gpu_status == "offline":
        return _build_miner_result("offline", miner_name, error="Both XMRig instances unavailable" if with_gpu else f"{miner_name} api unavailable ( {cpu_hosts[0]} / {cpu_ports[0]} not set or not reachable )")
    def _xmrig_algo(instance_data, instance_type, port):
        algo    = instance_data.get("algo", "unknown")
        hr_info = instance_data.get("hashrate", {})
        totals  = hr_info.get("total", [0, 0, 0])
        hr_hs   = float(totals[0]) if totals and totals[0] is not None else 0
        res     = instance_data.get("results", {})
        good    = res.get("shares_good", 0)
        total_s = res.get("shares_total", 0)
        conn    = instance_data.get("connection", {})
        entry = _build_algo_entry(
            algo.lower(),
            hashrate_hs=hr_hs,
            accepted_shares=good,
            rejected_shares=total_s - good if total_s and good else 0,
            difficulty=res.get("diff_current", 0), pool_latency_ms=conn.get("ping", 0),
            pool=extract_pool_host(conn.get("pool", "")), pool_url=conn.get("pool", ""),
            mining_type=instance_type,
            hashrate_1m=totals[0] if len(totals) > 0 else 0, hashrate_5m=totals[1] if len(totals) > 1 else 0,
            hashrate_15m=totals[2] if len(totals) > 2 else 0, total_shares=total_s,
            avg_time_ms=res.get("avg_time_ms", 0), instance_type=instance_type, source_port=port,
        )
        if instance_type == "CPU":
            entry["cpu_threads"] = instance_data.get("cpu", {}).get("threads", 0)
        return entry
    algorithms = []
    if cpu_status == "ok":
        algorithms.append(_xmrig_algo(cpu_data, "CPU", cpu_port))
    if gpu_status == "ok":
        algorithms.append(_xmrig_algo(gpu_data, "GPU", gpu_port))
    source   = cpu_data if cpu_status == "ok" else gpu_data
    res      = source.get("resources", {})
    mem      = res.get("memory", {})
    load_avg = res.get("load_average", [0, 0, 0])
    cpu_info = source.get("cpu", {})
    return _build_miner_result(
        "ok", miner_name,
        miner_version=source.get("version", "unknown"),
        uptime_s=source.get("uptime", 0),
        algorithms=algorithms,
        worker_id=source.get("worker_id", RIG_NAME),
        cpu_instance_active=cpu_status == "ok", gpu_instance_active=gpu_status == "ok",
        cpu={
            "brand":   cpu_info.get("brand", ""),
            "cores":   cpu_info.get("cores", 0),
            "threads": cpu_info.get("threads", 0),
            "aes":     cpu_info.get("aes", False),
            "avx2":    cpu_info.get("avx2", False),
        },
        system={
            "memory_total": mem.get("total", 0),
            "memory_free":  mem.get("free", 0),
            "load_1m":  load_avg[0] if len(load_avg) > 0 else 0,
            "load_5m":  load_avg[1] if len(load_avg) > 1 else 0,
            "load_15m": load_avg[2] if len(load_avg) > 2 else 0,
        },
    )
def collect_teamredminer_stats():
    """TeamRedMiner uses HTTP/0.9 text protocol on port 4028"""
    algorithm = pool_name = "unknown"
    try:
        result = subprocess.run(
            "ps aux | grep -w teamredminer | grep -v grep | head -1",
            shell=True, capture_output=True, text=True, timeout=2
        )
        if result.returncode == 0 and result.stdout.strip():
            try:
                args = shlex.split(result.stdout.strip())
            except Exception:
                args = result.stdout.strip().split()
            for i, arg in enumerate(args):
                if arg in ('-a', '--algo') and i + 1 < len(args):
                    algorithm = args[i + 1].lower()
                elif arg.startswith('-a=') or arg.startswith('--algo='):
                    algorithm = arg.split('=', 1)[1].lower()
                if arg in ('-o', '--pool') and i + 1 < len(args):
                    parts = args[i + 1].split("://", 1)[-1].split(":")[0].split("/")[0].split(".")
                    pool_name = parts[-2] if len(parts) >= 2 else parts[0]
    except Exception:
        pass
    trm_host = _api_setting("TEAMREDMINER_API_HOST")
    trm_port = _api_port("TEAMREDMINER_API_PORT")
    if not (trm_host and trm_port):
        return _build_miner_result("offline", "teamredminer", error="TEAMREDMINER_API_HOST / TEAMREDMINER_API_PORT not set in the flightsheet or rigcontrol-agent.conf")
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        s.settimeout(2)
        s.connect((trm_host, trm_port))
        s.sendall(b"summary\n")
        response = b""
        try:
            while True:
                chunk = s.recv(4096)
                if not chunk:
                    break
                response += chunk
        except socket.timeout:
            pass
        s.close()
    except Exception as e:
        return _build_miner_result("error", "teamredminer", error=str(e))
    response_text = response.decode('utf-8', errors='ignore')
    parts         = response_text.split('|')
    if len(parts) < 2:
        return _build_miner_result("error", "teamredminer", error="Invalid response format")
    parsed = {}
    for item in parts[1].split(','):
        if '=' in item:
            k, v = item.split('=', 1)
            parsed[k] = v
    def safe_int(v, d=0):
        try:
            return int(float(v))
        except Exception:
            return d
    def safe_float(v, d=None):
        try:
            return float(v)
        except Exception:
            return d
    mhs       = parsed.get('MHS 30s')
    hr_hs     = safe_float(mhs, 0) * 1e6 if mhs else None
    version   = "0.10.21"
    if 'TeamRedMiner' in parts[0]:
        m = re.search(r'TeamRedMiner\s+([\d.]+)', parts[0])
        if m:
            version = m.group(1)
    return _build_miner_result(
        "ok", "teamredminer",
        miner_version=version,
        uptime_s=safe_int(parsed.get('Elapsed', 0)),
        algorithms=[_build_algo_entry(
            algorithm.lower(),
            hashrate_hs=hr_hs,
            accepted_shares=safe_int(parsed.get('Accepted', 0)),
            rejected_shares=safe_int(parsed.get('Rejected', 0)),
            pool=pool_name,
            hardware_errors=safe_int(parsed.get('Hardware Errors', 0)),
            utility=safe_float(parsed.get('Utility')),
        )],
    )
def collect_trex_stats():
    host = _api_setting("TREX_API_HOST")
    port = _api_port("TREX_API_PORT")
    if not (host and port):
        return _build_miner_result("offline", "t-rex", error="TREX_API_HOST / TREX_API_PORT not set in the flightsheet or rigcontrol-agent.conf")
    response = requests.get(f"http://{host}:{port}/summary", timeout=5)
    data     = response.json()
    algo         = data.get("algorithm", "").lower()
    pool         = data.get("active_pool", {})
    pool_url     = pool.get("url", "")
    gpus = [
        _build_gpu_entry(
            g.get("device_id", g.get("gpu_id", 0)), name=g.get("name", f"GPU {g.get('gpu_id', 0)}"),
            hashrate_hs=int(g.get("hashrate", 0)),
            accepted_shares=g.get("shares", {}).get("accepted_count", 0),
            rejected_shares=g.get("shares", {}).get("rejected_count", 0),
            power=g.get("power", 0), core_clock=g.get("cclock", 0), mem_clock=g.get("mclock", 0),
            temperature=g.get("temperature", 0), fan_speed=g.get("fan_speed", 0),
            uuid=g.get("uuid", ""), pci_bus=g.get("pci_bus", 0),
            hashrate_minute=int(g.get("hashrate_minute", 0)), hashrate_hour=int(g.get("hashrate_hour", 0)),
            hashrate_day=int(g.get("hashrate_day", 0)), efficiency=g.get("efficiency", "0"),
            paused=g.get("paused", False),
        )
        for g in data.get("gpus", [])
    ]
    watchdog = data.get("watchdog_stat", {})
    return _build_miner_result(
        "ok", "trex",
        miner_version=data.get("version", ""),
        uptime_s=data.get("uptime", 0),
        algorithms=[_build_algo_entry(
            algo,
            hashrate_hs=int(data.get("hashrate", 0)),
            accepted_shares=data.get("accepted_count", 0),
            rejected_shares=data.get("rejected_count", 0),
            difficulty=pool.get("difficulty", "0"), pool_latency_ms=pool.get("ping", 0),
            pool=extract_pool_host(pool_url), pool_url=pool_url,
            workers=pool.get("worker", ""),
            hashrate_minute=int(data.get("hashrate_minute", 0)), hashrate_hour=int(data.get("hashrate_hour", 0)),
            hashrate_day=int(data.get("hashrate_day", 0)), user=pool.get("user", ""),
        )],
        gpus=gpus,
        cuda_driver=data.get("driver", ""), rig_name=RIG_NAME,
        paused=data.get("paused", False), gpu_total=data.get("gpu_total", 0),
        watchdog={
            "built_in":      watchdog.get("built_in", True),
            "version":       watchdog.get("wd_version", ""),
            "uptime":        watchdog.get("uptime", 0),
            "total_restarts":watchdog.get("total_restarts", 0),
        },
    )
def collect_peakminer_stats():
    """Reads PeakMiner's /summary HTTP endpoint; reports invalid_shares as its own field since PeakMiner"""
    host = _api_setting("PEAKMINER_API_HOST")
    port = _api_port("PEAKMINER_API_PORT")
    if not (host and port):
        return _build_miner_result("offline", "peakminer", error="PEAKMINER_API_HOST / PEAKMINER_API_PORT not set in the flightsheet or rigcontrol-agent.conf")
    try:
        with urllib.request.urlopen(f"http://{host}:{port}/summary", timeout=2.0) as r:
            data = json.loads(r.read().decode())
    except Exception as e:
        return _build_miner_result("offline", "peakminer", error=str(e))
    algo     = data.get("algo", "unknown")
    pool     = data.get("pool", {}) or {}
    pool_url = pool.get("url", "")
    gpus = [
        _build_gpu_entry(
            g.get("id", 0), name=g.get("name", f"GPU {g.get('id', 0)}"),
            hashrate_hs=g.get("hashrate", 0), accepted_shares=g.get("accepted_shares", 0),
            rejected_shares=0, invalid_shares=g.get("invalid_shares", 0),
            temperature=g.get("temperature_c", 0), fan_speed=g.get("fan_pct", 0),
            power=g.get("power_w", 0), core_clock=g.get("core_clock_mhz", 0),
            mem_clock=g.get("mem_clock_mhz", 0),
            pci_bus_id=g.get("pci_bus_id", ""), hashrate_per_watt=g.get("hashrate_per_watt", 0),
            status=g.get("status"),
        )
        for g in data.get("gpus", [])
    ]
    return _build_miner_result(
        "ok", "peakminer",
        miner_version=data.get("version", "unknown"),
        uptime_s=data.get("uptime", 0),
        algorithms=[_build_algo_entry(
            algo.lower(),
            hashrate_hs=data.get("hashrate", 0),
            accepted_shares=data.get("accepted_shares", 0),
            rejected_shares=0,
            invalid_shares=data.get("invalid_shares", 0),
            difficulty=pool.get("difficulty", 0), pool_latency_ms=pool.get("ping_ms", 0),
            pool=extract_pool_host(pool_url), pool_url=pool_url,
            hashrate_per_watt=data.get("hashrate_per_watt", 0), efficiency_pct=data.get("efficiency_pct", 0),
            effort_pct=data.get("effort_pct", 0), eta_share_secs=data.get("eta_share_secs", 0),
            last_share_at=data.get("last_share_at"), pool_connected=pool.get("connected", False),
        )],
        gpus=gpus,
        total_rejected_shares=0,
        rig_name=RIG_NAME, dev_fee_percent=data.get("dev_fee_percent", 0),
        power_w=data.get("power_w", 0), total_invalid_shares=data.get("invalid_shares", 0),
    )
def _query_binary_version(bin_path):
    """Runs `<bin_path> --version` and returns its first line, or '' on any failure; generic helper also"""
    try:
        out = subprocess.run(
            [bin_path, "--version"], capture_output=True, text=True, timeout=2.0
        )
        text = (out.stdout or out.stderr or "").strip()
        return text.splitlines()[0] if text else ""
    except Exception:
        return ""
def _sanitize_miner_key(name):
    """Converts a miner name into a valid rigcontrol-agent.conf variable prefix, e.g"""
    base = (name or "").strip()
    base = re.sub(r"-linux-x86_64$", "", base, flags=re.IGNORECASE)
    base = re.sub(r"-[0-9][0-9A-Za-z_.]*$", "", base)
    return re.sub(r"[^A-Za-z0-9]+", "_", base).strip("_").upper()
def _named_miner_bin(name):
    """Resolves a named custom miner's binary path via <NAME>_BIN in rigcontrol-agent.conf, falling back"""
    if not name:
        return ""
    bin_path = os.environ.get(f"{_sanitize_miner_key(name)}_BIN", "").strip()
    if bin_path:
        return bin_path
    return f"{CUSTOM_MINER_BASE_DIR}/custom/{name}/current/{name}"
_named_miner_version_cache = {}
def _named_miner_version(name, force=False):
    """Caches and returns `<name> --version`'s first line, re-querying only when forced (e.g"""
    cache = _named_miner_version_cache.setdefault(name, {"version": "", "queried": False, "last_uptime_s": None})
    if force or not cache["queried"]:
        cache["version"] = _query_binary_version(_named_miner_bin(name))
        cache["queried"] = True
    return cache["version"]
def _tail_file(path, max_bytes=131072):
    """Read the last max_bytes of a file as text (cheap tail, no deps)"""
    try:
        with open(path, "rb") as f:
            f.seek(0, os.SEEK_END)
            size = f.tell()
            f.seek(max(0, size - max_bytes))
            data = f.read()
        return data.decode("utf-8", errors="ignore")
    except Exception:
        return None
_log_event_state = {}
def _read_new_log_bytes(path, state, restart_threshold_bytes=1048576):
    """Reads only what's been appended to path since the last call"""
    try:
        with open(path, "rb") as f:
            f.seek(0, os.SEEK_END)
            size = f.tell()
            if size < state.get("offset", 0):
                fp = state.get("tail_fp")
                f.seek(0)
                whole = f.read()
                idx = whole.find(fp) if fp else -1
                if idx != -1:
                    resume_at = idx + len(fp)
                    state["offset"] = size
                    state["reset"] = False
                    new_tail = whole[resume_at:]
                    if new_tail:
                        state["tail_fp"] = new_tail[-256:]
                    return new_tail.decode("utf-8", errors="ignore")
                elif size < restart_threshold_bytes:
                    state["offset"] = 0
                    state["reset"] = True
                else:
                    state["offset"] = size
                    state["reset"] = False
                    return ""
            else:
                state["reset"] = False
            f.seek(state.get("offset", 0))
            data = f.read()
            state["offset"] = size
        if data:
            state["tail_fp"] = data[-256:]
        return data.decode("utf-8", errors="ignore")
    except Exception:
        return None
_agent_conf_cache = {"mtime": None, "data": {}}
def _read_agent_conf_val(key):
    """Reads a KEY=value from rigcontrol-agent.conf, only re-reading/re-parsing the file when its mtime"""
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
_rig_api_cache = {"sig": None, "data": {}}
def _rig_api_key_base(name):
    base = re.sub(r"-linux-x86_64$", "", (name or "").strip(), flags=re.IGNORECASE)
    base = re.sub(r"-[0-9][0-9A-Za-z_.]*$", "", base)
    base = re.sub(r"[^A-Za-z0-9]+", "_", base).strip("_").upper()
    return "TREX" if base == "T_REX" else base
def _read_rig_api_val(key):
    """Miner API host / port from the flightsheets: api_host / api_port of the item in /etc/rigcontrol/rig-<gpu|aux|cpu>.json ( set from the templates.json known miner template ), as <MINER>_API_HOST / _PORT and <MINER-FAMILY>_<SLOT>_API_HOST / _PORT keys, re-read only when a file changes"""
    paths = [f"/etc/rigcontrol/rig-{s}.json" for s in ("gpu", "aux", "cpu")]
    sig = []
    for p in paths:
        try:
            sig.append(os.path.getmtime(p))
        except OSError:
            sig.append(None)
    if _rig_api_cache["sig"] != sig:
        data = {}
        for slot, p in zip(("gpu", "aux", "cpu"), paths):
            try:
                with open(p) as fh:
                    items = (json.load(fh) or {}).get("items") or []
                it = items[0] if items else {}
            except Exception:
                continue
            host = str(it.get("api_host") or "").strip()
            port = str(it.get("api_port") or "").strip()
            name = (it.get("miner_alt") or "") if it.get("miner") == "custom" else (it.get("miner_alt") or it.get("miner") or "")
            base = _rig_api_key_base(name)
            if not (base and port.isdigit()):
                continue
            family = base.split("_")[0]
            for k in {base, family, f"{family}_{slot.upper()}"}:
                put = data.setdefault if k == family else data.__setitem__
                put(f"{k}_API_PORT", port)
                if host:
                    put(f"{k}_API_HOST", host)
        _rig_api_cache["sig"] = sig
        _rig_api_cache["data"] = data
    return _rig_api_cache["data"].get(key, "")
def _rig_slot_field(slot, field):
    """A text field of the flightsheet item in /etc/rigcontrol/rig-<slot>.json ( log_path / log_style come from the templates.json known miner template ), empty string if none"""
    try:
        with open(f"/etc/rigcontrol/rig-{slot}.json") as fh:
            items = (json.load(fh) or {}).get("items") or []
        return str((items[0] if items else {}).get(field) or "").strip()
    except Exception:
        return ""
_container_miner_cache = {"t": 0.0, "fam": {}, "msg": ""}
def _container_miner_families():
    """{family: sorted container ids} of the miners that run in a docker container ( the image or container name matches a known miner, family WILDRIG, TREX, ... ), cached 10 s"""
    now = time.time()
    if now - _container_miner_cache["t"] < 10:
        return _container_miner_cache["fam"]
    fam = {}
    used, ignored = [], []
    try:
        result = subprocess.run('docker ps --format "{{.ID}}|{{.Image}}|{{.Names}}"', shell=True, capture_output=True, text=True, timeout=3)
        if result.returncode == 0:
            for line in (result.stdout or "").strip().split("\n"):
                cid, _, rest = line.partition("|")
                cimage, _, cname = rest.partition("|")
                miner_name = _docker_miner_for(cimage, cname) if cid else None
                if miner_name:
                    if _miner_container_name_ok(cname):
                        fam.setdefault(miner_name.upper(), set()).add(cid)
                        used.append(cname)
                    else:
                        ignored.append(cname)
    except Exception:
        pass
    flt = _miner_container_filter_text()
    msg = ""
    if used or ignored:
        msg = f"[Telemetry] container name filter ( {flt or 'none, every container counts'} ): mining container: {', '.join(sorted(used)) or 'none, no miner is looked for in docker'}" + (f"; ignored: {', '.join(sorted(ignored))}" if ignored else "")
    elif flt:
        msg = f"[Telemetry] container name filter ( {flt} ): no known miner container running"
    _container_miner_cache["msg"] = msg
    started = {}
    all_ids = sorted({c for v in fam.values() for c in v})
    if all_ids:
        try:
            result = subprocess.run(["docker", "inspect", "--format", "{{.Id}}|{{.State.StartedAt}}"] + all_ids, capture_output=True, text=True, timeout=3)
            for line in (result.stdout or "").strip().split("\n"):
                full_id, _, st = line.partition("|")
                if full_id:
                    started[full_id[:12]] = st.strip()
        except Exception:
            pass
    _container_miner_cache["t"] = now
    _container_miner_cache["fam"] = {k: tuple(sorted(f"{c}@{started.get(c[:12], '')}" for c in v)) for k, v in fam.items()}
    return _container_miner_cache["fam"]
_container_api_failed = {}
_CONTAINER_API_GRACE_SECONDS = 120
def _container_api_signature(miner):
    """Changes when the container of this miner changes ( new container id, or the same container restarted: its start time changes, so its uptime starts again ) or rigcontrol-agent.conf is edited, None when the miner is not in a container"""
    ids = _container_miner_families().get(miner.upper())
    if not ids:
        return None
    try:
        conf_mtime = os.path.getmtime(AGENT_CONF_PATH)
    except OSError:
        conf_mtime = 0
    return (ids, conf_mtime)
def _api_setting(*keys):
    """Miner API host/port lookup, sources are the flightsheet ( /etc/rigcontrol/rig-*.json api_host / api_port ) and rigcontrol-agent.conf, first key with a value wins, empty string if none. A miner that runs in a docker container uses rigcontrol-agent.conf first ( no flightsheet started it, its api port can differ ), any other miner uses the flightsheet first and the conf only when the flightsheet has no value"""
    for key in keys:
        base = key.rsplit("_API_", 1)[0]
        if any(base == fam or (base.startswith(fam + "_") and base[len(fam) + 1:] in ("CPU", "GPU", "AUX", "MULTI")) for fam in _container_miner_families()):
            order = (_read_agent_conf_val, _read_rig_api_val)
        else:
            order = (_read_rig_api_val, _read_agent_conf_val)
        for reader in order:
            v = reader(key).strip()
            if v:
                return v
    return ""
def _api_port(*keys):
    v = _api_setting(*keys)
    return int(v) if v.isdigit() else 0
def _find_slot_miner_pid(slot):
    """Finds the PID/cmdline of the miner process running inside the detached `screen -S <slot>` session"""
    try:
        result = subprocess.run(["screen", "-list"], capture_output=True, text=True, timeout=2)
    except Exception:
        return None, None
    screen_pid = None
    for line in (result.stdout or "").splitlines():
        m = re.search(rf"(\d+)\.{re.escape(slot)}(?:\s|\t|$)", line.strip())
        if m:
            screen_pid = m.group(1)
            break
    if not screen_pid:
        return None, None
    skip_names = {"bash", "sh", "screen", "sed", "tee", "SCREEN", "awk", "grep"}
    frontier = [screen_pid]
    seen = set()
    for _ in range(5):
        if not frontier:
            break
        next_frontier = []
        for pid in frontier:
            if pid in seen:
                continue
            seen.add(pid)
            try:
                children = subprocess.run(
                    ["pgrep", "-P", pid], capture_output=True, text=True, timeout=2
                ).stdout.split()
            except Exception:
                children = []
            for cpid in children:
                try:
                    with open(f"/proc/{cpid}/cmdline", "rb") as f:
                        cmdline = f.read().replace(b"\x00", b" ").decode(errors="ignore").strip()
                except Exception:
                    cmdline = ""
                bin_name = os.path.basename(cmdline.split(" ", 1)[0]) if cmdline else ""
                if bin_name and bin_name not in skip_names:
                    return cpid, cmdline
                next_frontier.append(cpid)
        frontier = next_frontier
    return None, None
_HR_KEY_RE = re.compile(r"hash.?rate|^hs$|^hps$|^speed", re.IGNORECASE)
_HR_UNIT_RE = re.compile(r"(?:^|_)([kmgtp])h(?:ash)?s?(?:_|$)|([kmgtp])h/?s", re.IGNORECASE)
def _json_number(v):
    if isinstance(v, bool):
        return None
    if isinstance(v, (int, float)):
        return float(v) if v == v and abs(v) != float("inf") else None
    if isinstance(v, str):
        try:
            f = float(v.strip())
            return f if f == f and abs(f) != float("inf") else None
        except ValueError:
            return None
    return None
def _find_hashrate_hs(data, depth=0):
    """The first meaningful hashrate (H/s) found in a miner's JSON, or None. Knows the HiveOS (hs, total_khs), keryx (total_hashrate_hs) and xmrig (hashrate.total) shapes, otherwise looks for a key with hashrate / hs / speed in its name (the unit is taken from the key name, kh / mh / gh / th, else H/s is assumed), also inside nested objects and lists of devices"""
    if depth > 4:
        return None
    if isinstance(data, list):
        vals = [_find_hashrate_hs(x, depth + 1) for x in data[:64]]
        vals = [v for v in vals if v is not None]
        return sum(vals) if vals else None
    if not isinstance(data, dict):
        return None
    if isinstance(data.get("hs"), list):
        mult = {"hs": 1, "khs": 1e3, "mhs": 1e6, "ghs": 1e9}.get(str(data.get("hs_units", "hs")).lower(), 1)
        vals = [_json_number(x) for x in data["hs"]]
        vals = [v for v in vals if v is not None]
        if vals:
            return sum(vals) * mult
    v = _json_number(data.get("total_khs"))
    if v is not None:
        return v * 1e3
    v = _json_number(data.get("total_hashrate_hs"))
    if v is not None:
        return v
    hr = data.get("hashrate")
    if isinstance(hr, dict) and isinstance(hr.get("total"), list):
        for x in hr["total"]:
            v = _json_number(x)
            if v is not None:
                return v
    keys = [k for k in data if isinstance(k, str) and _HR_KEY_RE.search(k)]
    keys.sort(key=lambda k: (0 if "total" in k.lower() else 1))
    for k in keys:
        val = data[k]
        m = _HR_UNIT_RE.search(k)
        mult = {"k": 1e3, "m": 1e6, "g": 1e9, "t": 1e12, "p": 1e15}[(m.group(1) or m.group(2)).lower()] if m else 1
        v = _json_number(val)
        if v is None and isinstance(val, list):
            nums = [_json_number(x) for x in val]
            nums = [x for x in nums if x is not None]
            v = (nums[0] if "total" in k.lower() else sum(nums)) if nums else None
        if v is None and isinstance(val, (dict, list)):
            v = _find_hashrate_hs(val, depth + 1)
            mult = 1
        if v is not None:
            return v * mult
    for val in data.values():
        if isinstance(val, (dict, list)):
            v = _find_hashrate_hs(val, depth + 1)
            if v is not None:
                return v
    return None
def _find_json_number(data, key_re, depth=0):
    """First number under a key matching key_re, searched through nested objects"""
    if depth > 4 or not isinstance(data, dict):
        return None
    for k, v in data.items():
        if isinstance(k, str) and key_re.search(k):
            n = _json_number(v)
            if n is not None:
                return n
    for v in data.values():
        if isinstance(v, dict):
            n = _find_json_number(v, key_re, depth + 1)
            if n is not None:
                return n
    return None
def _generic_json_miner_result(name, data, hashrate_hs, mining_type):
    """Miner stats for a JSON api with a shape we do not know: the hashrate found, plus accepted / rejected shares and uptime when they are easy to find"""
    accepted = _find_json_number(data, re.compile(r"^accepted(_shares)?$", re.IGNORECASE))
    rejected = _find_json_number(data, re.compile(r"^rejected(_shares)?$", re.IGNORECASE))
    uptime = _find_json_number(data, re.compile(r"^uptime(_s|_sec|_seconds)?$", re.IGNORECASE))
    algo = data.get("algo") if isinstance(data, dict) else None
    return _build_miner_result(
        "ok", name,
        miner_version=_named_miner_version(name),
        uptime_s=int(uptime) if uptime is not None else 0,
        algorithms=[_build_algo_entry(
            str(algo).lower() if isinstance(algo, str) and algo else "unknown",
            hashrate_hs=hashrate_hs,
            cpu_hashrate_hs=hashrate_hs if mining_type == "CPU" else 0,
            gpu_hashrate_hs=hashrate_hs if mining_type == "GPU" else 0,
            mining_type=mining_type,
            accepted_shares=int(accepted) if accepted is not None else 0,
            rejected_shares=int(rejected) if rejected is not None else 0,
        )],
        gpus=[],
    )
def _api_discovery_enabled():
    v = (_read_agent_conf_val("API_DISCOVERY") or os.environ.get("API_DISCOVERY", "")).strip().strip("\"'").lower()
    return v in ("1", "true", "yes", "on")
def _discovery_hint():
    return " and no JSON api found on the ports the miner listens on" if _api_discovery_enabled() else " (set API_DISCOVERY=1 in rigcontrol-agent.conf to search the ports the miner listens on)"
_api_discovery_cache = {}
_API_DISCOVERY_PATHS = ("/stats", "/v1/miner/stats", "/2/summary", "/summary", "/api/v1/summary", "/")
_API_DISCOVERY_RETRY_SECONDS = 60
_NAMED_API_PATHS = ("/stats", "/v1/miner/stats", "/")
def _proc_tree_pids(root_pid):
    """The pid and every child process under it, read from /proc"""
    try:
        root = int(root_pid)
    except (TypeError, ValueError):
        return set()
    children = {}
    try:
        names = os.listdir("/proc")
    except OSError:
        return {root}
    for name in names:
        if not name.isdigit():
            continue
        try:
            with open(f"/proc/{name}/stat") as f:
                stat = f.read()
            ppid = int(stat.rsplit(")", 1)[1].split()[1])
        except (OSError, ValueError, IndexError):
            continue
        children.setdefault(ppid, []).append(int(name))
    found, todo = set(), [root]
    while todo:
        pid = todo.pop()
        if pid in found:
            continue
        found.add(pid)
        todo.extend(children.get(pid, []))
    return found
def _listening_tcp_ports(pids):
    """(host, port) pairs of TCP ports in LISTEN state that belong to the given pids, read from /proc without ss or lsof. ports listening on 127.0.0.1 come first, then 0.0.0.0 / ::, then a specific address, and every one but the last kind is reached on 127.0.0.1"""
    inodes = set()
    for pid in pids:
        try:
            for fd in os.listdir(f"/proc/{pid}/fd"):
                try:
                    target = os.readlink(f"/proc/{pid}/fd/{fd}")
                except OSError:
                    continue
                if target.startswith("socket:["):
                    inodes.add(target[8:-1])
        except OSError:
            continue
    if not inodes:
        return []
    ports = {}
    for table, v6 in (("/proc/net/tcp", False), ("/proc/net/tcp6", True)):
        try:
            with open(table) as f:
                lines = f.read().splitlines()[1:]
        except OSError:
            continue
        for line in lines:
            parts = line.split()
            if len(parts) < 10 or parts[3] != "0A" or parts[9] not in inodes:
                continue
            addr_hex, port_hex = parts[1].rsplit(":", 1)
            port = int(port_hex, 16)
            if v6:
                any_addr = set(addr_hex) == {"0"}
                loopback = addr_hex == "00000000000000000000000001000000"
            else:
                any_addr = addr_hex == "00000000"
                loopback = addr_hex.endswith("7F")
            host = "127.0.0.1" if (any_addr or loopback or v6) else socket.inet_ntoa(bytes.fromhex(addr_hex)[::-1])
            rank = 0 if (loopback and not v6) else (1 if any_addr else 2)
            if port not in ports or rank < ports[port][0]:
                ports[port] = (rank, host)
    return [(host, port) for port, (rank, host) in sorted(ports.items(), key=lambda kv: (kv[1][0], kv[0]))]
def _probe_json_api(host, port, paths=_API_DISCOVERY_PATHS):
    """(path, json) of the first path on host:port that answers JSON, or None"""
    for path in paths:
        try:
            with urllib.request.urlopen(f"http://{host}:{port}{path}", timeout=1.5) as r:
                body = r.read(2_000_000).decode(errors="ignore")
            data = json.loads(body)
        except Exception:
            continue
        if isinstance(data, (dict, list)):
            return path, data
    return None
def discover_miner_api(pid, tag="", skip_port=None, paths=_API_DISCOVERY_PATHS, need_hashrate=False):
    """Fallback when no API port is set (or the set one does not answer): tries the TCP ports the miner process listens on and returns (host, port, path, hashrate_hs) of the first one that answers JSON with a hashrate number in it (hashrate_hs is None for a port that only answers JSON, used only when need_hashrate is off), or None. The result is cached for as long as the process lives, a failed search is repeated at most every 60s"""
    if not pid or not _api_discovery_enabled():
        return None
    key = f"{pid}:{paths}"
    now = time.time()
    cached = _api_discovery_cache.get(key)
    if cached:
        if cached.get("found"):
            host, port, path = cached["found"][:3]
            if _probe_json_api(host, port, (path,)):
                return cached["found"]
            _api_discovery_cache.pop(key, None)
        elif now - cached["tried"] < _API_DISCOVERY_RETRY_SECONDS:
            return None
    found = None
    json_only = None
    for host, port in _listening_tcp_ports(_proc_tree_pids(pid)):
        if skip_port and port == skip_port:
            continue
        hit = _probe_json_api(host, port, paths)
        if not hit:
            continue
        hr = _find_hashrate_hs(hit[1])
        if hr is not None:
            found = (host, port, hit[0], hr)
            break
        if json_only is None:
            json_only = (host, port, hit[0], None)
    if found is None and not need_hashrate:
        found = json_only
    _api_discovery_cache[key] = {"found": found, "tried": now}
    if found:
        what = f"hashrate {found[3]:.0f} H/s" if found[3] is not None else "JSON, no hashrate found"
        print(f"[Telemetry] API discovery{' (' + tag + ')' if tag else ''}: found {found[0]}:{found[1]}{found[2]} ({what}) by looking at the ports the miner listens on")
    return found
def resolve_active_miner_api(slot):
    """Resolves the real HTTP/TCP stats-API endpoint for whichever miner is actually running under the"""
    pid, cmdline = _find_slot_miner_pid(slot)
    if not cmdline:
        return {"method": "none", "reason": f"no active miner process found under the '{slot}' screen session"}
    bin_name = os.path.basename(cmdline.split(" ", 1)[0])
    lc = cmdline.lower()
    def _ep(hosts, ports, path, miner):
        host = _api_setting(*hosts)
        port = _api_setting(*ports)
        if not (host and port):
            found = discover_miner_api(pid, miner)
            if found:
                return {"method": "http", "url": f"http://{found[0]}:{found[1]}{found[2]}", "miner": miner, "reason": f"{ports[0]} not set, port found by discovery"}
            return {"method": "none", "reason": f"{miner}: {ports[0]} / {hosts[0]} not set in the flightsheet or rigcontrol-agent.conf{_discovery_hint()}"}
        return {"method": "http", "url": f"http://{host}:{port}{path}", "miner": miner}
    if "rabid-miner-cpu" in lc:
        return _ep(["RABID_MINER_CPU_API_HOST", "RABID_CPU_API_HOST", "RABID_API_HOST"], ["RABID_MINER_CPU_API_PORT", "RABID_CPU_API_PORT", "RABID_API_PORT"], "/2/summary", "rabid-miner-cpu")
    if "xmrig" in lc:
        if slot == "cpu":
            return _ep(["XMRIG_CPU_API_HOST", "XMRIG_API_HOST"], ["XMRIG_CPU_API_PORT", "XMRIG_API_PORT"], "/2/summary", "xmrig")
        return _ep(["XMRIG_GPU_API_HOST"], ["XMRIG_GPU_API_PORT"], "/2/summary", "xmrig")
    if "lolminer" in lc:
        return _ep(["LOLMINER_API_HOST"], ["LOLMINER_API_PORT"], "/", "lolminer")
    if "bzminer" in lc:
        return _ep(["BZMINER_API_HOST"], ["BZMINER_API_PORT"], "/", "bzminer")
    if "rigel" in lc:
        return _ep(["RIGEL_API_HOST"], ["RIGEL_API_PORT"], "/", "rigel")
    if "srbminer" in lc:
        if slot == "cpu":
            return _ep(["SRBMINER_CPU_API_HOST"], ["SRBMINER_CPU_API_PORT"], "/", "srbminer")
        return _ep(["SRBMINER_MULTI_API_HOST", "SRBMINER_API_HOST", "SRBMINER_GPU_API_HOST"], ["SRBMINER_MULTI_API_PORT", "SRBMINER_API_PORT", "SRBMINER_GPU_API_PORT"], "/", "srbminer")
    if "wildrig-ng" in lc:
        return _ep(["WILDRIG_NG_API_HOST", "WILDRIG_API_HOST"], ["WILDRIG_NG_API_PORT", "WILDRIG_API_PORT"], "/", "wildrig-ng")
    if "wildrig" in lc:
        return _ep(["WILDRIG_API_HOST"], ["WILDRIG_API_PORT"], "/", "wildrig")
    if "onezerominer" in lc:
        return _ep(["ONEZEROMINER_API_HOST"], ["ONEZEROMINER_API_PORT"], "/", "onezerominer")
    if "gminer" in lc:
        return _ep(["GMINER_API_HOST"], ["GMINER_API_PORT"], "/stat", "gminer")
    if "t-rex" in lc or re.search(r"\btrex\b", lc):
        return _ep(["TREX_API_HOST"], ["TREX_API_PORT"], "/summary", "t-rex")
    if "peakminer" in lc:
        return _ep(["PEAKMINER_API_HOST"], ["PEAKMINER_API_PORT"], "/summary", "peakminer")
    if "teamredminer" in lc:
        host = _api_setting("TEAMREDMINER_API_HOST")
        port = _api_setting("TEAMREDMINER_API_PORT")
        if not (host and port):
            return {"method": "none", "reason": "teamredminer: TEAMREDMINER_API_PORT / TEAMREDMINER_API_HOST not set in the flightsheet or rigcontrol-agent.conf"}
        return {"method": "tcp", "host": host, "port": int(port), "payload": "summary\n", "miner": "teamredminer"}
    key = _sanitize_miner_key(bin_name)
    api_host = _api_setting(f"{key}_API_HOST")
    api_port = _api_setting(f"{key}_API_PORT")
    if api_host and api_port:
        return {
            "method": "http",
            "url": f"http://{api_host}:{api_port}/stats",
            "url_fallback": f"http://{api_host}:{api_port}/v1/miner/stats",
            "miner": bin_name,
        }
    found = discover_miner_api(pid, bin_name)
    if found:
        return {"method": "http", "url": f"http://{found[0]}:{found[1]}{found[2]}", "miner": bin_name, "reason": "port found by discovery"}
    return {
        "method": "none",
        "reason": f"detected '{bin_name}' but no known API port for it{_discovery_hint()} (or set {key}_API_HOST / {key}_API_PORT in rigcontrol-agent.conf)",
    }
def collect_named_custom_miner_stats(slot):
    """Telemetry for the custom miner registered for this slot ('cpu'/'gpu'/'aux', via"""
    with _custom_miner_lock:
        name = _CUSTOM_MINER_PROCESS_NAMES.get(slot, "")
    if not name:
        return _build_miner_result("error", f"custom_{slot}", error=f"no custom miner registered for slot '{slot}'")
    key = _sanitize_miner_key(name)
    mining_type = {"cpu": "CPU", "gpu": "GPU"}.get((slot or "").lower(), "AUX")
    api_host = _api_setting(f"{key}_API_HOST")
    api_port = _api_setting(f"{key}_API_PORT")
    if api_host and api_port:
        result = _collect_named_miner_api_stats(name, api_host, int(api_port), mining_type)
        if result.get("status") == "ok":
            return result
        pid, _cmd = _find_slot_miner_pid(slot)
        found = discover_miner_api(pid, name, skip_port=int(api_port), paths=_NAMED_API_PATHS, need_hashrate=True) if pid else None
        if found:
            return _collect_named_miner_api_stats(name, found[0], found[1], mining_type)
        return result
    pid, _cmd = _find_slot_miner_pid(slot)
    found = discover_miner_api(pid, name, paths=_NAMED_API_PATHS, need_hashrate=True) if pid else None
    if found:
        result = _collect_named_miner_api_stats(name, found[0], found[1], mining_type)
        if result.get("status") == "ok":
            return result
    log_path = _read_agent_conf_val(f"{key}_LOG_PATH") or os.environ.get(f"{key}_LOG_PATH", "").strip() or _rig_slot_field(slot, "log_path").replace("%SLOT%", slot)
    log_style = _read_agent_conf_val(f"{key}_LOG_STYLE") or os.environ.get(f"{key}_LOG_STYLE", "").strip() or _rig_slot_field(slot, "log_style")
    if log_style.lower() == "blocks":
        return _collect_named_miner_block_log_stats(name, log_path, mining_type)
    return _collect_named_miner_generic_log_stats(name, key, log_path, mining_type)
def _parse_hive_style_miner_stats(name, data, mining_type="GPU"):
    """Parses HiveOS-format miner stats (suprminer-neptune), e.g"""
    mult = {"hs": 1, "khs": 1e3, "mhs": 1e6, "ghs": 1e9}.get(str(data.get("hs_units", "hs")).lower(), 1)
    hs = [float(x or 0) * mult for x in (data.get("hs") or [])]
    total_hr = sum(hs)
    if not total_hr and data.get("total_khs"):
        total_hr = float(data["total_khs"]) * 1e3
    ar = list(data.get("ar") or [])
    ar += [0] * (3 - len(ar))
    accepted, rejected, invalid = int(ar[0] or 0), int(ar[1] or 0), int(ar[2] or 0)
    single = len(hs) == 1
    def _at(key, i):
        v = data.get(key)
        return v[i] if isinstance(v, list) and i < len(v) else None
    gpus = [
        _build_gpu_entry(
            i, hashrate_hs=h,
            accepted_shares=accepted if single else None,
            rejected_shares=rejected if single else None,
            invalid_shares=invalid if single else None,
        )
        for i, h in enumerate(hs)
    ]
    cache = _named_miner_version_cache.setdefault(name, {"version": "", "queried": False, "last_uptime_s": None})
    if data.get("ver"):
        cache["version"] = f"{name} {data['ver']}"
        cache["queried"] = True
    cache["last_uptime_s"] = data.get("uptime", 0)
    pool = data.get("pool")
    return _build_miner_result(
        "ok", name,
        miner_version=cache["version"],
        uptime_s=data.get("uptime", 0),
        algorithms=[_build_algo_entry(
            str(data.get("algo") or "unknown").lower(),
            hashrate_hs=total_hr,
            cpu_hashrate_hs=total_hr if mining_type == "CPU" else 0,
            gpu_hashrate_hs=total_hr if mining_type == "GPU" else 0,
            mining_type=mining_type,
            accepted_shares=accepted, rejected_shares=rejected, invalid_shares=invalid,
            pool=pool, pool_url=pool, difficulty=data.get("diff"),
        )],
        gpus=gpus,
    )
def _collect_named_miner_api_stats(name, api_host, api_port, mining_type="AUX"):
    """Reads a keryx-style JSON /stats API for hashrate, accepted/rejected OPoI SHARE counts, and (on"""
    data = None
    last_err = None
    for path in ("/stats", "/v1/miner/stats", "/"):
        try:
            with urllib.request.urlopen(f"http://{api_host}:{api_port}{path}", timeout=2.0) as r:
                data = json.loads(r.read().decode())
            break
        except Exception as e:
            last_err = e
    if data is None:
        return _build_miner_result(
            "error", name,
            error=f"{name} API unreachable at {api_host}:{api_port} (/stats, /v1/miner/stats): {last_err}",
            miner_version=_named_miner_version(name),
        )
    if isinstance(data, dict) and isinstance(data.get("hs"), list) and "ar" in data:
        return _parse_hive_style_miner_stats(name, data, mining_type)
    if not (isinstance(data, dict) and ("total_hashrate_hs" in data or "devices" in data)):
        hr = _find_hashrate_hs(data)
        if hr is None:
            return _build_miner_result(
                "error", name,
                error=f"{name} API at {api_host}:{api_port} answered, but no hashrate field was found in it",
                miner_version=_named_miner_version(name),
            )
        return _generic_json_miner_result(name, data, hr, mining_type)
    device_re = re.compile(r"#(\d+)\s*\(([^)]+)\)")
    raw_devices = data.get("devices", []) or []
    parsed_devices = []
    for i, dev in enumerate(raw_devices):
        dev_id = dev.get("id") or dev.get("name") or ""
        m = device_re.search(dev_id)
        idx  = int(m.group(1)) if m else i
        gname = m.group(2).strip() if m else dev_id
        parsed_devices.append((idx, gname, dev))
    parsed_devices.sort(key=lambda d: d[0])
    total_hr_hs = data.get("total_hashrate_hs", 0)
    if "accepted_blocks" in data or "rejected_blocks" in data:
        accepted_shares = data.get("accepted_blocks", 0)
        rejected_shares = data.get("rejected_blocks", 0)
    else:
        shares = data.get("shares") or {}
        accepted_shares = shares.get("accepted", 0)
        rejected_shares = shares.get("rejected", 0)
    uptime_s = data.get("uptime_s", 0)
    cache = _named_miner_version_cache.setdefault(name, {"version": "", "queried": False, "last_uptime_s": None})
    if data.get("version"):
        cache["version"] = f"{name} {data['version']}"
        cache["queried"] = True
    elif cache.get("last_uptime_s") is None or uptime_s < cache["last_uptime_s"]:
        _named_miner_version(name, force=True)
    cache["last_uptime_s"] = uptime_s
    single_gpu = len(parsed_devices) == 1
    gpus = [
        _build_gpu_entry(
            idx, name=gname, hashrate_hs=dev.get("hashrate_hs", 0),
            accepted_shares=dev.get("blocks_accepted", accepted_shares if single_gpu else None),
            rejected_shares=dev.get("blocks_rejected", rejected_shares if single_gpu else None),
        )
        for idx, gname, dev in parsed_devices
    ]
    return _build_miner_result(
        "ok", data.get("miner") or name,
        miner_version=_named_miner_version_cache[name]["version"],
        uptime_s=uptime_s,
        algorithms=[_build_algo_entry(
            "keryxhash",
            hashrate_hs=total_hr_hs,
            cpu_hashrate_hs=total_hr_hs if mining_type == "CPU" else 0,
            gpu_hashrate_hs=total_hr_hs if mining_type == "GPU" else 0,
            mining_type=mining_type,
            accepted_shares=accepted_shares,
            rejected_shares=rejected_shares,
        )],
        gpus=gpus,
        synced=data.get("synced"),
        mining_address=data.get("mining_address", ""),
    )
_NAMED_MINER_BLOCK_MAX_PLAUSIBLE_BATCH = 1000
def _collect_named_miner_block_log_stats(name, log_path, mining_type="AUX"):
    """Tails a keryxd-style log for 'Accepted N blocks' lines and sums the counts since the last poll"""
    line_re = re.compile(
        r"^\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}:\d{2}\.\d+[+-]\d{2}:\d{2}[ \t]+"
        r"\[[A-Za-z]+\s*\][ \t]+Accepted[ \t]+(\d+)[ \t]+blocks?"
        r"(?:[^\n]*?[ \t](\d+)[ \t]+via[ \t]+submit[ \t]+blocks?)?",
        re.MULTILINE,
    )
    miner_restarted = name in _miner_pid_changed_this_poll
    share_state = _log_event_state.setdefault(
        log_path, {"offset": 0, "accepted_shares": 0, "submit_block_shares": 0}
    )
    new_text = _read_new_log_bytes(log_path, share_state)
    if new_text is None:
        return _build_miner_result(
            "error", name, error=f"could not read log file '{log_path}'",
            miner_version=_named_miner_version(name),
        )
    if share_state.get("reset") or miner_restarted:
        share_state["accepted_shares"] = 0
        share_state["submit_block_shares"] = 0
    for match in line_re.finditer(new_text):
        total_n = int(match.group(1))
        if total_n <= _NAMED_MINER_BLOCK_MAX_PLAUSIBLE_BATCH:
            share_state["accepted_shares"] += total_n
        submit_n = int(match.group(2)) if match.group(2) else 0
        if submit_n <= _NAMED_MINER_BLOCK_MAX_PLAUSIBLE_BATCH:
            share_state["submit_block_shares"] += submit_n
    accepted_shares = share_state["accepted_shares"]
    submit_block_shares = share_state["submit_block_shares"]
    _named_miner_version(name, force=(share_state.get("reset") or miner_restarted))
    return _build_miner_result(
        "ok", name,
        miner_version=_named_miner_version_cache[name]["version"],
        uptime_s=0,
        algorithms=[_build_algo_entry(
            f"{name}-node",
            hashrate_hs=accepted_shares,
            cpu_hashrate_hs=accepted_shares if mining_type == "CPU" else 0,
            gpu_hashrate_hs=accepted_shares if mining_type == "GPU" else 0,
            mining_type=mining_type,
            accepted_shares=submit_block_shares,
        )],
        gpus=[],
        total_hashrate_hs=accepted_shares,
        total_accepted_shares=submit_block_shares,
    )
_CUSTOM_HASHRATE_RE = re.compile(
    r"([\d]+(?:\.\d+)?)\s*([kKmMgGtTpP]?)h(?:ash(?:es)?)?\s*/\s*s(?!\s*/\s*[Ww])", re.IGNORECASE
)
_CUSTOM_ACCEPTED_RE = re.compile(r"accepted[^\d\n]{0,10}(\d+)", re.IGNORECASE)
_CUSTOM_REJECTED_RE = re.compile(r"rejected[^\d\n]{0,10}(\d+)", re.IGNORECASE)
_CUSTOM_HASHRATE_UNIT_MULTIPLIER = {"": 1, "k": 1e3, "m": 1e6, "g": 1e9, "t": 1e12, "p": 1e15}
def _collect_named_miner_generic_log_stats(name, key, log_path, mining_type="AUX"):
    """Best-effort telemetry scraped from a custom miner's own log, taking the last matching"""
    tail_bytes = int(os.environ.get(f"{key}_LOG_TAIL_BYTES", "65536"))
    text = _tail_file(log_path, max_bytes=tail_bytes)
    if text is None:
        return _build_miner_result(
            "error", name or "custom_log", error=f"could not read log file '{log_path}'",
        )
    hashrate_hs = 0.0
    hr_matches = list(_CUSTOM_HASHRATE_RE.finditer(text))
    if hr_matches:
        value, unit = hr_matches[-1].groups()
        hashrate_hs = float(value) * _CUSTOM_HASHRATE_UNIT_MULTIPLIER.get(unit.lower(), 1)
    accepted_shares = 0
    acc_matches = list(_CUSTOM_ACCEPTED_RE.finditer(text))
    if acc_matches:
        accepted_shares = int(acc_matches[-1].group(1))
    rejected_shares = 0
    rej_matches = list(_CUSTOM_REJECTED_RE.finditer(text))
    if rej_matches:
        rejected_shares = int(rej_matches[-1].group(1))
    return _build_miner_result(
        "ok", name or "custom_log",
        miner_version=_named_miner_version(name),
        uptime_s=0,
        algorithms=[_build_algo_entry(
            "unknown",
            hashrate_hs=hashrate_hs,
            cpu_hashrate_hs=hashrate_hs if mining_type == "CPU" else 0,
            gpu_hashrate_hs=hashrate_hs if mining_type == "GPU" else 0,
            mining_type=mining_type,
            accepted_shares=accepted_shares,
            rejected_shares=rejected_shares,
        )],
        gpus=[],
        total_hashrate_hs=hashrate_hs,
        total_accepted_shares=accepted_shares,
        total_rejected_shares=rejected_shares,
    )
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
ALL_TELEMETRY_GROUPS = {
    "cpu_temp", "cpu_usage", "load", "memory", "uptime", "gpu", "miner", "docker", "network",
    "cpu_service", "gpu_service", "aux_service", "watchdog_service",
}
_OSN_LINE = re.compile(r'^([a-zA-Z_:][a-zA-Z0-9_:]*)(?:\{(.*)\})?\s+(\S+)')
_OSN_LABEL = re.compile(r'(\w+)="((?:[^"\\]|\\.)*)"')
_OSN_ID_KEYS = ("index", "gpu", "uuid", "bus_id", "pci", "device", "iface", "interface", "name")
def _osn_parse(text):
    for line in text.splitlines():
        if not line or line[0] == "#":
            continue
        m = _OSN_LINE.match(line)
        if not m:
            continue
        name, raw_labels, raw_val = m.groups()
        labels = {k: v.encode().decode("unicode_escape") for k, v in _OSN_LABEL.findall(raw_labels or "")}
        try:
            val = float(raw_val)
        except ValueError:
            continue
        yield name, labels, val
def _osn_num(v):
    try:
        return int(v) if v is not None and v == int(v) else v
    except (ValueError, OverflowError):
        return v
def _osn_service_active():
    try:
        r = subprocess.run(["systemctl", "is-active", OSN_UNIT], capture_output=True, text=True, timeout=2)
        return r.stdout.strip() == "active"
    except Exception:
        return None
def _osn_group(samples, prefix):
    """osn_gpu_temp{index='0'} -> {'0': {'temp': ...}}"""
    out = {}
    for name, labels, val in samples:
        if not name.startswith(prefix):
            continue
        key = next((labels[k] for k in _OSN_ID_KEYS if k in labels), "_")
        field = name[len(prefix):]
        extra = {k: v for k, v in labels.items() if k not in _OSN_ID_KEYS}
        if extra:
            field += "_" + "_".join(extra.values())
        out.setdefault(key, {})[field] = _osn_num(val)
    return out
def _osn_gpus(samples):
    """Per-GPU dict keyed by GPU index (str), already in the universal gpus[] field names, built from"""
    gpus = {}
    def g(labels):
        return gpus.setdefault(str(labels.get("gpu", "0")), {})
    for name, labels, val in samples:
        if not name.startswith("osn_gpu_") or "gpu" not in labels:
            continue
        d = g(labels)
        if labels.get("model"):
            d["name"] = labels["model"]
        if labels.get("uuid"):
            d["uuid"] = labels["uuid"]
        if labels.get("bus_id"):
            d["pci_bus_id"] = labels["bus_id"]
            d["pci_slot"] = labels["bus_id"].lower()
        f = name[len("osn_gpu_"):]
        clk = labels.get("clock")
        if f == "utilization_percent":            d["util"] = int(val)
        elif f == "temperature_celsius":          d["temp"] = int(val)
        elif f == "fan_percent":                  d["fan_percent"] = int(val)
        elif f == "memory_temperature_celsius":   d["mem_temp"] = int(val)
        elif f == "hotspot_temperature_celsius":  d["hotspot_temp"] = int(val)
        elif f == "power_draw_watts":             d["power_watts"] = val
        elif f == "power_limit_watts":            d["power_limit"] = val
        elif f == "power_default_limit_watts":    d["power_limit_default"] = val
        elif f == "clock_hertz" and clk == "graphics":        d["sm_clock"] = int(val / 1e6)
        elif f == "clock_hertz" and clk == "memory":          d["mem_clock"] = int(val / 1e6)
        elif f == "clock_limit_hertz" and clk == "graphics":  d["sm_clock_max"] = int(val / 1e6)
        elif f == "clock_limit_hertz" and clk == "memory":    d["mem_clock_max"] = int(val / 1e6)
        elif f == "memory_total_bytes":           d["vram_total"] = int(val / 1048576)
        elif f == "memory_used_bytes":            d["vram_used"] = int(val / 1048576)
        elif f == "pcie_link_gen":                d["pcie_gen"] = int(val)
        elif f == "pcie_link_gen_max":            d["pcie_gen_max"] = int(val)
        elif f == "pcie_link_width":              d["pcie_width"] = int(val)
        elif f == "pcie_link_width_max":          d["pcie_width_max"] = int(val)
        elif f == "energy_joules_total":          d["energy_joules"] = val
        elif f == "clocks_event_reason" and val:  d.setdefault("throttle_reasons", []).append(labels.get("reason"))
        elif f == "info":
            d["pstate"] = labels.get("pstate")
    return gpus
_host_info_cache = {"base": None, "cuda_tried": False, "cuda": None}
def collect_host_info(allow_smi=True):
    """Host details read locally (no osn needed): os, arch, virt, gpu_vendor, gpu_driver, cuda. Read once per agent start"""
    c = _host_info_cache
    if c["base"] is None:
        v = {}
        try:
            with open("/etc/os-release") as fh:
                for line in fh:
                    if line.startswith("PRETTY_NAME="):
                        v["os"] = line.split("=", 1)[1].strip().strip('"')
                        break
        except Exception:
            pass
        try:
            import platform
            v["arch"] = platform.machine()
        except Exception:
            pass
        try:
            rc, out, _ = run("systemd-detect-virt")
            if out:
                v["virt"] = out.splitlines()[0].strip()
        except Exception:
            pass
        try:
            names = {"0x10de": "nvidia", "0x1002": "amd", "0x8086": "intel"}
            found = []
            base = "/sys/bus/pci/devices"
            for d in sorted(os.listdir(base)):
                with open(os.path.join(base, d, "class")) as fh:
                    if not fh.read().strip().startswith("0x03"):
                        continue
                with open(os.path.join(base, d, "vendor")) as fh:
                    n = names.get(fh.read().strip())
                if n and n not in found:
                    found.append(n)
            if found:
                v["gpu_vendor"] = ",".join(found)
        except Exception:
            pass
        try:
            with open("/proc/driver/nvidia/version") as fh:
                m = re.search(r"NVRM version:.*?\s(\d+\.\d+(?:\.\d+)?)\s", fh.read())
            if m:
                v["gpu_driver"] = m.group(1)
        except Exception:
            pass
        c["base"] = v
    out = dict(c["base"])
    if not c["cuda_tried"] and "nvidia" in (out.get("gpu_vendor") or ""):
        try:
            import ctypes
            ver = ctypes.c_int(0)
            if ctypes.CDLL("libcuda.so.1").cuDriverGetVersion(ctypes.byref(ver)) == 0 and ver.value:
                c["cuda"] = "%d.%d" % (ver.value // 1000, (ver.value % 1000) // 10)
                c["cuda_tried"] = True
        except Exception:
            pass
    if not c["cuda_tried"] and allow_smi and "nvidia" in (out.get("gpu_vendor") or "") and _gpu_tool_allowed("nvidia-smi"):
        smi = shutil.which("nvidia-smi") or ("/usr/bin/nvidia-smi" if os.path.exists("/usr/bin/nvidia-smi") else None)
        if smi:
            c["cuda_tried"] = True
            try:
                rc = subprocess.run([smi], capture_output=True, text=True, timeout=GPU_TOOL_TIMEOUT_SECONDS)
                m = re.search(r"CUDA (?:UMD )?Version:\s*([0-9.]+)", rc.stdout or "")
                c["cuda"] = m.group(1) if m else None
            except subprocess.TimeoutExpired:
                _gpu_tool_record("nvidia-smi", False, "timeout reading the CUDA version", timed_out=True)
            except Exception:
                pass
    if c["cuda"]:
        out["cuda"] = c["cuda"]
    return out
def collect_osn(timeout=2):
    """Returns the osn stats dict, or None if osn's metrics endpoint isn't reachable"""
    try:
        text = urllib.request.urlopen(OSN_URL, timeout=timeout).read().decode()
    except Exception:
        return None
    samples = list(_osn_parse(text))
    flat = {n: v for n, l, v in samples if not l}
    res = {"up": 1, "service_active": _osn_service_active()}
    info = next((l for n, l, v in samples if n == "osn_info"), {})
    res["version"] = info.get("version")
    res["driver"] = info.get("gpu_driver")
    res["cuda"] = info.get("cuda")
    res["os"] = info.get("os")
    res["arch"] = info.get("arch")
    res["virt"] = info.get("virt")
    start = flat.get("osn_start_time_seconds")
    res["uptime_s"] = int(time.time() - start) if start else None
    res["activity"] = _osn_num(flat.get("osn_activity", 0))
    res["link"] = {
        "connected": _osn_num(flat.get("osn_link_connected", 0)),
        "heartbeat_age_s": _osn_num(flat.get("osn_link_heartbeat_age_seconds")),
        "reconnects": _osn_num(flat.get("osn_link_reconnects_total")),
        "rejected": _osn_num(flat.get("osn_link_rejected", 0)),
    }
    res["collect_failed"] = [l.get("part") for n, l, v in samples if n == "osn_collect_failed" and v]
    res["containers_running"] = _osn_num(flat.get("osn_containers_running"))
    res["cpu_load_pct"] = _osn_num(flat.get("osn_cpu_load_percent"))
    res["mem_used"] = _osn_num(flat.get("osn_memory_used_bytes"))
    res["mem_total"] = _osn_num(flat.get("osn_memory_total_bytes"))
    res["disk_free"] = _osn_num(flat.get("osn_docker_disk_free_bytes"))
    res["disk_total"] = _osn_num(flat.get("osn_docker_disk_total_bytes"))
    res["gpu_passthrough"] = _osn_num(flat.get("osn_gpu_passthrough_active", 0))
    if res["gpu_passthrough"] or "gpus" in res["collect_failed"]:
        res["gpus"] = {}
    else:
        res["gpus"] = _osn_gpus(samples)
    res["gpu_vendor"] = info.get("gpu_vendor")
    res["net"] = _osn_group(samples, "osn_network_")
    return res
def _gpu_passthrough_local(base="/sys/bus/pci/devices"):
    """Universal GPU-passthrough check, independent of osn: returns the PCI addresses of every NVIDIA/AMD"""
    try:
        entries = os.listdir(base)
    except OSError:
        return []
    bound = []
    for e in sorted(entries):
        d = os.path.join(base, e)
        try:
            with open(os.path.join(d, "class")) as f:
                cls = f.read().strip()
            if not cls.startswith("0x03"):
                continue
            with open(os.path.join(d, "vendor")) as f:
                vendor = f.read().strip()
            if vendor not in ("0x10de", "0x1002"):
                continue
            drv_link = os.path.join(d, "driver")
            drv = os.path.basename(os.path.realpath(drv_link)) if os.path.exists(drv_link) else ""
        except OSError:
            continue
        if drv == "vfio-pci":
            bound.append(e)
    return bound
def _docker_skip_gpu_enabled():
    """Safety flag DOCKER_SKIP_GPU_STATS (rigcontrol-agent.conf or env), OFF by default"""
    v = (_read_agent_conf_val("DOCKER_SKIP_GPU_STATS") or os.environ.get("DOCKER_SKIP_GPU_STATS", "")).strip().strip("\"'").lower()
    return v in ("1", "true", "yes", "on")
def _block_list_match():
    """BLOCK_LIST (rigcontrol-agent.conf or env, comma separated, default empty): if any running docker"""
    raw = (_read_agent_conf_val("BLOCK_LIST") or os.environ.get("BLOCK_LIST", "")).strip().strip("\"'")
    entries = [e.strip().strip("\"'").lower() for e in raw.split(",") if e.strip().strip("\"'")]
    if not entries:
        return ""
    try:
        rc, out, _ = run('docker ps --format "{{.Image}}"')
    except Exception:
        return ""
    if rc != 0 or not out.strip():
        return ""
    for image in out.strip().splitlines():
        il = image.strip().lower()
        for e in entries:
            if e in il:
                return f"{image.strip()} (BLOCK_LIST '{e}')"
    return ""
def _osn_primary_enabled():
    """OctaSpace node (osn) is the primary source of GPU and system stats (default OFF)"""
    v = (_read_agent_conf_val("OSN_PRIMARY") or os.environ.get("OSN_PRIMARY", "")).strip().strip("\"'").lower()
    return v in ("1", "true", "yes", "on")
def _apply_osn_stats(stats, osn, active_groups):
    """osn -> the SAME universal fields the dashboard already reads (gpus[], cpu_usage, memory), so no"""
    if "cpu_usage" in active_groups and osn.get("cpu_load_pct") is not None:
        stats["cpu_usage"] = round(float(osn["cpu_load_pct"]), 1)
    if "memory" in active_groups and osn.get("mem_total"):
        total = float(osn["mem_total"]); used = float(osn.get("mem_used") or 0)
        stats["memory"] = {
            "total_mb": int(total // 1048576),
            "used_mb":  int(used // 1048576),
            "free_mb":  int(max(total - used, 0) // 1048576),
            "percent":  round(used / total * 100, 1),
        }
    if "gpu" not in active_groups or not osn.get("gpus"):
        return
    base = {g.get("index"): g for g in (stats.get("gpus") or [])}
    for key, og in osn["gpus"].items():
        if not str(key).isdigit():
            continue
        idx = int(key)
        g = base.get(idx)
        if g is None:
            g = {"index": idx, "name": f"GPU {idx}", "vendor": (osn.get("gpu_vendor") or "NVIDIA").upper()}
            base[idx] = g
        g.update({k: v for k, v in og.items() if v is not None})
        if not g.get("architecture") and g.get("name"):
            try:
                g["architecture"] = _gpu_architecture_from_name(g["name"])
            except Exception:
                pass
        if osn.get("driver"):
            g["driver_version"] = osn["driver"]
    stats["gpus"] = [base[k] for k in sorted(base)]
    stats["gpu_count"] = len(stats["gpus"])
    stats["gpu_present"] = True
    stats["gpu_stats_skipped"] = False
def _osn_allow_missing_gpu_stats():
    """Agent flag OSN_ALLOW_MISSING_GPU_STATS (default ON)"""
    v = (_read_agent_conf_val("OSN_ALLOW_MISSING_GPU_STATS") or os.environ.get("OSN_ALLOW_MISSING_GPU_STATS", "")).strip().strip("\"'").lower()
    return v not in ("0", "false", "no", "off")
_OSN_STATIC_NO_SMI_CACHE = {}
_BOARD_PARTNER_SUBSYS = {
    "1043": "ASUS", "3842": "EVGA", "1462": "MSI", "1458": "Gigabyte", "19da": "Zotac",
    "196e": "PNY", "10b0": "Palit", "19f1": "Gainward", "1b4c": "Galax", "196d": "Colorful",
    "1c5c": "Inno3D", "10de": "NVIDIA Founders Edition",
}
_BOARD_PARTNER_NAME_HINTS = [
    ("asus", "ASUS"), ("rog ", "ASUS ROG"), ("strix", "ASUS ROG Strix"), ("tuf", "ASUS TUF"),
    ("evga", "EVGA"), ("msi", "MSI"), ("gigabyte", "Gigabyte"), ("aorus", "Gigabyte AORUS"),
    ("zotac", "Zotac"), ("pny", "PNY"), ("galax", "Galax"), ("colorful", "Colorful"),
    ("inno3d", "Inno3D"), ("palit", "Palit"), ("gainward", "Gainward"),
    ("founder", "NVIDIA Founders Edition"),
]
def _board_partner_no_smi(pci_slot, name):
    """Board partner from the card's PCI subsystem ID via lspci (no nvidia-smi), else a guess from the"""
    try:
        if pci_slot:
            slot = ":".join(str(pci_slot).split(":")[-2:]).lower()
            r = subprocess.run(f"lspci -nnv -s {slot}", shell=True, capture_output=True, text=True, timeout=1.0)
            if r.returncode == 0:
                line = next((l.lower() for l in r.stdout.splitlines() if "subsystem:" in l.lower()), "")
                m = re.search(r"\[([0-9a-f]{4}):([0-9a-f]{4})\]", line)
                if m and m.group(1) in _BOARD_PARTNER_SUBSYS:
                    return _BOARD_PARTNER_SUBSYS[m.group(1)]
                for pattern, partner in _BOARD_PARTNER_NAME_HINTS:
                    if pattern in line:
                        return partner
    except Exception:
        pass
    lname = (name or "").lower()
    for pattern, partner in _BOARD_PARTNER_NAME_HINTS:
        if pattern in lname:
            return partner
    return ""
def _vbios_no_smi(pci_slot):
    """Video BIOS version from /proc/driver/nvidia/gpus/<domain:bus:dev.fn>/information (no nvidia-smi)"""
    if not pci_slot:
        return ""
    slot = str(pci_slot).lower()
    candidates = [slot] if slot.count(":") >= 2 else [f"0000:{slot}"]
    for cand in candidates:
        try:
            with open(f"/proc/driver/nvidia/gpus/{cand}/information") as f:
                for line in f:
                    if line.lower().startswith("video bios"):
                        return line.split(":", 1)[1].strip()
        except OSError:
            continue
    return ""
_GPU_STATIC_KEYS = ("name", "uuid", "vendor", "architecture", "board_partner", "vbios_version",
                    "power_limit_min", "power_limit_default", "power_limit_max",
                    "pci_bus_id", "pci_slot", "vram_total", "driver_version")
_gpu_static_cache = {"by_index": {}, "by_uuid": {}, "done": False}
def _ensure_gpu_static_cache():
    """ONE full local GPU read on the first collection after agent start - ALWAYS, regardless of"""
    if _gpu_static_cache["done"]:
        return
    _gpu_static_cache["done"] = True
    try:
        local = collect_gpu_stats()
    except Exception as e:
        print(f"[Telemetry] static GPU cache start-up read failed: {e}")
        return
    for g in local:
        static = {k: g[k] for k in _GPU_STATIC_KEYS if g.get(k) not in (None, "")}
        if g.get("uuid"):
            _gpu_static_cache["by_uuid"][g["uuid"]] = static
        if g.get("index") is not None:
            _gpu_static_cache["by_index"][g["index"]] = static
    print(f"[Telemetry] Cached static GPU stats for {len(local)} gpu(s) from one full start-up read "
          f"(power limits, vbios, board partner, ...) - reused on every poll/refresh")
GPU_SUPPORTED_CLOCKS_PATH = "/var/lib/rigcontrol/gpu_supported_clocks.json"
GPU_SUPPORTED_CLOCKS_RETRY_SECONDS = 600
_gpu_supported_clocks = {"key": None, "by_index": {}, "next_try": 0.0}
_BLACKWELL_RE = re.compile(r"RTX\s*50\d\d|RTX\s*PRO|Blackwell|\bB[123]00\b|\bGB[12]\d{2}\b", re.I)
def _is_blackwell_gpu(g):
    """50-series ( Blackwell ) cards go into 'GPU requires reset' when asked for their supported clocks, so they are never asked"""
    return bool(_BLACKWELL_RE.search(f"{g.get('name') or ''} {g.get('architecture') or ''}"))
def _collect_nvidia_supported_clocks(indexes):
    """One 'nvidia-smi -i N -q -d SUPPORTED_CLOCKS' call per GPU index: {gpu index: {"memory": [{"mhz": N, "graphics": [mhz, ...]}, ...]}}, a GPU that reports nothing ( N/A, requires reset ) is left out"""
    out = {}
    for i in indexes:
        r = subprocess.run(["nvidia-smi", "-i", str(i), "-q", "-d", "SUPPORTED_CLOCKS"], capture_output=True, text=True, timeout=max(10, GPU_TOOL_TIMEOUT_SECONDS))
        if r.returncode != 0:
            raise RuntimeError(f"nvidia-smi -i {i} -q SUPPORTED_CLOCKS rc={r.returncode}")
        mems = []
        mem = None
        for line in r.stdout.splitlines():
            m = re.match(r"^\s*(Memory|Graphics)\s*:\s*(\d+)\s*MHz", line)
            if not m:
                continue
            if m.group(1) == "Memory":
                mem = {"mhz": int(m.group(2)), "graphics": []}
                mems.append(mem)
            elif mem is not None:
                mem["graphics"].append(int(m.group(2)))
        if mems:
            out[i] = {"memory": mems}
    return out
def _collect_nvidia_max_clocks(indexes):
    """50-series ( Blackwell ): never the supported clocks query, only the max clocks: {gpu index: {"max_graphics_mhz": N, "max_memory_mhz": N}}"""
    out = {}
    r = subprocess.run(["nvidia-smi", "--query-gpu=index,clocks.max.sm,clocks.max.mem", "--format=csv,noheader,nounits"], capture_output=True, text=True, timeout=max(10, GPU_TOOL_TIMEOUT_SECONDS))
    if r.returncode != 0:
        raise RuntimeError(f"nvidia-smi max clocks rc={r.returncode}")
    for line in r.stdout.strip().splitlines():
        f = [x.strip() for x in line.split(",")]
        if len(f) < 3 or not f[0].isdigit() or int(f[0]) not in indexes:
            continue
        ent = {}
        if f[1].isdigit():
            ent["max_graphics_mhz"] = int(f[1])
        if f[2].isdigit():
            ent["max_memory_mhz"] = int(f[2])
        if ent:
            out[int(f[0])] = ent
    return out
def _collect_amd_supported_clocks():
    """AMD: the DPM state lists from sysfs ( pp_dpm_sclk / pp_dpm_mclk ), cards ordered like rocm-smi: {gpu index: {"sclk": [mhz], "mclk": [mhz]}}"""
    import glob
    cards = []
    for dev in glob.glob("/sys/class/drm/card[0-9]*/device"):
        m = re.search(r"card(\d+)/device$", dev)
        try:
            with open(dev + "/vendor") as f:
                if f.read().strip().lower() != "0x1002":
                    continue
        except OSError:
            continue
        if m:
            cards.append((int(m.group(1)), dev))
    out = {}
    for n, (_, dev) in enumerate(sorted(cards)):
        entry = {}
        for key in ("sclk", "mclk"):
            try:
                with open(f"{dev}/pp_dpm_{key}") as f:
                    vals = [int(x) for x in re.findall(r":\s*(\d+)\s*Mhz", f.read(), re.I)]
            except OSError:
                vals = []
            if vals:
                entry[key] = vals
        out[n] = entry
    return out
def _supported_clocks_key(gpus):
    return "|".join(f"{g.get('index')}:{g.get('uuid') or g.get('name')}:{g.get('driver_version') or ''}" for g in gpus)
def _supported_clocks_enabled():
    """Agent flag GPU_SUPPORTED_CLOCKS ( default ON - set GPU_SUPPORTED_CLOCKS=0 in rigcontrol-agent.conf to turn off )"""
    v = (_read_agent_conf_val("GPU_SUPPORTED_CLOCKS") or os.environ.get("GPU_SUPPORTED_CLOCKS", "")).strip().strip("\"'").lower()
    return v not in ("0", "false", "no", "off")
def _supported_clocks_valid(sc):
    """A saved / read entry only counts when it holds real clock data ( an empty 'memory' list from an old cache or a failed read does not )"""
    if not isinstance(sc, dict):
        return False
    if any(isinstance(m, dict) and m.get("graphics") for m in (sc.get("memory") or [])):
        return True
    if sc.get("sclk") or sc.get("mclk"):
        return True
    return bool(sc.get("max_graphics_mhz") or sc.get("max_memory_mhz"))
def attach_supported_clocks(gpus, allow_smi=True):
    """One-off per GPU set / driver: supported clocks are read once, saved to GPU_SUPPORTED_CLOCKS_PATH and then added to every telemetry send ( g['supported_clocks'] ). GPUs without valid data are read again ( at most every GPU_SUPPORTED_CLOCKS_RETRY_SECONDS )"""
    if not gpus or gpu_type not in ("NVIDIA", "AMD") or not _supported_clocks_enabled():
        return
    key = _supported_clocks_key(gpus)
    c = _gpu_supported_clocks
    if c["key"] != key:
        c["key"] = key
        c["by_index"] = {}
        c["next_try"] = 0.0
        try:
            with open(GPU_SUPPORTED_CLOCKS_PATH) as f:
                saved = json.load(f)
            if saved.get("key") == key and isinstance(saved.get("gpus"), dict):
                c["by_index"] = {int(k): v for k, v in saved["gpus"].items() if _supported_clocks_valid(v)}
        except (OSError, ValueError):
            pass
    missing = [g.get("index") for g in gpus if isinstance(g.get("index"), int) and g.get("index") not in c["by_index"]]
    if missing and allow_smi and time.time() >= c["next_try"]:
        try:
            if gpu_type == "NVIDIA":
                idxs = [g.get("index") for g in gpus if g.get("index") in missing and not _is_blackwell_gpu(g)]
                bw_idxs = [g.get("index") for g in gpus if g.get("index") in missing and _is_blackwell_gpu(g)]
                got = {}
                if _gpu_tool_allowed("nvidia-smi"):
                    if idxs:
                        got.update(_collect_nvidia_supported_clocks(idxs))
                    if bw_idxs:
                        got.update(_collect_nvidia_max_clocks(bw_idxs))
            else:
                got = _collect_amd_supported_clocks()
        except Exception as e:
            print(f"[Telemetry] supported clocks read failed: {type(e).__name__}: {e}")
            got = {}
        got = {k: v for k, v in got.items() if _supported_clocks_valid(v)}
        if got:
            c["by_index"].update(got)
            try:
                os.makedirs(os.path.dirname(GPU_SUPPORTED_CLOCKS_PATH), exist_ok=True)
                with open(GPU_SUPPORTED_CLOCKS_PATH, "w") as f:
                    json.dump({"key": key, "gpus": {str(k): v for k, v in c["by_index"].items()}}, f)
            except OSError as e:
                print(f"[Telemetry] supported clocks cache not saved: {e}")
            print(f"[Telemetry] Supported clocks cached for {len(got)} gpu(s) ( {GPU_SUPPORTED_CLOCKS_PATH} ) - sent with every refresh")
        if any(i not in c["by_index"] for i in missing):
            c["next_try"] = time.time() + GPU_SUPPORTED_CLOCKS_RETRY_SECONDS
    for g in gpus:
        sc = c["by_index"].get(g.get("index"))
        if sc:
            g["supported_clocks"] = sc
def _osn_fill_static_from_cache(stats):
    """Always on while osn is primary (independent of OSN_ALLOW_MISSING_GPU_STATS): the start-up full"""
    gpus = stats.get("gpus") or []
    filled = 0
    for g in gpus:
        cached = _gpu_static_cache["by_uuid"].get(g.get("uuid")) or _gpu_static_cache["by_index"].get(g.get("index")) or {}
        for k, v in cached.items():
            if g.get(k) is None:
                g[k] = v
                filled += 1
    return filled
def _osn_fill_without_smi(stats):
    """OSN_ALLOW_MISSING_GPU_STATS=1 only: extra collection that never runs nvidia-smi - board_partner /"""
    gpus = stats.get("gpus") or []
    filled = 0
    for g in gpus:
        key = g.get("uuid") or g.get("index")
        nosmi = _OSN_STATIC_NO_SMI_CACHE.get(key)
        if nosmi is None and (g.get("board_partner") is None or g.get("vbios_version") is None):
            nosmi = {
                "board_partner": _board_partner_no_smi(g.get("pci_slot") or g.get("pci_bus_id"), g.get("name")),
                "vbios_version": _vbios_no_smi(g.get("pci_slot") or g.get("pci_bus_id")),
            }
            _OSN_STATIC_NO_SMI_CACHE[key] = nosmi
        for k, v in (nosmi or {}).items():
            if v and g.get(k) is None:
                g[k] = v
                filled += 1
    need = [g["index"] for g in gpus if g.get("mem_temp") is None and isinstance(g.get("index"), int)]
    if need:
        try:
            temps = _collect_gputemps_vram(need)
        except Exception:
            temps = {}
        for g in gpus:
            if g.get("mem_temp") is None and g.get("index") in temps:
                g["mem_temp"] = temps[g["index"]]
                filled += 1
    return filled
_nvml_state = {"lib": None, "tried": False, "warned": set()}
_NVML_ERR_NAMES = {1: "UNINITIALIZED", 2: "INVALID_ARGUMENT", 3: "NOT_SUPPORTED", 4: "NO_PERMISSION", 6: "NOT_FOUND", 13: "FUNCTION_NOT_FOUND", 999: "UNKNOWN"}
def _nvml_warn_once(msg):
    """Core-offset problems are logged once each (not every poll) so a missing value is explainable"""
    if msg not in _nvml_state["warned"]:
        _nvml_state["warned"].add(msg)
        print(f"[Telemetry] core offset: {msg}")
def _nvml_lib():
    """Lazily loads libnvidia-ml (NVML) once via ctypes and initialises it"""
    if _nvml_state["tried"]:
        return _nvml_state["lib"]
    _nvml_state["tried"] = True
    try:
        import ctypes
        lib = ctypes.CDLL("libnvidia-ml.so.1")
        rc = lib.nvmlInit_v2()
        if rc != 0:
            _nvml_warn_once(f"nvmlInit_v2 failed (rc={rc})")
            return None
        _nvml_state["lib"] = lib
    except Exception as e:
        _nvml_state["lib"] = None
        _nvml_warn_once(f"libnvidia-ml.so.1 load error: {e}")
    return _nvml_state["lib"]
def _nvml_core_offsets(indexes):
    """{gpu_index: core clock offset in MHz} via nvmlDeviceGetGpcClkVfOffset (the offset the driver has"""
    out = {}
    lib = _nvml_lib()
    if lib is None:
        return out
    if not hasattr(lib, "nvmlDeviceGetGpcClkVfOffset"):
        _nvml_warn_once("this NVML/driver has no nvmlDeviceGetGpcClkVfOffset")
        return out
    import ctypes
    for idx in indexes:
        try:
            handle = ctypes.c_void_p()
            rc = lib.nvmlDeviceGetHandleByIndex_v2(ctypes.c_uint(int(idx)), ctypes.byref(handle))
            if rc != 0:
                _nvml_warn_once(f"GPU {idx}: nvmlDeviceGetHandleByIndex_v2 returned {rc} ({_NVML_ERR_NAMES.get(rc, '?')})")
                continue
            off = ctypes.c_int()
            rc = lib.nvmlDeviceGetGpcClkVfOffset(handle, ctypes.byref(off))
            if rc == 0:
                out[idx] = off.value
            else:
                _nvml_warn_once(f"GPU {idx}: nvmlDeviceGetGpcClkVfOffset returned {rc} ({_NVML_ERR_NAMES.get(rc, '?')})")
        except Exception as e:
            _nvml_warn_once(f"GPU {idx}: read error {e}")
            continue
    return out
def _apply_gpu_core_offsets(gpus):
    """Adds 'coreoffset' (MHz, from NVML nvmlDeviceGetGpcClkVfOffset) to each NVIDIA GPU entry in the"""
    idxs = [g["index"] for g in gpus if isinstance(g.get("index"), int) and not g.get("stats_failed") and str(g.get("vendor", "NVIDIA")).upper() == "NVIDIA"]
    if not idxs:
        return
    offsets = _nvml_core_offsets(idxs)
    for g in gpus:
        if g.get("index") in offsets:
            g["coreoffset"] = offsets[g["index"]]
def _stats_source_summary(osn_primary, osn, stats, fill_note="", gpu_skip_reason=""):
    """One-line description of where this poll's stats came from (logged every collection)"""
    n_gpu = len(stats.get("gpus") or [])
    if gpu_skip_reason:
        gpu = f"GPU=NONE ({gpu_skip_reason})"
        sysrc = "CPU/mem=osn" if (osn_primary and osn is not None) else "CPU/mem=local (/proc)"
    elif not osn_primary:
        gpu = f"GPU=local (nvidia-smi/amd, OSN_PRIMARY=0) [{n_gpu} gpus]"
        sysrc = "CPU/mem=local (/proc)"
    elif osn is None:
        gpu = "GPU=-1 values (osn unreachable, no local GPU fallback)"
        sysrc = "CPU/mem=local (/proc, osn unreachable)"
    else:
        if osn.get("gpu_passthrough"):
            gpu = "GPU=NONE (osn reports GPU passthrough - readings stale, no fallback)"
        elif "gpus" in (osn.get("collect_failed") or []):
            gpu = "GPU=-1 values (osn GPU read failed, no fallback)"
        else:
            gpu = f"GPU=osn v{osn.get('version') or '?'} [{n_gpu} gpus]{fill_note}"
        sysrc = "CPU/mem=osn"
    return f"[Telemetry] Stats source: {gpu} | {sysrc} | miners=local API/logs | load/net/uptime/docker=local"
TELEMETRY_SHARE_PATH = "/run/rigcontrol/telemetry_share.json"
TELEMETRY_SHARE_LOCK_PATH = "/run/rigcontrol/telemetry_share.lock"
TELEMETRY_SHARE_LOCK_WAIT_SECONDS = 15
TELEMETRY_SHARE_LOCK_RETRY_SECONDS = 1.0
def _telemetry_share_seconds():
    """TELEMETRY_SHARE_SECONDS ( conf, default 5, 0 = off ): a collection newer than this is shared between the agent and the watchdog"""
    v = (_read_agent_conf_val("TELEMETRY_SHARE_SECONDS") or os.environ.get("TELEMETRY_SHARE_SECONDS", "")).strip().strip("\"'")
    try:
        return max(0, int(float(v))) if v else 5
    except ValueError:
        return 5
def _telemetry_share_read(max_age, want):
    try:
        with open(TELEMETRY_SHARE_PATH) as f:
            rec = json.load(f)
        if time.time() - float(rec["ts"]) < max_age and set(rec["groups"]) == want:
            return rec["stats"], time.time() - float(rec["ts"]), rec.get("pid")
    except Exception:
        pass
    return None, 0.0, None
def collect_full_stats(visible_groups=None):
    """Agent and watchdog are separate processes that both collect: one lock file makes only one of them run the GPU tools,
    docker and miner API reads at a time, and a collection newer than TELEMETRY_SHARE_SECONDS with the same groups is reused"""
    share = _telemetry_share_seconds()
    if share <= 0:
        return _collect_full_stats(visible_groups)
    want = set(ALL_TELEMETRY_GROUPS) if visible_groups is None else (set(visible_groups) & ALL_TELEMETRY_GROUPS)
    try:
        import fcntl
        os.makedirs(os.path.dirname(TELEMETRY_SHARE_LOCK_PATH), exist_ok=True)
        lock = open(TELEMETRY_SHARE_LOCK_PATH, "a")
    except Exception:
        return _collect_full_stats(visible_groups)
    got = False
    try:
        deadline = time.time() + TELEMETRY_SHARE_LOCK_WAIT_SECONDS
        while True:
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                got = True
                break
            except OSError:
                if time.time() > deadline:
                    break
                time.sleep(TELEMETRY_SHARE_LOCK_RETRY_SECONDS)
        if not got:
            print(f"[Telemetry] share: lock busy for {TELEMETRY_SHARE_LOCK_WAIT_SECONDS}s - collecting without it, not shared")
            return _collect_full_stats(visible_groups)
        cached, age, by_pid = _telemetry_share_read(share, want)
        if cached is not None:
            print(f"[Telemetry] share: using the shared collection ( {age:.1f}s old, collected by pid {by_pid}, nothing collected here )")
            return cached
        stats = _collect_full_stats(visible_groups)
        try:
            tmp = TELEMETRY_SHARE_PATH + f".{os.getpid()}.tmp"
            with open(tmp, "w") as f:
                json.dump({"ts": time.time(), "groups": sorted(want), "pid": os.getpid(), "stats": stats}, f)
            os.replace(tmp, TELEMETRY_SHARE_PATH)
            print(f"[Telemetry] share: collected here and wrote the shared collection ( pid {os.getpid()}, reused for {share}s )")
        except Exception as e:
            print(f"[Telemetry] share: collected here, could not write the shared collection: {e}")
        return stats
    finally:
        if got:
            try:
                fcntl.flock(lock, fcntl.LOCK_UN)
            except Exception:
                pass
        lock.close()
def _collect_full_stats(visible_groups=None):
    global gpu_present, gpu_type
    if visible_groups is None:
        active_groups = set(ALL_TELEMETRY_GROUPS)
        requested_label = "ALL (no filter)"
    else:
        active_groups = set(visible_groups) & ALL_TELEMETRY_GROUPS
        requested_label = sorted(active_groups) if active_groups else "NONE"
    telemetry_filtered = active_groups != set(ALL_TELEMETRY_GROUPS)
    stats = {
        "rig":                   RIG_NAME,
        "timestamp":             int(time.time()),
        "exclude_from_totals":   EXCLUDE_FROM_TOTALS,
        "telemetry_filtered":    telemetry_filtered,
        "cpu_temp":              collect_cpu_temp() if "cpu_temp" in active_groups else None,
        "cpu_usage":             collect_cpu_usage() if "cpu_usage" in active_groups else None,
        "load":                  collect_load() if "load" in active_groups else None,
        "memory":                collect_memory() if "memory" in active_groups else None,
        "system_uptime_seconds": collect_system_uptime() if "uptime" in active_groups else None,
        "network":               collect_network() if "network" in active_groups else None,
        "lan_ip":                collect_lan_ip(),
        "cpu_info":              collect_cpu_info(),
    }
    _local_pt = _gpu_passthrough_local()
    _osn = None
    try:
        _osn = collect_osn()
    except Exception as e:
        print(f"[Telemetry] osn collection failed: {e}")
    _gpu_passthrough = bool(_local_pt) or bool(_osn and _osn.get("gpu_passthrough"))
    _osn_primary = _osn_primary_enabled()
    _osn_src = _osn if _osn_primary else None
    _docker_gpu_skip = False
    if "gpu" in active_groups and not _gpu_passthrough and _docker_skip_gpu_enabled():
        try:
            _docker_gpu_skip = bool(docker_containers_running() and not _docker_known_miner_running())
        except Exception:
            _docker_gpu_skip = False
    _block_hit = ""
    if "gpu" in active_groups and not _gpu_passthrough:
        try:
            _block_hit = _block_list_match()
        except Exception:
            _block_hit = ""
    _gpu_skip_reason = ""
    if _local_pt:
        _gpu_skip_reason = f"GPU passthrough: {', '.join(_local_pt)} bound to vfio-pci (local check) - no GPU stats collected at all"
    elif _gpu_passthrough:
        _gpu_skip_reason = "osn reports GPU passthrough - no GPU stats collected at all"
    elif _block_hit:
        _gpu_skip_reason = f"docker container {_block_hit} - GPU stats always skipped"
    elif _docker_gpu_skip:
        _gpu_skip_reason = "docker container running that isn't a known miner - GPU stats skipped"
    _gpu_blocked = bool(_gpu_skip_reason)
    if not _gpu_blocked:
        try:
            _ensure_gpu_static_cache()
        except Exception as e:
            print(f"[Telemetry] static GPU cache start-up read failed: {e}")
    if "gpu" in active_groups:
        skip_gpu = _gpu_blocked or _osn_primary
        stats["gpus"] = collect_gpu_stats(skip=skip_gpu)
        if _gpu_passthrough or _block_hit:
            stats["gpus"] = _gpu_passthrough_zeros(_gpu_skip_reason, _local_pt)
        stats["gpu_present"] = gpu_present
        stats["gpu_stats_skipped"] = skip_gpu
        stats["gpu_count"] = len(stats["gpus"]) if stats["gpus"] else _last_gpu_count
    else:
        stats["gpus"] = []
        stats["gpu_present"] = gpu_present
        stats["gpu_stats_skipped"] = True
        stats["gpu_count"] = _last_gpu_count
    if "miner" in active_groups:
        detected_miners = detect_running_miners()
        stats["detected_miners"] = detected_miners
        stats.update(collect_miner_stats_based_on_processes())
        print("\n" + "=" * 60)
        print("CURRENT MINER HASHRATES:")
        print("=" * 60)
        print(f"Detected miner processes: {detected_miners or '(none)'}")
        for key, miner_data in stats.items():
            if key.startswith("miner_") and isinstance(miner_data, dict):
                if miner_data.get("status") == "ok":
                    miner_name = miner_data.get("miner", key[6:])
                    for algo in miner_data.get("algorithms", []):
                        hr = algo.get("hashrate_hs", 0)
                        if hr and hr > 0:
                            print(f"{miner_name.upper()}: {hr:,.0f} H/s - {algo.get('algorithm', 'Unknown')} (miner_version={miner_data.get('miner_version', 'unknown')!r})")
                else:
                    print(f"{key[6:].upper()}: status={miner_data.get('status')} - {miner_data.get('error', miner_data.get('reason', ''))}")
        print("=" * 60)
    else:
        stats["detected_miners"] = []
    stats.update({
        "docker": collect_docker_containers() if "docker" in active_groups else [],
    })
    try:
        if _osn_src is not None:
            _apply_osn_stats(stats, _osn_src, (active_groups - {"gpu"}) if _gpu_blocked else active_groups)
    except Exception as e:
        print(f"[Telemetry] osn apply failed: {e}")
    try:
        if not _gpu_blocked:
            attach_supported_clocks(stats.get("gpus"), allow_smi=not _osn_primary)
    except Exception as e:
        print(f"[Telemetry] supported clocks failed: {e}")
    if _osn is not None:
        stats["osn_activity"] = _osn.get("activity", 0)
    if _osn is not None:
        stats["osn_info"] = {
            "version": _osn.get("version"), "os": _osn.get("os"), "arch": _osn.get("arch"),
            "virt": _osn.get("virt"), "gpu_vendor": _osn.get("gpu_vendor"),
            "gpu_driver": _osn.get("driver"), "cuda": _osn.get("cuda"),
        }
    try:
        stats["host_info"] = collect_host_info(allow_smi=not _gpu_blocked and not _osn_primary)
    except Exception as e:
        print(f"[Telemetry] host info failed: {e}")
    stats["cpu_service"] = with_mc_mode(collect_service_uptime(CPU_SERVICE_NAME), "cpu") if "cpu_service" in active_groups else None
    stats["gpu_service"] = with_mc_mode(collect_service_uptime(GPU_SERVICE_NAME), "gpu") if "gpu_service" in active_groups else None
    stats["aux_service"] = with_mc_mode(collect_service_uptime(AUX_SERVICE_NAME), "aux") if "aux_service" in active_groups else None
    stats["watchdog_service"] = collect_watchdog_service(WATCHDOG_SERVICE_NAME) if "watchdog_service" in active_groups else None
    try:
        stats["flightsheets"] = collect_active_flightsheets()
    except Exception:
        stats["flightsheets"] = {}
    try:
        stats["overclocking"] = collect_active_overclocking()
    except Exception:
        stats["overclocking"] = None
    _fill_note = ""
    try:
        if _osn_primary and _osn and not _gpu_blocked and _osn.get("gpus") and "gpu" in active_groups:
            _n_static = _osn_fill_static_from_cache(stats)
            _fill_note = f" +{_n_static} static values from start-up cache"
            if _osn_allow_missing_gpu_stats():
                _n = _osn_fill_without_smi(stats)
                _fill_note += f" +{_n} live/no-smi values (gputemps/lspci/proc)"
    except Exception as e:
        print(f"[Telemetry] osn missing-field fill failed: {e}")
    if "gpu" in active_groups and not _gpu_blocked and _osn_primary and not stats.get("gpus"):
        _ph = _gpu_failure_placeholders("osn unreachable" if _osn is None else "osn GPU read failed")
        if _ph:
            stats["gpus"] = _ph
            stats["gpu_count"] = len(_ph)
            stats["gpu_stats_skipped"] = False
    if "gpu" in active_groups and not _gpu_blocked and stats.get("gpus"):
        try:
            _apply_gpu_core_offsets(stats["gpus"])
        except Exception as e:
            print(f"[Telemetry] core offset read failed: {e}")
    print(_stats_source_summary(_osn_primary, _osn, stats, _fill_note, _gpu_skip_reason))
    print(f"[Telemetry] Requested groups: {requested_label} | Collected: {sorted(active_groups) if active_groups else 'NONE'}")
    return stats
EOF
sudo tee /usr/local/bin/rigcontrol_cmd.sh.new > /dev/null <<'EOF'
#!/bin/bash
set -e
{
LOG="/var/lib/rigcontrol/rigcontrol_cmd.log"
mkdir -p "$(dirname "$LOG")" 2>/dev/null || true
GPU_SERVICE="${GPU_SERVICE_NAME:-miner-control_gpu.service}"
CPU_SERVICE="${CPU_SERVICE_NAME:-miner-control_cpu.service}"
AUX_SERVICE="${AUX_SERVICE_NAME:-miner-control_aux.service}"
WATCHDOG_SERVICE="${WATCHDOG_SERVICE_NAME:-rigcontrol_watchdog.service}"
rc_miner_api_fetch() {
    local prefix="$1"
    local method_var="${prefix}_API_METHOD"
    local url_var="${prefix}_API_URL"
    local urlfb_var="${prefix}_API_URL_FALLBACK"
    local tcphost_var="${prefix}_API_TCP_HOST"
    local tcpport_var="${prefix}_API_TCP_PORT"
    local tcppayload_var="${prefix}_API_TCP_PAYLOAD"
    local miner_var="${prefix}_API_MINER"
    local reason_var="${prefix}_API_REASON"
    local method="${!method_var:-}"
    local url="${!url_var:-}"
    local url_fb="${!urlfb_var:-}"
    local tcp_host="${!tcphost_var:-}"
    local tcp_port="${!tcpport_var:-}"
    local tcp_payload="${!tcppayload_var:-}"
    local miner="${!miner_var:-}"
    local reason="${!reason_var:-}"
    if [[ "$method" != "http" && "$method" != "tcp" ]]; then
        echo "No active miner API available for $prefix."
        [[ -n "$reason" ]] && echo "$reason"
        return 1
    fi
    [[ -n "$miner" ]] && echo "[$prefix] miner: $miner"
    local body=""
    if [[ "$method" == "tcp" ]]; then
        body=$(timeout 4 bash -c '
            exec 3<>"/dev/tcp/'"$tcp_host"'/'"$tcp_port"'" || exit 1
            printf "%s" "$1" >&3
            cat <&3
        ' _ "$tcp_payload" 2>/dev/null) || true
    else
        body=$(curl -s -m 4 "$url" 2>/dev/null) || true
        if [[ -z "$body" && -n "$url_fb" ]]; then
            body=$(curl -s -m 4 "$url_fb" 2>/dev/null) || true
        fi
    fi
    if [[ -z "$body" ]]; then
        echo "No response from the miner's API."
        return 1
    fi
    if command -v jq >/dev/null 2>&1 && echo "$body" | jq . >/dev/null 2>&1; then
        echo "$body" | jq .
    elif command -v python3 >/dev/null 2>&1 && echo "$body" | python3 -m json.tool >/dev/null 2>&1; then
        echo "$body" | python3 -m json.tool
    else
        echo "$body"
    fi
}
RAW_CMD="$(cat)"
if [[ -z "$RAW_CMD" ]]; then
    echo "No command received"
    exit 1
fi
echo "==================================================" >> "$LOG"
echo "$(date '+%Y-%m-%d %H:%M:%S')" >> "$LOG"
echo "$RAW_CMD" >> "$LOG"
FIRST_LINE="$(echo "$RAW_CMD" | head -n1)"
CMD="$(echo "$FIRST_LINE" | awk '{print $1}')"
ARG="$(echo "$FIRST_LINE" | cut -d' ' -f2-)"
case "$CMD" in
    gpu.start)
        systemctl start "$GPU_SERVICE"
        echo "Started $GPU_SERVICE"
        ;;
    gpu.stop)
        systemctl stop "$GPU_SERVICE"
        echo "Stopped $GPU_SERVICE"
        ;;
    gpu.restart)
        systemctl restart "$GPU_SERVICE"
        echo "Restarted $GPU_SERVICE"
        ;;
    cpu.start)
        systemctl start "$CPU_SERVICE"
        echo "Started $CPU_SERVICE"
        ;;
    cpu.stop)
        systemctl stop "$CPU_SERVICE"
        echo "Stopped $CPU_SERVICE"
        ;;
    cpu.restart)
        systemctl restart "$CPU_SERVICE"
        echo "Restarted $CPU_SERVICE"
        ;;
    aux.start)
        systemctl start "$AUX_SERVICE"
        echo "Started $AUX_SERVICE"
        ;;
    aux.stop)
        systemctl stop "$AUX_SERVICE"
        echo "Stopped $AUX_SERVICE"
        ;;
    aux.restart)
        systemctl restart "$AUX_SERVICE"
        echo "Restarted $AUX_SERVICE"
        ;;
    watchdog.start)
        systemctl enable "$WATCHDOG_SERVICE"
        systemctl start "$WATCHDOG_SERVICE"
        echo "Enabled + started $WATCHDOG_SERVICE"
        ;;
    watchdog.stop)
        systemctl disable "$WATCHDOG_SERVICE"
        systemctl stop "$WATCHDOG_SERVICE"
        echo "Disabled + stopped $WATCHDOG_SERVICE"
        ;;
    watchdog.restart)
        systemctl restart "$WATCHDOG_SERVICE"
        echo "Restarted $WATCHDOG_SERVICE"
        ;;
    cpu.api)
        rc_miner_api_fetch CPU
        ;;
    gpu.api)
        rc_miner_api_fetch GPU
        ;;
    aux.api)
        rc_miner_api_fetch AUX
        ;;
    mode.set)
        MODE="$(echo "$ARG" | tr '[:lower:]' '[:upper:]')"
        systemctl stop "$CPU_SERVICE" "$GPU_SERVICE"
        systemctl disable "$CPU_SERVICE" "$GPU_SERVICE"
        if [[ "$MODE" == "CPU" ]]; then
            systemctl enable "$CPU_SERVICE"
            systemctl start "$CPU_SERVICE"
            echo "Mode changed -> CPU"
        elif [[ "$MODE" == "GPU" ]]; then
            systemctl enable "$GPU_SERVICE"
            systemctl start "$GPU_SERVICE"
            echo "Mode changed -> GPU"
        else
            echo "Invalid mode: $ARG"
            exit 1
        fi
        ;;
    reboot)
        echo "Rebooting system..."
        shutdown -r now
        ;;
    shutdown)
        echo "Shutting down system..."
        shutdown now
        ;;
    *)
        echo "[RAW EXECUTION]"
        bash <<< "$RAW_CMD"
        ;;
esac
exit $?
}
EOF
sudo chmod +x /usr/local/bin/rigcontrol_cmd.sh.new
sudo mv -f /usr/local/bin/rigcontrol_cmd.sh.new /usr/local/bin/rigcontrol_cmd.sh
sudo tee /usr/local/bin/rigcontrol_agent.py > /dev/null <<'EOF'
import rigcontrol_telemetry as telemetry
import asyncio
import json
import socket
import sqlite3
import subprocess
import time
import urllib.request
import os
import datetime
import ssl
from aiomqtt import Client, MqttError, TLSParameters
BROKER_HOST = "127.0.0.1"
BROKER_PORT = 8883
BROKER_USER = None
BROKER_PASS = None
CMD_SCRIPT = "/usr/local/bin/rigcontrol_cmd.sh"
STATS_DB_PATH = "/var/lib/rigcontrol/rigcontrol_stats.db"
os.makedirs(os.path.dirname(STATS_DB_PATH), exist_ok=True)
STATS_DB_ENABLED = True
STATS_DB_MAX_HISTORY_DAYS = 7
STATS_DB_INTERVAL_SECONDS = 30
MIN_TELEMETRY_PULL_INTERVAL_SECONDS = 5
def log(msg):
    msg = __import__("re").sub(r'("sig"\s*:\s*")[^"]*"', r'\1***"', str(msg))
    print(f"[RigControl] {msg}", flush=True)
def load_broker_config():
    path = "/etc/rigcontrol/rigcontrol-agent.conf"
    cfg = {}
    if not os.path.isfile(path):
        return cfg
    try:
        with open(path, "r") as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                if "=" in line:
                    k, v = line.split("=", 1)
                    v = v.strip()
                    if len(v) >= 2 and v[0] == v[-1] and v[0] in ('"', "'"):
                        v = v[1:-1]
                    cfg[k.strip().upper()] = v
    except Exception as e:
        log(f"Config load error: {e}")
    return cfg
cfg = load_broker_config()
USE_AWS = "AWS_MQTT_HOST" in cfg
MQTT_TLS = True
MQTT_CA_FILE = ""
MQTT_CLIENT_CERT = ""
MQTT_CLIENT_KEY = ""
MQTT_TLS_INSECURE = False
if USE_AWS:
    BROKER_HOST = cfg["AWS_MQTT_HOST"]
    BROKER_PORT = int(cfg.get("AWS_MQTT_PORT", 8883))
    AWS_CERT = cfg["AWS_MQTT_CERT"]
    AWS_KEY  = cfg["AWS_MQTT_KEY"]
    AWS_CA   = cfg["AWS_MQTT_CA"]
    log("[Config] MQTT Mode = AWS IoT Core")
    log(f"[Config] Endpoint = {BROKER_HOST}:{BROKER_PORT}")
else:
    BROKER_HOST = cfg.get("BROKER_HOST", BROKER_HOST)
    BROKER_PORT = int(cfg.get("BROKER_PORT", BROKER_PORT))
    BROKER_USER = cfg.get("BROKER_USER")
    BROKER_PASS = cfg.get("BROKER_PASS")
    log("[Config] MQTT Mode = LOCAL")
    log(f"[Config] Broker = {BROKER_HOST}:{BROKER_PORT}")
    MQTT_TLS = cfg.get("MQTT_TLS", "1").strip().lower() in ("1", "true", "yes", "on")
    MQTT_CA_FILE = cfg.get("MQTT_CA_FILE", "").strip()
    if not MQTT_CA_FILE and os.path.isfile("/etc/rigcontrol/ca.crt"):
        MQTT_CA_FILE = "/etc/rigcontrol/ca.crt"
    MQTT_CLIENT_CERT = cfg.get("MQTT_CLIENT_CERT", "").strip()
    MQTT_CLIENT_KEY = cfg.get("MQTT_CLIENT_KEY", "").strip()
    MQTT_TLS_INSECURE = cfg.get("MQTT_TLS_INSECURE", "0").strip().lower() in ("1", "true", "yes", "on")
    if MQTT_TLS:
        log(f"[Config] MQTT TLS = ON (ca={MQTT_CA_FILE or 'system'}, verify={'off' if MQTT_TLS_INSECURE else 'on'})")
telemetry.OVERRIDE_LIST = [
    s.strip().lower()
    for s in cfg.get("OVERRIDE_LIST", "").split(",")
    if s.strip()
]
if telemetry.OVERRIDE_LIST:
    log(f"[Config] OVERRIDE_LIST = {telemetry.OVERRIDE_LIST}")
def _read_conf_key(path, *keys, gpu_id="0"):
    """Reads a KEY GPU_ID 'value' row from rig-gpu.conf/rig-cpu.conf's 3-column format (or a 2-column KEY"""
    if not os.path.isfile(path):
        return ""
    def _strip_quotes(v):
        v = v.strip()
        if len(v) >= 2 and v[0] == v[-1] and v[0] in ('"', "'"):
            v = v[1:-1]
        return v
    try:
        rows = {}
        with open(path, "r") as f:
            for line in f:
                stripped = line.strip()
                if not stripped or stripped.startswith("#"):
                    continue
                parts = line.split(None, 2)
                if len(parts) < 2:
                    continue
                file_key = parts[0]
                if len(parts) == 2:
                    rows.setdefault(file_key, {})["ALL"] = _strip_quotes(parts[1])
                else:
                    file_gpu = parts[1]
                    value = _strip_quotes(parts[2])
                    rows.setdefault(file_key, {})[file_gpu] = value
        for key in keys:
            entry = rows.get(key, {})
            val = entry.get(gpu_id)
            if not val:
                val = entry.get("ALL")
            if val:
                return val
    except Exception as e:
        log(f"[Config] Error reading {path}: {e}")
    return ""
def _read_conf_key_json(path, *keys):
    """JSON counterpart to _read_conf_key() for rigs with only rig-gpu.json/rig-cpu.json, mirroring"""
    if not os.path.isfile(path):
        return ""
    try:
        with open(path, "r") as f:
            data = json.load(f)
        items = data.get("items") or []
        if not items:
            return ""
        it = items[0]
        miner = (it.get("miner") or "").strip()
        miner_alt = (it.get("miner_alt") or "").strip()
        mc = it.get("miner_config") or {}
        mc_miner = (mc.get("miner") or "").strip()
        is_custom = miner.lower() == "custom"
        resolved = {
            "CUSTOM_MINER": (miner_alt or mc_miner) if is_custom else "",
            "MINER": "" if is_custom else (miner_alt or miner),
        }
        for key in keys:
            val = resolved.get(key, "")
            if val:
                return val
    except Exception as e:
        log(f"[Config] Error reading {path}: {e}")
    return ""
_custom_miner_slots = {"cpu": "", "gpu": "", "aux": ""}
_custom_miner_conf_paths = {"cpu": "", "gpu": "", "aux": ""}
def resolve_custom_miner():
    """Re-resolves the custom-miner slot/name/env vars for ALL THREE slots (cpu/gpu/aux) independently -"""
    global _custom_miner_slots, _custom_miner_conf_paths
    for _slot_name, _rig_conf_path in (
        ("gpu", "/etc/rigcontrol/rig-gpu.conf"),
        ("cpu", "/etc/rigcontrol/rig-cpu.conf"),
        ("aux", "/etc/rigcontrol/rig-aux.conf"),
    ):
        _override_bin = cfg.get(f"CUSTOM_MINER_BIN_{_slot_name.upper()}", "").strip()
        if _override_bin:
            _resolved_name = os.path.basename(_override_bin.rstrip("/"))
            _rig_conf_path = ""
        else:
            _rig_json_path = _rig_conf_path[:-len(".conf")] + ".json"
            _resolved_name = _read_conf_key_json(_rig_json_path, "CUSTOM_MINER", "MINER")
            if _resolved_name:
                _rig_conf_path = _rig_json_path
            else:
                _resolved_name = _read_conf_key(_rig_conf_path, "CUSTOM_MINER", "MINER")
        if not _resolved_name:
            telemetry.set_custom_miner_process_name(_slot_name, "")
            _custom_miner_slots[_slot_name] = ""
            _custom_miner_conf_paths[_slot_name] = ""
            continue
        _resolved_lower = _resolved_name.strip().lower()
        _already_known = (
            _resolved_lower in telemetry._BUILTIN_MINER_PROCESS_MAP
            or _resolved_lower in set(telemetry._BUILTIN_MINER_PROCESS_MAP.values())
        )
        if _already_known:
            _source_desc = f"CUSTOM_MINER_BIN_{_slot_name.upper()} basename" if _override_bin else str(_rig_conf_path)
            log(f"[Config] {_source_desc} MINER='{_resolved_name}' already has a known collector - not treating as custom")
            telemetry.set_custom_miner_process_name(_slot_name, "")
            _custom_miner_slots[_slot_name] = ""
            _custom_miner_conf_paths[_slot_name] = ""
            continue
        telemetry.set_custom_miner_process_name(_slot_name, _resolved_name)
        _custom_miner_slots[_slot_name] = _resolved_name
        _custom_miner_conf_paths[_slot_name] = _rig_conf_path
        if _override_bin:
            log(f"[Config] CUSTOM_MINER_PROCESS_NAME (manual, from CUSTOM_MINER_BIN_{_slot_name.upper()} basename, conf/json skipped) = {_resolved_name}")
        else:
            log(f"[Config] CUSTOM_MINER_PROCESS_NAME (auto-detected from {_rig_conf_path}) = {_resolved_name}")
        _miner_key = telemetry._sanitize_miner_key(_resolved_name)
        for _cfg_key, _cfg_val in cfg.items():
            if _cfg_key.startswith(f"{_miner_key}_") and _cfg_val.strip():
                os.environ[_cfg_key] = _cfg_val.strip()
                log(f"[Config] {_cfg_key} (rigcontrol-agent.conf) = {_cfg_val.strip()}")
        _custom_bin_override = cfg.get(f"CUSTOM_MINER_BIN_{_slot_name.upper()}", "").strip()
        if _custom_bin_override and f"{_miner_key}_BIN" not in os.environ:
            os.environ[f"{_miner_key}_BIN"] = _custom_bin_override
            log(f"[Config] {_miner_key}_BIN (from CUSTOM_MINER_BIN_{_slot_name.upper()}) = {_custom_bin_override}")
        if f"{_miner_key}_LOG_PATH" not in os.environ:
            os.environ[f"{_miner_key}_LOG_PATH"] = f"/run/rigcontrol/{_slot_name}_miner.log"
            log(f"[Config] {_miner_key}_LOG_PATH (auto-derived from {_slot_name} slot) = {os.environ[f'{_miner_key}_LOG_PATH']}")
resolve_custom_miner()
STATS_DB_ENABLED = cfg.get("STATS_DB_ENABLED", "true").strip().lower() not in ("false", "0", "no", "off")
try:
    STATS_DB_MAX_HISTORY_DAYS = int(cfg.get("STATS_DB_MAX_HISTORY_DAYS", STATS_DB_MAX_HISTORY_DAYS))
except (TypeError, ValueError):
    STATS_DB_MAX_HISTORY_DAYS = 7
try:
    STATS_DB_INTERVAL_SECONDS = int(cfg.get("STATS_DB_INTERVAL_SECONDS", STATS_DB_INTERVAL_SECONDS))
    if STATS_DB_INTERVAL_SECONDS < 5:
        STATS_DB_INTERVAL_SECONDS = 5
except (TypeError, ValueError):
    STATS_DB_INTERVAL_SECONDS = 30
try:
    MIN_TELEMETRY_PULL_INTERVAL_SECONDS = int(cfg.get("MIN_TELEMETRY_PULL_INTERVAL_SECONDS", MIN_TELEMETRY_PULL_INTERVAL_SECONDS))
    if MIN_TELEMETRY_PULL_INTERVAL_SECONDS < 0:
        MIN_TELEMETRY_PULL_INTERVAL_SECONDS = 0
except (TypeError, ValueError):
    MIN_TELEMETRY_PULL_INTERVAL_SECONDS = 5
log(f"[Config] Local stats DB enabled = {STATS_DB_ENABLED}")
log(f"[Config] Local stats DB max history days = {STATS_DB_MAX_HISTORY_DAYS}")
log(f"[Config] Local stats DB periodic save interval = {STATS_DB_INTERVAL_SECONDS}s")
log(f"[Config] Minimum telemetry pull interval = {MIN_TELEMETRY_PULL_INTERVAL_SECONDS}s")
CPU_SERVICE_NAME = cfg.get("CPU_SERVICE_NAME", "").strip() or "miner-control_cpu.service"
GPU_SERVICE_NAME = cfg.get("GPU_SERVICE_NAME", "").strip() or "miner-control_gpu.service"
WATCHDOG_SERVICE_NAME = cfg.get("WATCHDOG_SERVICE_NAME", "").strip() or "rigcontrol_watchdog.service"
AUX_SERVICE_NAME = cfg.get("AUX_SERVICE_NAME", "").strip() or "miner-control_aux.service"
log(f"[Config] CPU_SERVICE_NAME = {CPU_SERVICE_NAME}")
log(f"[Config] GPU_SERVICE_NAME = {GPU_SERVICE_NAME}")
log(f"[Config] WATCHDOG_SERVICE_NAME = {WATCHDOG_SERVICE_NAME}")
log(f"[Config] AUX_SERVICE_NAME = {AUX_SERVICE_NAME}")
telemetry.CPU_SERVICE_NAME = CPU_SERVICE_NAME
telemetry.GPU_SERVICE_NAME = GPU_SERVICE_NAME
telemetry.WATCHDOG_SERVICE_NAME = WATCHDOG_SERVICE_NAME
telemetry.AUX_SERVICE_NAME = AUX_SERVICE_NAME
TOPIC_PREFIX = "rigcontrol"
RIG_NAME = socket.gethostname()
STATUS_TOPIC = f"{TOPIC_PREFIX}/{RIG_NAME}/status"
CMD_TOPIC_DIRECT = f"{TOPIC_PREFIX}/{RIG_NAME}/cmd"
CMD_TOPIC_ALL = f"{TOPIC_PREFIX}/all/cmd"
CHECK_TOPIC_DIRECT = f"{TOPIC_PREFIX}/{RIG_NAME}/check"
CHECK_TOPIC_ALL = f"{TOPIC_PREFIX}/all/check"
SERVER_TOPIC_DIRECT = f"{TOPIC_PREFIX}/{RIG_NAME}/server"
STATS_REQUEST_TOPIC_DIRECT = f"{TOPIC_PREFIX}/{RIG_NAME}/stats_request"
STATS_RESPONSE_TOPIC = f"{TOPIC_PREFIX}/{RIG_NAME}/stats_response"
RESP_TOPIC   = f"{TOPIC_PREFIX}/{RIG_NAME}/cmd_response"
ACK_TOPIC = f"{TOPIC_PREFIX}/{RIG_NAME}/cmd_ack"
def run(cmd):
    proc = subprocess.run(cmd, shell=True, text=True,
                          stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE)
    return proc.returncode, proc.stdout.strip(), proc.stderr.strip()
_stats_db_last_cleanup = 0.0
_stats_db_last_save = 0.0
_last_telemetry_pull_ts = 0.0
_telemetry_pull_in_progress = False
def _stats_db_connect():
    conn = sqlite3.connect(STATS_DB_PATH)
    conn.execute('''
        CREATE TABLE IF NOT EXISTS rig_telemetry (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            timestamp DATETIME DEFAULT CURRENT_TIMESTAMP,
            telemetry_data TEXT NOT NULL
        )
    ''')
    conn.execute('CREATE INDEX IF NOT EXISTS idx_telemetry_timestamp ON rig_telemetry(timestamp DESC)')
    return conn
def _stats_db_cleanup(conn, days_to_keep):
    cursor = conn.cursor()
    cursor.execute(
        "DELETE FROM rig_telemetry WHERE timestamp < datetime('now', ?)",
        (f'-{days_to_keep} days',)
    )
    deleted = cursor.rowcount
    conn.commit()
    if deleted:
        log(f"[StatsDB] Cleanup: removed {deleted} entries older than {days_to_keep} days")
def save_stats_locally(payload):
    """Writes one telemetry snapshot to the local SQLite history and prunes rows past the retention window"""
    global _stats_db_last_cleanup, _stats_db_last_save
    try:
        conn = _stats_db_connect()
        try:
            conn.execute(
                "INSERT INTO rig_telemetry (telemetry_data) VALUES (?)",
                (json.dumps(payload),)
            )
            conn.commit()
            now = time.time()
            _stats_db_last_save = now
            if now - _stats_db_last_cleanup > 86400:
                _stats_db_cleanup(conn, STATS_DB_MAX_HISTORY_DAYS)
                _stats_db_last_cleanup = now
        finally:
            conn.close()
    except Exception as e:
        log(f"[StatsDB] Error saving local telemetry: {e}")
def _iso_to_sqlite_utc(iso_str):
    """Converts an ISO 8601 timestamp to the UTC 'YYYY-MM-DD HH:MM:SS' format SQLite writes into"""
    s = iso_str.strip()
    if s.endswith("Z"):
        s = s[:-1] + "+00:00"
    dt = datetime.datetime.fromisoformat(s)
    if dt.tzinfo is not None:
        dt = dt.astimezone(datetime.timezone.utc).replace(tzinfo=None)
    return dt.strftime("%Y-%m-%d %H:%M:%S")
def query_stats_history(days, limit=None, start_date=None):
    """Reads back locally-stored telemetry oldest first, either the last N days or a fixed window starting"""
    conn = _stats_db_connect()
    try:
        cursor = conn.cursor()
        start_sql = None
        if start_date:
            try:
                start_sql = _iso_to_sqlite_utc(start_date)
            except (ValueError, TypeError) as e:
                log(f"[StatsDB] Ignoring unparseable start_date {start_date!r}: {e}")
        if start_sql:
            query = (
                "SELECT timestamp, telemetry_data FROM rig_telemetry "
                "WHERE timestamp >= ? AND timestamp < datetime(?, ?) "
                "ORDER BY timestamp ASC"
            )
            cursor.execute(query, (start_sql, start_sql, f'+{days} days'))
        else:
            query = (
                "SELECT timestamp, telemetry_data FROM rig_telemetry "
                "WHERE timestamp >= datetime('now', ?) ORDER BY timestamp ASC"
            )
            cursor.execute(query, (f'-{days} days',))
        rows = cursor.fetchall()
    finally:
        conn.close()
    if limit is not None and len(rows) > limit > 0:
        n = len(rows)
        if limit == 1:
            rows = [rows[0]]
        else:
            rows = [rows[round(i * (n - 1) / (limit - 1))] for i in range(limit)]
    entries = []
    for ts, data in rows:
        try:
            entries.append({"timestamp": ts, "data": json.loads(data)})
        except Exception:
            continue
    return entries
def _conf_set_line(lines, key, value):
    """Finds KEY= in a list of conf lines and updates it in place, appending a new line if the key isn't"""
    prefix = f"{key}="
    for i, line in enumerate(lines):
        if line.strip().upper().startswith(prefix.upper()):
            lines[i] = f"{key}={value}\n"
            return lines
    lines.append(f"{key}={value}\n")
    return lines
def set_stats_config(enabled=None, max_history_days=None, interval_seconds=None):
    """Live-updates stats DB settings and persists the new values back into rigcontrol-agent.conf in a"""
    global STATS_DB_ENABLED, STATS_DB_MAX_HISTORY_DAYS, STATS_DB_INTERVAL_SECONDS
    changed_keys = {}
    if enabled is not None:
        STATS_DB_ENABLED = bool(enabled)
        log(f"[StatsDB] Local stats DB {'enabled' if STATS_DB_ENABLED else 'disabled'} via MQTT")
        changed_keys["STATS_DB_ENABLED"] = "true" if STATS_DB_ENABLED else "false"
    if max_history_days is not None:
        try:
            days = int(max_history_days)
            if days < 1:
                raise ValueError("must be >= 1")
            STATS_DB_MAX_HISTORY_DAYS = days
            log(f"[StatsDB] Max history days set to {STATS_DB_MAX_HISTORY_DAYS} via MQTT")
            changed_keys["STATS_DB_MAX_HISTORY_DAYS"] = str(STATS_DB_MAX_HISTORY_DAYS)
        except (TypeError, ValueError):
            log(f"[StatsDB] Ignoring invalid max_history_days value: {max_history_days!r}")
    if interval_seconds is not None:
        try:
            secs = int(interval_seconds)
            if secs < 5:
                raise ValueError("must be >= 5")
            STATS_DB_INTERVAL_SECONDS = secs
            log(f"[StatsDB] Periodic save interval set to {STATS_DB_INTERVAL_SECONDS}s via MQTT")
            changed_keys["STATS_DB_INTERVAL_SECONDS"] = str(STATS_DB_INTERVAL_SECONDS)
        except (TypeError, ValueError):
            log(f"[StatsDB] Ignoring invalid interval_seconds value: {interval_seconds!r}")
    if not changed_keys:
        return
    path = "/etc/rigcontrol/rigcontrol-agent.conf"
    try:
        if os.path.isfile(path):
            with open(path, "r") as f:
                lines = f.readlines()
            for key, value in changed_keys.items():
                lines = _conf_set_line(lines, key, value)
            with open(path, "w") as f:
                f.writelines(lines)
    except Exception as e:
        log(f"[StatsDB] Error persisting stats config to conf: {e}")
async def mqtt_publish_resilient(mqtt, topic, payload_str, context):
    """Wraps mqtt.publish() with one retry on a transient disconnect, logging which request failed and"""
    try:
        await mqtt.publish(topic, payload_str)
        return True
    except Exception as e:
        log(f"[MQTT] Publish failed for {context} (topic={topic}): {e} - retrying in 4s")
        await asyncio.sleep(4)
        try:
            await mqtt.publish(topic, payload_str)
            log(f"[MQTT] Retry succeeded for {context}")
            return True
        except Exception as e2:
            log(f"[MQTT] Retry failed for {context}: {e2} - giving up, response lost")
            return False
async def publish_status(mqtt, reason="periodic", visible_groups=None):
    global _last_telemetry_pull_ts, _telemetry_pull_in_progress
    if _telemetry_pull_in_progress:
        log(f"[Telemetry] Pull already in progress - skipping ({reason})")
        return
    now = time.time()
    elapsed = now - _last_telemetry_pull_ts
    if elapsed < MIN_TELEMETRY_PULL_INTERVAL_SECONDS:
        log(f"[Telemetry] Skipped ({reason}) - {elapsed:.1f}s since last pull, minimum is {MIN_TELEMETRY_PULL_INTERVAL_SECONDS}s")
        return
    _telemetry_pull_in_progress = True
    _last_telemetry_pull_ts = now
    try:
        effective_visible_groups = visible_groups
        if STATS_DB_ENABLED and (time.time() - _stats_db_last_save) >= STATS_DB_INTERVAL_SECONDS:
            effective_visible_groups = None
        try:
            await asyncio.to_thread(resolve_custom_miner)
        except Exception as e:
            log(f"[Config] custom miner re-resolve error (continuing with existing state): {e}")
        payload = await asyncio.to_thread(
            telemetry.collect_full_stats, effective_visible_groups
        )
        payload["event"] = reason
        payload["stats_db_enabled"] = STATS_DB_ENABLED
        payload["stats_db_max_history_days"] = STATS_DB_MAX_HISTORY_DAYS
        payload["stats_db_interval_seconds"] = STATS_DB_INTERVAL_SECONDS
        if STATS_DB_ENABLED and not payload.get("telemetry_filtered", False):
            asyncio.create_task(asyncio.to_thread(save_stats_locally, payload))
        status_payload_str = await asyncio.to_thread(json.dumps, payload)
        await mqtt_publish_resilient(mqtt, STATUS_TOPIC, status_payload_str, f"telemetry ({reason})")
        log(f"Telemetry sent ({reason})")
    finally:
        _telemetry_pull_in_progress = False
LAST_CMD_ID_PATH = "/var/lib/rigcontrol/last_cmd_id"
def _load_last_cmd_id():
    try:
        with open(LAST_CMD_ID_PATH) as f:
            return f.read().strip() or None
    except OSError:
        return None
def _save_last_cmd_id(value):
    try:
        os.makedirs(os.path.dirname(LAST_CMD_ID_PATH), exist_ok=True)
        with open(LAST_CMD_ID_PATH, "w") as f:
            f.write(value)
    except OSError as e:
        log(f"Could not save the last command id: {e}")
_last_cmd_id = _load_last_cmd_id()
def _cmd_id_parts(cmd_id):
    parts = str(cmd_id).split("-")
    if len(parts) == 3 and parts[1].isdigit() and parts[2].isdigit():
        return (int(parts[1]), int(parts[2]))
    return None
def check_signature(data, msg_id, body, last_id, reset_hint, expect_rig=None, quiet=False, out=None):
    """Returns (ok, reason). With COMMAND_SIGN_PUBKEY set a signed message must verify; unsigned ones are refused only when COMMAND_SIGN_REQUIRE is on"""
    settings = load_broker_config()
    pub = (settings.get("COMMAND_SIGN_PUBKEY") or "").strip()
    require = (settings.get("COMMAND_SIGN_REQUIRE") or "0").strip().lower() in ("1", "true", "yes", "on")
    sig = data.get("sig")
    if not sig:
        if require:
            return False, "unsigned message, COMMAND_SIGN_REQUIRE is on"
        if pub and not quiet:
            log(f"Unsigned message accepted: {msg_id} (COMMAND_SIGN_REQUIRE is off)")
        return True, ""
    if not pub:
        if require:
            return False, "COMMAND_SIGN_REQUIRE is on but COMMAND_SIGN_PUBKEY is not set in rigcontrol-agent.conf"
        return True, ""
    try:
        import base64
        from cryptography.exceptions import InvalidSignature
        from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
    except ImportError:
        if require:
            return False, "the python package cryptography is not installed on this worker (run the agent update)"
        log("Signature not checked: the python package cryptography is not installed (run the agent update)")
        return True, ""
    rig = data.get("rig")
    expected = expect_rig or RIG_NAME
    if rig != expected:
        return False, f"signed for {rig!r}, not for this worker" if not expect_rig else f"signed for {rig!r}, expected {expected!r}"
    try:
        Ed25519PublicKey.from_public_bytes(base64.b64decode(pub)).verify(base64.b64decode(sig), f"{rig}\n{msg_id}\n{body}".encode())
    except (InvalidSignature, ValueError):
        return False, "bad signature"
    new_parts, last_parts = _cmd_id_parts(msg_id), _cmd_id_parts(last_id)
    if msg_id != last_id and new_parts and last_parts and new_parts <= last_parts:
        return False, f"older than the last one ({last_id}), a replay or the server clock went back{reset_hint}"
    if not quiet:
        log(f"Signature OK: {msg_id} is signed by the dashboard server for {rig}")
    if out is not None:
        out["verified"] = True
    return True, ""
def check_command_signature(data, cmd_id, command):
    return check_signature(data, cmd_id, command, _last_cmd_id, " (delete /var/lib/rigcontrol/last_cmd_id to reset)")
_stream_last = {}
_stream_reject_logged = {}
def verify_stream(data, stream, msg_id, body, via_all=False, quiet=False):
    """Checks a signed message of one kind (refresh, check, stats_request), each kind has its own last id so an old one cannot be replayed. A broadcast on an all topic is signed for the rig all"""
    if not isinstance(data, dict):
        return False, "not a JSON object"
    if data.get("sig") and msg_id == _stream_last.get(stream):
        return False, "repeat of the last message, a replay"
    out = {}
    ok, reason = check_signature(data, msg_id, body, _stream_last.get(stream), " (restart the agent to reset)", expect_rig="all" if via_all else None, quiet=quiet, out=out)
    if ok and out.get("verified"):
        _stream_last[stream] = msg_id
    return ok, reason
def log_stream_reject(stream, msg_id, reason):
    now = time.time()
    if now - _stream_reject_logged.get(stream, 0) < 60:
        return
    _stream_reject_logged[stream] = now
    log(f"{stream} message REJECTED ({msg_id}): {reason}")
def _check_body(data):
    return "check\n" + json.dumps({"want_docker": bool(data.get("want_docker", False))}, sort_keys=True, separators=(",", ":"))
def _stats_request_body(data):
    return "stats_request\n" + json.dumps({"id": data.get("id"), "days": data.get("days"), "limit": data.get("limit"), "start_date": data.get("start_date")}, sort_keys=True, separators=(",", ":"))
_last_server_msg_id = None
def _server_msg_body(mtype, settings):
    return f"{mtype}\n" + json.dumps(settings, sort_keys=True, separators=(",", ":"))
async def handle_server_msg(raw, mqtt):
    """Signed messages from the server on the server topic, one topic for everything that is not a command"""
    global _last_server_msg_id
    log(f"Server message received RAW: {raw}")
    try:
        data = json.loads(raw)
    except Exception:
        log("Invalid JSON received on server topic")
        return
    sid, mtype, settings = data.get("id"), data.get("type"), data.get("settings")
    if not sid or not mtype or not isinstance(settings, dict):
        log("Server message ignored: needs id, type and settings")
        return
    ok, reason = check_signature(data, sid, _server_msg_body(mtype, settings), _last_server_msg_id, " (restart the agent to reset)")
    if not ok:
        log(f"Server message REJECTED ({sid}, {mtype}): {reason}")
        return
    if sid == _last_server_msg_id:
        log(f"Server message ignored: repeat of {sid}")
        return
    _last_server_msg_id = sid
    if mtype == "stats_control":
        await handle_stats_control(json.dumps(settings), mqtt)
    else:
        log(f"Server message ignored: unknown type {mtype!r}")
def all_topic_cmd_allowed(raw):
    """The all topic is only for the refresh message, a command on it is never run"""
    try:
        data = json.loads(raw)
    except Exception:
        return False
    return isinstance(data, dict) and str(data.get("command", "")).strip() == "refresh"
async def handle_command(raw, mqtt, via_all=False):
    global _last_cmd_id
    log(f"Command received RAW: {raw}")
    try:
        data = json.loads(raw)
    except Exception:
        log("Invalid JSON received")
        return
    cmd_id  = data.get("id")
    if not cmd_id:
        log("Command ignored: missing id")
        return
    command = data.get("command")
    if not command:
        log("Command missing 'command'")
        return
    if command.strip() == "refresh":
        ok, reason = verify_stream(data, "refresh", cmd_id, command, via_all, quiet=True)
        if not ok:
            log_stream_reject("refresh", cmd_id, reason)
            return
        visible_groups = data.get("visible_groups")
        await publish_status(mqtt, "refresh-request", visible_groups=visible_groups)
        return
    sig_ok, sig_reason = check_command_signature(data, cmd_id, command)
    if not sig_ok:
        log(f"Command REJECTED ({cmd_id}): {sig_reason}")
        await mqtt_publish_resilient(mqtt, ACK_TOPIC, json.dumps({"id": cmd_id, "rig": RIG_NAME, "timestamp": int(time.time()), "stage": "rejected"}), f"cmd ack ({cmd_id})")
        rejected = {"id": cmd_id, "rig": RIG_NAME, "timestamp": int(time.time()), "returncode": 126, "stdout": "", "stderr": f"command rejected: {sig_reason}"}
        await mqtt_publish_resilient(mqtt, RESP_TOPIC, json.dumps(rejected), f"cmd response ({cmd_id})")
        return
    if cmd_id == _last_cmd_id:
        log(f"Command ignored: repeat of the last command id ({cmd_id})")
        await mqtt_publish_resilient(mqtt, ACK_TOPIC, json.dumps({"id": cmd_id, "rig": RIG_NAME, "timestamp": int(time.time()), "stage": "duplicate"}), f"cmd ack ({cmd_id})")
        log(f"Command ack sent ({cmd_id})")
        return
    _last_cmd_id = cmd_id
    _save_last_cmd_id(cmd_id)
    await mqtt_publish_resilient(mqtt, ACK_TOPIC, json.dumps({"id": cmd_id, "rig": RIG_NAME, "timestamp": int(time.time()), "stage": "received"}), f"cmd ack ({cmd_id})")
    log(f"Command ack sent ({cmd_id})")
    extra_env = {}
    first_line = command.strip().splitlines()[0].strip() if command.strip() else ""
    if first_line in ("cpu.api", "gpu.api", "aux.api"):
        slot = first_line.split(".", 1)[0]
        try:
            resolved = await asyncio.to_thread(telemetry.resolve_active_miner_api, slot)
        except Exception as e:
            resolved = {"method": "none", "reason": f"resolution error: {e}"}
        prefix = f"{slot.upper()}_API_"
        extra_env[f"{prefix}METHOD"]       = resolved.get("method", "none")
        extra_env[f"{prefix}URL"]          = resolved.get("url", "")
        extra_env[f"{prefix}URL_FALLBACK"] = resolved.get("url_fallback", "")
        extra_env[f"{prefix}TCP_HOST"]     = resolved.get("host", "")
        extra_env[f"{prefix}TCP_PORT"]     = str(resolved.get("port", "") or "")
        extra_env[f"{prefix}TCP_PAYLOAD"]  = resolved.get("payload", "")
        extra_env[f"{prefix}MINER"]        = resolved.get("miner", "")
        extra_env[f"{prefix}REASON"]       = resolved.get("reason", "")
        log(f"[Logs] Resolved {slot} miner API: {resolved}")
    try:
        proc = await asyncio.to_thread(
            subprocess.run,
            [CMD_SCRIPT],
            input=command,
            capture_output=True,
            text=True,
            env={
                **os.environ,
                "CPU_SERVICE_NAME": CPU_SERVICE_NAME,
                "GPU_SERVICE_NAME": GPU_SERVICE_NAME,
                "WATCHDOG_SERVICE_NAME": WATCHDOG_SERVICE_NAME,
                "AUX_SERVICE_NAME": AUX_SERVICE_NAME,
                **extra_env,
            }
        )
        response = {
            "id": cmd_id,
            "rig": RIG_NAME,
            "timestamp": int(time.time()),
            "returncode": proc.returncode,
            "stdout": proc.stdout.strip(),
            "stderr": proc.stderr.strip(),
        }
        cmd_response_str = await asyncio.to_thread(json.dumps, response)
        await mqtt_publish_resilient(mqtt, RESP_TOPIC, cmd_response_str, f"cmd response ({cmd_id})")
        log(f"Command executed ({cmd_id})")
        await publish_status(mqtt, "cmd-run")
    except Exception as e:
        log(f"Command execution error: {e}")
        try:
            failed = {"id": cmd_id, "rig": RIG_NAME, "timestamp": int(time.time()), "returncode": -1, "stdout": "", "stderr": f"command execution error: {e}"}
            await mqtt_publish_resilient(mqtt, RESP_TOPIC, json.dumps(failed), f"cmd response ({cmd_id})")
        except Exception as e2:
            log(f"Could not report the command error ({cmd_id}): {e2}")
async def handle_stats_control(raw, mqtt):
    log(f"Stats control message received: {raw}")
    try:
        data = json.loads(raw)
    except Exception:
        log("Invalid JSON in the stats_control settings")
        return
    if not any(k in data for k in ("enabled", "max_history_days", "interval_seconds")):
        log("stats_control message missing 'enabled', 'max_history_days', and 'interval_seconds' - ignoring")
        return
    await asyncio.to_thread(
        set_stats_config,
        data.get("enabled"),
        data.get("max_history_days"),
        data.get("interval_seconds"),
    )
    await publish_status(mqtt, "stats-control")
async def handle_stats_request(raw, mqtt):
    log(f"Stats history request received: {raw}")
    try:
        data = json.loads(raw)
    except Exception:
        log("Invalid JSON received on stats_request topic")
        return
    sid = data.get("sid") or data.get("id")
    ok, reason = verify_stream(data, "stats_request", sid, _stats_request_body(data))
    if not ok:
        log(f"Stats request REJECTED ({sid}): {reason}")
        return
    req_id = data.get("id", "unknown")
    try:
        days = float(data.get("days"))
        if not (0 < days < 3650):
            raise ValueError("must be > 0")
        if days == int(days):
            days = int(days)
    except (TypeError, ValueError):
        log(f"stats_request missing/invalid 'days' value: {data.get('days')!r}")
        error_payload_str = await asyncio.to_thread(json.dumps, {
            "id": req_id,
            "rig": RIG_NAME,
            "error": "missing or invalid 'days' (must be a positive number)",
        })
        await mqtt_publish_resilient(mqtt, STATS_RESPONSE_TOPIC, error_payload_str, f"stats error response ({req_id})")
        return
    limit = data.get("limit")
    try:
        limit = int(limit) if limit is not None else None
        if limit is not None and limit < 1:
            limit = None
    except (TypeError, ValueError):
        limit = None
    start_date = data.get("start_date")
    entries = await asyncio.to_thread(query_stats_history, days, limit, start_date)
    CHUNK_MAX_BYTES = 150_000
    CHUNK_ENVELOPE_BYTES = 512
    def _build_chunk_payloads():
        chunks = []
        current = []
        current_bytes = CHUNK_ENVELOPE_BYTES
        for entry in entries:
            entry_bytes = len(json.dumps(entry).encode("utf-8")) + 1
            if current and current_bytes + entry_bytes > CHUNK_MAX_BYTES:
                chunks.append(current)
                current = []
                current_bytes = CHUNK_ENVELOPE_BYTES
            current.append(entry)
            current_bytes += entry_bytes
        chunks.append(current)
        total_entries = len(entries)
        chunk_count = len(chunks)
        payloads = []
        for idx, chunk in enumerate(chunks):
            resp = {
                "id": req_id,
                "rig": RIG_NAME,
                "timestamp": int(time.time()),
                "days": days,
                "limit": limit,
                "start_date": start_date,
                "count": total_entries,
                "chunk_index": idx,
                "chunk_count": chunk_count,
                "entries": chunk,
            }
            payloads.append(json.dumps(resp))
        return payloads, total_entries, chunk_count
    chunk_payloads, total_entries, chunk_count = await asyncio.to_thread(_build_chunk_payloads)
    total_bytes = sum(len(p.encode("utf-8")) for p in chunk_payloads)
    log(f"[StatsDB] Sending stats response for {req_id} as {chunk_count} chunk(s): {total_entries} entries, {total_bytes} bytes total")
    publish_started = time.time()
    for i, chunk_payload_str in enumerate(chunk_payloads):
        await mqtt_publish_resilient(
            mqtt, STATS_RESPONSE_TOPIC, chunk_payload_str,
            f"stats response ({req_id}) chunk {i + 1}/{chunk_count}"
        )
        if i < chunk_count - 1:
            await asyncio.sleep(0.02)
    log(f"[StatsDB] Finished publishing {chunk_count} chunk(s) for {req_id} in {time.time() - publish_started:.3f}s")
    if start_date:
        log(f"Stats history sent: {total_entries} entries covering {days} day(s) from {start_date} ({req_id}) in {chunk_count} chunk(s)")
    else:
        log(f"Stats history sent: {total_entries} entries covering last {days} day(s) ({req_id}) in {chunk_count} chunk(s)")
async def publish_check(mqtt, want_docker: bool = False, announce: bool = False):
    docker_containers = None
    if want_docker:
        docker_containers = await asyncio.to_thread(telemetry.collect_docker_containers)
    payload = {
        "rig": RIG_NAME,
        "type": "check",
        "timestamp": int(time.time()),
        "uptime": int(time.monotonic()),
        "state": "online"
    }
    if docker_containers is not None:
        payload["docker"] = docker_containers
    if announce:
        try:
            payload["flightsheets"] = telemetry.collect_active_flightsheets()
            payload["overclocking"] = telemetry.collect_active_overclocking()
        except Exception as e:
            log(f"Connect announce: could not read the applied flightsheet / overclock ids: {e}")
    check_payload_str = await asyncio.to_thread(json.dumps, payload)
    await mqtt_publish_resilient(mqtt, STATUS_TOPIC, check_payload_str, "offline check ping")
    if announce:
        log("Connected - announced online to the server")
    elif docker_containers is not None:
        log(f"Offline ping check received - replied online ({len(docker_containers)} docker container(s), no other telemetry collected)")
    else:
        log("Offline ping check received - replied online (no telemetry collected)")
async def stats_db_periodic_loop():
    """Background loop that tops up the local stats DB on its own cadence (STATS_DB_INTERVAL_SECONDS)"""
    CHECK_EVERY = 5
    while True:
        await asyncio.sleep(CHECK_EVERY)
        if not STATS_DB_ENABLED:
            continue
        elapsed = time.time() - _stats_db_last_save
        if elapsed < STATS_DB_INTERVAL_SECONDS:
            continue
        try:
            try:
                await asyncio.to_thread(resolve_custom_miner)
            except Exception as e:
                log(f"[Config] custom miner re-resolve error (continuing with existing state): {e}")
            payload = await asyncio.to_thread(telemetry.collect_full_stats)
            payload["event"] = "stats-db-periodic"
            payload["stats_db_enabled"] = STATS_DB_ENABLED
            payload["stats_db_max_history_days"] = STATS_DB_MAX_HISTORY_DAYS
            payload["stats_db_interval_seconds"] = STATS_DB_INTERVAL_SECONDS
            await asyncio.to_thread(save_stats_locally, payload)
            log(f"[StatsDB] Periodic save ({STATS_DB_INTERVAL_SECONDS}s interval)")
        except Exception as e:
            log(f"[StatsDB] Periodic collection error: {e}")
MQTT_READY_FILE = "/run/rigcontrol-agent.connected"
_boot_ready = {"done": False}
try:
    MQTT_CONNECT_WAIT_SECONDS = max(0, min(600, int(float(cfg.get("MQTT_CONNECT_WAIT_SECONDS", "300")))))
except Exception:
    MQTT_CONNECT_WAIT_SECONDS = 300
def set_mqtt_ready(ok):
    try:
        if ok:
            with open(MQTT_READY_FILE, "w") as f:
                f.write(str(int(time.time())))
            _boot_ready["done"] = True
        elif not _boot_ready["done"] and os.path.exists(MQTT_READY_FILE):
            os.remove(MQTT_READY_FILE)
    except Exception:
        pass
async def mqtt_connect_giveup():
    await asyncio.sleep(MQTT_CONNECT_WAIT_SECONDS)
    if not _boot_ready["done"]:
        log(f"No MQTT connection and re-send wait finished within {MQTT_CONNECT_WAIT_SECONDS}s - starting miner services anyway")
        set_mqtt_ready(True)
try:
    MQTT_READY_WAIT_SECONDS = max(0, min(90, int(float(cfg.get("MQTT_READY_WAIT_SECONDS", "30")))))
except Exception:
    MQTT_READY_WAIT_SECONDS = 30
async def mqtt_ready_gate(ready_evt, window):
    if MQTT_READY_WAIT_SECONDS <= 0:
        window["open"] = False
        set_mqtt_ready(True)
        return
    try:
        await asyncio.wait_for(ready_evt.wait(), MQTT_READY_WAIT_SECONDS)
        log("Re-sent command finished - starting miner services")
    except asyncio.TimeoutError:
        log(f"No re-sent command within {MQTT_READY_WAIT_SECONDS}s - starting miner services")
    window["open"] = False
    set_mqtt_ready(True)
async def mqtt_loop():
    gate_task = None
    while True:
        if gate_task is not None:
            gate_task.cancel()
            gate_task = None
        set_mqtt_ready(False)
        try:
            log(f"Connecting to MQTT {BROKER_HOST}:{BROKER_PORT}")
            client_kwargs = {
                "hostname": BROKER_HOST,
                "port": BROKER_PORT,
            }
            if USE_AWS:
                client_kwargs["tls_params"] = TLSParameters(
                    ca_certs=AWS_CA,
                    certfile=AWS_CERT,
                    keyfile=AWS_KEY,
                )
            else:
                if MQTT_TLS:
                    client_kwargs["tls_params"] = TLSParameters(
                        ca_certs=MQTT_CA_FILE or None,
                        certfile=MQTT_CLIENT_CERT or None,
                        keyfile=MQTT_CLIENT_KEY or None,
                        cert_reqs=ssl.CERT_NONE if MQTT_TLS_INSECURE else ssl.CERT_REQUIRED,
                    )
                    client_kwargs["tls_insecure"] = MQTT_TLS_INSECURE
                if BROKER_USER:
                    client_kwargs["username"] = BROKER_USER
                    client_kwargs["password"] = BROKER_PASS
            async with Client(**client_kwargs) as mqtt:
                await mqtt.subscribe(CMD_TOPIC_ALL)
                await mqtt.subscribe(CMD_TOPIC_DIRECT)
                await mqtt.subscribe(CHECK_TOPIC_ALL)
                await mqtt.subscribe(CHECK_TOPIC_DIRECT)
                await mqtt.subscribe(SERVER_TOPIC_DIRECT)
                await mqtt.subscribe(STATS_REQUEST_TOPIC_DIRECT)
                log(f"Subscribed → {CMD_TOPIC_ALL}")
                log(f"Subscribed → {CMD_TOPIC_DIRECT}")
                log(f"Subscribed → {CHECK_TOPIC_ALL}")
                log(f"Subscribed → {CHECK_TOPIC_DIRECT}")
                log(f"Subscribed → {SERVER_TOPIC_DIRECT}")
                log(f"Subscribed → {STATS_REQUEST_TOPIC_DIRECT}")
                try:
                    await publish_check(mqtt, announce=True)
                except Exception as e:
                    log(f"Connect announce failed: {e}")
                ready_evt = asyncio.Event()
                window = {"open": True}
                gate_task = asyncio.create_task(mqtt_ready_gate(ready_evt, window))
                async for msg in mqtt.messages:
                    topic = str(msg.topic)
                    payload = msg.payload.decode(errors="ignore")
                    if topic.endswith("/check"):
                        log(f"Offline ping received on {topic}")
                        try:
                            check_data = json.loads(payload) if payload else {}
                        except Exception:
                            check_data = {}
                        if not isinstance(check_data, dict):
                            check_data = {}
                        ok, reason = verify_stream(check_data, "check", check_data.get("id"), _check_body(check_data), topic == CHECK_TOPIC_ALL, quiet=True)
                        if not ok:
                            log_stream_reject("check", check_data.get("id"), reason)
                            continue
                        want_docker = bool(check_data.get("want_docker", False))
                        asyncio.create_task(publish_check(mqtt, want_docker))
                        continue
                    if topic.endswith("/server"):
                        asyncio.create_task(handle_server_msg(payload, mqtt))
                        continue
                    if topic.endswith("/stats_request"):
                        asyncio.create_task(handle_stats_request(payload, mqtt))
                        continue
                    if topic.endswith("/cmd"):
                        if topic == CMD_TOPIC_ALL and not all_topic_cmd_allowed(payload):
                            log(f"Ignored a message on {topic}: only refresh is accepted there, commands go to this worker's own topic")
                            continue
                        cmd_task = asyncio.create_task(handle_command(payload, mqtt, topic == CMD_TOPIC_ALL))
                        if window["open"]:
                            cmd_task.add_done_callback(lambda _t: ready_evt.set())
                        continue
                    log(f"Ignoring message on unexpected topic: {topic}")
        except MqttError as e:
            log(f"MQTT error: {e} — retrying in 3s")
            await asyncio.sleep(3)
async def main():
    await asyncio.gather(
        mqtt_loop(),
        mqtt_connect_giveup(),
        stats_db_periodic_loop(),
    )
if __name__ == "__main__":
    asyncio.run(main())
EOF
AGENT_VENV="${AGENT_VENV:-/usr/local/lib/rigcontrol-agent/.venv}"
if [ ! -x "$AGENT_VENV/bin/pip" ]; then
    echo "Creating rigcontrol-agent virtual environment at $AGENT_VENV ..."
    sudo mkdir -p "$(dirname "$AGENT_VENV")"
    sudo apt-get update
    sudo apt-get install -y python3-venv
    sudo python3 -m venv --clear "$AGENT_VENV"
    if [ ! -x "$AGENT_VENV/bin/pip" ]; then
        echo "ERROR: $AGENT_VENV/bin/pip still doesn't exist after venv creation - see any ensurepip/apt-get error above. Not starting the agent under a broken interpreter; fix the venv (apt-get install python3-venv) and re-run the agent install."
        exit 1
    fi
    sudo "$AGENT_VENV/bin/pip" install --upgrade pip
    sudo "$AGENT_VENV/bin/pip" install aiomqtt typing_extensions paho-mqtt requests
    echo "Virtual environment created and dependencies installed."
else
    echo "rigcontrol-agent virtual environment already exists at $AGENT_VENV - skipping dependency install."
fi
if ! "$AGENT_VENV/bin/python3" -c "import cryptography" >/dev/null 2>&1; then
    echo "installing cryptography (checks the signature of signed commands) ..."
    sudo "$AGENT_VENV/bin/pip" install cryptography || echo "WARNING: could not install cryptography, signed commands cannot be checked on this worker (keep COMMAND_SIGN_REQUIRE off)"
fi
sudo tee /etc/systemd/system/rigcontrol-agent.service > /dev/null <<EOF
[Unit]
Description=RigControl MQTT Agent
After=network-online.target
Wants=network-online.target
[Service]
Type=simple
TimeoutStartSec=700
ExecStartPre=-/bin/rm -f /run/rigcontrol-agent.connected
ExecStart=$AGENT_VENV/bin/python3 /usr/local/bin/rigcontrol_agent.py
ExecStartPost=-/bin/bash -c 'timeout 650 bash -c "until [ -f /run/rigcontrol-agent.connected ]; do sleep 1; done"'
Restart=always
RestartSec=5
User=root
[Install]
WantedBy=multi-user.target
EOF
sudo systemctl daemon-reload
sudo systemctl enable rigcontrol-agent.service
if [ -n "${RIGCONTROL_SKIP_AGENT_RESTART:-}" ]; then
    echo "the agent is not restarted here, the caller restarts it"
else
    sudo systemctl restart rigcontrol-agent.service
fi
