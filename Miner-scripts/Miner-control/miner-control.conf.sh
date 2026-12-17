sudo mkdir -p /etc/rigcontrol
sudo tee /etc/rigcontrol/miner-control.conf > /dev/null <<'MINER_CONTROL_CONF_EOF'
# miner-control.conf - settings for miner-control.sh ( idle miner watcher, docker / podman, no-container )
# Written by miner-control.conf.sh to /etc/rigcontrol/miner-control.conf ( re-run it to reset, or edit the file in place ).
# Loaded by miner-control.sh at start ( path override: Environment="MINER_CONTROL_CONF=..." in the service ).
# Every value uses ${VAR:-default}, so a value set in the systemd service Environment= wins over this file.
# Restart after editing:  sudo systemctl restart miner-control_gpu   ( or _cpu / _aux )
# What each setting does: see the descriptions at the bottom ( same order ).

DOCKER="${DOCKER:-true}"
PODMAN="${PODMAN:-false}"
SCREEN_SESSION="${SCREEN_SESSION:-true}"
ALWAYS_LOGS="${ALWAYS_LOGS:-true}"
LOG_EVENTS="${LOG_EVENTS:-false}"
MINER_START_STOP="${MINER_START_STOP:-true}"
FAN_ALGO="${FAN_ALGO:-}"
OC_ALGO="${OC_ALGO:-}"
RESET_OC_ON_IDLE="${RESET_OC_ON_IDLE:-false}"
RESET_POWER_LIMIT="${RESET_POWER_LIMIT:-}"
START_SCRIPT="${START_SCRIPT:-}"
STOP_SCRIPT="${STOP_SCRIPT:-}"
DOCKER_IGNORED_IMAGES=()
DOCKER_IGNORED_IMAGES_STARTS_WITH=()
DOCKER_IGNORED_CONTAINERS=()
DOCKER_IGNORED_CONTAINERS_STARTS_WITH=()
PODMAN_IGNORED_IMAGES=()
PODMAN_IGNORED_IMAGES_STARTS_WITH=()
PODMAN_IGNORED_CONTAINERS=()
PODMAN_IGNORED_CONTAINERS_STARTS_WITH=()
PODMAN_IN_DOCKER_CONTAINER="${PODMAN_IN_DOCKER_CONTAINER:-}"
DOCKER_WATCH_CONTAINERS=()
DOCKER_WATCH_CONTAINERS_STARTS_WITH=()
DOCKER_WATCH_IMAGES=()
DOCKER_WATCH_IMAGES_STARTS_WITH=()
PODMAN_WATCH_CONTAINERS=()
PODMAN_WATCH_CONTAINERS_STARTS_WITH=()
PODMAN_WATCH_IMAGES=()
PODMAN_WATCH_IMAGES_STARTS_WITH=()
IDLE_CONFIRM_LOOPS="${IDLE_CONFIRM_LOOPS:-7}"
IDLE_CHECK_INTERVAL="${IDLE_CHECK_INTERVAL:-2}"
STOP_EVENT_DELAY="${STOP_EVENT_DELAY:-3}"
MINER_START_CALL_LIMIT="${MINER_START_CALL_LIMIT:-1}"
MINER_STOP_CALL_LIMIT="${MINER_STOP_CALL_LIMIT:-2}"
OC_START_CALL_LIMIT="${OC_START_CALL_LIMIT:-1}"
OC_STOP_CALL_LIMIT="${OC_STOP_CALL_LIMIT:-1}"
SCRIPT_START_CALL_LIMIT="${SCRIPT_START_CALL_LIMIT:-1}"
SCRIPT_STOP_CALL_LIMIT="${SCRIPT_STOP_CALL_LIMIT:-1}"
DOCKER_IDLE_STOP_CALL_EVENTS="${DOCKER_IDLE_STOP_CALL_EVENTS:-init,start,create,unpause,restart}"
DOCKER_IDLE_START_CALL_EVENTS="${DOCKER_IDLE_START_CALL_EVENTS:-kill,destroy,remove,stop,die,died,pause}"
DOCKER_WATCH_STOP_CALL_EVENTS="${DOCKER_WATCH_STOP_CALL_EVENTS:-kill,destroy,remove,stop,die,died,pause}"
DOCKER_WATCH_START_CALL_EVENTS="${DOCKER_WATCH_START_CALL_EVENTS:-start,unpause,restart}"
PODMAN_IDLE_STOP_CALL_EVENTS="${PODMAN_IDLE_STOP_CALL_EVENTS:-init,start,create,unpause,restart}"
PODMAN_IDLE_START_CALL_EVENTS="${PODMAN_IDLE_START_CALL_EVENTS:-kill,destroy,remove,stop,die,died,pause}"
PODMAN_WATCH_STOP_CALL_EVENTS="${PODMAN_WATCH_STOP_CALL_EVENTS:-kill,destroy,remove,stop,die,died,pause}"
PODMAN_WATCH_START_CALL_EVENTS="${PODMAN_WATCH_START_CALL_EVENTS:-start,unpause,restart}"
MAX_LOG_BYTES="${MAX_LOG_BYTES:-10485760}"
LOG_CHECK_INTERVAL="${LOG_CHECK_INTERVAL:-10}"

# ================= Setting descriptions ( same order as above ) =================
#
# Mode: idle mining ( miner runs only while no container is running ) is the default: leave all watch lists empty.
# Any watch list ( contains or starts with ) filled = the miner runs only while a matching container IS running ( matched on the engine it runs on ), stops when none are.
# When a container list and an image list are both filled, a container is watched only when its name AND its image match; only one filled = that one decides.
# Other containers are ignored. An engine with empty lists matches nothing while another engine has a list.
#
# DOCKER  ( --docker )
#   true = watch docker containers ( needs docker ). Both DOCKER and PODMAN false = no container watching: the miner just runs while the service is active ( watch lists and ignored lists unused ).
#
# PODMAN  ( --podman )
#   true = watch podman containers ( needs podman ). Both can be true.
#
# SCREEN_SESSION  ( --screen )
#   true = miner runs in a screen session named after the service ( view: sudo screen -r <gpu|cpu|aux> ), stopped with Ctrl+C then quit.
#   false = no screen: miner runs in its own process group, output goes to the service journal ( journalctl -u <service> -f ), stopped with SIGINT then SIGKILL.
#
# ALWAYS_LOGS  ( --always-logs )
#   Always write the miner log file ( /run/rigcontrol/<type>_miner.log ), also for miners with an api.
#
# LOG_EVENTS  ( --log-events )
#   true = every docker / podman event is written to the log ( type, action, container name, image ), also the ones that are ignored or not a container event, to see what miner-control gets.
#   false = only the events that are skipped or acted on are logged.
#
# MINER_START_STOP  ( --miner-start-stop )
#   true = the miner is started / stopped with the containers ( idle mining / watch lists ), as always.
#   false = the miner is never started or stopped by miner-control ( something else runs it ), only the overclock profile ( OC_ALGO ) is applied / reset.
#
# FAN_ALGO  ( --fan-algo )
#   Fan profile to apply ( /usr/local/bin/gpu_apply_fans.sh <algo>, the Fan tab setting ) when the miner would start, with or without miner start / stop, same moment and call limit as OC_ALGO. It only applies fans, no overclock. With MINER_START_STOP=false the RESET_OC / RESET_OC_ON_IDLE reset on stop still runs when set, also when only the fans were applied.
#   Empty = off: the miner start applies the fans of its own algo when the flightsheet has Apply Fans ( APPLY_FANS ) on.
#
# OC_ALGO  ( --oc-algo )
#   Overclock profile to apply ( /usr/local/bin/gpu_apply_ocs.sh <algo> ) when the miner would start ( idle mining: no container, watch lists: a watched container ), with or without miner start / stop.
#   Empty = off: the miner start applies the overclock of its own algo when the flightsheet has Apply OC on.
#
# RESET_OC_ON_IDLE  ( --reset-oc )
#   true = /usr/local/bin/gpu_reset_poststop.sh runs when the miner / overclock profile is no longer applied ( miner stopped, or the profile ended with MINER_START_STOP=false ), also when the miner's own RESET_OC is off.
#   false = only the miner's own RESET_OC decides.
#
# RESET_POWER_LIMIT  ( --reset-power-limit )
#   Power limit ( watts ) sent with the reset: gpu_reset_poststop.sh <watts>. Empty = the miner's own POWER_LIMIT.
#
# START_SCRIPT  ( --start-script )
#   Path of a script ( bash ) that runs when the miner would start, BEFORE the overclock profile and the miner start, once per start spell. It also runs without a miner and without an OC profile ( MINER_START_STOP=false, empty OC_ALGO ). Output goes to the miner-control log, 60 s limit, a failure is logged and miner-control carries on. Empty = off.
#
# STOP_SCRIPT  ( --stop-script )
#   Path of a script ( bash ) that runs when the miner would stop, AFTER the miner stop and the overclock reset, once per stop spell ( also at service stop ). Also runs without a miner and without an OC profile. Output goes to the miner-control log, 60 s limit, a failure is logged and miner-control carries on. Empty = off.
#
# DOCKER_IGNORED_IMAGES  ( --docker-ignored-images )
#   docker images with one of these keywords anywhere in the name ( no case ) are always ignored ( never start / stop the miner ), checked before the watch lists. e.g. ("octaspace/idle" "nosana/helper")
#
# DOCKER_IGNORED_IMAGES_STARTS_WITH  ( --docker-ignored-images-starts-with )
#   Same, matched on the start of the image name ( no case ).
#
# DOCKER_IGNORED_CONTAINERS  ( --docker-ignored-containers )
#   docker container names with one of these keywords anywhere in the name ( no case ) are always ignored. e.g. ("tunnel-api" "frpc-api")
#
# DOCKER_IGNORED_CONTAINERS_STARTS_WITH  ( --docker-ignored-containers-starts-with )
#   Same, matched on the start of the container name ( no case ).
#
# PODMAN_IGNORED_IMAGES  ( --podman-ignored-images )
#   podman images with one of these keywords anywhere in the name ( no case ) are always ignored ( never start / stop the miner ), checked before the watch lists. e.g. ("octaspace/idle" "nosana/helper")
#
# PODMAN_IGNORED_IMAGES_STARTS_WITH  ( --podman-ignored-images-starts-with )
#   Same, matched on the start of the image name ( no case ).
#
# PODMAN_IGNORED_CONTAINERS  ( --podman-ignored-containers )
#   podman container names with one of these keywords anywhere in the name ( no case ) are always ignored. e.g. ("tunnel-api" "frpc-api")
#
# PODMAN_IGNORED_CONTAINERS_STARTS_WITH  ( --podman-ignored-containers-starts-with )
#   Same, matched on the start of the container name ( no case ).
#
# PODMAN_IN_DOCKER_CONTAINER  ( --podman-in-docker )
#   Name of a docker container that runs podman inside ( Nosana: podman ), podman is then reached with docker exec. Empty = podman on the host.
#
# DOCKER_WATCH_CONTAINERS  ( --docker-watch-containers )
#   docker container name keywords ( anywhere in the name, no case ). e.g. ("octa-job" "clore-job"). See the watch rules below.
#
# DOCKER_WATCH_CONTAINERS_STARTS_WITH  ( --docker-watch-containers-starts-with )
#   Same, matched on the start of the container name.
#
# DOCKER_WATCH_IMAGES  ( --docker-watch-images )
#   docker image keywords ( anywhere in the name, no case ). e.g. ("octaspace/" "cloreai/"). See the watch rules below.
#
# DOCKER_WATCH_IMAGES_STARTS_WITH  ( --docker-watch-images-starts-with )
#   Same, matched on the start of the image name.
#
# PODMAN_WATCH_CONTAINERS  ( --podman-watch-containers )
#   podman container name keywords ( anywhere in the name, no case ). e.g. ("octa-job" "clore-job"). See the watch rules below.
#
# PODMAN_WATCH_CONTAINERS_STARTS_WITH  ( --podman-watch-containers-starts-with )
#   Same, matched on the start of the container name.
#
# PODMAN_WATCH_IMAGES  ( --podman-watch-images )
#   podman image keywords ( anywhere in the name, no case ). e.g. ("octaspace/" "cloreai/"). See the watch rules below.
#
# PODMAN_WATCH_IMAGES_STARTS_WITH  ( --podman-watch-images-starts-with )
#   Same, matched on the start of the image name.
#
# IDLE_CONFIRM_LOOPS  ( --idle-confirm-loops )
#   Consecutive "no containers" checks required before the miner is started ( idle mining only ).
#
# IDLE_CHECK_INTERVAL  ( --idle-check-interval )
#   Seconds between those checks.
#
# STOP_EVENT_DELAY  ( --stop-event-delay )
#   Seconds to wait after a container stops ( stop / die / kill / destroy event ) before deciding what to do.
#   A container restart sends a stop event then a start event a second or two later; this pause lets the restart finish so the miner is not stopped / started needlessly. 0 = act immediately.
#   Idle mining: after the pause the idle checks begin and the miner starts if none are running.
#   Watch lists: after the pause the idle checks ( IDLE_CONFIRM_LOOPS ) run for the watched containers and the miner stops if none is running.
#
# MINER_START_CALL_LIMIT  ( --miner-start-call-limit )
#   Most times to call the miner process start ( the miner start itself, not the start script or the OC profile ), until the next miner stop. More calls are skipped and logged. 0 = no limit.
#
# MINER_STOP_CALL_LIMIT  ( --miner-stop-call-limit )
#   Most times to call the miner process stop, until the next miner start. A stop call with no miner running does nothing anyway, the second call is the retry. More calls are skipped and logged. 0 = no limit.
#   A container stop sends several events ( kill, die, stop, destroy ), these limits keep it to one call. The service stop is never limited.
#
# OC_START_CALL_LIMIT  ( --oc-start-call-limit )
#   Most times to call the OC profile apply ( OC_ALGO ), until the next miner stop. More calls are skipped and logged. 0 = no limit.
#
# OC_STOP_CALL_LIMIT  ( --oc-stop-call-limit )
#   Most times to call the OC reset ( gpu_reset_poststop.sh with RESET_OC_ON_IDLE ), until the next miner start. More calls are skipped and logged. 0 = no limit.
#
# SCRIPT_START_CALL_LIMIT  ( --script-start-call-limit )
#   Most times to call the START_SCRIPT, until the next miner stop. More calls are skipped and logged. 0 = no limit.
#
# SCRIPT_STOP_CALL_LIMIT  ( --script-stop-call-limit )
#   Most times to call the STOP_SCRIPT, until the next miner start. More calls are skipped and logged. 0 = no limit.
#
# DOCKER_IDLE_STOP_CALL_EVENTS  ( --docker-idle-stop-call-events )
#   Comma separated docker event names ( the event Action ) that call the miner stop, idle mining ( no watch lists ): a container appears: stop at once. Empty = the default. LOG_EVENTS true shows the names.
#
# DOCKER_IDLE_START_CALL_EVENTS  ( --docker-idle-start-call-events )
#   Comma separated docker event names ( the event Action ) that call the miner start, idle mining ( no watch lists ): a container goes away, start after the idle checks. Empty = the default. LOG_EVENTS true shows the names.
#
# DOCKER_WATCH_STOP_CALL_EVENTS  ( --docker-watch-stop-call-events )
#   Comma separated docker event names ( the event Action ) that call the miner stop, watch lists: the watched container goes away, stop after the idle checks. Empty = the default. LOG_EVENTS true shows the names.
#
# DOCKER_WATCH_START_CALL_EVENTS  ( --docker-watch-start-call-events )
#   Comma separated docker event names ( the event Action ) that call the miner start, watch lists: the watched container starts, start at once. Empty = the default. LOG_EVENTS true shows the names.
#
# PODMAN_IDLE_STOP_CALL_EVENTS  ( --podman-idle-stop-call-events )
#   Comma separated podman event names ( the event Action ) that call the miner stop, idle mining ( no watch lists ): a container appears: stop at once. Empty = the default. LOG_EVENTS true shows the names.
#
# PODMAN_IDLE_START_CALL_EVENTS  ( --podman-idle-start-call-events )
#   Comma separated podman event names ( the event Action ) that call the miner start, idle mining ( no watch lists ): a container goes away, start after the idle checks. Empty = the default. LOG_EVENTS true shows the names.
#
# PODMAN_WATCH_STOP_CALL_EVENTS  ( --podman-watch-stop-call-events )
#   Comma separated podman event names ( the event Action ) that call the miner stop, watch lists: the watched container goes away, stop after the idle checks. Empty = the default. LOG_EVENTS true shows the names.
#
# PODMAN_WATCH_START_CALL_EVENTS  ( --podman-watch-start-call-events )
#   Comma separated podman event names ( the event Action ) that call the miner start, watch lists: the watched container starts, start at once. Empty = the default. LOG_EVENTS true shows the names.
#
# MAX_LOG_BYTES  ( --max-log-bytes )
#   Miner log size limit ( log rotation ).
#
# LOG_CHECK_INTERVAL  ( --log-check-interval )
#   Seconds between miner log size checks.
#
# Other paths ( defaults shown, only uncomment to change )
# MINER_CONF=/etc/rigcontrol/miner.conf
MINER_CONTROL_CONF_EOF
