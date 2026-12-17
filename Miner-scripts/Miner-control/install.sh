#!/bin/bash
# Miner-control install / update: curl -fsSL <raw url>/install.sh | bash -s -- [options]
# Installs /usr/local/bin/miner-control.sh, writes /etc/rigcontrol/miner-control.conf from the options
# ( a setting that is not given keeps its current value in an existing conf, with no value yet the default is written ) and optionally the services.
set -Eeuo pipefail
RAW="${MINER_CONTROL_RAW:-https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control}"
CONF_PATH="${MINER_CONTROL_CONF_PATH:-/etc/rigcontrol/miner-control.conf}"
usage() {
cat <<'USAGE'
Miner-control install / update

  curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh | bash -s -- [options]

conf options ( not given = keep the current value in the existing conf, or the default when there is none; an empty value = the default ):
  --docker true|false              watch docker ( default true )
  --podman true|false              watch podman ( default false ), both false = just run the miner while the service is active
  --screen true|false              run the miner in a screen session ( default true )
  --always-logs true|false         always write the miner log file ( default true )
  --log-events true|false          log every docker / podman event with its details ( default false )
  --start-script PATH              script ( bash ) run when the miner would start, before the OC profile and the miner ( default empty = off )
  --stop-script PATH               script ( bash ) run when the miner would stop, after the miner stop and the OC reset ( default empty = off )
  --reset-power-limit WATTS        power limit sent with the reset ( default empty = the miner's own POWER_LIMIT )
  --reset-oc true|false            reset the GPU clocks / power limits when the miner or the overclock profile is no longer applied ( default false )
  --miner-start-stop true|false    start / stop the miner with the containers ( default true ), false = the miner is never started or stopped here
  --fan-algo NAME                  apply this algo's fan profile ( gpu_apply_fans.sh NAME ) when the miner would start, with or without miner start / stop ( default empty = off )
  --oc-algo NAME                   apply this algo's overclock profile ( gpu_apply_ocs.sh NAME ) when the miner would start, with or without miner start / stop
  --docker-ignored-containers a,b  docker container name keywords that never start / stop the miner
  --podman-ignored-containers a,b  same for podman
  --podman-in-docker NAME          podman runs inside the docker container NAME ( docker exec NAME podman ... ), Nosana
  --docker-watch-containers a,b    run the miner only while a docker container with one of these name keywords runs
  --docker-watch-images a,b        run the miner only while a docker container with one of these image keywords runs
  --podman-watch-containers a,b    same for podman container names
  --podman-watch-images a,b        same for podman image keywords
  --docker-ignored-images a,b      docker image keywords that never start / stop the miner
  --podman-ignored-images a,b      same for podman
  --docker-ignored-images-starts-with a,b       the same lists, matched on the start of the name instead of anywhere in it
  --docker-ignored-containers-starts-with a,b   ( also --podman-... and the four watch lists: --docker-watch-containers-starts-with,
  --docker-watch-images-starts-with, --podman-watch-containers-starts-with, --podman-watch-images-starts-with )
  --idle-confirm-loops N           idle checks in a row before the miner starts ( default 7 )
  --idle-check-interval N          seconds between those checks ( default 2 )
  --miner-start-call-limit N        most times to call the miner start until the next miner stop ( default 1, 0 = no limit )
  --miner-stop-call-limit N         most times to call the miner stop until the next miner start ( default 2, 0 = no limit )
  --oc-start-call-limit N           most times to call the OC profile apply until the next miner stop ( default 1, 0 = no limit )
  --oc-stop-call-limit N            most times to call the OC reset until the next miner start ( default 1, 0 = no limit )
  --script-start-call-limit N       most times to call the START_SCRIPT until the next miner stop ( default 1, 0 = no limit )
  --script-stop-call-limit N        most times to call the STOP_SCRIPT until the next miner start ( default 1, 0 = no limit )
  --docker-idle-stop-call-events LIST event names ( comma separated ) that call the miner stop, docker idle mining ( default init,start,create,unpause,restart )
  --docker-idle-start-call-events LIST event names ( comma separated ) that call the miner start, docker idle mining ( default kill,destroy,remove,stop,die,died,pause )
  --docker-watch-stop-call-events LIST event names ( comma separated ) that call the miner stop, docker watch lists ( default kill,destroy,remove,stop,die,died,pause )
  --docker-watch-start-call-events LIST event names ( comma separated ) that call the miner start, docker watch lists ( default start,unpause,restart )
  --podman-idle-stop-call-events LIST event names ( comma separated ) that call the miner stop, podman idle mining ( default init,start,create,unpause,restart )
  --podman-idle-start-call-events LIST event names ( comma separated ) that call the miner start, podman idle mining ( default kill,destroy,remove,stop,die,died,pause )
  --podman-watch-stop-call-events LIST event names ( comma separated ) that call the miner stop, podman watch lists ( default kill,destroy,remove,stop,die,died,pause )
  --podman-watch-start-call-events LIST event names ( comma separated ) that call the miner start, podman watch lists ( default start,unpause,restart )
  --stop-event-delay N             seconds to wait after a container stops ( default 3 )
  --max-log-bytes N                miner log size limit ( default 10485760 )
  --log-check-interval N           seconds between log size checks ( default 10 )

install options:
  --service gpu[,cpu,aux]          also write these services ( miner-control_<type>.service )
  --enable                         enable and start the services given with --service ( restart if running )
  --rm-old                         first stop, disable and remove the old docker_events_gpu / _cpu / _aux services ( files in /etc/systemd/system )
  --no-script                      do not install / update miner-control.sh, only the conf
  --no-conf                        do not write the conf
  --reset-conf                     ignore the existing conf: settings not given are written with their defaults, the old conf is kept as a .bak
  --dry-run                        print the conf and what would run, change nothing
  -h, --help                       this text

example:
  ... | bash -s -- --service gpu --enable --docker true --podman false --idle-confirm-loops 7
USAGE
}
die() { echo "install.sh: $*" >&2; exit 1; }
declare -A V=()
SERVICES=""; ENABLE=0; RM_OLD=0; RESET=0; DO_SCRIPT=1; DO_CONF=1; DRY=0
need() { [[ $# -ge 2 ]] || die "$1 needs a value"; }
while [[ $# -gt 0 ]]; do
    case "$1" in
        --docker) need "$@"; V[DOCKER]="$2"; shift 2 ;;
        --podman) need "$@"; V[PODMAN]="$2"; shift 2 ;;
        --screen) need "$@"; V[SCREEN_SESSION]="$2"; shift 2 ;;
        --always-logs) need "$@"; V[ALWAYS_LOGS]="$2"; shift 2 ;;
        --log-events) need "$@"; V[LOG_EVENTS]="$2"; shift 2 ;;
        --start-script) need "$@"; V[START_SCRIPT]="$2"; shift 2 ;;
        --stop-script) need "$@"; V[STOP_SCRIPT]="$2"; shift 2 ;;
        --reset-power-limit) need "$@"; V[RESET_POWER_LIMIT]="$2"; shift 2 ;;
        --reset-oc) need "$@"; V[RESET_OC_ON_IDLE]="$2"; shift 2 ;;
        --miner-start-stop) need "$@"; V[MINER_START_STOP]="$2"; shift 2 ;;
        --fan-algo) need "$@"; V[FAN_ALGO]="$2"; shift 2 ;;
        --oc-algo) need "$@"; V[OC_ALGO]="$2"; shift 2 ;;
        --docker-ignored-containers) need "$@"; V[DOCKER_IGNORED_CONTAINERS]="$2"; shift 2 ;;
        --podman-ignored-containers) need "$@"; V[PODMAN_IGNORED_CONTAINERS]="$2"; shift 2 ;;
        --podman-in-docker) need "$@"; V[PODMAN_IN_DOCKER_CONTAINER]="$2"; shift 2 ;;
        --docker-watch-containers) need "$@"; V[DOCKER_WATCH_CONTAINERS]="$2"; shift 2 ;;
        --docker-watch-images) need "$@"; V[DOCKER_WATCH_IMAGES]="$2"; shift 2 ;;
        --podman-watch-containers) need "$@"; V[PODMAN_WATCH_CONTAINERS]="$2"; shift 2 ;;
        --podman-watch-images) need "$@"; V[PODMAN_WATCH_IMAGES]="$2"; shift 2 ;;
        --docker-ignored-images) need "$@"; V[DOCKER_IGNORED_IMAGES]="$2"; shift 2 ;;
        --podman-ignored-images) need "$@"; V[PODMAN_IGNORED_IMAGES]="$2"; shift 2 ;;
        --docker-ignored-images-starts-with) need "$@"; V[DOCKER_IGNORED_IMAGES_STARTS_WITH]="$2"; shift 2 ;;
        --docker-ignored-containers-starts-with) need "$@"; V[DOCKER_IGNORED_CONTAINERS_STARTS_WITH]="$2"; shift 2 ;;
        --docker-watch-containers-starts-with) need "$@"; V[DOCKER_WATCH_CONTAINERS_STARTS_WITH]="$2"; shift 2 ;;
        --docker-watch-images-starts-with) need "$@"; V[DOCKER_WATCH_IMAGES_STARTS_WITH]="$2"; shift 2 ;;
        --podman-ignored-images-starts-with) need "$@"; V[PODMAN_IGNORED_IMAGES_STARTS_WITH]="$2"; shift 2 ;;
        --podman-ignored-containers-starts-with) need "$@"; V[PODMAN_IGNORED_CONTAINERS_STARTS_WITH]="$2"; shift 2 ;;
        --podman-watch-containers-starts-with) need "$@"; V[PODMAN_WATCH_CONTAINERS_STARTS_WITH]="$2"; shift 2 ;;
        --podman-watch-images-starts-with) need "$@"; V[PODMAN_WATCH_IMAGES_STARTS_WITH]="$2"; shift 2 ;;
        --idle-confirm-loops) need "$@"; V[IDLE_CONFIRM_LOOPS]="$2"; shift 2 ;;
        --idle-check-interval) need "$@"; V[IDLE_CHECK_INTERVAL]="$2"; shift 2 ;;
        --stop-event-delay) need "$@"; V[STOP_EVENT_DELAY]="$2"; shift 2 ;;
        --miner-start-call-limit) need "$@"; V[MINER_START_CALL_LIMIT]="$2"; shift 2 ;;
        --miner-stop-call-limit) need "$@"; V[MINER_STOP_CALL_LIMIT]="$2"; shift 2 ;;
        --oc-start-call-limit) need "$@"; V[OC_START_CALL_LIMIT]="$2"; shift 2 ;;
        --oc-stop-call-limit) need "$@"; V[OC_STOP_CALL_LIMIT]="$2"; shift 2 ;;
        --script-start-call-limit) need "$@"; V[SCRIPT_START_CALL_LIMIT]="$2"; shift 2 ;;
        --script-stop-call-limit) need "$@"; V[SCRIPT_STOP_CALL_LIMIT]="$2"; shift 2 ;;
        --docker-idle-stop-call-events) need "$@"; V[DOCKER_IDLE_STOP_CALL_EVENTS]="$2"; shift 2 ;;
        --docker-idle-start-call-events) need "$@"; V[DOCKER_IDLE_START_CALL_EVENTS]="$2"; shift 2 ;;
        --docker-watch-stop-call-events) need "$@"; V[DOCKER_WATCH_STOP_CALL_EVENTS]="$2"; shift 2 ;;
        --docker-watch-start-call-events) need "$@"; V[DOCKER_WATCH_START_CALL_EVENTS]="$2"; shift 2 ;;
        --podman-idle-stop-call-events) need "$@"; V[PODMAN_IDLE_STOP_CALL_EVENTS]="$2"; shift 2 ;;
        --podman-idle-start-call-events) need "$@"; V[PODMAN_IDLE_START_CALL_EVENTS]="$2"; shift 2 ;;
        --podman-watch-stop-call-events) need "$@"; V[PODMAN_WATCH_STOP_CALL_EVENTS]="$2"; shift 2 ;;
        --podman-watch-start-call-events) need "$@"; V[PODMAN_WATCH_START_CALL_EVENTS]="$2"; shift 2 ;;
        --max-log-bytes) need "$@"; V[MAX_LOG_BYTES]="$2"; shift 2 ;;
        --log-check-interval) need "$@"; V[LOG_CHECK_INTERVAL]="$2"; shift 2 ;;
        --service) need "$@"; SERVICES="$2"; shift 2 ;;
        --enable) ENABLE=1; shift ;;
        --rm-old) RM_OLD=1; shift ;;
        --no-script) DO_SCRIPT=0; shift ;;
        --no-conf) DO_CONF=0; shift ;;
        --reset-conf) RESET=1; shift ;;
        --dry-run) DRY=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; die "unknown option: $1" ;;
    esac
done
for k in DOCKER PODMAN SCREEN_SESSION ALWAYS_LOGS LOG_EVENTS MINER_START_STOP RESET_OC_ON_IDLE; do
    [[ -z "${V[$k]:-}" || "${V[$k]}" == "true" || "${V[$k]}" == "false" ]] || die "$k must be true or false ( got: ${V[$k]} )"
done
for k in DOCKER_IDLE_STOP_CALL_EVENTS DOCKER_IDLE_START_CALL_EVENTS DOCKER_WATCH_STOP_CALL_EVENTS DOCKER_WATCH_START_CALL_EVENTS PODMAN_IDLE_STOP_CALL_EVENTS PODMAN_IDLE_START_CALL_EVENTS PODMAN_WATCH_STOP_CALL_EVENTS PODMAN_WATCH_START_CALL_EVENTS; do
    [[ "${V[$k]:-}" =~ ^[A-Za-z0-9_,\ -]*$ ]] || die "$k has a character that is not allowed ( event names: letters, digits _ - and commas )"
done
for k in IDLE_CONFIRM_LOOPS IDLE_CHECK_INTERVAL STOP_EVENT_DELAY MINER_START_CALL_LIMIT MINER_STOP_CALL_LIMIT OC_START_CALL_LIMIT OC_STOP_CALL_LIMIT SCRIPT_START_CALL_LIMIT SCRIPT_STOP_CALL_LIMIT MAX_LOG_BYTES LOG_CHECK_INTERVAL RESET_POWER_LIMIT; do
    [[ -z "${V[$k]:-}" || "${V[$k]}" =~ ^[0-9]+$ ]] || die "$k must be a whole number ( got: ${V[$k]} )"
done
for k in DOCKER_WATCH_CONTAINERS DOCKER_WATCH_IMAGES PODMAN_WATCH_CONTAINERS PODMAN_WATCH_IMAGES DOCKER_IGNORED_IMAGES PODMAN_IGNORED_IMAGES DOCKER_IGNORED_CONTAINERS PODMAN_IGNORED_CONTAINERS DOCKER_IGNORED_IMAGES_STARTS_WITH DOCKER_IGNORED_CONTAINERS_STARTS_WITH DOCKER_WATCH_CONTAINERS_STARTS_WITH DOCKER_WATCH_IMAGES_STARTS_WITH PODMAN_IGNORED_IMAGES_STARTS_WITH PODMAN_IGNORED_CONTAINERS_STARTS_WITH PODMAN_WATCH_CONTAINERS_STARTS_WITH PODMAN_WATCH_IMAGES_STARTS_WITH; do
    [[ "${V[$k]:-}" =~ ^[A-Za-z0-9._/:@,-]*$ ]] || die "$k has a character that is not allowed ( letters, digits . _ / : @ - and commas only )"
done
SCALARS=(ALWAYS_LOGS LOG_EVENTS SCREEN_SESSION MINER_START_STOP OC_ALGO FAN_ALGO RESET_OC_ON_IDLE RESET_POWER_LIMIT START_SCRIPT STOP_SCRIPT DOCKER PODMAN PODMAN_IN_DOCKER_CONTAINER IDLE_CONFIRM_LOOPS IDLE_CHECK_INTERVAL STOP_EVENT_DELAY MINER_START_CALL_LIMIT MINER_STOP_CALL_LIMIT OC_START_CALL_LIMIT OC_STOP_CALL_LIMIT SCRIPT_START_CALL_LIMIT SCRIPT_STOP_CALL_LIMIT DOCKER_IDLE_STOP_CALL_EVENTS DOCKER_IDLE_START_CALL_EVENTS DOCKER_WATCH_STOP_CALL_EVENTS DOCKER_WATCH_START_CALL_EVENTS PODMAN_IDLE_STOP_CALL_EVENTS PODMAN_IDLE_START_CALL_EVENTS PODMAN_WATCH_STOP_CALL_EVENTS PODMAN_WATCH_START_CALL_EVENTS MAX_LOG_BYTES LOG_CHECK_INTERVAL)
ARRAYS=(DOCKER_IGNORED_IMAGES DOCKER_IGNORED_CONTAINERS DOCKER_WATCH_CONTAINERS DOCKER_WATCH_IMAGES PODMAN_IGNORED_IMAGES PODMAN_IGNORED_CONTAINERS PODMAN_WATCH_CONTAINERS PODMAN_WATCH_IMAGES DOCKER_IGNORED_IMAGES_STARTS_WITH DOCKER_IGNORED_CONTAINERS_STARTS_WITH DOCKER_WATCH_CONTAINERS_STARTS_WITH DOCKER_WATCH_IMAGES_STARTS_WITH PODMAN_IGNORED_IMAGES_STARTS_WITH PODMAN_IGNORED_CONTAINERS_STARTS_WITH PODMAN_WATCH_CONTAINERS_STARTS_WITH PODMAN_WATCH_IMAGES_STARTS_WITH)
declare -A OLD=()
load_existing() {
    local line k v
    while IFS=$'\t' read -r k v; do
        [[ -n "$k" ]] && OLD[$k]="$v"
    done < <(env -i bash -c '
        source "$1" > /dev/null 2>&1 || true
        for k in '"${SCALARS[*]}"'; do printf "%s\t%s\n" "$k" "${!k-}"; done
        for a in '"${ARRAYS[*]}"'; do declare -n r="$a" 2> /dev/null || continue; printf "%s\t%s\n" "$a" "$(IFS=,; echo "${r[*]-}")"; done
        for o in WATCH_CONTAINERS WATCH_IMAGES; do declare -n r="$o" 2> /dev/null || continue; v="$(IFS=,; echo "${r[*]-}")"; [ -n "$v" ] && printf "OLD_%s\t%s\n" "$o" "$v"; done
    ' _ "$CONF_PATH")
}
HAVE_OLD=0
if [[ $DO_CONF -eq 1 && $RESET -eq 0 && -f "$CONF_PATH" ]]; then
    load_existing
    HAVE_OLD=1
    for k in "${SCALARS[@]}" "${ARRAYS[@]}"; do
        [[ -v "V[$k]" ]] || V[$k]="${OLD[$k]:-}"
    done
    for o in WATCH_CONTAINERS WATCH_IMAGES; do
        [[ -n "${OLD[OLD_$o]:-}" ]] && echo "[miner-control] the old $o ( ${OLD[OLD_$o]} ) is not carried over, the watch lists are per engine now: use --docker-watch-* / --podman-watch-*"
    done
fi
for k in START_SCRIPT STOP_SCRIPT; do
    [[ "${V[$k]:-}" =~ ^(/[A-Za-z0-9._@:+-]+)*$ ]] || die "$k must be an absolute path ( letters, digits . _ @ : + - and / only ), got: ${V[$k]}"
done
[[ "${V[OC_ALGO]:-}" =~ ^[A-Za-z0-9._-]*$ ]] || die "--oc-algo has a character that is not allowed ( letters, digits . _ - only )"
[[ "${V[FAN_ALGO]:-}" =~ ^[A-Za-z0-9._-]*$ ]] || die "--fan-algo has a character that is not allowed ( letters, digits . _ - only )"
[[ "${V[PODMAN_IN_DOCKER_CONTAINER]:-}" =~ ^[A-Za-z0-9._-]*$ ]] || die "--podman-in-docker has a character that is not allowed ( letters, digits . _ - only )"
SVC_LIST=()
if [[ -n "$SERVICES" ]]; then
    IFS=',' read -ra SVC_LIST <<< "$SERVICES"
    for s in "${SVC_LIST[@]}"; do [[ "$s" == gpu || "$s" == cpu || "$s" == aux ]] || die "--service takes gpu, cpu or aux ( got: $s )"; done
fi
[[ $ENABLE -eq 0 || ${#SVC_LIST[@]} -gt 0 ]] || die "--enable needs --service"
arr() {
    local out="" item
    IFS=',' read -ra items <<< "${1:-}"
    for item in "${items[@]}"; do [[ -n "$item" ]] && out+="\"$item\" "; done
    printf '(%s)' "${out% }"
}
declare -A DEF=([ALWAYS_LOGS]=true [LOG_EVENTS]=false [SCREEN_SESSION]=true [MINER_START_STOP]=true [RESET_OC_ON_IDLE]=false [DOCKER]=true [PODMAN]=false [IDLE_CONFIRM_LOOPS]=7 [IDLE_CHECK_INTERVAL]=2 [STOP_EVENT_DELAY]=3 [MINER_START_CALL_LIMIT]=1 [MINER_STOP_CALL_LIMIT]=2 [OC_START_CALL_LIMIT]=1 [OC_STOP_CALL_LIMIT]=1 [SCRIPT_START_CALL_LIMIT]=1 [SCRIPT_STOP_CALL_LIMIT]=1 [DOCKER_IDLE_STOP_CALL_EVENTS]=init,start,create,unpause,restart [DOCKER_IDLE_START_CALL_EVENTS]=kill,destroy,remove,stop,die,died,pause [DOCKER_WATCH_STOP_CALL_EVENTS]=kill,destroy,remove,stop,die,died,pause [DOCKER_WATCH_START_CALL_EVENTS]=start,unpause,restart [PODMAN_IDLE_STOP_CALL_EVENTS]=init,start,create,unpause,restart [PODMAN_IDLE_START_CALL_EVENTS]=kill,destroy,remove,stop,die,died,pause [PODMAN_WATCH_STOP_CALL_EVENTS]=kill,destroy,remove,stop,die,died,pause [PODMAN_WATCH_START_CALL_EVENTS]=start,unpause,restart [MAX_LOG_BYTES]=10485760 [LOG_CHECK_INTERVAL]=10)
q() { printf '%s="${%s:-%s}"\n' "$1" "$1" "${V[$1]:-${DEF[$1]:-}}"; }
build_conf() {
cat <<CONF
# miner-control.conf - settings for miner-control.sh ( idle miner watcher, docker / podman, no-container )
# Written by install.sh ( re-run it with options to change values, the others keep their value, an empty value = the miner-control.sh default ).
# Loaded by miner-control.sh at start ( path override: Environment="MINER_CONTROL_CONF=..." in the service ).
# Every value uses \${VAR:-default}, so a value set in the systemd service Environment= wins over this file.
# Restart after editing:  sudo systemctl restart miner-control_gpu   ( or _cpu / _aux )
# What each setting does: see the descriptions at the bottom ( same order ).

$(q DOCKER)
$(q PODMAN)
$(q SCREEN_SESSION)
$(q ALWAYS_LOGS)
$(q LOG_EVENTS)
$(q MINER_START_STOP)
$(q OC_ALGO)
$(q FAN_ALGO)
$(q RESET_OC_ON_IDLE)
$(q RESET_POWER_LIMIT)
$(q START_SCRIPT)
$(q STOP_SCRIPT)
DOCKER_IGNORED_IMAGES=$(arr "${V[DOCKER_IGNORED_IMAGES]:-}")
DOCKER_IGNORED_IMAGES_STARTS_WITH=$(arr "${V[DOCKER_IGNORED_IMAGES_STARTS_WITH]:-}")
DOCKER_IGNORED_CONTAINERS=$(arr "${V[DOCKER_IGNORED_CONTAINERS]:-}")
DOCKER_IGNORED_CONTAINERS_STARTS_WITH=$(arr "${V[DOCKER_IGNORED_CONTAINERS_STARTS_WITH]:-}")
PODMAN_IGNORED_IMAGES=$(arr "${V[PODMAN_IGNORED_IMAGES]:-}")
PODMAN_IGNORED_IMAGES_STARTS_WITH=$(arr "${V[PODMAN_IGNORED_IMAGES_STARTS_WITH]:-}")
PODMAN_IGNORED_CONTAINERS=$(arr "${V[PODMAN_IGNORED_CONTAINERS]:-}")
PODMAN_IGNORED_CONTAINERS_STARTS_WITH=$(arr "${V[PODMAN_IGNORED_CONTAINERS_STARTS_WITH]:-}")
$(q PODMAN_IN_DOCKER_CONTAINER)
DOCKER_WATCH_CONTAINERS=$(arr "${V[DOCKER_WATCH_CONTAINERS]:-}")
DOCKER_WATCH_CONTAINERS_STARTS_WITH=$(arr "${V[DOCKER_WATCH_CONTAINERS_STARTS_WITH]:-}")
DOCKER_WATCH_IMAGES=$(arr "${V[DOCKER_WATCH_IMAGES]:-}")
DOCKER_WATCH_IMAGES_STARTS_WITH=$(arr "${V[DOCKER_WATCH_IMAGES_STARTS_WITH]:-}")
PODMAN_WATCH_CONTAINERS=$(arr "${V[PODMAN_WATCH_CONTAINERS]:-}")
PODMAN_WATCH_CONTAINERS_STARTS_WITH=$(arr "${V[PODMAN_WATCH_CONTAINERS_STARTS_WITH]:-}")
PODMAN_WATCH_IMAGES=$(arr "${V[PODMAN_WATCH_IMAGES]:-}")
PODMAN_WATCH_IMAGES_STARTS_WITH=$(arr "${V[PODMAN_WATCH_IMAGES_STARTS_WITH]:-}")
$(q IDLE_CONFIRM_LOOPS)
$(q IDLE_CHECK_INTERVAL)
$(q STOP_EVENT_DELAY)
$(q MINER_START_CALL_LIMIT)
$(q MINER_STOP_CALL_LIMIT)
$(q OC_START_CALL_LIMIT)
$(q OC_STOP_CALL_LIMIT)
$(q SCRIPT_START_CALL_LIMIT)
$(q SCRIPT_STOP_CALL_LIMIT)
$(q DOCKER_IDLE_STOP_CALL_EVENTS)
$(q DOCKER_IDLE_START_CALL_EVENTS)
$(q DOCKER_WATCH_STOP_CALL_EVENTS)
$(q DOCKER_WATCH_START_CALL_EVENTS)
$(q PODMAN_IDLE_STOP_CALL_EVENTS)
$(q PODMAN_IDLE_START_CALL_EVENTS)
$(q PODMAN_WATCH_STOP_CALL_EVENTS)
$(q PODMAN_WATCH_START_CALL_EVENTS)
$(q MAX_LOG_BYTES)
$(q LOG_CHECK_INTERVAL)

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
# OC_ALGO  ( --oc-algo )
#   Overclock profile to apply ( /usr/local/bin/gpu_apply_ocs.sh <algo> ) when the miner would start ( idle mining: no container, watch lists: a watched container ), with or without miner start / stop.
#   Empty = off: the miner start applies the overclock of its own algo when the flightsheet has Apply OC on.
#
# FAN_ALGO  ( --fan-algo )
#   Fan profile to apply ( /usr/local/bin/gpu_apply_fans.sh <algo>, the Fan tab setting ) when the miner would start, with or without miner start / stop, same moment and call limit as OC_ALGO. It only applies fans, no overclock. With MINER_START_STOP=false the RESET_OC / RESET_OC_ON_IDLE reset on stop still runs when set, also when only the fans were applied.
#   Empty = off: the miner start applies the fans of its own algo when the flightsheet has Apply Fans ( APPLY_FANS ) on.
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
CONF
}
SUDO=""; [[ $EUID -eq 0 ]] || SUDO="sudo"
run() { if [[ $DRY -eq 1 ]]; then echo "[dry-run] $*"; else "$@"; fi; }
SUMS_URL="${MINER_CONTROL_SUMS_URL:-${RAW%/Miner-scripts/Miner-control}/SHA256SUMS}"
# verify_github <downloaded file> <path of the file in the repo>: compares its sha256 with the line for that path in SHA256SUMS
# ( downloaded once per run from SUMS_URL ). sets VERIFY_RESULT, returns 1 only when the hash differs.
# SHA256SUMS not available / file not listed / no sha256sum = "not verified" and it goes on. RIGCONTROL_SKIP_VERIFY=1 skips the check
SUMS_TMP=""
verify_github() {
    local f="$1" p="$2" want got
    VERIFY_RESULT=""
    [ "${RIGCONTROL_SKIP_VERIFY:-0}" = "1" ] && { VERIFY_RESULT="verify skipped"; return 0; }
    command -v sha256sum >/dev/null 2>&1 || { VERIFY_RESULT="not verified ( no sha256sum )"; return 0; }
    if [ -z "$SUMS_TMP" ]; then
        SUMS_TMP="$(mktemp)"
        curl -fsSL --retry 2 --connect-timeout 15 -o "$SUMS_TMP" "$SUMS_URL" 2>/dev/null || : > "$SUMS_TMP"
    fi
    [ -s "$SUMS_TMP" ] || { VERIFY_RESULT="not verified ( SHA256SUMS not available )"; return 0; }
    want="$(awk -v p="$p" '$2==p {print $1; exit}' "$SUMS_TMP")"
    [ -n "$want" ] || { VERIFY_RESULT="not verified ( not listed in SHA256SUMS )"; return 0; }
    got="$(sha256sum < "$f" | cut -d' ' -f1)"
    if [ "$got" = "$want" ]; then VERIFY_RESULT="sha256 ok"; return 0; fi
    VERIFY_RESULT="sha256 DOES NOT MATCH SHA256SUMS ( ${got:0:12}... vs ${want:0:12}... )"
    return 1
}
fetch_run() {
    local url="$1"
    if [[ $DRY -eq 1 ]]; then echo "[dry-run] curl -fsSL $url | bash"; return 0; fi
    local tmp; tmp="$(mktemp)"
    curl -fsSL "$url" -o "$tmp" || { rm -f "$tmp"; die "download failed: $url"; }
    if verify_github "$tmp" "${url#"${RAW%/Miner-scripts/Miner-control}/"}"; then
        echo "[miner-control] ${url##*/}: $VERIFY_RESULT"
    else
        rm -f "$tmp"
        die "${url##*/} $VERIFY_RESULT, nothing was run ( run it again, right after a push GitHub can serve an old copy for a moment, SHA256SUMS is made by tools/make-sha256sums.bat. RIGCONTROL_SKIP_VERIFY=1 skips the check )"
    fi
    bash "$tmp"; rm -f "$tmp"
}
UNIT_DIR="${MINER_CONTROL_UNIT_DIR:-/etc/systemd/system}"
if [[ $RM_OLD -eq 1 ]]; then
    for t in gpu cpu aux; do
        old="docker_events_$t"
        if [[ -f "$UNIT_DIR/$old.service" ]] || $SUDO systemctl cat "$old.service" > /dev/null 2>&1; then
            echo "[miner-control] stop, disable and remove $old.service"
            run $SUDO systemctl disable --now "$old" || echo "[miner-control] could not stop / disable $old, continuing"
            run $SUDO rm -f "$UNIT_DIR/$old.service"
        else
            echo "[miner-control] $old.service not found, skipping"
        fi
    done
    run $SUDO systemctl daemon-reload
fi
if [[ $DO_SCRIPT -eq 1 ]]; then
    echo "[miner-control] installing miner-control.sh"
    fetch_run "$RAW/miner-control.sh"
fi
if [[ $DO_CONF -eq 1 ]]; then
    echo "[miner-control] writing $CONF_PATH"
    if [[ $DRY -eq 1 ]]; then build_conf
    else
        $SUDO mkdir -p "$(dirname "$CONF_PATH")"
        if [[ -f "$CONF_PATH" ]]; then
            BAK="$CONF_PATH.bak-$(date +%Y%m%d-%H%M%S)"
            $SUDO cp -p "$CONF_PATH" "$BAK"
            echo "[miner-control] old conf kept as $BAK"
        fi
        build_conf | $SUDO tee "$CONF_PATH" > /dev/null
    fi
fi
for s in "${SVC_LIST[@]}"; do
    echo "[miner-control] writing miner-control_$s.service"
    fetch_run "$RAW/service-files/miner-control_$s-service.sh"
done
if [[ $ENABLE -eq 1 ]]; then
    for s in "${SVC_LIST[@]}"; do
        echo "[miner-control] enable + restart miner-control_$s"
        run $SUDO systemctl enable "miner-control_$s"
        run $SUDO systemctl restart "miner-control_$s"
    done
else
    echo "[miner-control] restart the services from the dashboard ( or: sudo systemctl restart miner-control_<gpu|cpu|aux> ) to use the new script / conf"
fi
echo "[miner-control] done"
