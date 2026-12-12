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

# true = the miner is started / stopped with the containers ( idle mining / watch lists ), as always.
# false = the miner is never started or stopped by miner-control ( something else runs it ), only the overclock profile below is applied / reset.
MINER_START_STOP="${MINER_START_STOP:-true}"

# Overclock profile to apply ( /usr/local/bin/gpu_apply_ocs.sh <algo> ) when the miner would start ( idle mining: no container, watch lists: a watched container ), with or without miner start / stop.
# Empty = the miner start applies the overclock of its own algo when the flightsheet has Apply OC on. With RESET_OC on, the clocks are reset when it would stop ( with MINER_START_STOP=false ).
OC_ALGO="${OC_ALGO:-}"

# true = /usr/local/bin/gpu_reset_poststop.sh runs when the miner / overclock profile is no longer applied ( miner stopped, or the profile ended with MINER_START_STOP=false ), also when the miner's own RESET_OC is off.
# false = only the miner's own RESET_OC decides.
RESET_OC_ON_IDLE="${RESET_OC_ON_IDLE:-false}"

# Power limit ( watts ) sent with the reset: gpu_reset_poststop.sh <watts>. Empty = the miner's own POWER_LIMIT.
RESET_POWER_LIMIT="${RESET_POWER_LIMIT:-}"

# --- Mode ---
# Idle mining ( miner runs only while no container is running ) is the default: leave the watch lists below empty.
# Which container engines to watch ( both can be true ). Needs the engine installed.
# Both false = no container watching: the miner just runs while the service is active ( watch lists and ignored images unused ).
DOCKER="${DOCKER:-true}"
# Images with one of these keywords anywhere in the name ( no case ) are always ignored on docker ( never start/stop the miner ), checked before the watch lists.
# DOCKER_IGNORED_IMAGES=("octaspace/idle" "nosana/helper")
DOCKER_IGNORED_IMAGES=()
# Container names with one of these keywords anywhere in the name ( no case ) are always ignored on docker, e.g. ("tunnel-api" "frpc-api").
DOCKER_IGNORED_CONTAINERS=()
# The same lists matched on the start of the name instead of anywhere in it ( no case ).
DOCKER_IGNORED_IMAGES_STARTS_WITH=()
DOCKER_IGNORED_CONTAINERS_STARTS_WITH=()
# Watch lists, see "Watch for container / image" below. Container name / image keywords ( anywhere in the name, no case ) on docker.
# DOCKER_WATCH_CONTAINERS=("octa-job" "clore-job")
# DOCKER_WATCH_IMAGES=("octaspace/" "cloreai/")
DOCKER_WATCH_CONTAINERS=()
DOCKER_WATCH_IMAGES=()
DOCKER_WATCH_CONTAINERS_STARTS_WITH=()
DOCKER_WATCH_IMAGES_STARTS_WITH=()

PODMAN="${PODMAN:-false}"
# Same for podman.
PODMAN_IGNORED_IMAGES=()
PODMAN_IGNORED_CONTAINERS=()
PODMAN_IGNORED_IMAGES_STARTS_WITH=()
PODMAN_IGNORED_CONTAINERS_STARTS_WITH=()
# Name of a docker container that runs podman inside ( Nosana: podman ), podman is then reached with docker exec. Empty = podman on the host.
PODMAN_IN_DOCKER_CONTAINER="${PODMAN_IN_DOCKER_CONTAINER:-}"
# Same for podman.
PODMAN_WATCH_CONTAINERS=()
PODMAN_WATCH_IMAGES=()
PODMAN_WATCH_CONTAINERS_STARTS_WITH=()
PODMAN_WATCH_IMAGES_STARTS_WITH=()

# --- Watch for container / image ---
# All watch lists above ( contains and starts with ) empty = idle mining: miner runs only while NO container is running ( ignored images excluded ).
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
