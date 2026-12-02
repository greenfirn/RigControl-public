sudo mkdir -p /etc/rigcontrol /var/lib/rigcontrol /run/rigcontrol
[ -f /etc/rigcontrol/api.conf ] || sudo tee /etc/rigcontrol/api.conf > /dev/null <<'PORTS_EOF'
# API port configuration for all miners
# Format: <MINER_NAME_UPPERCASE>_API_HOST and <MINER_NAME_UPPERCASE>_API_PORT

# XMRig (CPU/GPU) - Default port: 18080
XMRIG_API_HOST="127.0.0.1"
XMRIG_API_PORT="18080"
XMRIG_CPU_API_HOST="127.0.0.1"
XMRIG_CPU_API_PORT="18080"
XMRIG_GPU_API_HOST="127.0.0.1"
XMRIG_GPU_API_PORT="18081"

# Rigel - Default port: 5000
RIGEL_API_HOST="127.0.0.1"
RIGEL_API_PORT="5000"

# SRBMiner-MULTI - 2 endpoints: regular (GPU) and CPU
# Regular/GPU service - Default port: 21550
SRBMINER_API_HOST="127.0.0.1"
SRBMINER_API_PORT="21550"
# CPU service - Default port: 21551
SRBMINER_GPU_API_HOST="127.0.0.1"
SRBMINER_GPU_API_PORT="21550"
SRBMINER_MULTI_API_HOST="127.0.0.1"
SRBMINER_MULTI_API_PORT="21550"
SRBMINER_CPU_API_HOST="127.0.0.1"
SRBMINER_CPU_API_PORT="21551"

# lolMiner - Default port: 8020
LOLMINER_API_HOST="127.0.0.1"
LOLMINER_API_PORT="8020"

# wildrig - Default port: 4000
WILDRIG_API_HOST="127.0.0.1"
WILDRIG_API_PORT="4000"

WILDRIG_MULTI_API_HOST="127.0.0.1"
WILDRIG_MULTI_API_PORT="4000"

# GMiner - Default port: 10050
GMINER_API_HOST="127.0.0.1"
GMINER_API_PORT="10050"

# BZminer - Default port: 4014
BZMINER_API_HOST="127.0.0.1"
BZMINER_API_PORT="4014"

# OneZeroMiner - Default port: 3001
ONEZEROMINER_API_HOST="127.0.0.1"
ONEZEROMINER_API_PORT="3001"

# T-Rex - Default port: 4067
TREX_API_HOST="127.0.0.1"
TREX_API_PORT="4067"

# TeamRedMiner - Default port: 4028
TEAMREDMINER_API_HOST="127.0.0.1"
TEAMREDMINER_API_PORT="4028"

# NBMiner - Default port: 4070
NBMINER_API_HOST="127.0.0.1"
NBMINER_API_PORT="4070"

# PeakMiner - Default port: 4068
PEAKMINER_API_HOST="127.0.0.1"
PEAKMINER_API_PORT="4068"

# Global fallback (if miner not listed above)
API_HOST="127.0.0.1"
API_PORT="0"
PORTS_EOF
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
MIN_TELEMETRY_PULL_INTERVAL_SECONDS=5
# ===== END SERVER SETTINGS =====
# ===== USER FLAG DESCRIPTION (rigcontrol-agent.conf, read live) =====
# BROKER_HOST / BROKER_PORT / BROKER_USER / BROKER_PASS: MQTT broker (dashboard server) the agent connects to
# MQTT_TLS (default 1): 1 = encrypted connection to the broker (BROKER_PORT = broker TLS port, 8883), 0 = plain MQTT (BROKER_PORT 1883)
# MQTT_CA_FILE: CA certificate that signed the broker certificate (copy the broker's ca.crt to this path once; empty = /etc/rigcontrol/ca.crt if present, else system CAs)
# MQTT_CLIENT_CERT / MQTT_CLIENT_KEY: client certificate and key, only if the broker requires them
# MQTT_TLS_INSECURE (default 0): 1 = skip certificate/hostname verification (testing only)
# MIN_TELEMETRY_PULL_INTERVAL_SECONDS: minimum seconds between telemetry pulls
# OSN_PRIMARY (default 0): 1 = GPU + CPU/memory from OctaSpace osn only, no local GPU fallback; 0 = ignore osn, collect locally
# OSN_ALLOW_MISSING_GPU_STATS (default 1): with osn, also fetch what it leaves out without nvidia-smi (mem temp, lspci/proc); the start-up read happens regardless
# DOCKER_SKIP_GPU_STATS (default 0): 1 = skip GPU stats while a non-miner docker container is running
# OVERRIDE_LIST: docker image keywords that are GPU-stats safe (keyword match anywhere in the image name)
# BLOCK_LIST: docker image keywords that ALWAYS skip GPU stats while running (same match, values report 0)
# STATS_DB_ENABLED / STATS_DB_MAX_HISTORY_DAYS / STATS_DB_INTERVAL_SECONDS: local stats history on/off, days kept, seconds between samples
# CPU_SERVICE_NAME / GPU_SERVICE_NAME / AUX_SERVICE_NAME / WATCHDOG_SERVICE_NAME: service names the dashboard controls
# CUSTOM_MINER_BIN_GPU / _CPU / _AUX: custom miner binary per slot
# <NAME>_BIN / _API_HOST / _API_PORT / _LOG_PATH / _LOG_STYLE: per custom miner, NAME = miner name as A-Z0-9_ (LOG_STYLE=blocks counts "Accepted N blocks")
# ===== END USER FLAG DESCRIPTION =====
OSN_PRIMARY=0
#OSN_ALLOW_MISSING_GPU_STATS=1
#DOCKER_SKIP_GPU_STATS=0
OVERRIDE_LIST=""
BLOCK_LIST=""
STATS_DB_ENABLED=true
STATS_DB_MAX_HISTORY_DAYS=7
STATS_DB_INTERVAL_SECONDS=10
#CPU_SERVICE_NAME=docker_events_cpu.service
#GPU_SERVICE_NAME=docker_events_gpu.service
#AUX_SERVICE_NAME=keryxd.service
#WATCHDOG_SERVICE_NAME=rigcontrol_watchdog.service
#CUSTOM_MINER_BIN_GPU=/opt/miners/my-custom-miner/current/my-custom-miner
#CUSTOM_MINER_BIN_CPU=/opt/miners/my-custom-miner/current/my-custom-miner
#CUSTOM_MINER_BIN_AUX=/opt/miners/my-custom-miner/current/my-custom-miner
KERYX_MINER_API_HOST=127.0.0.1
KERYX_MINER_API_PORT=3338
KERYX_MINER_SUPR_API_HOST=127.0.0.1
KERYX_MINER_SUPR_API_PORT=3338
EOF
sudo chown root:root /etc/rigcontrol/rigcontrol-agent.conf
sudo chmod 600 /etc/rigcontrol/rigcontrol-agent.conf
