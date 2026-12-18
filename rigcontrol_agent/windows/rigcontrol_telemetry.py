#!/usr/bin/env python3
import subprocess
import json
import urllib.request
import os
import re
import psutil
import time
import socket
import platform
import sys
from datetime import datetime
try:
    import wmi
    WMI_AVAILABLE = True
except ImportError:
    WMI_AVAILABLE = False
# ===== USER FLAG DESCRIPTION (defaults; env vars / agent conf override where noted) =====
# EXCLUDE_FROM_TOTALS: True: leave this rig out of the dashboard totals
# KERYX_MINER_BIN_DEFAULT: default keryx-miner path (env KERYX_MINER_BIN overrides)
# KERYX_MINER_SUPR_BIN_DEFAULT: default keryx-miner-supr path (env KERYX_MINER_SUPR_BIN overrides)
# KERYX_API_HOST_DEFAULT: keryx miner stats API host (env KERYX_*_API_HOST overrides)
# KERYX_API_PORT_DEFAULT: keryx miner stats API port; must match the miner's --api-bind
# CUSTOM_MINER_LOG_PATH_DEFAULT: log file scraped for a custom miner without an API (env CUSTOM_MINER_LOG_PATH)
# CUSTOM_LOG_MINER_DISPLAY_NAME: dashboard name for the custom-log miner
# CUSTOM_LOG_MINER_NAMES: miner names handled by the custom-log collector
# GPU_TOOL_PAUSE_SECONDS: pause after a failed GPU tool call
# GPU_TOOL_TIMEOUT_SECONDS: max seconds per GPU tool call; a timeout blocks the tool until restart
# Env vars (set from the agent conf by rigcontrol_agent_win.py):
# KERYX_BIN_PATH: generic keryx binary path override; KERYX_MINER_BIN / KERYX_MINER_SUPR_BIN: per-binary path
# KERYX_MINER_API_HOST / _PORT, KERYX_MINER_SUPR_API_HOST / _PORT, KERYX_API_HOST / _PORT: keryx miner stats API
# KERYXD_LOG_PATH / KERYXD_LOG_STYLE: keryxd log scraping (blocks = count "Accepted N blocks")
# CUSTOM_MINER_PROCESS_NAME: dashboard name for the custom-log miner; CUSTOM_MINER_LOG_PATH: its log file; CUSTOM_LOG_TAIL_BYTES: bytes read from its end
# <MINER>_API_HOST / _PORT: stats API for RIGEL, SRB, WILDRIG ( WILDRIG_NG for wildrig-ng, falls back to WILDRIG ), LOLMINER, ONEZEROMINER, GMINER, TREX, NBMINER, XMRIG_HTTP
# RIGCONTROL_CPU_TEMP_DEBUG: 1 = verbose CPU temperature logging
# ===== END USER FLAG DESCRIPTION =====
# ===== USER FLAGS =====
EXCLUDE_FROM_TOTALS = False
KERYX_MINER_BIN_DEFAULT      = r"C:\miners\keryx-miner\keryx-miner.exe"
KERYX_MINER_SUPR_BIN_DEFAULT = r"C:\miners\keryx-miner-supr-windows-nvidia-pom\keryx-miner-supr.exe"
KERYX_API_HOST_DEFAULT = "127.0.0.1"
KERYX_API_PORT_DEFAULT = "3338"
CUSTOM_MINER_LOG_PATH_DEFAULT = r"C:\Temp\gpu-miner.log"
CUSTOM_LOG_MINER_DISPLAY_NAME = "quanpool-miner"
CUSTOM_LOG_MINER_NAMES = ("quanpool-miner", "suprminer-neptune")
GPU_TOOL_PAUSE_SECONDS = 30
GPU_TOOL_TIMEOUT_SECONDS = 5
# ===== END USER FLAGS =====
RIG_NAME = socket.gethostname().lower()
def _keryx_bin_path_override():
    """Live read of KERYX_BIN_PATH - see _custom_miner_display_name() below for why this can't be a frozen"""
    return os.environ.get("KERYX_BIN_PATH", "").strip()
def _custom_miner_log_path():
    """Live read of CUSTOM_MINER_LOG_PATH - see _custom_miner_display_name() below for why this can't be a"""
    return os.environ.get("CUSTOM_MINER_LOG_PATH", CUSTOM_MINER_LOG_PATH_DEFAULT)
def _custom_miner_display_name():
    """Live read of CUSTOM_MINER_PROCESS_NAME (dashboard display name for the custom-log collector, e.g"""
    return os.environ.get("CUSTOM_MINER_PROCESS_NAME", "keryx-miner-supr")
MINER_PROCESSES = {
    "xmrig.exe": "xmrig",
    "xmrig": "xmrig",
    "rabid-miner-cpu.exe": "rabid_miner_cpu",
    "rabid-miner-cpu": "rabid_miner_cpu",
    "t-rex.exe": "trex",
    "t-rex": "trex",
    "trex.exe": "trex",
    "nbminer.exe": "nbminer",
    "nbminer": "nbminer",
    "lolminer.exe": "lolminer",
    "lolminer": "lolminer",
    "bzminer.exe": "bzminer",
    "bzminer": "bzminer",
    "rigel.exe": "rigel",
    "rigel": "rigel",
    "srbminer.exe": "srbminer",
    "SRBMiner.exe": "srbminer",
    "SRBMiner-MULTI.exe": "srbminer",
    "SRBMiner": "srbminer",
    "SRBMiner-MULTI": "srbminer",
    "gminer.exe": "gminer",
    "gminer": "gminer",
    "onezerominer.exe": "onezerominer",
    "onezerominer": "onezerominer",
    "wildrig-ng.exe": "wildrig_ng",
    "wildrig-ng": "wildrig_ng",
    "wildrig.exe": "wildrig",
    "wildrig": "wildrig",
    "keryx-miner-supr.exe": "keryx",
    "keryx-miner-supr": "keryx",
    "keryx-miner.exe": "keryx",
    "keryx-miner": "keryx",
    "keryxd.exe": "keryxd",
    "keryxd": "keryxd",
    "quanpool-miner.exe": "custom_log",
    "quanpool-miner": "custom_log",
    "suprminer-neptune.exe": "custom_log",
    "suprminer-neptune": "custom_log",
}
NON_MINER_PROCESS_EXCLUSIONS = {
    "lolminergui.exe",
    "lolminergui",
}
_wildrig_actual = [None]
def detect_running_miners():
    names = _detect_running_miners_raw()
    if _wildrig_actual[0] and ("wildrig" in names) != ("wildrig_ng" in names):
        names = [n for n in names if n not in ("wildrig", "wildrig_ng")] + [_wildrig_actual[0]]
    return names
def _detect_running_miners_raw():
    running_miners = {}
    if platform.system() != "Windows":
        for proc in psutil.process_iter(['name']):
            try:
                proc_name = proc.info['name'].lower()
                if proc_name in NON_MINER_PROCESS_EXCLUSIONS:
                    continue
                for miner_proc, miner_name in MINER_PROCESSES.items():
                    if miner_proc.lower() in proc_name:
                        running_miners[miner_name] = True
                        break
            except (psutil.NoSuchProcess, psutil.AccessDenied, psutil.ZombieProcess):
                continue
        return list(running_miners.keys())
    try:
        result = subprocess.run(
            'tasklist /fo csv /nh',
            shell=True,
            capture_output=True,
            text=True,
            timeout=2,
            encoding='utf-8',
            errors='ignore'
        )
        if result.returncode == 0:
            lines = result.stdout.strip().split('\n')
            for line in lines:
                if line:
                    parts = line.strip('"').split('","')
                    if len(parts) >= 1:
                        process_name = parts[0].lower()
                        if process_name in NON_MINER_PROCESS_EXCLUSIONS:
                            continue
                        for miner_proc, miner_name in MINER_PROCESSES.items():
                            if miner_proc.lower() in process_name:
                                running_miners[miner_name] = True
                                break
    except Exception as e:
        print(f"Error detecting miners with tasklist: {e}")
    try:
        for proc in psutil.process_iter(['name']):
            try:
                proc_name = proc.info['name'].lower()
                if proc_name in NON_MINER_PROCESS_EXCLUSIONS:
                    continue
                for miner_proc, miner_name in MINER_PROCESSES.items():
                    if miner_proc.lower() in proc_name:
                        running_miners[miner_name] = True
                        break
            except (psutil.NoSuchProcess, psutil.AccessDenied, psutil.ZombieProcess):
                continue
    except Exception as e:
        print(f"Error detecting miners with psutil: {e}")
    return list(running_miners.keys())
def collect_miner_stats_based_on_processes():
    detected_miners = detect_running_miners()
    miner_stats = {}
    miner_collectors = {
        "xmrig": collect_xmrig_stats,
        "rabid_miner_cpu": collect_rabid_miner_cpu_stats,
        "lolminer": collect_lolminer_stats,
        "bzminer": collect_bzminer_stats,
        "rigel": collect_rigel_stats,
        "srbminer": collect_srbminer_stats,
        "gminer": collect_gminer_stats,
        "onezerominer": collect_onezerominer_stats,
        "wildrig": collect_wildrig_stats,
        "wildrig_ng": collect_wildrig_ng_stats,
        "keryx": collect_keryx_stats,
        "keryxd": collect_keryxd_stats,
        "custom_log": collect_custom_log_miner_stats,
    }
    for miner_name in detected_miners:
        if miner_name in miner_collectors:
            try:
                stats = miner_collectors[miner_name]()
                key = miner_name
                if miner_name in ("wildrig", "wildrig_ng") and isinstance(stats, dict) and stats.get("miner") in ("wildrig", "wildrig-ng"):
                    key = "wildrig_ng" if stats["miner"] == "wildrig-ng" else "wildrig"
                miner_stats[f"miner_{key}"] = stats
            except Exception as e:
                miner_stats[f"miner_{miner_name}"] = {
                    "status": "error",
                    "error": f"Failed to collect stats: {str(e)}"
                }
    try:
        cpu_service_result = subprocess.run(
            'sc query CPU_Miner_Service',
            shell=True,
            capture_output=True,
            text=True
        )
        if cpu_service_result.returncode == 0 and "RUNNING" in cpu_service_result.stdout:
            miner_stats["cpu_miner_service"] = {
                "status": "running",
                "service": "CPU_Miner_Service"
            }
    except:
        pass
    try:
        gpu_service_result = subprocess.run(
            'sc query GPU_Miner_Service',
            shell=True,
            capture_output=True,
            text=True
        )
        if gpu_service_result.returncode == 0 and "RUNNING" in gpu_service_result.stdout:
            miner_stats["gpu_miner_service"] = {
                "status": "running",
                "service": "GPU_Miner_Service"
            }
    except:
        pass
    return miner_stats
def collect_service_uptime(service_name):
    try:
        result = subprocess.run(f"sc query {service_name}", shell=True, capture_output=True, text=True)
        if result.returncode != 0:
            return {"state": "unknown", "uptime_seconds": 0}
        state = "unknown"
        for line in result.stdout.splitlines():
            if "STATE" in line:
                if "RUNNING" in line:
                    state = "active"
                elif "STOPPED" in line:
                    state = "inactive"
                break
        uptime_seconds = 0
        if state == "active":
            try:
                ps_result = subprocess.run(
                    f'powershell -command "(Get-CimInstance -ClassName Win32_Service -Filter \'Name=\"{service_name}\"\').ProcessId | ForEach-Object {{ (Get-Process -Id $_).StartTime | Get-Date -UFormat %s }}"',
                    shell=True,
                    capture_output=True,
                    text=True,
                    timeout=3
                )
                if ps_result.returncode == 0 and ps_result.stdout.strip():
                    start_time_unix = float(ps_result.stdout.strip())
                    uptime_seconds = int(time.time() - start_time_unix)
            except:
                pass
        return {
            "state": state,
            "uptime_seconds": uptime_seconds
        }
    except:
        return {"state": "unknown", "uptime_seconds": 0}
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
def _windows_cpu_name():
    try:
        import winreg
        with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, r"HARDWARE\DESCRIPTION\System\CentralProcessor\0") as k:
            name = winreg.QueryValueEx(k, "ProcessorNameString")[0]
            name = re.sub(r"\s+", " ", str(name)).strip()
            if name:
                return name
    except Exception:
        pass
    try:
        r = subprocess.run(["powershell", "-NoProfile", "-Command", "(Get-CimInstance Win32_Processor | Select-Object -First 1).Name"],
                           capture_output=True, text=True, timeout=15)
        name = re.sub(r"\s+", " ", r.stdout or "").strip()
        if name:
            return name
    except Exception:
        pass
    try:
        r = subprocess.run(["wmic", "cpu", "get", "name"], capture_output=True, text=True, timeout=10)
        lines = [l.strip() for l in r.stdout.splitlines() if l.strip() and l.strip().lower() != "name"]
        if lines:
            return lines[0]
    except Exception:
        pass
    return ""
def collect_cpu_info():
    model = ""
    try:
        model = _windows_cpu_name() or platform.processor() or ""
    except Exception:
        pass
    try:
        return {"model": model, "cores": psutil.cpu_count(logical=False) or 0, "threads": psutil.cpu_count(logical=True) or 0, "features": []}
    except Exception:
        return {"model": model, "cores": 0, "threads": 0, "features": []}
def collect_docker_containers():
    containers = []
    try:
        result = subprocess.run("docker ps --format \"{{.Names}}|{{.Image}}|{{.ID}}|{{.Status}}\"",
                               shell=True, capture_output=True, text=True)
        if result.returncode == 0 and result.stdout.strip():
            for line in result.stdout.strip().splitlines():
                try:
                    name, image, cid, status = line.split("|", 3)
                    state = "paused" if "Paused" in status else "running"
                    start_result = subprocess.run(f'docker inspect -f "{{{{.State.StartedAt}}}}" {cid}', 
                                                 shell=True, capture_output=True, text=True)
                    uptime_seconds = None
                    if start_result.returncode == 0 and start_result.stdout.strip():
                        ts = start_result.stdout.strip()
                        try:
                            dt = datetime.fromisoformat(ts.replace('Z', '+00:00'))
                            now = datetime.now(dt.tzinfo)
                            uptime_seconds = int((now - dt).total_seconds())
                        except:
                            pass
                    containers.append({
                        "name": name,
                        "image": image,
                        "state": state,
                        "uptime_seconds": uptime_seconds
                    })
                except:
                    continue
    except:
        pass
    return containers
def collect_system_uptime():
    """Collect system uptime in seconds on Windows - matches Ubuntu version naming"""
    try:
        ps_result = subprocess.run(
            'powershell -command "[Environment]::TickCount / 1000"',
            shell=True,
            capture_output=True,
            text=True,
            timeout=3
        )
        if ps_result.returncode == 0 and ps_result.stdout.strip():
            uptime_seconds = float(ps_result.stdout.strip())
            return uptime_seconds
        if WMI_AVAILABLE:
            import pythoncom
            pythoncom.CoInitialize()
            try:
                w = wmi.WMI()
                os_info = w.Win32_OperatingSystem()[0]
                if hasattr(os_info, 'LastBootUpTime'):
                    boot_time = os_info.LastBootUpTime
                    if boot_time:
                        boot_datetime = datetime.strptime(boot_time.split('.')[0], '%Y%m%d%H%M%S')
                        now = datetime.now()
                        uptime_seconds = int((now - boot_datetime).total_seconds())
                        return uptime_seconds
            finally:
                pythoncom.CoUninitialize()
        result = subprocess.run(
            'net stats server | find "Statistics since"',
            shell=True,
            capture_output=True,
            text=True,
            timeout=3
        )
        if result.returncode == 0 and result.stdout.strip():
            line = result.stdout.strip()
            import re
            match = re.search(r'Statistics since\s+(.+)', line)
            if match:
                boot_time_str = match.group(1).strip()
                try:
                    boot_time = datetime.strptime(boot_time_str, '%m/%d/%Y %I:%M:%S %p')
                    uptime_seconds = int((datetime.now() - boot_time).total_seconds())
                    return uptime_seconds
                except:
                    pass
    except Exception as e:
        print(f"Error collecting system uptime: {e}")
    return 0
def normalize_to_hs(value, unit=None):
    """Convert any hash rate unit to H/s"""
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
            else:
                return val
        unit = unit.lower().strip()
        if unit in ['h/s', 'hs', 'hash', 'hashes']:
            return val
        elif unit in ['kh/s', 'khs', 'kilo']:
            return val * 1e3
        elif unit in ['mh/s', 'mhs', 'mega']:
            return val * 1e6
        elif unit in ['gh/s', 'ghs', 'giga']:
            return val * 1e9
        elif unit in ['th/s', 'ths', 'tera']:
            return val * 1e12
        elif unit in ['ph/s', 'phs', 'peta']:
            return val * 1e15
        else:
            return val
    except (ValueError, TypeError):
        return None
def detect_board_partner(gpu_name, pnp_device_id=None, power_watts=0):
    """Detect board partner from GPU name and/or PNPDeviceID"""
    name_lower = gpu_name.lower()
    board_partner = "NVIDIA"
    name_patterns = {
        "founders edition": "NVIDIA Founders Edition",
        "founder's edition": "NVIDIA Founders Edition",
        "fe ": "NVIDIA Founders Edition",
        "asus": "ASUS",
        "rog strix": "ASUS ROG Strix",
        "strix": "ASUS Strix",
        "rog ": "ASUS ROG",
        "tuf": "ASUS TUF",
        "dual": "ASUS Dual",
        "evga": "EVGA",
        "ftw3": "EVGA FTW3",
        "ftw": "EVGA FTW",
        "xc3": "EVGA XC3",
        "xc": "EVGA XC",
        "kingpin": "EVGA Kingpin",
        "msi": "MSI",
        "suprim x": "MSI Suprim X",
        "suprim": "MSI Suprim",
        "gaming x trio": "MSI Gaming X Trio",
        "ventus": "MSI Ventus",
        "gigabyte": "Gigabyte",
        "aorus": "Gigabyte AORUS",
        "gaming oc": "Gigabyte Gaming OC",
        "windforce": "Gigabyte Windforce",
        "eagle": "Gigabyte Eagle",
        "zotac": "Zotac",
        "amp": "Zotac AMP",
        "trinity": "Zotac Trinity",
        "pny": "PNY",
        "palit": "Palit",
        "gainward": "Gainward",
        "galax": "Galax",
        "inno3d": "Inno3D",
        "colorful": "Colorful",
    }
    for pattern, partner in name_patterns.items():
        if pattern in name_lower:
            return partner
    if pnp_device_id:
        import re
        pnp_lower = pnp_device_id.lower()
        subsys_match = re.search(r'subsys_([0-9a-f]{4})([0-9a-f]{4})', pnp_lower)
        if subsys_match:
            vendor_id = subsys_match.group(2)
            vendor_map = {
                "1043": "ASUS",
                "3842": "EVGA",
                "1462": "MSI",
                "1458": "Gigabyte",
                "19da": "Zotac",
                "196e": "PNY",
                "10b0": "Palit",
                "19f1": "Gainward",
                "1b4c": "Galax",
                "196d": "Colorful",
                "1c5c": "Inno3D",
                "10de": "NVIDIA Founders Edition",
            }
            if vendor_id in vendor_map:
                return vendor_map[vendor_id]
    if "nvidia" in name_lower and not any(brand in name_lower for brand in 
                                         ["asus", "evga", "msi", "gigabyte", "zotac"]):
        return "NVIDIA"
    return board_partner
def _parse_float_or_none(raw):
    """nvidia-smi prints '[N/A]' / '[Not Supported]' for fields a GPU/driver can't report; treat that as"""
    try:
        return float(str(raw).strip())
    except (TypeError, ValueError):
        return None
def _collect_nvidia_power_limits():
    """Returns {gpu_index: {"power_limit_min","power_limit_default","power_limit_max","vbios_version"}}"""
    limits = {}
    try:
        result = subprocess.run(
            'nvidia-smi --query-gpu=index,vbios_version,power.min_limit,power.default_limit,power.max_limit '
            '--format=csv,noheader,nounits',
            shell=True, capture_output=True, text=True, timeout=5
        )
        if result.returncode == 0:
            for line in result.stdout.strip().splitlines():
                f = [x.strip() for x in line.split(",")]
                if len(f) < 5 or not f[0].isdigit():
                    continue
                vb = f[1] if f[1] and not f[1].startswith("[") else None
                limits[int(f[0])] = {
                    "vbios_version": vb,
                    "power_limit_min": _parse_float_or_none(f[2]),
                    "power_limit_default": _parse_float_or_none(f[3]),
                    "power_limit_max": _parse_float_or_none(f[4]),
                }
    except Exception as e:
        print(f"Error querying GPU power limits (csv): {e}")
    try:
        missing = [i for i, v in limits.items()
                   if v["power_limit_min"] is None or v["power_limit_default"] is None or v["power_limit_max"] is None]
        if missing or not limits:
            result = subprocess.run("nvidia-smi -q -d POWER", shell=True, capture_output=True, text=True, timeout=8)
            if result.returncode == 0:
                sections = re.split(r"(?m)^GPU\s+[0-9A-Fa-f:.]+\s*$", result.stdout)[1:]
                keymap = (("power_limit_min", r"Min Power Limit\s*:\s*([0-9.]+)"),
                          ("power_limit_default", r"Default Power Limit\s*:\s*([0-9.]+)"),
                          ("power_limit_max", r"Max Power Limit\s*:\s*([0-9.]+)"))
                for pos, sec in enumerate(sections):
                    entry = limits.setdefault(pos, {"vbios_version": None, "power_limit_min": None,
                                                    "power_limit_default": None, "power_limit_max": None})
                    for key, rx in keymap:
                        if entry[key] is None:
                            m = re.search(rx, sec)
                            if m:
                                entry[key] = float(m.group(1))
    except Exception as e:
        print(f"Error querying GPU power limits (-q): {e}")
    return limits
def _collect_nvidia_power_draw():
    """Returns {gpu_index: watts} for GPUs whose plain "power.draw" came back [N/A]/0"""
    draw = {}
    try:
        result = subprocess.run(
            'nvidia-smi --query-gpu=index,power.draw.instant,power.draw.average --format=csv,noheader,nounits',
            shell=True, capture_output=True, text=True, timeout=5
        )
        if result.returncode == 0:
            for line in result.stdout.strip().splitlines():
                f = [x.strip() for x in line.split(",")]
                if len(f) < 3 or not f[0].isdigit():
                    continue
                for raw in (f[1], f[2]):
                    v = _parse_float_or_none(raw)
                    if v is not None and v > 0:
                        draw[int(f[0])] = v
                        break
    except Exception as e:
        print(f"Error querying GPU power draw (csv): {e}")
    try:
        result = subprocess.run("nvidia-smi -q -d POWER", shell=True, capture_output=True, text=True, timeout=8)
        if result.returncode == 0:
            sections = re.split(r"(?m)^GPU\s+[0-9A-Fa-f:.]+\s*$", result.stdout)[1:]
            for pos, sec in enumerate(sections):
                if pos in draw:
                    continue
                for label in ("Instantaneous Power Draw", "Average Power Draw", "Power Draw"):
                    m = re.search(r"(?m)^\s*" + label + r"\s*:\s*([0-9.]+)\s*W", sec)
                    if m and float(m.group(1)) > 0:
                        draw[pos] = float(m.group(1))
                        break
    except Exception as e:
        print(f"Error querying GPU power draw (-q): {e}")
    return draw
def _collect_nvidia_core_temps():
    """Returns {gpu_index: core_temp_c} read from the "nvidia-smi -q -d TEMPERATURE" text report ("GPU"""
    temps = {}
    try:
        result = subprocess.run("nvidia-smi -q -d TEMPERATURE", shell=True, capture_output=True, text=True, timeout=8)
        if result.returncode == 0:
            sections = re.split(r"(?m)^GPU\s+[0-9A-Fa-f:.]+\s*$", result.stdout)[1:]
            for pos, sec in enumerate(sections):
                m = re.search(r"(?m)^\s*GPU Current Temp\s*:\s*(-?\d+(?:\.\d+)?)", sec)
                if m and float(m.group(1)) > 0:
                    temps[pos] = int(round(float(m.group(1))))
    except Exception as e:
        print(f"Error querying GPU core temp (-q): {e}")
    return temps
_nvml_state = {"lib": None, "tried": False, "warned": set()}
_NVML_ERR_NAMES = {1: "UNINITIALIZED", 2: "INVALID_ARGUMENT", 3: "NOT_SUPPORTED", 4: "NO_PERMISSION", 6: "NOT_FOUND", 13: "FUNCTION_NOT_FOUND", 999: "UNKNOWN"}
def _nvml_warn_once(msg):
    """Core-offset problems are logged once each (not every poll) so a missing value is explainable"""
    if msg not in _nvml_state["warned"]:
        _nvml_state["warned"].add(msg)
        print(f"[Telemetry] core offset: {msg}")
def _nvml_lib():
    """Lazily loads nvml.dll (NVML) once via ctypes and initialises it"""
    if _nvml_state["tried"]:
        return _nvml_state["lib"]
    _nvml_state["tried"] = True
    try:
        import ctypes
        import glob
        sysroot = os.environ.get("SystemRoot", r"C:\Windows")
        progfiles = os.environ.get("ProgramFiles", r"C:\Program Files")
        store = sorted(glob.glob(os.path.join(sysroot, "System32", "DriverStore", "FileRepository", "nv*", "nvml.dll")),
                       key=lambda p: os.path.getmtime(p), reverse=True)
        for path in (["nvml.dll",
                      os.path.join(sysroot, "System32", "nvml.dll"),
                      os.path.join(progfiles, "NVIDIA Corporation", "NVSMI", "nvml.dll")] + store):
            try:
                lib = ctypes.CDLL(path)
            except OSError as e:
                _nvml_warn_once(f"could not load {path}: {e}")
                continue
            rc = lib.nvmlInit_v2()
            if rc == 0:
                _nvml_state["lib"] = lib
                _nvml_warn_once(f"NVML loaded from {path}")
                break
            _nvml_warn_once(f"nvmlInit_v2 failed in {path} (rc={rc})")
    except Exception as e:
        _nvml_state["lib"] = None
        _nvml_warn_once(f"NVML load error: {e}")
    if _nvml_state["lib"] is None:
        _nvml_warn_once("nvml.dll not found/initialised - no core offsets")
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
    unsupported = _nvml_state.setdefault("offset_unsupported", set())
    for idx in indexes:
        if idx in unsupported:
            continue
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
                if rc == 3:
                    unsupported.add(idx)
                _nvml_warn_once(f"GPU {idx}: nvmlDeviceGetGpcClkVfOffset returned {rc} ({_NVML_ERR_NAMES.get(rc, '?')})")
        except Exception as e:
            _nvml_warn_once(f"GPU {idx}: read error {e}")
            continue
    return out
_nvapi_state = {"funcs": None, "tried": False, "size": None, "handles": None}
def _nvapi_funcs():
    """Lazily loads nvapi64.dll and the few NvAPI functions needed to read the core clock offset ( NVML says NOT_SUPPORTED for it on
    most Windows drivers ). NvAPI functions are looked up by id through nvapi_QueryInterface"""
    if _nvapi_state["tried"]:
        return _nvapi_state["funcs"]
    _nvapi_state["tried"] = True
    try:
        import ctypes
        dll = ctypes.CDLL("nvapi64.dll")
        qi = dll.nvapi_QueryInterface
        qi.restype = ctypes.c_void_p
        qi.argtypes = [ctypes.c_uint32]
        def get(fid, restype, *argtypes):
            ptr = qi(fid)
            if not ptr:
                return None
            return ctypes.CFUNCTYPE(restype, *argtypes)(ptr)
        f = {
            "init": get(0x0150E828, ctypes.c_int),
            "enum": get(0xE5AC921F, ctypes.c_int, ctypes.c_void_p, ctypes.POINTER(ctypes.c_uint32)),
            "bus": get(0x1BE0B8E5, ctypes.c_int, ctypes.c_void_p, ctypes.POINTER(ctypes.c_uint32)),
            "pstates": get(0x6FF81213, ctypes.c_int, ctypes.c_void_p, ctypes.c_void_p),
        }
        if not all(f.values()):
            _nvml_warn_once("NvAPI: a needed function is missing: " + ", ".join(k for k, v in f.items() if not v))
            return None
        rc = f["init"]()
        if rc != 0:
            _nvml_warn_once(f"NvAPI_Initialize failed ( {rc} )")
            return None
        _nvapi_state["funcs"] = f
        _nvml_warn_once("NvAPI loaded ( used for the core offset, NVML does not support it here )")
    except Exception as e:
        _nvml_warn_once(f"NvAPI not available: {e}")
    return _nvapi_state["funcs"]
def _nvapi_core_offsets(gpus):
    """{gpu_index: core clock offset in MHz} from NvAPI_GPU_GetPstates20: the graphics clock delta ( kHz ) of the highest performance
    state, the value overclocking tools show as Core Clock offset. GPUs are matched to nvidia-smi indexes by PCI bus number"""
    out = {}
    f = _nvapi_funcs()
    if f is None:
        return out
    import ctypes
    import struct
    if _nvapi_state["handles"] is None:
        arr = (ctypes.c_void_p * 64)()
        cnt = ctypes.c_uint32(0)
        rc = f["enum"](arr, ctypes.byref(cnt))
        if rc != 0:
            _nvml_warn_once(f"NvAPI_EnumPhysicalGPUs failed ( {rc} )")
            _nvapi_state["handles"] = []
        else:
            by_bus = {}
            for i in range(cnt.value):
                bus = ctypes.c_uint32(0)
                if f["bus"](arr[i], ctypes.byref(bus)) == 0:
                    by_bus[int(bus.value)] = arr[i]
            _nvapi_state["handles"] = [by_bus, [arr[i] for i in range(cnt.value)]]
    if not _nvapi_state["handles"]:
        return out
    by_bus, ordered = _nvapi_state["handles"]
    for g in gpus:
        idx = g.get("index")
        if not isinstance(idx, int):
            continue
        handle = None
        try:
            bus = int(str(g.get("pci_bus_id", "")).split(":")[1], 16)
            handle = by_bus.get(bus)
        except Exception:
            pass
        if handle is None and idx < len(ordered):
            handle = ordered[idx]
        if handle is None:
            continue
        cands = [_nvapi_state["size"]] if _nvapi_state["size"] else [(2, 7416), (1, 7316), (3, 7416)]
        last_rc = None
        for ver, size in cands:
            buf = ctypes.create_string_buffer(size)
            struct.pack_into("<I", buf, 0, size | (ver << 16))
            rc = f["pstates"](handle, buf)
            last_rc = rc
            if rc == 0:
                _nvapi_state["size"] = (ver, size)
                raw = buf.raw
                num_pstates, num_clocks = struct.unpack_from("<II", raw, 8)
                found = None
                for p in range(min(num_pstates, 16)):
                    base = 20 + p * 456
                    pstate_id = struct.unpack_from("<I", raw, base)[0]
                    for c in range(min(num_clocks, 8)):
                        cb = base + 8 + c * 44
                        domain, _typ, _bits, delta = struct.unpack_from("<IIIi", raw, cb)
                        if domain == 0 and (found is None or pstate_id < found[0]):
                            found = (pstate_id, delta)
                if found is not None:
                    out[idx] = int(round(found[1] / 1000.0))
                break
        else:
            _nvml_warn_once(f"GPU {idx}: NvAPI_GPU_GetPstates20 returned {last_rc}")
    return out
_gpu_tool_state = {}
def _gpu_tool_allowed(tool):
    """Safety guard for local GPU tool calls (nvidia-smi)"""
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
_last_gpu_count = 0
def _gpu_failure_placeholders(reason):
    """When a GPU stats source FAILS (tool paused/blocked/failed/timed out, or osn unreachable) report"""
    idxs = list(range(_last_gpu_count or 0))
    out = []
    for i in idxs:
        st = {}
        out.append({
            "index": i, "name": st.get("name") or f"GPU {i}", "vendor": st.get("vendor") or "NVIDIA",
            "uuid": st.get("uuid"),
            "temp": -1, "mem_temp": -1, "util": -1, "mem_util": -1, "power_watts": -1, "fan_percent": -1,
            "sm_clock": -1, "mem_clock": -1, "vram_used": -1, "vram_total": -1,
            "stats_failed": True, "stats_error": reason,
        })
    return out
def collect_gpu_stats():
    gpus = []
    if platform.system() != "Windows":
        return []
    if not _gpu_tool_allowed("nvidia-smi"):
        return _gpu_failure_placeholders("nvidia-smi paused/blocked by the GPU tool guard")
    try:
        cmd = (
            'nvidia-smi --query-gpu='
            'index,name,temperature.gpu,utilization.gpu,utilization.memory,'
            'power.draw,fan.speed,clocks.current.sm,clocks.current.memory,'
            'memory.used,memory.total,driver_version,pci.bus_id,power.limit '
            '--format=csv,noheader,nounits'
        )
        result = subprocess.run(cmd.split(), capture_output=True, text=True, timeout=GPU_TOOL_TIMEOUT_SECONDS)
        _gpu_tool_record("nvidia-smi", result.returncode == 0, f"nvidia-smi query rc={result.returncode}")
        if result.returncode != 0:
            return _gpu_failure_placeholders(f"nvidia-smi query rc={result.returncode}")
        lines = result.stdout.strip().split("\n")
        for i, line in enumerate(lines):
            fields = [x.strip() for x in line.split(",")]
            if len(fields) < 12:
                continue
            try:
                idx = fields[0]
                name = fields[1]
                temp = fields[2]
                util = fields[3]
                mem_util = fields[4]
                power_watts = fields[5]
                fan_percent = fields[6]
                sm_clock = fields[7]
                mem_clock = fields[8]
                vram_used = fields[9]
                vram_total = fields[10]
                driver_version = fields[11]
                pci_bus = fields[12] if len(fields) > 12 else ""
                power_limit_cur = _parse_float_or_none(fields[13]) if len(fields) > 13 else None
                pnp_id = None
                if WMI_AVAILABLE:
                    try:
                        import pythoncom
                        pythoncom.CoInitialize()
                        try:
                            w = wmi.WMI()
                            for wmi_gpu in w.Win32_VideoController():
                                if wmi_gpu.Name.strip() == name and hasattr(wmi_gpu, 'PNPDeviceID'):
                                    pnp_id = wmi_gpu.PNPDeviceID
                                    break
                        finally:
                            pythoncom.CoUninitialize()
                    except:
                        pass
                board_partner = detect_board_partner(name, pnp_id, float(power_watts) if power_watts.replace('.', '', 1).isdigit() else 0)
                _tm = re.search(r"-?\d+(?:\.\d+)?", temp)
                temp_val = int(round(float(_tm.group(0)))) if _tm else 0
                util_val = int(util) if util.isdigit() else 0
                memutil_val = int(mem_util) if mem_util.isdigit() else 0
                watts_val = float(power_watts) if power_watts.replace('.', '', 1).isdigit() else 0.0
                fan_val = int(fan_percent) if fan_percent.isdigit() else 0
                smclk_val = int(sm_clock) if sm_clock.isdigit() else 0
                memclk_val = int(mem_clock) if mem_clock.isdigit() else 0
                memused_val = int(vram_used) if vram_used.isdigit() else 0
                memtotal_val = int(vram_total) if vram_total.isdigit() else 0
                gpu_uuid = f"GPU_{idx}"
                if pnp_id:
                    gpu_uuid = pnp_id
                gpus.append({
                    "index": int(idx),
                    "uuid": gpu_uuid,
                    "name": name,
                    "board_partner": board_partner,
                    "vendor": "NVIDIA",
                    "temp": temp_val,
                    "util": util_val,
                    "mem_util": memutil_val,
                    "power_watts": watts_val,
                    "power_limit": power_limit_cur,
                    "fan_percent": fan_val,
                    "sm_clock": smclk_val,
                    "mem_clock": memclk_val,
                    "vram_used": memused_val,
                    "vram_total": memtotal_val,
                    "driver_version": driver_version,
                    "pci_bus_id": pci_bus,
                    "pci_slot": pci_bus.split(":")[-1] if pci_bus else ""
                })
            except Exception as e:
                print(f"Error parsing GPU {i}: {e}")
                continue
    except Exception as e:
        _gpu_tool_record("nvidia-smi", False, f"{type(e).__name__}: {e}", timed_out=isinstance(e, subprocess.TimeoutExpired))
        print(f"Error collecting GPU stats: {e}")
    if gpus and any(g.get("temp", 0) <= 0 for g in gpus):
        fallback_temps = _collect_nvidia_core_temps()
        for g in gpus:
            if g.get("temp", 0) <= 0 and g["index"] in fallback_temps:
                g["temp"] = fallback_temps[g["index"]]
    if gpus and any(g.get("power_watts", 0) <= 0 for g in gpus):
        fallback_draw = _collect_nvidia_power_draw()
        for g in gpus:
            if g.get("power_watts", 0) <= 0 and g["index"] in fallback_draw:
                g["power_watts"] = fallback_draw[g["index"]]
    if gpus:
        limits = _collect_nvidia_power_limits()
        for g in gpus:
            lim = limits.get(g["index"], {})
            g["power_limit_min"] = lim.get("power_limit_min")
            g["power_limit_default"] = lim.get("power_limit_default")
            g["power_limit_max"] = lim.get("power_limit_max")
            if lim.get("vbios_version"):
                g["vbios_version"] = lim["vbios_version"]
        try:
            offsets = _nvml_core_offsets([g["index"] for g in gpus if isinstance(g.get("index"), int)])
            for g in gpus:
                if g.get("index") in offsets:
                    g["coreoffset"] = offsets[g["index"]]
            if any("coreoffset" not in g for g in gpus):
                api_offsets = _nvapi_core_offsets([g for g in gpus if "coreoffset" not in g])
                for g in gpus:
                    if "coreoffset" not in g and g.get("index") in api_offsets:
                        g["coreoffset"] = api_offsets[g["index"]]
        except Exception as e:
            print(f"Error reading GPU core offsets: {e}")
    global _last_gpu_count
    if gpus:
        _last_gpu_count = len(gpus)
    elif _last_gpu_count:
        return _gpu_failure_placeholders("nvidia-smi returned no GPU data")
    return gpus
def has_nvidia_gpu():
    if platform.system() != "Windows":
        return False
    try:
        if _gpu_tool_allowed("nvidia-smi"):
            result = subprocess.run(["nvidia-smi", "-L"], capture_output=True, text=True, timeout=GPU_TOOL_TIMEOUT_SECONDS)
            _gpu_tool_record("nvidia-smi", result.returncode == 0, f"nvidia-smi -L rc={result.returncode}")
            if result.returncode == 0 and "GPU" in result.stdout:
                return True
    except Exception as e:
        _gpu_tool_record("nvidia-smi", False, f"nvidia-smi -L {type(e).__name__}", timed_out=isinstance(e, subprocess.TimeoutExpired))
    if WMI_AVAILABLE:
        try:
            import pythoncom
            pythoncom.CoInitialize()
            try:
                w = wmi.WMI()
                gpus = w.Win32_VideoController()
                for gpu in gpus:
                    if "nvidia" in gpu.Name.lower():
                        return True
            finally:
                pythoncom.CoUninitialize()
        except:
            pass
    return False
def _cpu_temp_debug(msg):
    """Diagnostic trace for collect_cpu_temp(), off by default"""
    if os.environ.get("RIGCONTROL_CPU_TEMP_DEBUG", "").strip().lower() in ("1", "true", "yes", "on"):
        print(f"[cpu_temp] {msg}", flush=True)
def collect_cpu_temp():
    """Get CPU temperature for Windows - similar structure to Ubuntu version"""
    if platform.system() != "Windows":
        return None
    try:
        import pythoncom
        pythoncom.CoInitialize()
        try:
            w = wmi.WMI(namespace="root\\wmi")
            temperatures = w.MSAcpi_ThermalZoneTemperature()
            if not temperatures:
                _cpu_temp_debug("1) MSAcpi_ThermalZoneTemperature returned no entries - this board/BIOS doesn't expose ACPI thermal zones to WMI")
            for temp_obj in temperatures or []:
                if hasattr(temp_obj, 'CurrentTemperature'):
                    temp_kelvin = temp_obj.CurrentTemperature / 10.0
                    celsius = temp_kelvin - 273.15
                    if -20 <= celsius <= 120:
                        _cpu_temp_debug(f"1) MSAcpi_ThermalZoneTemperature succeeded: {celsius:.1f}C")
                        return round(celsius, 1)
                    _cpu_temp_debug(f"1) MSAcpi_ThermalZoneTemperature out of range: {celsius:.1f}C, ignoring")
        finally:
            pythoncom.CoUninitialize()
    except Exception as e:
        _cpu_temp_debug(f"1) MSAcpi_ThermalZoneTemperature raised: {e}")
    try:
        result = subprocess.run(
            'tasklist /fi "imagename eq OpenHardwareMonitor.exe"',
            shell=True,
            capture_output=True,
            text=True,
            timeout=2
        )
        if "OpenHardwareMonitor.exe" in result.stdout:
            ps_script = (
                "try { "
                "$temp = Get-WmiObject -Namespace root/OpenHardwareMonitor -Class Sensor | "
                "Where-Object {$_.SensorType -eq 'Temperature' -and $_.Name -match 'CPU|Core|Package'} | "
                "Sort-Object Value -Descending | Select-Object -First 1; "
                "if ($temp) { [math]::Round($temp.Value, 1) } else { $null } "
                "} catch { $null }"
            )
            result = subprocess.run(
                ["powershell", "-NoProfile", "-NonInteractive", "-Command", ps_script],
                capture_output=True,
                text=True,
                timeout=3
            )
            if result.returncode == 0 and result.stdout.strip():
                temp = float(result.stdout.strip())
                if -20 <= temp <= 120:
                    _cpu_temp_debug(f"2) OpenHardwareMonitor succeeded: {temp}C")
                    return temp
                _cpu_temp_debug(f"2) OpenHardwareMonitor out of range: {temp}C, ignoring")
            else:
                _cpu_temp_debug(f"2) OpenHardwareMonitor.exe is running but WMI query returned nothing (rc={result.returncode}, stdout={result.stdout!r}, stderr={result.stderr!r})")
        else:
            _cpu_temp_debug("2) OpenHardwareMonitor.exe is not running - skipped")
    except Exception as e:
        _cpu_temp_debug(f"2) OpenHardwareMonitor check raised: {e}")
    try:
        ps_script = (
            "try { "
            "$temps = Get-WmiObject -Namespace root/LibreHardwareMonitor -Class Sensor | "
            "Where-Object {$_.SensorType -eq 'Temperature' -and $_.Name -match 'CPU|Core|Package'} | "
            "Sort-Object Value -Descending; "
            "if ($temps) { [math]::Round(($temps | Select-Object -First 1).Value, 1) } else { $null } "
            "} catch { $null }"
        )
        result = subprocess.run(
            ["powershell", "-NoProfile", "-NonInteractive", "-Command", ps_script],
            capture_output=True,
            text=True,
            timeout=3
        )
        if result.returncode == 0 and result.stdout.strip():
            temp = float(result.stdout.strip())
            if -20 <= temp <= 120:
                _cpu_temp_debug(f"3) LibreHardwareMonitor succeeded: {temp}C")
                return temp
            _cpu_temp_debug(f"3) LibreHardwareMonitor out of range: {temp}C, ignoring")
        else:
            _cpu_temp_debug(f"3) LibreHardwareMonitor WMI query returned nothing - likely not installed/running, or its 'Expose WMI' option is off (rc={result.returncode}, stdout={result.stdout!r}, stderr={result.stderr!r})")
    except Exception as e:
        _cpu_temp_debug(f"3) LibreHardwareMonitor query raised: {e}")
    try:
        result = subprocess.run(
            'wmic /namespace:\\\\root\\wmi PATH MSAcpi_ThermalZoneTemperature get CurrentTemperature /format:value',
            shell=True,
            capture_output=True,
            text=True,
            timeout=2,
            encoding='utf-8',
            errors='ignore'
        )
        if result.returncode == 0:
            import re
            match = re.search(r'CurrentTemperature=(\d+)', result.stdout)
            if match:
                temp_decikelvin = float(match.group(1))
                celsius = (temp_decikelvin / 10.0) - 273.15
                if -20 <= celsius <= 120:
                    _cpu_temp_debug(f"4) wmic succeeded: {celsius:.1f}C")
                    return round(celsius, 1)
                _cpu_temp_debug(f"4) wmic out of range: {celsius:.1f}C, ignoring")
            else:
                _cpu_temp_debug(f"4) wmic returned no CurrentTemperature field (stdout={result.stdout!r}) - same ACPI limitation as method 1, or wmic is unavailable/removed on this Windows build")
        else:
            _cpu_temp_debug(f"4) wmic exited non-zero (rc={result.returncode}, stderr={result.stderr!r}) - wmic may have been removed (Windows 11 23H2+ drops it by default)")
    except Exception as e:
        _cpu_temp_debug(f"4) wmic raised: {e}")
    try:
        if hasattr(psutil, "sensors_temperatures"):
            temps = psutil.sensors_temperatures()
            if temps:
                for name, entries in temps.items():
                    name_lower = name.lower()
                    if any(keyword in name_lower for keyword in ['cpu', 'core', 'package', 'k10', 'coretemp']):
                        for entry in entries:
                            if entry.current:
                                _cpu_temp_debug(f"5) psutil succeeded via '{name}': {entry.current}C")
                                return round(entry.current, 1)
                all_temps = []
                for name, entries in temps.items():
                    for entry in entries:
                        if entry.current and -20 <= entry.current <= 120:
                            all_temps.append(entry.current)
                if all_temps:
                    _cpu_temp_debug(f"5) psutil succeeded (highest of {len(all_temps)} sensors): {max(all_temps)}C")
                    return round(max(all_temps), 1)
            _cpu_temp_debug("5) psutil.sensors_temperatures() returned nothing (expected - not implemented on Windows)")
        else:
            _cpu_temp_debug("5) psutil.sensors_temperatures not available on this platform (expected on Windows) - skipped")
    except Exception as e:
        _cpu_temp_debug(f"5) psutil.sensors_temperatures raised: {e}")
    try:
        result = subprocess.run(
            'powershell "try { '
            '$temp = Get-WmiObject MSAcpi_ThermalZoneTemperature -Namespace root/wmi -ErrorAction Stop | '
            'Select-Object -First 1 | Select-Object -ExpandProperty CurrentTemperature; '
            '[math]::Round(($temp/10) - 273.15, 1) '
            '} catch { $null }"',
            shell=True,
            capture_output=True,
            text=True,
            timeout=3
        )
        if result.returncode == 0 and result.stdout.strip():
            temp = float(result.stdout.strip())
            if -20 <= temp <= 120:
                _cpu_temp_debug(f"6) PowerShell WMI succeeded: {temp}C")
                return temp
            _cpu_temp_debug(f"6) PowerShell WMI out of range: {temp}C, ignoring")
        else:
            _cpu_temp_debug(f"6) PowerShell WMI returned nothing (rc={result.returncode}, stdout={result.stdout!r}, stderr={result.stderr!r}) - same ACPI limitation as method 1")
    except Exception as e:
        _cpu_temp_debug(f"6) PowerShell WMI raised: {e}")
    _cpu_temp_debug("All 6 methods failed - returning None. If method 1/4/6 all report 'no ACPI thermal zone data', install and run LibreHardwareMonitor with its WMI/'Remote Web Server' option enabled so method 3 can pick it up.")
    return None
def collect_cpu_usage():
    return psutil.cpu_percent(interval=0.1)
def collect_load():
    """Get load averages in Linux format (load1, load5, load15)"""
    cpu_count = psutil.cpu_count()
    current_load = psutil.cpu_percent(interval=0.1) / 100.0 * cpu_count
    load_rounded = round(current_load, 2)
    return {
        "1m": load_rounded,
        "5m": load_rounded,
        "15m": load_rounded
    }
def collect_memory():
    mem = psutil.virtual_memory()
    return {
        "total_mb": mem.total // (1024 * 1024),
        "used_mb": mem.used // (1024 * 1024),
        "free_mb": mem.available // (1024 * 1024),
        "percent": mem.percent
    }
def collect_network():
    """rx_bytes/tx_bytes are raw cumulative counters via psutil.net_io_counters() (reset on reboot) - used"""
    try:
        c1 = psutil.net_io_counters()
        sample_window_s = 0.5
        time.sleep(sample_window_s)
        c2 = psutil.net_io_counters()
        rx_mbps = max(0.0, (c2.bytes_recv - c1.bytes_recv) * 8 / (sample_window_s * 1_000_000))
        tx_mbps = max(0.0, (c2.bytes_sent - c1.bytes_sent) * 8 / (sample_window_s * 1_000_000))
        return {
            "rx_bytes": c2.bytes_recv, "tx_bytes": c2.bytes_sent,
            "rx_mbps": round(rx_mbps, 3), "tx_mbps": round(tx_mbps, 3),
        }
    except Exception:
        return {"rx_bytes": 0, "tx_bytes": 0, "rx_mbps": 0, "tx_mbps": 0}
def extract_pool_host(pool_str: str) -> str:
    """Extract the bare host:port from any pool URL string (strips only the scheme prefix, e.g"""
    if not pool_str:
        return ""
    if "://" in pool_str:
        return pool_str.split("://")[1]
    return pool_str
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
    host = os.environ.get("BZMINER_API_HOST", "127.0.0.1")
    port = int(os.environ.get("BZMINER_API_PORT", "4014"))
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
    host = os.environ.get("RIGEL_API_HOST", "127.0.0.1")
    port = int(os.environ.get("RIGEL_API_PORT", "5000"))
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
    gpu_host = os.environ.get("SRBMINER_MULTI_API_HOST",
               os.environ.get("SRBMINER_API_HOST",
               os.environ.get("SRBMINER_GPU_API_HOST", "127.0.0.1")))
    gpu_port = int(os.environ.get("SRBMINER_MULTI_API_PORT",
               os.environ.get("SRBMINER_API_PORT",
               os.environ.get("SRBMINER_GPU_API_PORT", "21550"))))
    cpu_host = os.environ.get("SRBMINER_CPU_API_HOST", "127.0.0.1")
    cpu_port = int(os.environ.get("SRBMINER_CPU_API_PORT", "21551"))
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
def collect_wildrig_stats():
    return _collect_wildrig_family("WILDRIG", "wildrig")
def collect_wildrig_ng_stats():
    return _collect_wildrig_family("WILDRIG_NG", "wildrig-ng")
def _collect_wildrig_family(prefix, miner_name):
    host = os.environ.get(f"{prefix}_API_HOST") or os.environ.get("WILDRIG_API_HOST", "127.0.0.1")
    port = int(os.environ.get(f"{prefix}_API_PORT") or os.environ.get("WILDRIG_API_PORT", "4000"))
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
def collect_lolminer_stats():
    host = os.environ.get("LOLMINER_API_HOST", "127.0.0.1")
    port = int(os.environ.get("LOLMINER_API_PORT", "8020"))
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
    host = os.environ.get("ONEZEROMINER_API_HOST", "127.0.0.1")
    port = int(os.environ.get("ONEZEROMINER_API_PORT", "3001"))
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
    host = os.environ.get("GMINER_API_HOST", "127.0.0.1")
    port = int(os.environ.get("GMINER_API_PORT", "10050"))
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
    return collect_xmrig_stats("rabid-miner-cpu", os.environ.get("RABID_MINER_CPU_API_HOST", "127.0.0.1"), int(os.environ.get("RABID_MINER_CPU_API_PORT", "18080")), False)
def collect_xmrig_stats(miner_name="xmrig", cpu_host=None, cpu_port=None, with_gpu=True):
    """Collect XMRig stats from CPU and/or GPU instances"""
    if cpu_host is None:
        cpu_host = os.environ.get("XMRIG_CPU_API_HOST", os.environ.get("XMRIG_API_HOST", "127.0.0.1"))
    if cpu_port is None:
        cpu_port = int(os.environ.get("XMRIG_CPU_API_PORT", os.environ.get("XMRIG_API_PORT", "18080")))
    gpu_host = os.environ.get("XMRIG_GPU_API_HOST", "127.0.0.1")
    gpu_port = int(os.environ.get("XMRIG_GPU_API_PORT", "18081"))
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
        return _build_miner_result("offline", miner_name, error="Both XMRig instances unavailable" if with_gpu else f"{miner_name} api unavailable")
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
def collect_trex_stats():
    host = os.environ.get("TREX_API_HOST", "127.0.0.1")
    port = int(os.environ.get("TREX_API_PORT", "4067"))
    with urllib.request.urlopen(f"http://{host}:{port}/summary", timeout=5) as _resp:
        data = json.loads(_resp.read().decode("utf-8"))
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
def collect_nbminer_stats():
    host = os.environ.get("NBMINER_API_HOST", "127.0.0.1")
    port = int(os.environ.get("NBMINER_API_PORT", "22333"))
    url = f"http://{host}:{port}/api/v1/status"
    try:
        with urllib.request.urlopen(url, timeout=1.0) as resp:
            data = json.loads(resp.read().decode("utf-8"))
    except Exception as e:
        return _build_miner_result("offline", "nbminer", error=str(e))
    algo = data.get("miner", {}).get("algorithm")
    algorithms = []
    gpu_entries = []
    if algo:
        hashrate = data.get("miner", {}).get("total_hashrate_raw", 0)
        hashrate_hs = float(hashrate)
        devices = data.get("miner", {}).get("devices", [])
        thread_hashrates = {}
        if isinstance(devices, list):
            for i, device in enumerate(devices):
                device_hashrate = device.get("hashrate_raw", 0)
                if device_hashrate:
                    thread_hashrates[f"gpu_{i}"] = device_hashrate
                gpu_entries.append(_build_gpu_entry(
                    device.get("id", i),
                    name=device.get("name"),
                    hashrate_hs=device_hashrate,
                ))
        algorithms.append(_build_algo_entry(
            algo,
            hashrate_hs=hashrate_hs,
            accepted_shares=data.get("stratum", {}).get("accepted_shares"),
            rejected_shares=data.get("stratum", {}).get("rejected_shares"),
            pool=data.get("stratum", {}).get("url", "").split("://")[-1].split(":")[0] if data.get("stratum", {}).get("url") else None,
            thread_hashrates=thread_hashrates if thread_hashrates else None,
        ))
    return _build_miner_result(
        "ok", "nbminer",
        miner_version=data.get("miner", {}).get("version"),
        uptime_s=data.get("miner", {}).get("runtime"),
        algorithms=algorithms,
        gpus=gpu_entries,
    )
def _decode_log_bytes(data):
    """Decode miner log bytes to text, tolerating both UTF-8/ASCII and UTF-16 - including a single chunk"""
    if data.startswith(b"\xff\xfe") or data.startswith(b"\xfe\xff"):
        data = data[2:]
    return data.replace(b"\x00", b"").decode("utf-8", errors="ignore")
def _tail_file(path, max_bytes=131072):
    """Read the last max_bytes of a file as text (cheap tail, no deps)"""
    try:
        with open(path, "rb") as f:
            f.seek(0, os.SEEK_END)
            size = f.tell()
            f.seek(max(0, size - max_bytes))
            data = f.read()
        return _decode_log_bytes(data)
    except Exception:
        return None
_log_event_state = {}
def _read_new_log_bytes(path, state, restart_threshold_bytes=1048576):
    """Read only what's been appended to `path` since the last call for this state dict (tracked via"""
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
                    return _decode_log_bytes(new_tail)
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
        return _decode_log_bytes(data)
    except Exception:
        return None
def _keryx_bin_for(display_name, default_bin):
    """Resolves a keryx binary's path via <NAME>_BIN (KERYX_MINER_BIN / KERYX_MINER_SUPR_BIN, sanitized"""
    prefix = re.sub(r"[^A-Za-z0-9]+", "_", display_name).strip("_").upper()
    return os.environ.get(f"{prefix}_BIN", "").strip() or default_bin
def _detect_keryx_variant():
    """Checks the actually-running process list for keryx-miner-supr.exe vs plain keryx-miner.exe (checked"""
    try:
        for proc in psutil.process_iter(['name']):
            try:
                proc_name = (proc.info['name'] or "").lower()
            except (psutil.NoSuchProcess, psutil.AccessDenied, psutil.ZombieProcess):
                continue
            if "keryx-miner-supr" in proc_name:
                return "keryx-miner-supr", _keryx_bin_for("keryx-miner-supr", KERYX_MINER_SUPR_BIN_DEFAULT)
        for proc in psutil.process_iter(['name']):
            try:
                proc_name = (proc.info['name'] or "").lower()
            except (psutil.NoSuchProcess, psutil.AccessDenied, psutil.ZombieProcess):
                continue
            if "keryx-miner" in proc_name:
                return "keryx-miner", _keryx_bin_for("keryx-miner", KERYX_MINER_BIN_DEFAULT)
    except Exception:
        pass
    return "keryx-miner-supr", _keryx_bin_for("keryx-miner-supr", KERYX_MINER_SUPR_BIN_DEFAULT)
_keryx_version_cache = {"version": "", "last_uptime_s": None}
def _query_keryx_version(bin_path):
    """Runs `<bin_path> --version` and returns its first line, or "" on any failure (binary missing"""
    try:
        out = subprocess.run(
            [bin_path, "--version"], capture_output=True, text=True, timeout=2.0
        )
        text = (out.stdout or out.stderr or "").strip()
        return text.splitlines()[0] if text else ""
    except Exception:
        return ""
def collect_keryx_stats():
    """keryx-miner 0.3.7+ exposes a small JSON stats API on 127.0.0.1:3338 (KERYX_API_HOST/KERYX_API_PORT"""
    _keryx_bin_path = _keryx_bin_path_override()
    if _keryx_bin_path:
        display_name, bin_path = _custom_miner_display_name(), _keryx_bin_path
    else:
        display_name, bin_path = _detect_keryx_variant()
    _name_prefix = re.sub(r"[^A-Za-z0-9]+", "_", display_name).strip("_").upper()
    api_host = os.environ.get(f"{_name_prefix}_API_HOST", os.environ.get("KERYX_API_HOST", KERYX_API_HOST_DEFAULT))
    api_port = int(os.environ.get(f"{_name_prefix}_API_PORT", os.environ.get("KERYX_API_PORT", KERYX_API_PORT_DEFAULT)))
    data = None
    last_err = None
    for path in ("/stats", "/v1/miner/stats"):
        try:
            with urllib.request.urlopen(f"http://{api_host}:{api_port}{path}", timeout=2.0) as r:
                data = json.loads(r.read().decode())
            break
        except Exception as e:
            last_err = e
    if data is None:
        return _build_miner_result("error", display_name,
                                    error=f"keryx-miner API unreachable at {api_host}:{api_port} (/stats, /v1/miner/stats): {last_err}")
    device_re = re.compile(r"#(\d+)\s*\(([^)]+)\)")
    raw_devices = data.get("devices", []) or []
    parsed_devices = []
    for i, dev in enumerate(raw_devices):
        dev_id = dev.get("id") or dev.get("name") or ""
        m = device_re.search(dev_id)
        idx  = int(m.group(1)) if m else i
        name = m.group(2).strip() if m else dev_id
        parsed_devices.append((idx, name, dev.get("hashrate_hs", 0)))
    parsed_devices.sort(key=lambda d: d[0])
    total_hr_hs = data.get("total_hashrate_hs", 0)
    if "accepted_blocks" in data or "rejected_blocks" in data:
        accepted_blocks = data.get("accepted_blocks", 0)
        rejected_blocks = data.get("rejected_blocks", 0)
    else:
        shares = data.get("shares") or {}
        accepted_blocks = shares.get("accepted", 0)
        rejected_blocks = shares.get("rejected", 0)
    uptime_s = data.get("uptime_s", 0)
    if data.get("version"):
        _keryx_version_cache["version"] = f"{display_name} {data['version']}"
    else:
        last_uptime = _keryx_version_cache["last_uptime_s"]
        if last_uptime is None or uptime_s < last_uptime:
            _keryx_version_cache["version"] = _query_keryx_version(bin_path)
    _keryx_version_cache["last_uptime_s"] = uptime_s
    single_gpu = len(parsed_devices) == 1
    gpus = [
        _build_gpu_entry(
            idx, name=name, hashrate_hs=hr,
            accepted_shares=accepted_blocks if single_gpu else None,
            rejected_shares=rejected_blocks if single_gpu else None,
        )
        for idx, name, hr in parsed_devices
    ]
    return _build_miner_result(
        "ok", data.get("miner") or display_name,
        miner_version=_keryx_version_cache["version"],
        uptime_s=uptime_s,
        algorithms=[_build_algo_entry(
            "keryxhash",
            hashrate_hs=total_hr_hs,
            accepted_shares=accepted_blocks,
            rejected_shares=rejected_blocks,
        )],
        gpus=gpus,
        synced=data.get("synced"),
        mining_address=data.get("mining_address", ""),
    )
_KERYXD_MAX_PLAUSIBLE_BATCH = 1000
_keryxd_pid_cache = {"pid": None}
def _get_keryxd_pid():
    """Return keryxd's current PID (int), or None if it's not running"""
    try:
        for proc in psutil.process_iter(['pid', 'name']):
            try:
                if proc.info['name'] and proc.info['name'].lower().startswith('keryxd'):
                    return proc.info['pid']
            except (psutil.NoSuchProcess, psutil.AccessDenied, psutil.ZombieProcess):
                continue
    except Exception:
        pass
    return None
def collect_keryxd_stats():
    """keryxd (the Keryx node itself, not the miner) logs to stdout"""
    default_log_path = os.path.join(os.environ.get("TEMP", "C:\\Temp"), "keryxd.log")
    log_path = os.environ.get("KERYXD_LOG_PATH", default_log_path)
    log_style = os.environ.get("KERYXD_LOG_STYLE", "").strip().lower()
    line_re = re.compile(
        r"^\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}:\d{2}\.\d+[+-]\d{2}:\d{2}[ \t]+"
        r"\[[A-Za-z]+\s*\][ \t]+Accepted[ \t]+(\d+)[ \t]+blocks?"
        r"(?:[^\n]*?[ \t](\d+)[ \t]+via[ \t]+submit[ \t]+blocks?)?",
        re.MULTILINE,
    )
    use_submit_only = (log_style == "blocks")
    current_pid = _get_keryxd_pid()
    keryxd_restarted = (
        current_pid is not None
        and _keryxd_pid_cache["pid"] is not None
        and current_pid != _keryxd_pid_cache["pid"]
    )
    _keryxd_pid_cache["pid"] = current_pid
    share_state = _log_event_state.setdefault(
        log_path, {"offset": 0, "accepted_shares": 0}
    )
    new_text = _read_new_log_bytes(log_path, share_state)
    if new_text is None:
        return _build_miner_result("error", "keryxd", error=f"could not read log file '{log_path}'")
    if share_state.get("reset") or keryxd_restarted:
        share_state["accepted_shares"] = 0
    for match in line_re.finditer(new_text):
        if use_submit_only:
            n = int(match.group(2)) if match.group(2) else 0
        else:
            n = int(match.group(1))
        if n > _KERYXD_MAX_PLAUSIBLE_BATCH:
            continue
        share_state["accepted_shares"] += n
    accepted_shares = share_state["accepted_shares"]
    return _build_miner_result(
        "ok", "keryxd",
        algorithms=[_build_algo_entry("keryxd-node", hashrate_hs=accepted_shares)],
    )
_CUSTOM_HASHRATE_RE = re.compile(
    r"([\d]+(?:\.\d+)?)\s*([kKmMgGtTpP]?)h(?:ash(?:es)?)?\s*/\s*s", re.IGNORECASE
)
_CUSTOM_ACCEPTED_RE = re.compile(r"accepted[^\d\n]{0,10}(\d+)", re.IGNORECASE)
_CUSTOM_REJECTED_RE = re.compile(r"rejected[^\d\n]{0,10}(\d+)", re.IGNORECASE)
_CUSTOM_HASHRATE_UNIT_MULTIPLIER = {"": 1, "k": 1e3, "m": 1e6, "g": 1e9, "t": 1e12, "p": 1e15}
_CUSTOM_LOG_VERSION_RE = re.compile(r"(suprminer[-\w]*|quanpool-miner)[\s_:]+v?(\d+(?:\.\d+)+\S*)", re.IGNORECASE)
_custom_log_version_cache = {"pid": None, "name": "", "version": ""}
def _detect_custom_log_miner(log_text=""):
    """Finds the running custom_log miner process and returns (display_name, version)"""
    try:
        for proc in psutil.process_iter(['name', 'exe']):
            try:
                proc_name = proc.info.get('name') or ""
                low = proc_name.lower()
                match = next((n for n in CUSTOM_LOG_MINER_NAMES if n in low), None)
                if not match:
                    continue
                pid = proc.pid
                exe_path = proc.info.get('exe') or ""
            except (psutil.NoSuchProcess, psutil.AccessDenied, psutil.ZombieProcess):
                continue
            if pid == _custom_log_version_cache["pid"] and _custom_log_version_cache["version"]:
                return match, _custom_log_version_cache["version"]
            version = ""
            if exe_path:
                try:
                    out = subprocess.run([exe_path, "--version"], capture_output=True, text=True, timeout=2.0)
                    if out.returncode == 0:
                        text = (out.stdout or out.stderr or "").strip()
                        version = text.splitlines()[0] if text else ""
                except Exception:
                    version = ""
            if not version and log_text:
                m = None
                for m in _CUSTOM_LOG_VERSION_RE.finditer(log_text):
                    pass
                if m:
                    version = f"{m.group(1)} {m.group(2)}"
            _custom_log_version_cache["pid"] = pid if version else None
            _custom_log_version_cache["version"] = version
            return match, version
    except Exception:
        pass
    return CUSTOM_LOG_MINER_DISPLAY_NAME, ""
def collect_custom_log_miner_stats():
    """Best-effort telemetry for a custom miner with no known stats API, scraped from its own log file"""
    log_path = _custom_miner_log_path()
    tail_bytes = int(os.environ.get("CUSTOM_LOG_TAIL_BYTES", "65536"))
    text = _tail_file(log_path, max_bytes=tail_bytes)
    display_name, detected_version = _detect_custom_log_miner(text or "")
    if text is None:
        return _build_miner_result("error", display_name, error=f"could not read log file '{log_path}'")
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
        "ok", display_name,
        miner_version=detected_version,
        algorithms=[_build_algo_entry(
            "unknown",
            hashrate_hs=hashrate_hs,
            accepted_shares=accepted_shares,
            rejected_shares=rejected_shares,
        )],
    )
_host_info_cache = {"base": None, "cuda": None, "tries": 0}
def collect_host_info():
    """Host details for the dashboard: os, arch and, with an NVIDIA card, gpu_vendor and the CUDA version from the nvidia-smi header ( read until found, at most 3 tries per agent start )"""
    c = _host_info_cache
    if c["base"] is None:
        rel = platform.release()
        try:
            if rel == "10" and sys.getwindowsversion().build >= 22000:
                rel = "11"
        except Exception:
            pass
        c["base"] = {"os": f"Windows {rel}", "arch": platform.machine()}
    out = dict(c["base"])
    if c["cuda"] is None and c["tries"] < 3 and platform.system() == "Windows" and _gpu_tool_allowed("nvidia-smi"):
        c["tries"] += 1
        try:
            result = subprocess.run(["nvidia-smi"], capture_output=True, text=True, timeout=GPU_TOOL_TIMEOUT_SECONDS)
            _gpu_tool_record("nvidia-smi", result.returncode == 0, f"nvidia-smi header rc={result.returncode}")
            m = re.search(r"CUDA (?:UMD )?Version:\s*([0-9.]+)", result.stdout or "")
            if m:
                c["cuda"] = m.group(1)
        except Exception:
            pass
    if c["cuda"]:
        out["cuda"] = c["cuda"]
        out["gpu_vendor"] = "nvidia"
    return out
def collect_full_stats():
    gpu_present = has_nvidia_gpu()
    gpu_list = collect_gpu_stats() if gpu_present else []
    stats = {
        "rig": RIG_NAME,
        "timestamp": int(time.time()),
        "cpu_temp": None,
        "cpu_usage": collect_cpu_usage(),
        "load": collect_load(),
        "memory": collect_memory(),
        "network": collect_network(),
        "lan_ip": collect_lan_ip(),
        "cpu_info": collect_cpu_info(),
        "system_uptime_seconds": collect_system_uptime(),
        "gpu_present": gpu_present,
        "gpus": gpu_list,
        "gpu_count": len(gpu_list),
        "exclude_from_totals": EXCLUDE_FROM_TOTALS,
        "platform": platform.system(),
        "platform_version": platform.version(),
        "host_info": collect_host_info(),
    }
    detected_miners = detect_running_miners()
    stats["detected_miners"] = detected_miners
    miner_stats = collect_miner_stats_based_on_processes()
    stats.update(miner_stats)
    try:
        cpu_service_result = subprocess.run(
            'sc query CPU_Miner_Service',
            shell=True,
            capture_output=True,
            text=True
        )
        if cpu_service_result.returncode == 0 and "RUNNING" in cpu_service_result.stdout:
            stats["cpu_service"] = {
                "state": "active",
                "uptime_seconds": 0
            }
        else:
            stats["cpu_service"] = {
                "state": "inactive",
                "uptime_seconds": 0
            }
    except:
        stats["cpu_service"] = {
            "state": "unknown",
            "uptime_seconds": 0
        }
    try:
        gpu_service_result = subprocess.run(
            'sc query GPU_Miner_Service',
            shell=True,
            capture_output=True,
            text=True
        )
        if gpu_service_result.returncode == 0 and "RUNNING" in gpu_service_result.stdout:
            stats["gpu_service"] = {
                "state": "active",
                "uptime_seconds": 0
            }
        else:
            stats["gpu_service"] = {
                "state": "inactive",
                "uptime_seconds": 0
            }
    except:
        stats["gpu_service"] = {
            "state": "unknown",
            "uptime_seconds": 0
        }    
    try:
        _mcdir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "miner-control")
        if _mcdir not in sys.path:
            sys.path.insert(0, _mcdir)
        import rigcontrol_miner_control_win as _mc
        for _slot in ("cpu", "gpu", "aux"):
            _state = _mc.slot_state(_slot)
            if _state is not None:
                stats[f"{_slot}_service"] = {"state": _state, "uptime_seconds": 0}
    except Exception:
        pass
    stats["docker"] = collect_docker_containers()
    return stats
if __name__ == "__main__":
    stats = collect_full_stats()
    print(json.dumps(stats, indent=2))
