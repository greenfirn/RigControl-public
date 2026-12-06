sudo tee /usr/local/bin/rigcontrol_agent.py > /dev/null <<'EOF'
import rigcontrol_telemetry as telemetry
import asyncio
import json
import socket
import subprocess
import time
import urllib.request
import os
import datetime
import ssl
from aiomqtt import Client, MqttError, TLSParameters
BROKER_HOST = "127.0.0.1"
BROKER_PORT = 8883
BROKER_USER = None
BROKER_PASS = None
MQTT_TLS = True
MQTT_CA_FILE = ""
MQTT_CLIENT_CERT = ""
MQTT_CLIENT_KEY = ""
MQTT_TLS_INSECURE = False
CMD_SCRIPT = "/usr/local/bin/rigcontrol_cmd.sh"
MIN_TELEMETRY_PULL_INTERVAL_SECONDS = 5
def log(msg):
    msg = __import__("re").sub(r'("sig"\s*:\s*")[^"]*"', r'\1***"', str(msg))
    print(f"[RigControl] {msg}", flush=True)
def load_broker_config():
    path = "/etc/rigcontrol/rigcontrol-agent.conf"
    cfg = {}
    if not os.path.isfile(path):
        return cfg
    try:
        with open(path, "r") as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                if "=" in line:
                    k, v = line.split("=", 1)
                    cfg[k.strip().upper()] = v.strip()
    except Exception as e:
        log(f"Config load error: {e}")
    return cfg
# CONFIG - LOCAL MQTT OR AWS
cfg = load_broker_config()
USE_AWS = "AWS_MQTT_HOST" in cfg
if USE_AWS:
    BROKER_HOST = cfg["AWS_MQTT_HOST"]
    BROKER_PORT = int(cfg.get("AWS_MQTT_PORT", 8883))
    AWS_CERT = cfg["AWS_MQTT_CERT"]
    AWS_KEY  = cfg["AWS_MQTT_KEY"]
    AWS_CA   = cfg["AWS_MQTT_CA"]
    log("[Config] MQTT Mode = AWS IoT Core")
    log(f"[Config] Endpoint = {BROKER_HOST}:{BROKER_PORT}")
else:
    BROKER_HOST = cfg.get("BROKER_HOST", BROKER_HOST)
    BROKER_PORT = int(cfg.get("BROKER_PORT", BROKER_PORT))
    BROKER_USER = cfg.get("BROKER_USER")
    BROKER_PASS = cfg.get("BROKER_PASS")
    log("[Config] MQTT Mode = LOCAL")
    log(f"[Config] Broker = {BROKER_HOST}:{BROKER_PORT}")
    MQTT_TLS = cfg.get("MQTT_TLS", "1").strip().lower() in ("1", "true", "yes", "on")
    MQTT_CA_FILE = cfg.get("MQTT_CA_FILE", "").strip()
    if not MQTT_CA_FILE and os.path.isfile("/etc/rigcontrol/ca.crt"):
        MQTT_CA_FILE = "/etc/rigcontrol/ca.crt"
    MQTT_CLIENT_CERT = cfg.get("MQTT_CLIENT_CERT", "").strip()
    MQTT_CLIENT_KEY = cfg.get("MQTT_CLIENT_KEY", "").strip()
    MQTT_TLS_INSECURE = cfg.get("MQTT_TLS_INSECURE", "0").strip().lower() in ("1", "true", "yes", "on")
    if MQTT_TLS:
        log(f"[Config] MQTT TLS = ON (ca={MQTT_CA_FILE or 'system'}, verify={'off' if MQTT_TLS_INSECURE else 'on'})")
try:
    MIN_TELEMETRY_PULL_INTERVAL_SECONDS = int(cfg.get("MIN_TELEMETRY_PULL_INTERVAL_SECONDS", MIN_TELEMETRY_PULL_INTERVAL_SECONDS))
    if MIN_TELEMETRY_PULL_INTERVAL_SECONDS < 0:
        MIN_TELEMETRY_PULL_INTERVAL_SECONDS = 0
except (TypeError, ValueError):
    MIN_TELEMETRY_PULL_INTERVAL_SECONDS = 5
log(f"[Config] Minimum telemetry pull interval = {MIN_TELEMETRY_PULL_INTERVAL_SECONDS}s")
TOPIC_PREFIX = "rigcontrol"
RIG_NAME = socket.gethostname()
STATUS_TOPIC = f"{TOPIC_PREFIX}/{RIG_NAME}/status"
CMD_TOPIC_DIRECT = f"{TOPIC_PREFIX}/{RIG_NAME}/cmd"
CMD_TOPIC_ALL = f"{TOPIC_PREFIX}/all/cmd"
CHECK_TOPIC_DIRECT = f"{TOPIC_PREFIX}/{RIG_NAME}/check"
CHECK_TOPIC_ALL = f"{TOPIC_PREFIX}/all/check"
RESP_TOPIC   = f"{TOPIC_PREFIX}/{RIG_NAME}/cmd_response"
ACK_TOPIC = f"{TOPIC_PREFIX}/{RIG_NAME}/cmd_ack"
def run(cmd):
    proc = subprocess.run(cmd, shell=True, text=True,
                          stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE)
    return proc.returncode, proc.stdout.strip(), proc.stderr.strip()
_last_telemetry_pull_ts = 0.0
_telemetry_pull_in_progress = False
async def publish_status(mqtt, reason="periodic"):
    global _last_telemetry_pull_ts, _telemetry_pull_in_progress
    if _telemetry_pull_in_progress:
        log(f"[Telemetry] Pull already in progress - skipping ({reason})")
        return
    now = time.time()
    elapsed = now - _last_telemetry_pull_ts
    if elapsed < MIN_TELEMETRY_PULL_INTERVAL_SECONDS:
        log(f"[Telemetry] Skipped ({reason}) - {elapsed:.1f}s since last pull, minimum is {MIN_TELEMETRY_PULL_INTERVAL_SECONDS}s")
        return
    _telemetry_pull_in_progress = True
    _last_telemetry_pull_ts = now
    try:
        payload = await asyncio.to_thread(
            telemetry.collect_full_stats
        )
        payload["event"] = reason
        await mqtt.publish(STATUS_TOPIC, json.dumps(payload))
        log(f"Telemetry sent ({reason})")
    finally:
        _telemetry_pull_in_progress = False
LAST_CMD_ID_PATH = "/var/lib/rigcontrol/last_cmd_id"
def _load_last_cmd_id():
    try:
        with open(LAST_CMD_ID_PATH) as f:
            return f.read().strip() or None
    except OSError:
        return None
def _save_last_cmd_id(value):
    try:
        os.makedirs(os.path.dirname(LAST_CMD_ID_PATH), exist_ok=True)
        with open(LAST_CMD_ID_PATH, "w") as f:
            f.write(value)
    except OSError as e:
        log(f"Could not save the last command id: {e}")
_last_cmd_id = _load_last_cmd_id()
async def handle_command(raw, mqtt):
    global _last_cmd_id
    log(f"Command received RAW: {raw}")
    try:
        data = json.loads(raw)
    except Exception:
        log("Invalid JSON received")
        return
    cmd_id  = data.get("id")
    if not cmd_id:
        log("Command ignored: missing id")
        return
    command = data.get("command")
    if not command:
        log("Command missing 'command'")
        return
    if command.strip() == "refresh":
        await publish_status(mqtt, "refresh-request")
        return
    if cmd_id == _last_cmd_id:
        log(f"Command ignored: repeat of the last command id ({cmd_id})")
        await mqtt.publish(ACK_TOPIC, json.dumps({"id": cmd_id, "rig": RIG_NAME, "timestamp": int(time.time())}))
        log(f"Command ack sent ({cmd_id})")
        return
    _last_cmd_id = cmd_id
    _save_last_cmd_id(cmd_id)
    await mqtt.publish(ACK_TOPIC, json.dumps({"id": cmd_id, "rig": RIG_NAME, "timestamp": int(time.time())}))
    log(f"Command ack sent ({cmd_id})")
    try:
        proc = await asyncio.to_thread(
            subprocess.run,
            [CMD_SCRIPT],
            input=command,
            capture_output=True,
            text=True
        )
        response = {
            "id": cmd_id,
            "rig": RIG_NAME,
            "timestamp": int(time.time()),
            "returncode": proc.returncode,
            "stdout": proc.stdout.strip(),
            "stderr": proc.stderr.strip(),
        }
        await mqtt.publish(RESP_TOPIC, json.dumps(response))
        log(f"Command executed ({cmd_id})")
        await publish_status(mqtt, "cmd-run")
    except Exception as e:
        log(f"Command execution error: {e}")
async def publish_check(mqtt):
    payload = {
        "rig": RIG_NAME,
        "type": "check",
        "timestamp": int(time.time()),
        "uptime": int(time.monotonic()),
        "state": "online"
    }
    await mqtt.publish(STATUS_TOPIC, json.dumps(payload))
async def mqtt_loop():
    while True:
        try:
            log(f"Connecting to MQTT {BROKER_HOST}:{BROKER_PORT}")
            client_kwargs = {
                "hostname": BROKER_HOST,
                "port": BROKER_PORT,
            }
            if USE_AWS:
                client_kwargs["tls_params"] = TLSParameters(
                    ca_certs=AWS_CA,
                    certfile=AWS_CERT,
                    keyfile=AWS_KEY,
                )
            else:
                if MQTT_TLS:
                    client_kwargs["tls_params"] = TLSParameters(
                        ca_certs=MQTT_CA_FILE or None,
                        certfile=MQTT_CLIENT_CERT or None,
                        keyfile=MQTT_CLIENT_KEY or None,
                        cert_reqs=ssl.CERT_NONE if MQTT_TLS_INSECURE else ssl.CERT_REQUIRED,
                    )
                    client_kwargs["tls_insecure"] = MQTT_TLS_INSECURE
                if BROKER_USER:
                    client_kwargs["username"] = BROKER_USER
                    client_kwargs["password"] = BROKER_PASS
            async with Client(**client_kwargs) as mqtt:
                await mqtt.subscribe(CMD_TOPIC_ALL)
                await mqtt.subscribe(CMD_TOPIC_DIRECT)
                await mqtt.subscribe(CHECK_TOPIC_ALL)
                await mqtt.subscribe(CHECK_TOPIC_DIRECT)
                log(f"Subscribed → {CMD_TOPIC_ALL}")
                log(f"Subscribed → {CMD_TOPIC_DIRECT}")
                log(f"Subscribed → {CHECK_TOPIC_ALL}")
                log(f"Subscribed → {CHECK_TOPIC_DIRECT}")
                try:
                    await publish_check(mqtt)
                    log("Connected - announced online to the server")
                except Exception as e:
                    log(f"Connect announce failed: {e}")
                async for msg in mqtt.messages:
                    topic = str(msg.topic)
                    payload = msg.payload.decode(errors="ignore")
                    if topic.endswith("/check"):
                        asyncio.create_task(publish_check(mqtt))
                        continue
                    if topic.endswith("/cmd"):
                        asyncio.create_task(handle_command(payload, mqtt))
                        continue
                    log(f"Ignoring message on unexpected topic: {topic}")
        except MqttError as e:
            log(f"MQTT error: {e} — retrying in 3s")
            await asyncio.sleep(3)
async def main():
    await asyncio.gather(
        mqtt_loop()
    )
if __name__ == "__main__":
    asyncio.run(main())
EOF
sudo systemctl restart rigcontrol-agent
