# usage: curl -fsSL <url> | bash -s -- --server 10.10.0.10 --user admin --pass 'YOUR_MQTT_PASSWORD'
# no options: 127.0.0.1 / admin / CHANGE_ME
BROKER_HOST_VALUE=127.0.0.1
BROKER_USER_VALUE=admin
BROKER_PASS_VALUE=CHANGE_ME
while [ $# -gt 0 ]; do
    case "$1" in
        --server) BROKER_HOST_VALUE="$2"; shift 2 ;;
        --user)   BROKER_USER_VALUE="$2"; shift 2 ;;
        --pass)   BROKER_PASS_VALUE="$2"; shift 2 ;;
        *) echo "unknown option: $1"; exit 1 ;;
    esac
done
sudo mkdir -p /etc/rigcontrol
{
printf 'BROKER_HOST=%s\nBROKER_PORT=8883\nBROKER_USER=%s\nBROKER_PASS=%s\n' "$BROKER_HOST_VALUE" "$BROKER_USER_VALUE" "$BROKER_PASS_VALUE"
cat <<'EOF'
# MQTT_TLS (default 1): 1 = encrypted connection to the broker (BROKER_PORT = broker TLS port, 8883), 0 = plain MQTT (BROKER_PORT 1883)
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
# Minimum seconds between telemetry pulls, prevents overlapping collection calls
MIN_TELEMETRY_PULL_INTERVAL_SECONDS=5
EOF
} | sudo tee /etc/rigcontrol/rigcontrol-agent.conf > /dev/null
