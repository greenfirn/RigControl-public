sudo mkdir -p /etc/rigcontrol
sudo tee /etc/rigcontrol/miner-control.conf > /dev/null <<'MINER_CONTROL_CONF_EOF'
# miner-control.conf - settings for miner-control.sh (idle miner watcher, docker / podman, no-container)
# Written by miner-control.conf.sh to /etc/rigcontrol/miner-control.conf ( re-run it to reset, or edit the file in place ).
# Loaded by miner-control.sh at start (path override: Environment="MINER_CONTROL_CONF=..." in the service).
# Every value uses ${VAR:-default}, so a value set in the systemd service Environment= wins over this file.
# Restart after editing:  sudo systemctl restart miner-control_gpu   (or _cpu / _aux)
#
# Default ( idle mining ): miner stops as soon as any non-ignored container starts, and starts again
# once none has been running for IDLE_CONFIRM_LOOPS checks in a row. See the watch lists to invert this.

# Always write the miner log file ( /run/rigcontrol/<type>_miner.log ), also for miners with an api.
ALWAYS_LOGS="${ALWAYS_LOGS:-true}"

# true = miner runs in a screen session named after the service ( view: sudo screen -r <gpu|cpu|aux> ), stopped with Ctrl+C then quit.
# false = no screen: miner runs in its own process group, output goes to the service journal ( journalctl -u <service> -f ), stopped with SIGINT then SIGKILL.
SCREEN_SESSION="${SCREEN_SESSION:-true}"

# --- Mode ---
# Idle mining ( miner runs only while no container is running ) is the default: leave the watch lists below empty.
# Which container engines to watch ( both can be true ). Needs the engine installed.
# Both false = no container watching: the miner just runs while the service is active ( watch lists and ignored images unused ).
DOCKER="${DOCKER:-true}"
# Images starting with one of these are always ignored on docker ( never start/stop the miner ), checked before the watch lists.
# DOCKER_IGNORED_IMAGES=("octaspace/idle" "nosana/helper")
DOCKER_IGNORED_IMAGES=()
# Container name prefixes that are always ignored on docker, e.g. ("tunnel-api-" "frpc-api-").
DOCKER_IGNORED_CONTAINERS=()
# Watch lists, see "Watch for container / image" below. Container names ( exact ) / image prefixes on docker.
# DOCKER_WATCH_CONTAINERS=("octa-job" "clore-job")
# DOCKER_WATCH_IMAGES=("octaspace/" "cloreai/")
DOCKER_WATCH_CONTAINERS=()
DOCKER_WATCH_IMAGES=()

PODMAN="${PODMAN:-false}"
# Same for podman.
PODMAN_IGNORED_IMAGES=()
PODMAN_IGNORED_CONTAINERS=()
# Name of a docker container that runs podman inside ( Nosana: podman ), podman is then reached with docker exec. Empty = podman on the host.
PODMAN_IN_DOCKER_CONTAINER="${PODMAN_IN_DOCKER_CONTAINER:-}"
# Same for podman.
PODMAN_WATCH_CONTAINERS=()
PODMAN_WATCH_IMAGES=()

# --- Watch for container / image ---
# All four watch lists above empty = idle mining: miner runs only while NO container is running ( ignored images excluded ).
# Any of them filled = miner runs only while a matching container IS running ( matched on the engine it runs on ), stops when none are.
# Other containers are ignored. An engine with empty lists matches nothing while another engine has a list.

# Consecutive "no containers" checks required before the miner is started ( idle mining only )
IDLE_CONFIRM_LOOPS="${IDLE_CONFIRM_LOOPS:-7}"

# Seconds between those checks
IDLE_CHECK_INTERVAL="${IDLE_CHECK_INTERVAL:-2}"

# Seconds to wait after a container stops ( stop / die / kill / destroy event ) before deciding what to do.
# A container restart sends a stop event then a start event a second or two later; this pause lets
# the restart finish so the miner is not stopped / started needlessly. 0 = act immediately.
# Idle mining: after the pause the idle checks above begin and the miner starts if none are running.
# Watch lists: after the pause the miner stops if no watched container is running.
STOP_EVENT_DELAY="${STOP_EVENT_DELAY:-3}"

# Log rotation for the miner log
MAX_LOG_BYTES="${MAX_LOG_BYTES:-10485760}"
LOG_CHECK_INTERVAL="${LOG_CHECK_INTERVAL:-10}"

# Other paths (defaults shown, only uncomment to change)
# MINER_CONF=/etc/rigcontrol/miner.conf
# API_CONF=/etc/rigcontrol/api.conf
# AGENT_CONF=/etc/rigcontrol/rigcontrol-agent.conf
MINER_CONTROL_CONF_EOF
