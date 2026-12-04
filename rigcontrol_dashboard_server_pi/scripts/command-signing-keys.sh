#!/bin/bash
# creates the Ed25519 key that signs the commands the dashboard server sends to the workers
# run it on the server from ~/rigcontrol-server:   sudo bash scripts/command-signing-keys.sh
#   --show   only print the public key line again
#   --new    replace an existing key (every worker then needs the new public key)
# the private key stays in mosquitto/config/certs/command-signing.key (the server container reads it from /mqtt-certs)
# see guides/command-signing.md
set -e
CERT_DIR="${CERT_DIR:-$PWD/mosquitto/config/certs}"
KEY="$CERT_DIR/command-signing.key"
OWNER="${SUDO_USER:-$USER}"
[ -d "$CERT_DIR" ] || { echo "$CERT_DIR not found, run this from the rigcontrol-server folder (or set CERT_DIR)"; exit 1; }
print_pub() {
    local pub
    pub="$(openssl pkey -in "$KEY" -pubout -outform DER | tail -c 32 | base64 -w0)"
    echo
    echo "add this line to /etc/rigcontrol/rigcontrol-agent.conf on every worker (and on this server's own agent):"
    echo
    echo "COMMAND_SIGN_PUBKEY=$pub"
    echo
}
case "${1:-}" in
    --show) [ -f "$KEY" ] || { echo "no key yet, run without --show"; exit 1; }; print_pub; exit 0 ;;
    --new) ;;
    "") if [ -f "$KEY" ]; then echo "$KEY already exists (use --new to replace it, --show to print the public key)"; print_pub; exit 0; fi ;;
    *) echo "unknown option: $1 (use --show or --new)"; exit 1 ;;
esac
[ -f "$KEY" ] && cp -p "$KEY" "$KEY.bak-$(date +%Y%m%d-%H%M%S)"
openssl genpkey -algorithm ed25519 -out "$KEY"
chmod 600 "$KEY"
chown "$OWNER" "$KEY" 2>/dev/null || true
echo "created $KEY"
print_pub
echo "the server signs commands as soon as the key exists (no restart needed). workers without COMMAND_SIGN_PUBKEY keep running commands as before."
