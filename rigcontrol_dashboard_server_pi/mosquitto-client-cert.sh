sudo tee mosquitto-client-cert.sh > /dev/null <<'EOF'
#!/bin/bash
# client certificate for the dashboard server, see the server README
# Creates a client certificate (mutual TLS) signed by the broker CA: sudo bash mosquitto-client-cert.sh <name>
# run it from the parent folder of mosquitto, certificates are read from ./mosquitto/config/certs
# <name> = worker hostname, or rigcontrol-dashboard for the dashboard server. Output: <certs>/clients/<name>.crt + .key
# CERT_DIR=/path/to/certs overrides the certificate folder (windows git bash: CERT_DIR=/c/mosquitto-certs bash mosquitto-client-cert.sh <name>)
set -e
if [ $# -lt 1 ]; then
    echo "usage: sudo $0 <name>   (name e.g. 5900x-3-4070tis, or rigcontrol-dashboard; run from the parent folder of mosquitto)"
    exit 1
fi
NAME="$1"
OWNER="${SUDO_USER:-$USER}"
CERT_DIR="${CERT_DIR:-$PWD/mosquitto/config/certs}"
OUT="$CERT_DIR/clients"
if [ ! -f "$CERT_DIR/ca.crt" ] || [ ! -f "$CERT_DIR/ca.key" ]; then
    echo "ca.crt / ca.key not found in $CERT_DIR (see the server README, initial setup step 5)"
    exit 1
fi
mkdir -p "$OUT"
openssl genrsa -out "$OUT/$NAME.key" 2048
openssl req -new -key "$OUT/$NAME.key" -subj "/CN=$NAME" -out "$OUT/$NAME.csr"
printf "keyUsage=digitalSignature\nextendedKeyUsage=clientAuth\n" > "$OUT/$NAME.ext"
openssl x509 -req -in "$OUT/$NAME.csr" -CA "$CERT_DIR/ca.crt" -CAkey "$CERT_DIR/ca.key" -CAcreateserial \
    -out "$OUT/$NAME.crt" -days 36500 -sha256 -extfile "$OUT/$NAME.ext"
rm -f "$OUT/$NAME.csr" "$OUT/$NAME.ext"
chown "$OWNER" "$OUT/$NAME.key" "$OUT/$NAME.crt" 2>/dev/null || true
chmod 600 "$OUT/$NAME.key"
chmod 644 "$OUT/$NAME.crt"
openssl verify -CAfile "$CERT_DIR/ca.crt" -purpose sslclient "$OUT/$NAME.crt"
echo "created $OUT/$NAME.crt and $OUT/$NAME.key"
EOF
sudo chmod +x mosquitto-client-cert.sh
