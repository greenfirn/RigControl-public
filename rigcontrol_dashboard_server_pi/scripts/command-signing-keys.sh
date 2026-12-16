#!/bin/bash
# creates the Ed25519 key that signs the commands the dashboard server sends to the workers
# run it on the dashboard server:
#   curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/command-signing-keys.sh | sudo bash
#   ... | sudo bash -s -- --show   only print the public key line again
#   ... | sudo bash -s -- --new    replace an existing key (every worker then needs the new public key)
# the private key stays in mosquitto/config/certs/command-signing.key (the server container reads it from /mqtt-certs)
# the install folder is found in ~/rigcontrol-server, /home/*/rigcontrol-server or /root/rigcontrol-server (or set CERT_DIR)
# see guides/command-signing.md
set -e
if [ -z "${CERT_DIR:-}" ]; then
    for d in "$PWD" "$HOME/rigcontrol-server" /home/*/rigcontrol-server /root/rigcontrol-server; do
        if [ -d "$d/mosquitto/config/certs" ]; then CERT_DIR="$d/mosquitto/config/certs"; SRV_DIR="$d"; break; fi
    done
fi
[ -n "${CERT_DIR:-}" ] || { echo "no rigcontrol-server folder found, set CERT_DIR=/path/to/mosquitto/config/certs"; exit 1; }
KEY="$CERT_DIR/command-signing.key"
OWNER="${SUDO_USER:-$USER}"
[ -n "${SRV_DIR:-}" ] && OWNER="$(stat -c %U "$SRV_DIR" 2>/dev/null || echo "$OWNER")"
[ -d "$CERT_DIR" ] || { echo "$CERT_DIR not found, set CERT_DIR"; exit 1; }
print_pub() {
    local pub
    pub="$(openssl pkey -in "$KEY" -pubout -outform DER | tail -c 32 | base64 -w0)"
    echo
    echo "run this command on the workers:"
    echo
    echo "f=\$(mktemp); curl -fsSL \"https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/command-signing-set.sh\" -o \"\$f\" && echo \"\$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '\$2==\"rigcontrol_agent/command-signing-set.sh\" {print \$1}')  \$f\" | sha256sum -c - && sudo bash \"\$f\" --key $pub; rc=\$?; rm -f \"\$f\"; (exit \$rc)"
    echo
    echo "windows workers, in PowerShell:"
    echo
    echo "& ([scriptblock]::Create((irm https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/windows/command-signing-set.ps1))) -Key $pub"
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
