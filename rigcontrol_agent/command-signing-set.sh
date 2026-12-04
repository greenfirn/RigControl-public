#!/usr/bin/env bash
# sets the signed commands options in /etc/rigcontrol/rigcontrol-agent.conf on this worker (no restart needed)
#   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/command-signing-set.sh | sudo bash -s -- --key PASTE_KEY
#   ... | sudo bash -s -- --require      refuse every unsigned command (COMMAND_SIGN_REQUIRE=1)
#   ... | sudo bash -s -- --optional     run unsigned commands again (COMMAND_SIGN_REQUIRE=0)
# see guides/command-signing.md
set -e
CONF="${RIGCONTROL_CONF:-/etc/rigcontrol/rigcontrol-agent.conf}"
[ -f "$CONF" ] || { echo "$CONF not found, install the agent first"; exit 1; }
setkey() {
    if grep -q "^$1=" "$CONF"; then sed -i "s|^$1=.*|$1=$2|" "$CONF"
    elif grep -q "^#$1=" "$CONF"; then sed -i "s|^#$1=.*|$1=$2|" "$CONF"
    else echo "$1=$2" >> "$CONF"; fi
    echo "$1=$2"
}
case "${1:-}" in
    --key) [ -n "${2:-}" ] || { echo "usage: --key PASTE_KEY"; exit 1; }
           case "$2" in *[!A-Za-z0-9+/=]*) echo "that does not look like a public key"; exit 1 ;; esac
           setkey COMMAND_SIGN_PUBKEY "$2" ;;
    --require) setkey COMMAND_SIGN_REQUIRE 1 ;;
    --optional) setkey COMMAND_SIGN_REQUIRE 0 ;;
    *) echo "use --key PASTE_KEY, --require or --optional"; exit 1 ;;
esac
