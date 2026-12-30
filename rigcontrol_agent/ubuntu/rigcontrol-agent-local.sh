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
TELEMETRY_SHARE_SECONDS=5
API_DISCOVERY=0
MINER_CONTAINER_RESTRICT=1
#MINER_CONTAINER_CONTAINS=
MINER_CONTAINER_STARTS_WITH=octa_idle_job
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
# TELEMETRY_SHARE_SECONDS: (default 5, 0 = off) the agent and the watchdog share one telemetry collection newer than this many seconds, one lock so only one of them runs the GPU tools at a time
# API_DISCOVERY: (default 0) 1 = when a custom miner or unknown binary has no api port set (or the set port gives no stats), look at the TCP ports the miner listens on, use the first JSON api with a hashrate; 0 = only the ports from the flightsheet / rigcontrol-agent.conf
# MINER_CONTAINER_RESTRICT: (default 1) 1 = only a running container whose name is in the two lists below is accepted as a mining container ( api calls, stats, container miner detection, the watchdog Restart Docker ), so an empty list accepts no container and a rental container with open ports is never looked at; 0 = every container counts, the lists are ignored
# MINER_CONTAINER_CONTAINS / MINER_CONTAINER_STARTS_WITH: (default empty) idle mining container names, words ( comma separated, no case ): a container whose name contains / starts with one of them is accepted while MINER_CONTAINER_RESTRICT is 1, e.g. octa_idle_job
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
