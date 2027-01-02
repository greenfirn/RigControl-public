import errno
import hashlib
import os
import asyncio
import ipaddress
import itertools
import json
import re
import secrets
import string
import threading
import time
import queue
import boto3
import csv
import sqlite3
from datetime import datetime
import smtplib
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart
from typing import Dict, List, Optional, Any, Tuple
from twilio.rest import Client
from twilio.base.exceptions import TwilioRestException
from pathlib import Path
import aiomqtt
import uvicorn
from fastapi import FastAPI, WebSocket, WebSocketDisconnect, APIRouter, HTTPException, Request, Response, UploadFile, File
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, JSONResponse
from fastapi.staticfiles import StaticFiles
from contextlib import asynccontextmanager
from pydantic import BaseModel, ConfigDict
from boto3.dynamodb.conditions import Key
from botocore.exceptions import ClientError
dynamodb = None
flightsheets_table = None
router = APIRouter()
class FlightSheetEntryIn(BaseModel):
    key: str
    gpu: int
    value: str
class FlightSheetPutIn(BaseModel):
    entries: List[FlightSheetEntryIn]
class OverclockEntryIn(BaseModel):
    key: str
    gpu: int
    value: str
class OverclockPutIn(BaseModel):
    entries: List[OverclockEntryIn]
class SavedCommandEntryIn(BaseModel):
    key: str
    gpu: int
    value: str
class SavedCommandPutIn(BaseModel):
    entries: List[SavedCommandEntryIn]
class CmdHistoryEntryIn(BaseModel):
    command: str
class WalletEntryIn(BaseModel):
    key: str
    gpu: int
    value: str
class WalletPutIn(BaseModel):
    entries: List[WalletEntryIn]
class WatchdogProfileEntryIn(BaseModel):
    key: str
    gpu: int
    value: str
class WatchdogProfilePutIn(BaseModel):
    entries: List[WatchdogProfileEntryIn]
class NotificationSettings(BaseModel):
    email_enabled: bool = True
    sms_primary_enabled: bool = False
    sms_secondary_enabled: bool = False
    sms_primary_number: Optional[str] = None
    sms_secondary_number: Optional[str] = None
    docker_email_enabled: bool = False
    docker_sms_primary_enabled: bool = False
    docker_sms_secondary_enabled: bool = False
    model_config = ConfigDict(from_attributes=True)
class SchedulePutIn(BaseModel):
    name: str
    apply_to: List[str] = []
    rows: List[dict] = []
class FanProfilePutIn(BaseModel):
    name: str
    apply_to: List[str] = []
    apply_algo: str = ""
    default_fan: str = ""
    service: Dict[str, str] = {}
    service_apply: bool = False
    rows: List[dict] = []
class QuickActionsIn(BaseModel):
    a: Optional[str] = ""
    b: Optional[str] = ""
    c: Optional[str] = ""
class TelemetryColumnsIn(BaseModel):
    visible_groups: Optional[List[str]] = None
USE_AWS_DB = os.getenv("USE_AWS_DB", "false").lower() == "true"
MQTT_MODE = os.getenv("MQTT_MODE", "local")
if MQTT_MODE == "local":
    MQTT_BROKER = os.getenv("MQTT_HOST", "127.0.0.1")
    MQTT_PORT   = int(os.getenv("MQTT_PORT", "8883"))
    MQTT_USER   = os.getenv("MQTT_USER", "admin")
    MQTT_PASS   = os.getenv("MQTT_PASS", "******")
    MQTT_CERT = None
    MQTT_KEY  = None
    MQTT_CA   = None
    BASE_PATH = os.getenv("BASE_PATH", "")
elif MQTT_MODE == "pi":
    MQTT_BROKER = os.getenv("MQTT_HOST", "127.0.0.1")
    MQTT_PORT   = int(os.getenv("MQTT_PORT", "8883"))
    MQTT_USER   = os.getenv("MQTT_USER", "admin")
    MQTT_PASS   = os.getenv("MQTT_PASS", "******")
    MQTT_CERT = None
    MQTT_KEY  = None
    MQTT_CA   = None
    BASE_PATH = os.getenv("BASE_PATH", "")
elif MQTT_MODE == "aws":
    MQTT_BROKER = os.getenv("AWS_MQTT_HOST", "")
    MQTT_PORT   = int(os.getenv("AWS_MQTT_PORT", "8883"))
    MQTT_USER = None
    MQTT_PASS = None
    MQTT_CERT = os.getenv("AWS_MQTT_CERT", "/certs/device.pem.crt")
    MQTT_KEY  = os.getenv("AWS_MQTT_KEY",  "/certs/private.pem.key")
    MQTT_CA   = os.getenv("AWS_MQTT_CA",   "/certs/AmazonRootCA1.pem")
    BASE_PATH = os.getenv("BASE_PATH", "")
else:
    raise RuntimeError(f"Invalid MQTT_MODE: {MQTT_MODE}")
MQTT_TLS = os.getenv("MQTT_TLS", "true").lower() in ("1", "true", "yes", "on")
MQTT_CA_FILE = os.getenv("MQTT_CA_FILE", "")
MQTT_CLIENT_CERT = os.getenv("MQTT_CLIENT_CERT", "")
MQTT_CLIENT_KEY = os.getenv("MQTT_CLIENT_KEY", "")
MQTT_TLS_INSECURE = os.getenv("MQTT_TLS_INSECURE", "false").lower() in ("1", "true", "yes", "on")
BASE_DIR = Path(__file__).resolve().parent
STATIC_DIR = BASE_DIR / "static"
API_BIND = os.getenv("API_BIND", "0.0.0.0")
API_PORT = int(os.getenv("API_PORT", "8765"))
MQTT_TOPIC_FILTER = os.getenv("MQTT_TOPIC_FILTER", "rigcontrol/+/+")
BROADCAST_INTERVAL = float(os.getenv("BROADCAST_INTERVAL", "10"))
OFFLINE_PING_INTERVAL = float(os.getenv("OFFLINE_PING_INTERVAL", "10"))
OFFLINE_THRESHOLD = float(os.getenv("OFFLINE_THRESHOLD", "300"))
VIEW_ONLY_MODE = os.getenv("VIEW_ONLY_MODE", "true").lower() != "false"
PROXY_SECRET = os.getenv("RIGCONTROL_PROXY_SECRET", "")
TRUST_PROXY_HEADERS = os.getenv("TRUST_PROXY_HEADERS", "false").lower() == "true"
TRUSTED_PROXY_HOPS = max(1, int(os.getenv("TRUSTED_PROXY_HOPS", "1")))
TRUST_CLOUDFLARE = os.getenv("TRUST_CLOUDFLARE", "false").lower() == "true"
_PRIVATE_NETWORKS = [
    ipaddress.ip_network(net) for net in (
        "127.0.0.0/8",
        "10.0.0.0/8",
        "172.16.0.0/12",
        "192.168.0.0/16",
        "169.254.0.0/16",
        "::1/128",
        "fc00::/7",
        "fe80::/10",
    )
]
UNLOCK_CODE_TTL = int(os.getenv("UNLOCK_CODE_TTL_SECONDS", "600"))                                                   
UNLOCK_CODE_COOLDOWN = int(os.getenv("UNLOCK_CODE_COOLDOWN_SECONDS", "60"))                                        
UNLOCK_TOKEN_TTL = int(os.getenv("UNLOCK_TOKEN_TTL_SECONDS", str(12 * 3600)))                                        
UNLOCK_COOKIE_NAME = os.getenv("UNLOCK_COOKIE_NAME", "rigcontrol_unlock")
UNLOCK_MAX_ATTEMPTS_PER_IP = int(os.getenv("UNLOCK_MAX_ATTEMPTS_PER_IP", "3"))
UNLOCK_ATTEMPTS_WINDOW_SECONDS = int(os.getenv("UNLOCK_ATTEMPTS_WINDOW_SECONDS", str(24 * 3600)))
_unlock_code: Optional[str] = None
_unlock_code_expires: float = 0.0
_unlock_code_last_sent: float = 0.0
_unlock_lock = threading.Lock()
_unlock_tokens: Dict[str, float] = {}
_unlock_attempts_by_ip: Dict[str, List[float]] = {}
PERIODIC_SWEEP_INTERVAL_SECONDS = 300
DB_CONNECTION_IDLE_TIMEOUT_SECONDS = 300
_last_periodic_sweep_ts = 0.0
VIEW_ONLY_MUTATING_METHODS = {"POST", "PUT", "DELETE", "PATCH"}
VIEW_ONLY_EXEMPT_PATHS = {
    "/api/stats/request",
    "/api/view-only/request-code",
    "/api/view-only/verify-code",
}
MAX_WS_CONNECTIONS = 5
ws_connection_count = 0
CMD_ALL_TOPIC = "rigcontrol/all/cmd"
_cmd_seq = itertools.count(1)
def new_cmd_id(prefix):
    return f"{prefix}-{int(time.time() * 1000)}-{next(_cmd_seq)}"
COMMAND_SIGN_KEY_FILE = os.getenv("COMMAND_SIGN_KEY_FILE", "/mqtt-certs/command-signing.key")
_cmd_sign_cache = {"mtime": None, "key": None}
def _cmd_sign_key():
    if not COMMAND_SIGN_KEY_FILE:
        return None
    try:
        mtime = os.stat(COMMAND_SIGN_KEY_FILE).st_mtime
    except OSError:
        if _cmd_sign_cache["mtime"] is not None:
            _cmd_sign_cache.update(mtime=None, key=None)
            log("[Sign] signing key removed, commands are sent unsigned")
        return None
    if _cmd_sign_cache["mtime"] == mtime:
        return _cmd_sign_cache["key"]
    key = None
    try:
        from cryptography.hazmat.primitives import serialization
        from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
        with open(COMMAND_SIGN_KEY_FILE, "rb") as f:
            loaded = serialization.load_pem_private_key(f.read(), password=None)
        if isinstance(loaded, Ed25519PrivateKey):
            key = loaded
            log(f"[Sign] command signing is ON ({COMMAND_SIGN_KEY_FILE})")
        else:
            log(f"[Sign] {COMMAND_SIGN_KEY_FILE} is not an Ed25519 key, commands are sent unsigned")
    except Exception as e:
        log(f"[Sign] could not load {COMMAND_SIGN_KEY_FILE}: {e}, commands are sent unsigned")
    _cmd_sign_cache.update(mtime=mtime, key=key)
    return key
def sign_cmd_msg(rig, msg):
    """Adds the target rig and an Ed25519 signature over rig, id and command when a signing key is present"""
    key = _cmd_sign_key()
    if key is None:
        return msg
    import base64
    signed = dict(msg)
    signed["rig"] = rig
    signed["sig"] = base64.b64encode(key.sign(f"{rig}\n{msg['id']}\n{msg['command']}".encode())).decode()
    return signed
def sign_server_msg(rig, mtype, settings):
    """The server topic carries everything that is not a command: id, type, settings, and when a key is present the rig and signature"""
    msg = {"id": new_cmd_id("srv"), "type": mtype, "settings": settings}
    key = _cmd_sign_key()
    if key is None:
        return msg
    import base64
    body = f"{mtype}\n" + json.dumps(settings, sort_keys=True, separators=(",", ":"))
    msg["rig"] = rig
    msg["sig"] = base64.b64encode(key.sign(f"{rig}\n{msg['id']}\n{body}".encode())).decode()
    return msg
def sign_msg(rig, msg, mtype, fields, id_field="id"):
    """Signs any other message to a worker: the signature covers the rig (or all for a broadcast), the id and the message type and fields"""
    key = _cmd_sign_key()
    if key is None:
        return msg
    import base64
    signed = dict(msg)
    body = f"{mtype}\n" + json.dumps(fields, sort_keys=True, separators=(",", ":"))
    signed["rig"] = rig
    signed["sig"] = base64.b64encode(key.sign(f"{rig}\n{msg[id_field]}\n{body}".encode())).decode()
    return signed
def signed_check_msg(source):
    want = bool(docker_notifications_enabled())
    return sign_msg("all", {"id": new_cmd_id("check"), "source": source, "want_docker": want}, "check", {"want_docker": want})
CHECK_ALL_TOPIC = "rigcontrol/all/check"
MQTT_PUBLISH_TIMEOUT = 10.0
_mqtt_client_ref: "aiomqtt.Client | None" = None
mqtt_stop: asyncio.Event | None = None
mqtt_task: asyncio.Task | None = None
scheduler_task: asyncio.Task | None = None
miner_version_task: asyncio.Task | None = None
miner_version_check: dict = {"enabled": True, "auto_update": False, "check_templates": False, "time": "00:00", "last_run_date": "", "checked": 0.0, "failed": 0, "latest": {}, "seen": {}}
theme_settings: dict = {"save_images": True, "browser_only": False, "use_links": False}
worker_mirror: dict = {"enabled": False, "token": "", "synced": 0.0, "files": 0, "error": "", "miners": False, "verify": False, "repo": "", "needs_token": False, "miners_synced": 0.0, "miners_note": "", "auto_miners": False, "auto_workers": False, "auto_restart": False, "auto_containers": False, "push_exclude": [], "auto_exclude": None, "sha_skip": [], "repo_token": "", "repo_history": []}
coin_profit_task: asyncio.Task | None = None
coin_profit: dict = {"enabled": True, "refresh_minutes": 10, "cpu_busy_scope": "rentals", "coins": {}, "last_run": 0, "cpu_watts": {}, "cpu_default_watts": 0, "cpu_idle_watts": 85, "kwh_price_usd": 0, "currency_primary": "USD", "currency_secondary": "", "kwh_currency": "USD", "backups": {}, "wallets": {}, "fees": {"miners": {}, "pools": {}}, "hardware": {"gpus": {}, "cpus": {}, "systems": {}, "system": 0, "currency": "USD"}}
coin_profit_state: dict = {}
coins_legacy_from_config = None
profit_keys: dict = {}
profit_calls: dict = {}
profit_last: dict = {}
profit_busy: dict = {}
profit_last_try: dict = {}
coins_in_config = False
server_flags: dict = {"full_refresh": True}
dashboard_since = 0.0
version_refresh_until = 0.0   # a full refresh for the miner version check is running: worker reports are recorded until then
last_refresh_ts = 0.0
OFFLINE_GRACE_PERIOD = 60
last_ws_push = 0.0
WS_PUSH_MIN_INTERVAL = 2.0
ws_broadcast_pending = False
rigs: Dict[str, Dict[str, Any]] = {}
rigs_lock = threading.Lock()
connected_clients: List[WebSocket] = []
clients_lock = asyncio.Lock()
stats_response_chunk_buffers: Dict[str, Dict[str, Any]] = {}
stats_response_chunk_lock = asyncio.Lock()
STATS_CHUNK_STALE_SECONDS = 60
rig_last_update: Dict[str, float] = {}
rig_online_status: Dict[str, bool] = {}
rig_online_status_lock = threading.Lock()
offline_ping_mode_active = False
known_rigs: set[str] = set()
known_rigs_lock = threading.Lock()
last_offline_ping_ts = 0.0
NOTIFICATION_SETTINGS_FILE = BASE_DIR / "notification_settings.json"
notification_settings = {
    "email_enabled": True,
    "sms_primary_enabled": False,
    "sms_secondary_enabled": False,
    "sms_primary_number": None,
    "sms_secondary_number": None,
    "docker_email_enabled": False,
    "docker_sms_primary_enabled": False,
    "docker_sms_secondary_enabled": False,
}
quick_actions = {
    "a": "",
    "b": "",
    "c": ""
}
scheduler_profiles: Dict[str, dict] = {}
fan_profiles: Dict[str, dict] = {}
fan_migrated: bool = False
telemetry_visible_groups: Optional[list] = None
rig_offline_notifications: Dict[str, float] = {}
rig_offline_notifications_lock = threading.Lock()
pending_cmds: Dict[str, dict] = {}
executing_cmds: Dict[str, dict] = {}
SERVICE_RESTORE = (os.getenv("SERVICE_RESTORE") or "1").strip().lower() not in ("0", "false", "no", "off")
SERVICE_RESTORE_MAX_UPTIME = 600
SERVICE_KEYS = ("cpu_service", "gpu_service", "aux_service", "watchdog_service")
service_states: Dict[str, dict] = {}
worker_applied: Dict[str, dict] = {}
action_notices: list = []
service_restore_boot: Dict[str, float] = {}
service_restore_sent: Dict[str, float] = {}
CMD_RETRY_MAX_AGE = float(os.getenv("CMD_RETRY_MAX_AGE") or "0")
CMD_ACK_TIMEOUT = float(os.getenv("CMD_ACK_TIMEOUT") or "10")
CMD_EXEC_WARN_AFTER = float(os.getenv("CMD_EXEC_WARN_AFTER") or "900")
rig_docker_state: Dict[str, bool] = {}
rig_docker_state_lock = threading.Lock()
MISSED_REFRESH_THRESHOLD = 3
def log(msg: str) -> None:
    now = time.time()
    ts = time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(now))
    ms = int((now % 1) * 1000)
    print(f"[{ts}.{ms:03d} UTC] [RigControl] {msg}", flush=True)
class _ThreadLocalSQLiteConnections:
    def __init__(self, db_path, ensure_schema_fn, label=None):
        self.db_path = db_path
        self._ensure_schema_fn = ensure_schema_fn
        self._label = label or Path(db_path).name
        self._lock = threading.Lock()
        self._connections = {}
    def get(self):
        thread_id = threading.get_ident()
        entry = self._connections.get(thread_id)
        if entry is not None:
            entry[1] = time.time()
            return entry[0]
        with self._lock:
            entry = self._connections.get(thread_id)
            if entry is not None:
                entry[1] = time.time()
                return entry[0]
            self.db_path.parent.mkdir(parents=True, exist_ok=True)
            conn = sqlite3.connect(self.db_path)
            conn.row_factory = sqlite3.Row
            self._ensure_schema_fn(conn)
            self._connections[thread_id] = [conn, time.time()]
            active = len(self._connections)
            log(f"[{self._label}] Opened connection for thread {thread_id} (active={active})")
            return conn
    def sweep_idle(self, idle_timeout_seconds=300):
        now = time.time()
        closed_ids = []
        with self._lock:
            stale_ids = [tid for tid, (conn, last_used) in self._connections.items()
                         if now - last_used > idle_timeout_seconds]
            for tid in stale_ids:
                conn, _ = self._connections.pop(tid)
                try:
                    conn.close()
                except Exception:
                    pass
                closed_ids.append(tid)
            active = len(self._connections)
        if closed_ids:
            log(f"[{self._label}] Cleanup: closed {len(closed_ids)} idle connection(s) "
                f"for thread(s) {closed_ids} (active={active})")
        return len(closed_ids)
    def close_all(self):
        with self._lock:
            thread_ids = list(self._connections.keys())
            for tid, (conn, _) in self._connections.items():
                try:
                    conn.close()
                except Exception:
                    pass
            self._connections.clear()
        if thread_ids:
            log(f"[{self._label}] Shutdown cleanup: closed {len(thread_ids)} connection(s) "
                f"for thread(s) {thread_ids}")
class LocalFlightsheetDB:
    def __init__(self, db_path: str = None):
        if db_path is None:
            db_path = BASE_DIR / "rigcontrol_flightsheets.db"
        self.db_path = Path(db_path)
        self._conns = _ThreadLocalSQLiteConnections(self.db_path, self._ensure_table_for_thread, label="FlightsheetDB")
    def _get_connection(self):
        return self._conns.get()
    def _ensure_table_for_thread(self, conn):
        try:
            cursor = conn.cursor()
            cursor.execute('''
                CREATE TABLE IF NOT EXISTS flightsheets (
                    FlightsheetId TEXT NOT NULL,
                    GpuId INTEGER NOT NULL,
                    Key TEXT NOT NULL,
                    Value TEXT,
                    UpdatedAt INTEGER,
                    SavedAt TEXT DEFAULT CURRENT_TIMESTAMP,
                    UNIQUE(FlightsheetId, GpuId, Key)
                )
            ''')
            cursor.execute("SELECT name FROM sqlite_master WHERE type='index' AND name='idx_fs_id'")
            if not cursor.fetchone():
                cursor.execute('CREATE INDEX idx_fs_id ON flightsheets(FlightsheetId)')
            cursor.execute("SELECT name FROM sqlite_master WHERE type='index' AND name='idx_fs_gpu'")
            if not cursor.fetchone():
                cursor.execute('CREATE INDEX idx_fs_gpu ON flightsheets(GpuId)')
            conn.commit()
            return True
        except Exception as e:
            log(f"[LocalDB] Error ensuring table: {e}")
            return False
    def connect(self):
        try:
            conn = self._get_connection()
            return True
        except Exception as e:
            log(f"[LocalDB] Error connecting: {e}")
            return False
    def ensure_table(self):
        try:
            conn = self._get_connection()
            return True
        except Exception as e:
            log(f"[LocalDB] Error ensuring table: {e}")
            return False
    def scan(self):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            cursor.execute('''
                SELECT FlightsheetId, GpuId, Key, Value, UpdatedAt
                FROM flightsheets
                ORDER BY FlightsheetId, GpuId, Key
            ''')
            items = []
            for row in cursor.fetchall():
                items.append({
                    "FlightsheetId": row[0],
                    "GpuId": row[1],
                    "Key": row[2],
                    "Value": row[3],
                    "UpdatedAt": row[4]
                })
            return {"Items": items}
        except Exception as e:
            log(f"[LocalDB] Scan error: {e}")
            return {"Items": []}
    def delete_flightsheet(self, flightsheet_id: str):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            cursor.execute('DELETE FROM flightsheets WHERE FlightsheetId = ?', (flightsheet_id,))
            deleted = cursor.rowcount
            conn.commit()
            return deleted
        except Exception as e:
            log(f"[LocalDB] Delete error: {e}")
            return 0
    def put_flightsheet(self, flightsheet_id: str, entries: List[FlightSheetEntryIn], updated_at: int):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            prev_name = None
            try:
                _r = cursor.execute('SELECT Value FROM flightsheets WHERE FlightsheetId = ? AND Key = ?', (flightsheet_id, 'NAME')).fetchone()
                prev_name = _r[0] if _r else None
            except Exception:
                prev_name = None
            deleted = self.delete_flightsheet(flightsheet_id)
            inserted = 0
            for e in entries:
                try:
                    cursor.execute('''
                        INSERT INTO flightsheets
                        (FlightsheetId, GpuId, Key, Value, UpdatedAt)
                        VALUES (?, ?, ?, ?, ?)
                    ''', (
                        flightsheet_id,
                        int(e.gpu),
                        e.key.strip().upper(),
                        e.value,
                        updated_at
                    ))
                    inserted += 1
                except Exception as e:
                    log(f"[LocalDB] Insert error for {flightsheet_id}: {e}")
                    continue
            if prev_name is not None and not any(str(getattr(_e, 'key', '')).strip().upper() == 'NAME' for _e in entries):
                try:
                    cursor.execute('INSERT INTO flightsheets (FlightsheetId, GpuId, Key, Value, UpdatedAt) VALUES (?, 0, ?, ?, ?)', (flightsheet_id, 'NAME', prev_name, updated_at))
                    inserted += 1
                except Exception as _ex:
                    log(f"[IDs] could not keep the name of {flightsheet_id}: {_ex}")
            conn.commit()
            return deleted, inserted
        except Exception as e:
            log(f"[LocalDB] Put error: {e}")
            return 0, 0
    def close_all(self):
        self._conns.close_all()
local_flightsheet_db = LocalFlightsheetDB()
class LocalOverclockDB:
    def __init__(self, db_path: str = None):
        if db_path is None:
            db_path = BASE_DIR / "rigcontrol_overclocks.db"
        self.db_path = Path(db_path)
        self._conns = _ThreadLocalSQLiteConnections(self.db_path, self._ensure_table_for_thread, label="OverclockDB")
    def _get_connection(self):
        return self._conns.get()
    def _ensure_table_for_thread(self, conn):
        try:
            cursor = conn.cursor()
            cursor.execute('''
                CREATE TABLE IF NOT EXISTS overclocks (
                    OverclockId TEXT NOT NULL,
                    GpuId INTEGER NOT NULL,
                    Key TEXT NOT NULL,
                    Value TEXT,
                    UpdatedAt INTEGER,
                    SavedAt TEXT DEFAULT CURRENT_TIMESTAMP,
                    UNIQUE(OverclockId, GpuId, Key)
                )
            ''')
            cursor.execute("SELECT name FROM sqlite_master WHERE type='index' AND name='idx_oc_id'")
            if not cursor.fetchone():
                cursor.execute('CREATE INDEX idx_oc_id ON overclocks(OverclockId)')
            cursor.execute("SELECT name FROM sqlite_master WHERE type='index' AND name='idx_oc_gpu'")
            if not cursor.fetchone():
                cursor.execute('CREATE INDEX idx_oc_gpu ON overclocks(GpuId)')
            conn.commit()
            return True
        except Exception as e:
            log(f"[OverclockDB] Error ensuring table: {e}")
            return False
    def connect(self):
        try:
            conn = self._get_connection()
            return True
        except Exception as e:
            log(f"[OverclockDB] Error connecting: {e}")
            return False
    def ensure_table(self):
        try:
            conn = self._get_connection()
            return True
        except Exception as e:
            log(f"[OverclockDB] Error ensuring table: {e}")
            return False
    def scan(self):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            cursor.execute('''
                SELECT OverclockId, GpuId, Key, Value, UpdatedAt
                FROM overclocks
                ORDER BY OverclockId, GpuId, Key
            ''')
            items = []
            for row in cursor.fetchall():
                items.append({
                    "OverclockId": row[0],
                    "GpuId": row[1],
                    "Key": row[2],
                    "Value": row[3],
                    "UpdatedAt": row[4]
                })
            return {"Items": items}
        except Exception as e:
            log(f"[OverclockDB] Scan error: {e}")
            return {"Items": []}
    def delete_overclock(self, overclock_id: str):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            cursor.execute('DELETE FROM overclocks WHERE OverclockId = ?', (overclock_id,))
            deleted = cursor.rowcount
            conn.commit()
            return deleted
        except Exception as e:
            log(f"[OverclockDB] Delete error: {e}")
            return 0
    def put_overclock(self, overclock_id: str, entries: List[OverclockEntryIn], updated_at: int):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            prev_name = None
            try:
                _r = cursor.execute('SELECT Value FROM overclocks WHERE OverclockId = ? AND Key = ?', (overclock_id, 'NAME')).fetchone()
                prev_name = _r[0] if _r else None
            except Exception:
                prev_name = None
            deleted = self.delete_overclock(overclock_id)
            inserted = 0
            for e in entries:
                try:
                    cursor.execute('''
                        INSERT INTO overclocks
                        (OverclockId, GpuId, Key, Value, UpdatedAt)
                        VALUES (?, ?, ?, ?, ?)
                    ''', (
                        overclock_id,
                        int(e.gpu),
                        e.key.strip().upper(),
                        e.value,
                        updated_at
                    ))
                    inserted += 1
                except Exception as e:
                    log(f"[OverclockDB] Insert error for {overclock_id}: {e}")
                    continue
            if prev_name is not None and not any(str(getattr(_e, 'key', '')).strip().upper() == 'NAME' for _e in entries):
                try:
                    cursor.execute('INSERT INTO overclocks (OverclockId, GpuId, Key, Value, UpdatedAt) VALUES (?, 0, ?, ?, ?)', (overclock_id, 'NAME', prev_name, updated_at))
                    inserted += 1
                except Exception as _ex:
                    log(f"[IDs] could not keep the name of {overclock_id}: {_ex}")
            conn.commit()
            return deleted, inserted
        except Exception as e:
            log(f"[OverclockDB] Put error: {e}")
            return 0, 0
    def close_all(self):
        self._conns.close_all()
local_overclock_db = LocalOverclockDB()
class LocalSavedCommandDB:
    def __init__(self, db_path: str = None):
        if db_path is None:
            db_path = BASE_DIR / "rigcontrol_saved_commands.db"
        self.db_path = Path(db_path)
        self._conns = _ThreadLocalSQLiteConnections(self.db_path, self._ensure_table_for_thread, label="SavedCommandDB")
    def _get_connection(self):
        return self._conns.get()
    def _ensure_table_for_thread(self, conn):
        try:
            cursor = conn.cursor()
            cursor.execute('''
                CREATE TABLE IF NOT EXISTS saved_commands (
                    CommandId TEXT NOT NULL,
                    GpuId INTEGER NOT NULL,
                    Key TEXT NOT NULL,
                    Value TEXT,
                    UpdatedAt INTEGER,
                    SavedAt TEXT DEFAULT CURRENT_TIMESTAMP,
                    UNIQUE(CommandId, GpuId, Key)
                )
            ''')
            cursor.execute("SELECT name FROM sqlite_master WHERE type='index' AND name='idx_cmd_id'")
            if not cursor.fetchone():
                cursor.execute('CREATE INDEX idx_cmd_id ON saved_commands(CommandId)')
            cursor.execute("SELECT name FROM sqlite_master WHERE type='index' AND name='idx_cmd_gpu'")
            if not cursor.fetchone():
                cursor.execute('CREATE INDEX idx_cmd_gpu ON saved_commands(GpuId)')
            conn.commit()
            return True
        except Exception as e:
            log(f"[SavedCommandDB] Error ensuring table: {e}")
            return False
    def connect(self):
        try:
            conn = self._get_connection()
            return True
        except Exception as e:
            log(f"[SavedCommandDB] Error connecting: {e}")
            return False
    def ensure_table(self):
        try:
            conn = self._get_connection()
            return True
        except Exception as e:
            log(f"[SavedCommandDB] Error ensuring table: {e}")
            return False
    def scan(self):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            cursor.execute('''
                SELECT CommandId, GpuId, Key, Value, UpdatedAt
                FROM saved_commands
                ORDER BY CommandId, GpuId, Key
            ''')
            items = []
            for row in cursor.fetchall():
                items.append({
                    "CommandId": row[0],
                    "GpuId": row[1],
                    "Key": row[2],
                    "Value": row[3],
                    "UpdatedAt": row[4]
                })
            return {"Items": items}
        except Exception as e:
            log(f"[SavedCommandDB] Scan error: {e}")
            return {"Items": []}
    def delete_command(self, command_id: str):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            cursor.execute('DELETE FROM saved_commands WHERE CommandId = ?', (command_id,))
            deleted = cursor.rowcount
            conn.commit()
            return deleted
        except Exception as e:
            log(f"[SavedCommandDB] Delete error: {e}")
            return 0
    def put_command(self, command_id: str, entries: List[SavedCommandEntryIn], updated_at: int):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            deleted = self.delete_command(command_id)
            inserted = 0
            for e in entries:
                try:
                    cursor.execute('''
                        INSERT INTO saved_commands
                        (CommandId, GpuId, Key, Value, UpdatedAt)
                        VALUES (?, ?, ?, ?, ?)
                    ''', (
                        command_id,
                        int(e.gpu),
                        e.key.strip().upper(),
                        e.value,
                        updated_at
                    ))
                    inserted += 1
                except Exception as e:
                    log(f"[SavedCommandDB] Insert error for {command_id}: {e}")
                    continue
            conn.commit()
            return deleted, inserted
        except Exception as e:
            log(f"[SavedCommandDB] Put error: {e}")
            return 0, 0
    def close_all(self):
        self._conns.close_all()
local_saved_command_db = LocalSavedCommandDB()
class LocalCmdHistoryDB:
    def __init__(self, db_path: str = None):
        if db_path is None:
            db_path = BASE_DIR / "rigcontrol_cmd_history.db"
        self.db_path = Path(db_path)
        self._conns = _ThreadLocalSQLiteConnections(self.db_path, self._ensure_table_for_thread, label="CmdHistoryDB")
    def _get_connection(self):
        return self._conns.get()
    def _ensure_table_for_thread(self, conn):
        try:
            cursor = conn.cursor()
            cursor.execute('''
                CREATE TABLE IF NOT EXISTS cmd_history (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    command TEXT NOT NULL,
                    created_at TEXT DEFAULT CURRENT_TIMESTAMP
                )
            ''')
            cursor.execute("SELECT name FROM sqlite_master WHERE type='index' AND name='idx_cmdhistory_created_at'")
            if not cursor.fetchone():
                cursor.execute('CREATE INDEX idx_cmdhistory_created_at ON cmd_history(created_at)')
            conn.commit()
            return True
        except Exception as e:
            log(f"[CmdHistoryDB] Error ensuring table: {e}")
            return False
    def connect(self):
        try:
            self._get_connection()
            return True
        except Exception as e:
            log(f"[CmdHistoryDB] Error connecting: {e}")
            return False
    def insert_entry(self, command: str):
        MAX_ENTRIES = 500
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            cursor.execute('INSERT INTO cmd_history (command) VALUES (?)', (command,))
            new_id = cursor.lastrowid
            cursor.execute('''
                DELETE FROM cmd_history
                WHERE id NOT IN (
                    SELECT id FROM cmd_history ORDER BY id DESC LIMIT ?
                )
            ''', (MAX_ENTRIES,))
            conn.commit()
            return new_id
        except Exception as e:
            log(f"[CmdHistoryDB] Insert error: {e}")
            return None
    def list_entries(self, limit: int = 500):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            cursor.execute('''
                SELECT id, command, created_at FROM cmd_history
                ORDER BY id DESC LIMIT ?
            ''', (limit,))
            return [
                {"id": row["id"], "command": row["command"], "created_at": row["created_at"]}
                for row in cursor.fetchall()
            ]
        except Exception as e:
            log(f"[CmdHistoryDB] List error: {e}")
            return []
    def delete_entries(self, ids: list) -> int:
        if not ids:
            return 0
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            placeholders = ",".join("?" for _ in ids)
            cursor.execute(
                f"DELETE FROM cmd_history WHERE id IN ({placeholders})",
                list(ids),
            )
            conn.commit()
            return cursor.rowcount
        except Exception as e:
            log(f"[CmdHistoryDB] Delete error: {e}")
            return 0
    def clear_all(self) -> int:
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            cursor.execute('DELETE FROM cmd_history')
            conn.commit()
            return cursor.rowcount
        except Exception as e:
            log(f"[CmdHistoryDB] Clear error: {e}")
            return 0
    def close_all(self):
        self._conns.close_all()
local_cmd_history_db = LocalCmdHistoryDB()
local_cmd_history_db.connect()
class LocalWatchdogProfileDB:
    def __init__(self, db_path: str = None):
        if db_path is None:
            db_path = BASE_DIR / "rigcontrol_watchdog_profiles.db"
        self.db_path = Path(db_path)
        self._conns = _ThreadLocalSQLiteConnections(self.db_path, self._ensure_table_for_thread, label="WatchdogProfileDB")
    def _get_connection(self):
        return self._conns.get()
    def _ensure_table_for_thread(self, conn):
        try:
            cursor = conn.cursor()
            cursor.execute('''
                CREATE TABLE IF NOT EXISTS watchdog_profiles (
                    WatchdogProfileId TEXT NOT NULL,
                    GpuId INTEGER NOT NULL,
                    Key TEXT NOT NULL,
                    Value TEXT,
                    UpdatedAt INTEGER,
                    SavedAt TEXT DEFAULT CURRENT_TIMESTAMP,
                    UNIQUE(WatchdogProfileId, GpuId, Key)
                )
            ''')
            cursor.execute("SELECT name FROM sqlite_master WHERE type='index' AND name='idx_wd_id'")
            if not cursor.fetchone():
                cursor.execute('CREATE INDEX idx_wd_id ON watchdog_profiles(WatchdogProfileId)')
            conn.commit()
            return True
        except Exception as e:
            log(f"[WatchdogProfileDB] Error ensuring table: {e}")
            return False
    def connect(self):
        try:
            self._get_connection()
            return True
        except Exception as e:
            log(f"[WatchdogProfileDB] Error connecting: {e}")
            return False
    def scan(self):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            cursor.execute('''
                SELECT WatchdogProfileId, GpuId, Key, Value, UpdatedAt
                FROM watchdog_profiles
                ORDER BY WatchdogProfileId, GpuId, Key
            ''')
            items = []
            for row in cursor.fetchall():
                items.append({
                    "WatchdogProfileId": row[0],
                    "GpuId": row[1],
                    "Key": row[2],
                    "Value": row[3],
                    "UpdatedAt": row[4]
                })
            return {"Items": items}
        except Exception as e:
            log(f"[WatchdogProfileDB] Scan error: {e}")
            return {"Items": []}
    def delete_profile(self, profile_id: str):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            cursor.execute('DELETE FROM watchdog_profiles WHERE WatchdogProfileId = ?', (profile_id,))
            deleted = cursor.rowcount
            conn.commit()
            return deleted
        except Exception as e:
            log(f"[WatchdogProfileDB] Delete error: {e}")
            return 0
    def put_profile(self, profile_id: str, entries, updated_at: int):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            deleted = self.delete_profile(profile_id)
            inserted = 0
            for e in entries:
                try:
                    cursor.execute('''
                        INSERT INTO watchdog_profiles
                        (WatchdogProfileId, GpuId, Key, Value, UpdatedAt)
                        VALUES (?, ?, ?, ?, ?)
                    ''', (
                        profile_id,
                        int(e.gpu),
                        e.key.strip().upper(),
                        e.value,
                        updated_at
                    ))
                    inserted += 1
                except Exception as ex:
                    log(f"[WatchdogProfileDB] Insert error for {profile_id}: {ex}")
                    continue
            conn.commit()
            return deleted, inserted
        except Exception as e:
            log(f"[WatchdogProfileDB] Put error: {e}")
            return 0, 0
    def close_all(self):
        self._conns.close_all()
local_watchdog_profile_db = LocalWatchdogProfileDB()
local_watchdog_profile_db.connect()
class LocalStatusLogDB:
    def __init__(self, db_path: str = None):
        if db_path is None:
            db_path = BASE_DIR / "rigcontrol_status_log.db"
        self.db_path = Path(db_path)
        self._conns = _ThreadLocalSQLiteConnections(self.db_path, self._ensure_table_for_thread, label="StatusLogDB")
    def _get_connection(self):
        return self._conns.get()
    def _ensure_table_for_thread(self, conn):
        try:
            cursor = conn.cursor()
            cursor.execute('''
                CREATE TABLE IF NOT EXISTS status_log_events (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    rig TEXT,
                    algo TEXT,
                    title TEXT,
                    details TEXT,
                    reasons TEXT,
                    actions TEXT,
                    created_at TEXT DEFAULT CURRENT_TIMESTAMP
                )
            ''')
            cursor.execute("SELECT name FROM sqlite_master WHERE type='index' AND name='idx_statuslog_rig'")
            if not cursor.fetchone():
                cursor.execute('CREATE INDEX idx_statuslog_rig ON status_log_events(rig)')
            cursor.execute("SELECT name FROM sqlite_master WHERE type='index' AND name='idx_statuslog_created_at'")
            if not cursor.fetchone():
                cursor.execute('CREATE INDEX idx_statuslog_created_at ON status_log_events(created_at)')
            conn.commit()
            return True
        except Exception as e:
            log(f"[StatusLogDB] Error ensuring table: {e}")
            return False
    def connect(self):
        try:
            self._get_connection()
            return True
        except Exception as e:
            log(f"[StatusLogDB] Error connecting: {e}")
            return False
    def insert_event(self, rig: str, algo: str, title: str, details: str,
                      reasons: str = "", actions=None):
        MAX_EVENTS = 2000
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            cursor.execute('''
                INSERT INTO status_log_events (rig, algo, title, details, reasons, actions)
                VALUES (?, ?, ?, ?, ?, ?)
            ''', (rig, algo, title, details, reasons, json.dumps(actions or [])))
            new_id = cursor.lastrowid
            cursor.execute('''
                DELETE FROM status_log_events
                WHERE id NOT IN (
                    SELECT id FROM status_log_events ORDER BY id DESC LIMIT ?
                )
            ''', (MAX_EVENTS,))
            conn.commit()
            return new_id
        except Exception as e:
            log(f"[StatusLogDB] Insert error: {e}")
            return None
    def _build_where(self, rig: str = None, title_q: str = None, content_q: str = None, title_q_exclude: bool = False, content_q_exclude: bool = False, severity_include=None, severity_exclude=None):
        where_clauses = []
        params = []
        if rig:
            where_clauses.append("rig = ?")
            params.append(rig)
        if title_q:
            where_clauses.append("title NOT LIKE ?" if title_q_exclude else "title LIKE ?")
            params.append(f"%{title_q}%")
        if content_q:
            where_clauses.append("NOT (details LIKE ? OR reasons LIKE ?)" if content_q_exclude else "(details LIKE ? OR reasons LIKE ?)")
            params.append(f"%{content_q}%")
            params.append(f"%{content_q}%")
        if severity_include:
            or_clauses = " OR ".join(["title LIKE ?"] * len(severity_include))
            where_clauses.append(f"({or_clauses})")
            params.extend(f"%[{s}]%" for s in severity_include)
        if severity_exclude:
            for s in severity_exclude:
                where_clauses.append("title NOT LIKE ?")
                params.append(f"%[{s}]%")
        where_sql = f"WHERE {' AND '.join(where_clauses)}" if where_clauses else ""
        return where_sql, params
    def list_events(self, rig: str = None, limit: int = 200, offset: int = 0, title_q: str = None, content_q: str = None, title_q_exclude: bool = False, content_q_exclude: bool = False, severity_include=None, severity_exclude=None):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            where_sql, params = self._build_where(rig, title_q, content_q, title_q_exclude, content_q_exclude, severity_include, severity_exclude)
            cursor.execute(f'''
                SELECT id, rig, algo, title, created_at FROM status_log_events
                {where_sql}
                ORDER BY id DESC LIMIT ? OFFSET ?
            ''', (*params, limit, offset))
            items = []
            for row in cursor.fetchall():
                items.append({
                    "id": row["id"],
                    "rig": row["rig"],
                    "algo": row["algo"],
                    "title": row["title"],
                    "created_at": row["created_at"],
                })
            return items
        except Exception as e:
            log(f"[StatusLogDB] List error: {e}")
            return []
    def count_filtered(self, rig: str = None, title_q: str = None, content_q: str = None, title_q_exclude: bool = False, content_q_exclude: bool = False, severity_include=None, severity_exclude=None):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            where_sql, params = self._build_where(rig, title_q, content_q, title_q_exclude, content_q_exclude, severity_include, severity_exclude)
            cursor.execute(f'SELECT COUNT(*) as cnt FROM status_log_events {where_sql}', params)
            row = cursor.fetchone()
            return row["cnt"] if row else 0
        except Exception as e:
            log(f"[StatusLogDB] Count error: {e}")
            return 0
    def count_by_rig(self):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            cursor.execute("SELECT rig, COUNT(*) as cnt FROM status_log_events WHERE title NOT LIKE '%[HISTORY]%' GROUP BY rig")
            return {row["rig"]: row["cnt"] for row in cursor.fetchall()}
        except Exception as e:
            log(f"[StatusLogDB] Count error: {e}")
            return {}
    def severity_flags_by_rig(self):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            cursor.execute('''
                SELECT rig,
                       SUM(CASE WHEN title LIKE '%[CRITICAL]%' THEN 1 ELSE 0 END) as critical_cnt,
                       SUM(CASE WHEN title LIKE '%[WARN]%' THEN 1 ELSE 0 END) as warn_cnt
                FROM status_log_events WHERE title NOT LIKE '%[HISTORY]%' GROUP BY rig
            ''')
            result = {}
            for row in cursor.fetchall():
                result[row["rig"]] = {
                    "critical": (row["critical_cnt"] or 0) > 0,
                    "warn": (row["warn_cnt"] or 0) > 0,
                }
            return result
        except Exception as e:
            log(f"[StatusLogDB] Severity count error: {e}")
            return {}
    def get_event(self, event_id):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            cursor.execute('''
                SELECT id, rig, algo, title, details, reasons, actions, created_at
                FROM status_log_events WHERE id = ?
            ''', (event_id,))
            row = cursor.fetchone()
            if not row:
                return None
            try:
                actions = json.loads(row["actions"]) if row["actions"] else []
            except Exception:
                actions = []
            return {
                "id": row["id"],
                "rig": row["rig"],
                "algo": row["algo"],
                "title": row["title"],
                "details": row["details"],
                "reasons": row["reasons"],
                "actions": actions,
                "created_at": row["created_at"],
            }
        except Exception as e:
            log(f"[StatusLogDB] Get error: {e}")
            return None
    def delete_events(self, ids: list) -> int:
        if not ids:
            return 0
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            placeholders = ",".join("?" for _ in ids)
            cursor.execute(
                f"DELETE FROM status_log_events WHERE id IN ({placeholders})",
                list(ids),
            )
            conn.commit()
            return cursor.rowcount
        except Exception as e:
            log(f"[StatusLogDB] Delete error: {e}")
            return 0
    def close_all(self):
        self._conns.close_all()
local_status_log_db = LocalStatusLogDB()
local_status_log_db.connect()
class LocalWalletDB:
    def __init__(self, db_path: str = None):
        if db_path is None:
            db_path = BASE_DIR / "rigcontrol_wallets.db"
        self.db_path = Path(db_path)
        self._conns = _ThreadLocalSQLiteConnections(self.db_path, self._ensure_table_for_thread, label="WalletDB")
    def _get_connection(self):
        return self._conns.get()
    def _ensure_table_for_thread(self, conn):
        try:
            cursor = conn.cursor()
            cursor.execute('''
                CREATE TABLE IF NOT EXISTS wallets (
                    WalletId TEXT NOT NULL,
                    GpuId INTEGER NOT NULL,
                    Key TEXT NOT NULL,
                    Value TEXT,
                    UpdatedAt INTEGER,
                    SavedAt TEXT DEFAULT CURRENT_TIMESTAMP,
                    UNIQUE(WalletId, GpuId, Key)
                )
            ''')
            cursor.execute("SELECT name FROM sqlite_master WHERE type='index' AND name='idx_wallet_id'")
            if not cursor.fetchone():
                cursor.execute('CREATE INDEX idx_wallet_id ON wallets(WalletId)')
            conn.commit()
            return True
        except Exception as e:
            log(f"[WalletDB] Error ensuring table: {e}")
            return False
    def connect(self):
        try:
            conn = self._get_connection()
            return True
        except Exception as e:
            log(f"[WalletDB] Error connecting: {e}")
            return False
    def ensure_table(self):
        try:
            conn = self._get_connection()
            return True
        except Exception as e:
            log(f"[WalletDB] Error ensuring table: {e}")
            return False
    def scan(self):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            cursor.execute('''
                SELECT WalletId, GpuId, Key, Value, UpdatedAt
                FROM wallets
                ORDER BY WalletId, GpuId, Key
            ''')
            items = []
            for row in cursor.fetchall():
                items.append({
                    "WalletId": row[0],
                    "GpuId": row[1],
                    "Key": row[2],
                    "Value": row[3],
                    "UpdatedAt": row[4]
                })
            return {"Items": items}
        except Exception as e:
            log(f"[WalletDB] Scan error: {e}")
            return {"Items": []}
    def delete_wallet(self, wallet_id: str):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            cursor.execute('DELETE FROM wallets WHERE WalletId = ?', (wallet_id,))
            deleted = cursor.rowcount
            conn.commit()
            return deleted
        except Exception as e:
            log(f"[WalletDB] Delete error: {e}")
            return 0
    def put_wallet(self, wallet_id: str, entries: List[WalletEntryIn], updated_at: int):
        try:
            conn = self._get_connection()
            cursor = conn.cursor()
            prev_name = None
            try:
                _r = cursor.execute('SELECT Value FROM wallets WHERE WalletId = ? AND Key = ?', (wallet_id, 'NAME')).fetchone()
                prev_name = _r[0] if _r else None
            except Exception:
                prev_name = None
            deleted = self.delete_wallet(wallet_id)
            inserted = 0
            for e in entries:
                try:
                    cursor.execute('''
                        INSERT INTO wallets
                        (WalletId, GpuId, Key, Value, UpdatedAt)
                        VALUES (?, ?, ?, ?, ?)
                    ''', (
                        wallet_id,
                        int(e.gpu),
                        e.key.strip().upper(),
                        e.value,
                        updated_at
                    ))
                    inserted += 1
                except Exception as e:
                    log(f"[WalletDB] Insert error for {wallet_id}: {e}")
                    continue
            if prev_name is not None and not any(str(getattr(_e, 'key', '')).strip().upper() == 'NAME' for _e in entries):
                try:
                    cursor.execute('INSERT INTO wallets (WalletId, GpuId, Key, Value, UpdatedAt) VALUES (?, 0, ?, ?, ?)', (wallet_id, 'NAME', prev_name, updated_at))
                    inserted += 1
                except Exception as _ex:
                    log(f"[IDs] could not keep the name of {wallet_id}: {_ex}")
            conn.commit()
            return deleted, inserted
        except Exception as e:
            log(f"[WalletDB] Put error: {e}")
            return 0, 0
    def close_all(self):
        self._conns.close_all()
local_wallet_db = LocalWalletDB()

def _migrate_items_to_ids():
    """One-time ( safe to repeat ): saved flightsheets, overclocks and wallets used their NAME as the database key. The key becomes a unique ID and the old key is kept as a NAME row ( Key = NAME ), so two items may share a name. A copy of each database file is made first. Items that already have a NAME row are left alone"""
    import shutil
    import sqlite3 as _sq
    import random as _rnd
    import re as _re
    targets = (
        ("flightsheets", local_flightsheet_db, "FlightsheetId", "fs", r'"flightsheetID"\s*:\s*"([^"]*)"', "RAW_COMMAND"),
        ("overclocks", local_overclock_db, "OverclockId", "oc", r'^[ \t]*#[ \t]*overclockingID[ \t]*[=:][ \t]*(\S+)', None),
        ("wallets", local_wallet_db, "WalletId", "wallet", None, None),
    )
    for table, db, col, prefix, id_re, id_key in targets:
        try:
            path = Path(db.db_path)
            if not path.exists():
                continue
            conn = _sq.connect(str(path), timeout=30)
            try:
                cur = conn.cursor()
                ids = [r[0] for r in cur.execute(f"SELECT DISTINCT {col} FROM {table}").fetchall()]
                named = {r[0] for r in cur.execute(f"SELECT DISTINCT {col} FROM {table} WHERE Key = 'NAME'").fetchall()}
                todo = [i for i in ids if i not in named]
                if not todo:
                    continue
                backup = path.with_name(path.name + f".pre-ids-{int(time.time())}.bak")
                shutil.copy2(str(path), str(backup))
                taken = set(ids)
                done = 0
                now = int(time.time())
                for old in todo:
                    new = ""
                    if id_re:
                        sql = f"SELECT Value FROM {table} WHERE {col} = ?" + (" AND Key = ?" if id_key else "")
                        for (val,) in cur.execute(sql, (old, id_key) if id_key else (old,)).fetchall():
                            m = _re.search(id_re, str(val or ""), _re.M)
                            if m:
                                new = m.group(1)
                                break
                    if not new or new in taken:
                        slug = _re.sub(r"[^A-Za-z0-9._-]+", "-", old).strip("-")[:40] or prefix
                        for _ in range(50):
                            new = f"{slug}-{_rnd.randint(100000, 999999)}"
                            if new not in taken:
                                break
                    taken.add(new)
                    cur.execute(f"UPDATE {table} SET {col} = ? WHERE {col} = ?", (new, old))
                    cur.execute(f"INSERT OR REPLACE INTO {table} ({col}, GpuId, Key, Value, UpdatedAt) VALUES (?, 0, 'NAME', ?, ?)", (new, old, now))
                    done += 1
                conn.commit()
                log(f"[ID Migration] {table}: {done} item(s) now use a unique ID, the old name is kept as the NAME. Backup: {backup.name}")
            finally:
                conn.close()
        except Exception as e:
            log(f"[ID Migration] {table} failed ( nothing was lost, the backup file is next to the database ): {e}")
try:
    _migrate_items_to_ids()
except Exception as _e:
    log(f"[ID Migration] failed: {_e}")
def _add_missing_flightsheet_ids():
    """Safe to repeat: saved flightsheets from before the flightsheetID existed get one ( the database ID of the flightsheet, or that ID plus 6 digits when another
    flightsheet already uses it ), inserted as the first key of every JSON body of the saved command, nothing else in the text is changed. Backup first."""
    import shutil
    import sqlite3 as _sq
    import random as _rnd
    import re as _re
    path = Path(local_flightsheet_db.db_path)
    if not path.exists():
        return
    id_re = _re.compile(r'"flightsheetID"\s*:\s*"([^"]*)"')
    heredoc = _re.compile(r"(<<'EOF'\n)([\s\S]*?)(\n[ \t]*EOF[ \t]*(?=\n|$))")
    def json_body(text):
        t = (text or "").strip()
        if not t.startswith("{"):
            return False
        try:
            d = json.loads(t)
        except ValueError:
            return False
        return isinstance(d, dict) and isinstance(d.get("items"), list)
    def stamp(raw, fid):
        def one(body):
            i = body.index("{")
            new = body[:i + 1] + '\n  "flightsheetID": ' + json.dumps(fid) + "," + body[i + 1:]
            if next(iter(json.loads(new.strip()))) != "flightsheetID":
                raise ValueError("flightsheetID is not the first key")
            return new
        count = [0]
        def repl(mt):
            if not json_body(mt.group(2)):
                return mt.group(0)
            count[0] += 1
            return mt.group(1) + one(mt.group(2)) + mt.group(3)
        out = heredoc.sub(repl, raw)
        if count[0] == 0 and json_body(raw):
            lead = raw[:len(raw) - len(raw.lstrip())]
            out = lead + one(raw.lstrip())
        return out if count[0] or out != raw else raw
    conn = _sq.connect(str(path), timeout=30)
    try:
        rows = conn.execute("SELECT FlightsheetId, GpuId, Value FROM flightsheets WHERE Key = 'RAW_COMMAND'").fetchall()
        taken = set()
        for _i, _g, val in rows:
            m = id_re.search(val or "")
            if m and m.group(1):
                taken.add(m.group(1))
        changes = []
        for key, gpu, val in rows:
            if not val or not val.strip():
                continue
            m = id_re.search(val)
            if m and m.group(1):
                continue
            if not (any(json_body(mt.group(2)) for mt in heredoc.finditer(val)) or json_body(val)):
                continue
            fid = key
            for _ in range(100):
                if fid not in taken:
                    break
                fid = f"{key}-{_rnd.randint(100000, 999999)}"
            try:
                newval = stamp(val, fid)
            except Exception as e:
                log(f"[Flightsheet IDs] {key}: left as it is ( {e} )")
                continue
            if newval == val:
                continue
            taken.add(fid)
            changes.append((key, gpu, newval))
        if not changes:
            return
        backup = path.with_name(path.name + f".pre-fsids-{int(time.time())}.bak")
        shutil.copy2(str(path), str(backup))
        with conn:
            for key, gpu, newval in changes:
                conn.execute("UPDATE flightsheets SET Value = ? WHERE FlightsheetId = ? AND GpuId = ? AND Key = 'RAW_COMMAND'", (newval, key, gpu))
        log(f"[Flightsheet IDs] {len(changes)} flightsheet(s) had no flightsheetID and got one. Backup: {backup.name}")
    finally:
        conn.close()
try:
    _add_missing_flightsheet_ids()
except Exception as _e:
    log(f"[Flightsheet IDs] failed ( nothing was changed ): {_e}")
def _add_missing_overclocking_ids():
    """Safe to repeat: saved overclocks from before the overclockingID existed get one ( the overclock's database ID, or that ID plus 6 digits when another
    overclock already uses it ), written as the comment line "# overclockingID=<id>" right after the #!/bin/bash line, nothing else in the script is changed. Backup first."""
    import shutil
    import sqlite3 as _sq
    import random as _rnd
    import re as _re
    path = Path(local_overclock_db.db_path)
    if not path.exists():
        return
    id_re = _re.compile(r"^[ \t]*#[ \t]*overclockingID[ \t]*[=:][ \t]*(\S+)", _re.M)
    shebang_re = _re.compile(r"^#!/bin/bash[ \t]*\n", _re.M)
    heredoc_re = _re.compile(r"<<'EOF'\n")
    conn = _sq.connect(str(path), timeout=30)
    try:
        rows = conn.execute("SELECT OverclockId, GpuId, Value FROM overclocks WHERE Key = 'RAW_COMMAND'").fetchall()
        taken = set()
        for _i, _g, val in rows:
            m = id_re.search(val or "")
            if m:
                taken.add(m.group(1))
        changes = []
        for key, gpu, val in rows:
            if not val or not val.strip() or id_re.search(val):
                continue
            oid = key
            for _ in range(100):
                if oid not in taken:
                    break
                oid = f"{key}-{_rnd.randint(100000, 999999)}"
            line = f"# overclockingID={oid}\n"
            m = shebang_re.search(val) or heredoc_re.search(val)
            newval = val[:m.end()] + line + val[m.end():] if m else line + val
            taken.add(oid)
            changes.append((key, gpu, newval))
        if not changes:
            return
        backup = path.with_name(path.name + f".pre-ocids-{int(time.time())}.bak")
        shutil.copy2(str(path), str(backup))
        with conn:
            for key, gpu, newval in changes:
                conn.execute("UPDATE overclocks SET Value = ? WHERE OverclockId = ? AND GpuId = ? AND Key = 'RAW_COMMAND'", (newval, key, gpu))
        log(f"[Overclock IDs] {len(changes)} overclock(s) had no overclockingID and got one. Backup: {backup.name}")
    finally:
        conn.close()
try:
    _add_missing_overclocking_ids()
except Exception as _e:
    log(f"[Overclock IDs] failed ( nothing was changed ): {_e}")
SMS_FAIL_LIMIT = 3
class NotificationService:
    def __init__(self):
        self._sms_fail_count = 0
        self._sms_fail_lock = threading.Lock()
        self.last_sms_error = ""
        self.load_settings()
    def load_settings(self):
        self.twilio_account_sid = os.getenv("TWILIO_ACCOUNT_SID")
        self.twilio_auth_token = os.getenv("TWILIO_AUTH_TOKEN")
        self.twilio_phone_number = os.getenv("TWILIO_PHONE_NUMBER")
        self.smtp_server = (os.getenv("SMTP_SERVER") or "").strip() or None
        try:
            self.smtp_port = int(os.getenv("SMTP_PORT") or "")
        except (ValueError, TypeError):
            self.smtp_port = None
        if not self.smtp_server or not self.smtp_port:
            log("[Notifications] WARNING: SMTP_SERVER / SMTP_PORT not set in .env, email notifications disabled")
        self.smtp_username = os.getenv("GMAIL_USERNAME")
        self.smtp_password = os.getenv("GMAIL_PASSWORD")
        log(f"[Notifications] Loaded settings:")
        log(f"[Notifications]   SMTP Server: {self.smtp_server}:{self.smtp_port}")
        log(f"[Notifications]   SMTP Username: {self.smtp_username}")
        log(f"[Notifications]   SMTP Password set: {'Yes' if self.smtp_password else 'No'}")
        email_recipient_str = os.getenv("EMAIL_RECIPIENTS", "")
        self.email_recipient = [email.strip() for email in email_recipient_str.split(",") if email.strip()]
        log(f"[Notifications]   Email recipients: {len(self.email_recipient)} recipients")
        self.twilio_client = None
        if self.twilio_account_sid and self.twilio_auth_token:
            try:
                self.twilio_client = Client(self.twilio_account_sid, self.twilio_auth_token)
                log(f"[Notifications] Twilio client initialized")
            except Exception as e:
                log(f"[Notifications] Failed to initialize Twilio client: {e}")
                self.twilio_client = None
    def refresh_settings(self):
        self.load_settings()
        with self._sms_fail_lock:
            self._sms_fail_count = 0
        log(f"[Notifications] Settings refreshed: email_recipient={len(self.email_recipient)}, twilio_configured={self.twilio_client is not None}")
    def send_email(self, subject: str, body: str, html_body: Optional[str] = None,
                   bypass_enabled_check: bool = False) -> bool:
        try:
            if not bypass_enabled_check and not notification_settings.get("email_enabled", True):
                log("Email notifications are disabled in settings")
                return False
            if not all([self.smtp_username, self.smtp_password, self.smtp_server, self.smtp_port]):
                log(f"Email configuration incomplete - missing SMTP credentials. Username: {bool(self.smtp_username)}, Password: {bool(self.smtp_password)}")
                return False
            if not self.email_recipient:
                log(f"No email recipients configured. Current recipients: {self.email_recipient}")
                return False
            log(f"[Email] Attempting to send to {len(self.email_recipient)} recipients: {self.email_recipient}")
            msg = MIMEMultipart('alternative')
            msg['Subject'] = subject
            msg['From'] = self.smtp_username
            msg['To'] = ", ".join(self.email_recipient)
            text_part = MIMEText(body, 'plain')
            msg.attach(text_part)
            if html_body:
                html_part = MIMEText(html_body, 'html')
                msg.attach(html_part)
            server = None
            try:
                server = smtplib.SMTP(self.smtp_server, self.smtp_port, timeout=30)
                log(f"[Email] Connection established")
                server.starttls()
                log(f"[Email] TLS started")
                server.login(self.smtp_username, self.smtp_password)
                log(f"[Email] Login successful")
                server.send_message(msg)
                log(f"[Email] Message sent")
                log(f"[Email] Email sent successfully to {len(self.email_recipient)} recipients")
                return True
            except smtplib.SMTPAuthenticationError as e:
                log(f"SMTP authentication failed: {e}")
                return False
            except smtplib.SMTPException as e:
                log(f"SMTP error: {e}")
                return False
            except Exception as e:
                log(f"Email sending error: {type(e).__name__}: {e}")
                return False
            finally:
                if server:
                    try:
                        server.quit()
                        log(f"[Email] Connection closed")
                    except:
                        pass
        except Exception as e:
            log(f"Failed to send email (outer exception): {type(e).__name__}: {e}")
            import traceback
            log(f"Traceback: {traceback.format_exc()}")
            return False
    def send_sms(self, message: str, to_number: str, from_number: Optional[str] = None) -> bool:
        return self._send_twilio_sms(message, to_number, from_number, "primary")
    def send_sms_secondary(self, message: str, to_number: str, from_number: Optional[str] = None) -> bool:
        return self._send_twilio_sms(message, to_number, from_number, "secondary")
    def _send_twilio_sms(self, message: str, to_number: str, from_number: Optional[str], notification_type: str) -> bool:
        try:
            self.last_sms_error = ""
            if not self.twilio_client:
                log(f"Twilio client not initialized for {notification_type} SMS")
                self.last_sms_error = "Twilio is not set up ( TWILIO_ACCOUNT_SID / TWILIO_AUTH_TOKEN missing or not accepted )"
                return False
            if to_number:
                to_number = to_number.strip()
            from_num = from_number or self.twilio_phone_number
            if not from_num or not to_number:
                log(f"Missing phone numbers for {notification_type} SMS")
                self.last_sms_error = "Missing phone number ( TWILIO_PHONE_NUMBER or the SMS number )"
                return False
            sms = self.twilio_client.messages.create(
                body=message,
                from_=from_num,
                to=to_number
            )
            log(f"{notification_type.capitalize()} SMS sent to {to_number}, SID: {sms.sid}")
            with self._sms_fail_lock:
                self._sms_fail_count = 0
            return True
        except TwilioRestException as e:
            log(f"Twilio API error for {notification_type} SMS: {e}")
            self.last_sms_error = str(e)
            self._sms_note_failure(notification_type, e)
            return False
        except Exception as e:
            log(f"Failed to send {notification_type} SMS: {e}")
            self.last_sms_error = str(e)
            self._sms_note_failure(notification_type, e)
            return False
    def _sms_note_failure(self, notification_type: str, error: Exception):
        with self._sms_fail_lock:
            self._sms_fail_count += 1
            count = self._sms_fail_count
            trip = count >= SMS_FAIL_LIMIT
            if trip:
                self._sms_fail_count = 0
        if not trip:
            log(f"[Notifications] SMS failure {count}/{SMS_FAIL_LIMIT} in a row ( {notification_type} )")
            return
        sms_keys = ("sms_primary_enabled", "sms_secondary_enabled", "docker_sms_primary_enabled", "docker_sms_secondary_enabled")
        was_on = [k for k in sms_keys if notification_settings.get(k)]
        if not was_on:
            return
        for k in sms_keys:
            notification_settings[k] = False
        try:
            save_all_settings()
        except Exception as save_err:
            log(f"[Notifications] Could not save settings after turning SMS off: {save_err}")
        log(f"[Notifications] SMS turned OFF after {SMS_FAIL_LIMIT} failures in a row, last error: {error}")
        body = (f"RigControl turned SMS notifications off after {SMS_FAIL_LIMIT} failed text messages in a row. "
                f"This usually means the Twilio free / trial credit is used up or the account is suspended.\n\n"
                f"Last error: {error}\n\n"
                f"Email notifications are unchanged. After fixing the Twilio account, turn SMS back on in Settings > Server "
                f"( SMS Numbers, Docker State Change and Notification ) and press Apply.")
        try:
            self.send_email("RigControl: SMS notifications turned off", body, bypass_enabled_check=True)
        except Exception as mail_err:
            log(f"[Notifications] Could not send the SMS-off email: {mail_err}")
    def send_notification(self, message: str, subject: Optional[str] = None,
                         email: bool = True, sms_primary: bool = False,
                         sms_secondary: bool = False, sms_primary_number: Optional[str] = None,
                         sms_secondary_number: Optional[str] = None) -> Dict[str, bool]:
        results = {
            "email_sent": False,
            "sms_primary_sent": False,
            "sms_secondary_sent": False
        }
        if email:
            email_subject = subject or "RigControl Notification"
            results["email_sent"] = self.send_email(email_subject, message, bypass_enabled_check=True)
        if sms_primary:
            target_number = sms_primary_number or notification_settings.get("sms_primary_number")
            if target_number:
                results["sms_primary_sent"] = self.send_sms(message, target_number)
            else:
                log("Primary SMS enabled but no phone number configured")
        if sms_secondary:
            target_number = sms_secondary_number or notification_settings.get("sms_secondary_number")
            if target_number:
                results["sms_secondary_sent"] = self.send_sms_secondary(message, target_number)
            else:
                log("Secondary SMS enabled but no phone number configured")
        return results
notification_service = NotificationService()
NOTIFICATION_WORKER_COUNT = 3
_notification_queue: "queue.Queue" = queue.Queue()
_notification_worker_threads: List[threading.Thread] = []
_notification_workers_stop = threading.Event()
def enqueue_notification(context_label: str, **kwargs):
    _notification_queue.put((context_label, kwargs))
def _notification_worker_loop(worker_id: int):
    log(f"[Notifications] Worker {worker_id} started")
    while not _notification_workers_stop.is_set():
        try:
            job = _notification_queue.get(timeout=1.0)
        except queue.Empty:
            continue
        if job is None:
            _notification_queue.task_done()
            break
        context_label, kwargs = job
        try:
            results = notification_service.send_notification(**kwargs)
            log(f"[Notifications] ({context_label}) Results: "
                f"Email={results['email_sent']}, SMS1={results['sms_primary_sent']}, "
                f"SMS2={results['sms_secondary_sent']}")
        except Exception as e:
            log(f"[Notifications] Worker {worker_id} error sending ({context_label}): {e}")
        finally:
            _notification_queue.task_done()
    log(f"[Notifications] Worker {worker_id} stopped")
def start_notification_workers():
    _notification_workers_stop.clear()
    for i in range(NOTIFICATION_WORKER_COUNT):
        t = threading.Thread(target=_notification_worker_loop, args=(i,), daemon=True)
        t.start()
        _notification_worker_threads.append(t)
    log(f"[Notifications] {NOTIFICATION_WORKER_COUNT} worker(s) started")
def stop_notification_workers():
    _notification_workers_stop.set()
    for _ in _notification_worker_threads:
        _notification_queue.put(None)
    for t in _notification_worker_threads:
        t.join(timeout=5.0)
    _notification_worker_threads.clear()
    log("[Notifications] Workers stopped")
CONFIG_FILE = BASE_DIR / "rigcontrol_config.json"
default_config = {
    "broadcast_interval": 10.0,
    "offline_ping_interval": 10.0,
    "offline_threshold": 300.0,
    "ws_push_min_interval": 2.0,
    "missed_refresh_threshold": 3,
    "cmd_ack_timeout": 10.0,
    "cmd_retry_max_age": 0.0,
    "notification_settings": {
        "email_enabled": True,
        "sms_primary_enabled": False,
        "sms_secondary_enabled": False,
        "sms_primary_number": None,
        "sms_secondary_number": None,
        "docker_email_enabled": False,
        "docker_sms_primary_enabled": False,
        "docker_sms_secondary_enabled": False
    },
    "quick_actions": {
        "a": "",
        "b": "",
        "c": ""
    },
    "scheduler_profiles": {},
    "fan_profiles": {},
    "fan_migrated": False,
    "miner_version_check": {"enabled": True, "auto_update": False, "check_templates": False, "time": "00:00"},
    "worker_mirror": {"enabled": False},
    "telemetry_visible_groups": None
}
def _client_ip(request: Request) -> str:
    if TRUST_CLOUDFLARE:
        cf_ip = request.headers.get("cf-connecting-ip")
        if cf_ip:
            return cf_ip.strip()
    if TRUST_PROXY_HEADERS:
        fwd = request.headers.get("x-forwarded-for")
        if fwd:
            parts = [p.strip() for p in fwd.split(",") if p.strip()]
            if parts:
                idx = len(parts) - TRUSTED_PROXY_HOPS
                idx = max(0, min(idx, len(parts) - 1))
                return parts[idx]
    return request.client.host if request.client else ""
def is_local_ip(ip: str) -> bool:
    if not ip:
        return False
    try:
        addr = ipaddress.ip_address(ip)
    except ValueError:
        return False
    return any(addr in net for net in _PRIVATE_NETWORKS)
_access_warned = set()
def _access_warn(reason: str) -> None:
    if reason not in _access_warned:
        _access_warned.add(reason)
        log(f"[ViewOnly] request counted as remote: {reason}")
def is_local_request(request: Request) -> bool:
    if TRUST_PROXY_HEADERS:
        peer = request.client.host if request.client else ""
        if peer not in ("127.0.0.1", "::1"):
            _access_warn(f"connection did not come from Caddy on 127.0.0.1 (peer {peer or 'unknown'})")
            return False
        if not PROXY_SECRET:
            _access_warn("RIGCONTROL_PROXY_SECRET is empty in the dashboard server (set it in .env and recreate rigcontrol-ws)")
            return False
        if not secrets.compare_digest(request.headers.get("x-rigcontrol-secret", ""), PROXY_SECRET):
            _access_warn("X-RigControl-Secret from Caddy is missing or does not match RIGCONTROL_PROXY_SECRET (recreate caddy and rigcontrol-ws)")
            return False
        acc = request.headers.get("x-rigcontrol-access", "").strip().lower()
        if acc != "local":
            _access_warn(f"Caddy sent X-RigControl-Access={acc or 'nothing'} (only the :8081 LAN listener sends local, check caddy/Caddyfile is updated and caddy was recreated)")
            return False
        return True
    return is_local_ip(_client_ip(request))
def _check_and_record_ip_attempt(ip: str) -> Optional[str]:
    now = time.time()
    window_start = now - UNLOCK_ATTEMPTS_WINDOW_SECONDS
    with _unlock_lock:
        attempts = [t for t in _unlock_attempts_by_ip.get(ip, []) if t > window_start]
        if len(attempts) >= UNLOCK_MAX_ATTEMPTS_PER_IP:
            wait_s = int(min(attempts) + UNLOCK_ATTEMPTS_WINDOW_SECONDS - now)
            _unlock_attempts_by_ip[ip] = attempts
            return f"Too many unlock attempts from this IP - try again in {wait_s}s"
        attempts.append(now)
        _unlock_attempts_by_ip[ip] = attempts
    return None
def is_unlocked_request(request: Request) -> bool:
    token = request.cookies.get(UNLOCK_COOKIE_NAME)
    if not token:
        return False
    expires = _unlock_tokens.get(token)
    if not expires:
        return False
    if time.time() > expires:
        _unlock_tokens.pop(token, None)
        return False
    return True
def has_dashboard_access(request: Request) -> bool:
    if not VIEW_ONLY_MODE:
        return True
    return is_local_request(request) or is_unlocked_request(request)
# DynamoDB flightsheets table: one item per flightsheet, key FlightsheetId, the rows ( NAME, RAW_COMMAND ... ) are in its "Rows" field ( same for overclocks, saved commands, watchdog profiles and wallets )
FS_DYNAMO_KEY_SCHEMA = [
    {"AttributeName": "FlightsheetId", "KeyType": "HASH"},
]
FS_DYNAMO_ATTR_DEFS = [
    {"AttributeName": "FlightsheetId", "AttributeType": "S"},
]
def initialize_aws_dynamodb():
    global dynamodb, flightsheets_table
    AWS_KEYS_CSV = os.getenv(
        "AWS_KEYS_CSV",
        os.path.join(os.path.dirname(__file__), "accessKeys.csv")
    )
    if not Path(AWS_KEYS_CSV).exists():
        log(f"[AWS] AWS credentials file not found: {AWS_KEYS_CSV}")
        flightsheets_table = None
        return
    log("[AWS] Initializing AWS DynamoDB...")
    try:
        dynamodb = boto3.resource(
            "dynamodb",
            region_name=os.getenv("AWS_REGION", "us-east-1"),
            **load_aws_credentials_from_csv(AWS_KEYS_CSV),
        )
        try:
            flightsheets_table = dynamodb.Table("RigControlFlightsheets")
            flightsheets_table.load()
            if not _key_schema_matches(flightsheets_table.key_schema, FS_DYNAMO_KEY_SCHEMA):
                _st, _n, _err = convert_dynamo_table_if_old(get_backup_target("flightsheets"))
                flightsheets_table = dynamodb.Table("RigControlFlightsheets")
                flightsheets_table.load()
                if _st == "failed" or not _key_schema_matches(flightsheets_table.key_schema, FS_DYNAMO_KEY_SCHEMA):
                    log(f"[AWS] The RigControlFlightsheets table has the old layout and could not be converted ( {_err} ): delete it in Settings > Backups ( DynamoDB ) and restart. Flightsheets are not used from DynamoDB until then")
                    flightsheets_table = None
                else:
                    log("[AWS] Flightsheets table converted to the new layout")
            else:
                log("[AWS] Flightsheets table found")
        except ClientError as e:
            if e.response["Error"]["Code"] == "ResourceNotFoundException":
                log("[AWS] Flightsheets table missing \u2014 creating it")
                flightsheets_table = dynamodb.create_table(
                    TableName="RigControlFlightsheets",
                    KeySchema=FS_DYNAMO_KEY_SCHEMA,
                    AttributeDefinitions=FS_DYNAMO_ATTR_DEFS,
                    BillingMode="PAY_PER_REQUEST",
                )
                flightsheets_table.wait_until_exists()
                log("[AWS] Flightsheets table created")
            else:
                log(f"[AWS] Error accessing DynamoDB: {e}")
                flightsheets_table = None
    except Exception as e:
        log(f"[AWS] Failed to initialize DynamoDB: {e}")
        flightsheets_table = None
def delete_flightsheet_if_exists(flightsheet_id: str) -> int:
    log(f"[FS DELETE] deleting flightsheet {flightsheet_id}")
    if USE_AWS_DB and flightsheets_table:
        resp = flightsheets_table.get_item(Key={"FlightsheetId": flightsheet_id})
        item = resp.get("Item")
        if not item:
            return 0
        flightsheets_table.delete_item(Key={"FlightsheetId": flightsheet_id})
        return len(item.get("Rows") or {}) or 1
    else:
        return local_flightsheet_db.delete_flightsheet(flightsheet_id)
def initialize_local_database():
    log(f"[LocalDB Init] Starting database initialization for '{local_flightsheet_db.db_path.name}' (USE_AWS_DB={USE_AWS_DB})")
    if not USE_AWS_DB:
        log(f"[LocalDB Init] Using local SQLite database: {local_flightsheet_db.db_path.name}")
        local_flightsheet_db.connect()
        resp = local_flightsheet_db.scan()
        item_count = len(resp.get("Items", []))
        if item_count == 0:
            log(f"[LocalDB Init] Local database is empty, attempting to import from DynamoDB...")
            if not flightsheets_table:
                initialize_aws_dynamodb()
            if flightsheets_table:
                success = import_from_dynamodb_to_local()
                if success:
                    resp = local_flightsheet_db.scan()
                    item_count = len(resp.get("Items", []))
                    log(f"[LocalDB Init] Import successful! Now have {item_count} entries")
                else:
                    log(f"[LocalDB Init] Import failed, starting with empty database")
            else:
                log(f"[LocalDB Init] No DynamoDB available for import, starting with empty database")
        log(f"[LocalDB Init] '{local_flightsheet_db.db_path.name}' ready with {item_count} entries")
        return True
    log(f"[LocalDB Init] Using AWS DynamoDB")
    initialize_aws_dynamodb()
    if not flightsheets_table:
        log(f"[LocalDB Init] WARNING: AWS DynamoDB not available!")
        return False
    local_db_exists = local_flightsheet_db.db_path.exists()
    if local_db_exists:
        log(f"[LocalDB Init] Local backup database exists: {local_flightsheet_db.db_path.name}")
        resp = local_flightsheet_db.scan()
        local_count = len(resp.get("Items", []))
        if local_count == 0:
            log(f"[LocalDB Init] Local backup '{local_flightsheet_db.db_path.name}' is empty, importing from DynamoDB...")
            success = import_from_dynamodb_to_local()
            log(f"[LocalDB Init] Import {'successful' if success else 'failed'}")
            return success
        else:
            log(f"[LocalDB Init] Local backup '{local_flightsheet_db.db_path.name}' has {local_count} entries")
            return True
    else:
        log(f"[LocalDB Init] No local backup database found")
        return True
def import_from_dynamodb_to_local():
    if not flightsheets_table:
        log(f"[LocalDB Import] DynamoDB table not available, skipping import")
        return False
    try:
        log(f"[LocalDB Import] Starting import from DynamoDB")
        conn = local_flightsheet_db._get_connection()
        local_flightsheet_db._ensure_table_for_thread(conn)
        cursor = conn.cursor()
        cursor.execute('DELETE FROM flightsheets')
        conn.commit()
        import_count = 0
        response = flightsheets_table.scan()
        items = response.get('Items', [])
        import_count = process_dynamodb_batch(conn, items)
        while 'LastEvaluatedKey' in response:
            response = flightsheets_table.scan(
                ExclusiveStartKey=response['LastEvaluatedKey']
            )
            items = response.get('Items', [])
            import_count += process_dynamodb_batch(conn, items)
        log(f"[LocalDB Import] Successfully imported {import_count} items from DynamoDB")
        return True
    except Exception as e:
        log(f"[LocalDB Import] Error importing from DynamoDB: {e}")
        return False
def process_dynamodb_batch(conn, items: List[Dict[str, Any]]) -> int:
    items = _dynamo_unpack_rows(items, "FlightsheetId")
    import_count = 0
    try:
        cursor = conn.cursor()
        for item in items:
            try:
                flightsheet_id = item.get('FlightsheetId')
                gpu_id = item.get('GpuId')
                key = item.get('Key')
                value = item.get('Value')
                updated_at = item.get('UpdatedAt')
                if not all([flightsheet_id, gpu_id is not None, key]):
                    continue
                cursor.execute('''
                    INSERT INTO flightsheets
                    (FlightsheetId, GpuId, Key, Value, UpdatedAt)
                    VALUES (?, ?, ?, ?, ?)
                ''', (
                    flightsheet_id,
                    int(gpu_id),
                    str(key).strip().upper(),
                    str(value) if value is not None else '',
                    int(updated_at) if updated_at is not None else int(time.time())
                ))
                import_count += 1
            except Exception as e:
                log(f"[LocalDB Import] Error processing item: {e}")
                continue
        conn.commit()
        return import_count
    except Exception as e:
        log(f"[LocalDB Import] Batch processing error: {e}")
        return 0
def create_local_database_from_dynamodb():
    try:
        local_flightsheet_db.db_path.parent.mkdir(parents=True, exist_ok=True)
        local_flightsheet_db.connect()
        local_flightsheet_db.ensure_table()
        if flightsheets_table:
            success = import_from_dynamodb_to_local()
            if success:
                log(f"[LocalDB Create] Successfully created local database from DynamoDB")
            else:
                log(f"[LocalDB Create] Created empty local database (DynamoDB import failed)")
            return success
        else:
            log(f"[LocalDB Create] Created empty local database (no DynamoDB table)")
            return True
    except Exception as e:
        log(f"[LocalDB Create] Error creating local database: {e}")
        return False
def load_aws_credentials_from_csv(csv_path: str | Path) -> dict:
    csv_path = Path(csv_path)
    if not csv_path.exists():
        raise FileNotFoundError(f"AWS credentials file not found: {csv_path}")
    with csv_path.open(newline="", encoding="utf-8-sig") as f:
        reader = csv.DictReader(f)
        for row in reader:
            access_key = (
                row.get("Access key ID")
                or row.get("Access key")
                or row.get("AccessKeyId")
            )
            secret_key = (
                row.get("Secret access key")
                or row.get("Secret access key ")
                or row.get("SecretAccessKey")
            )
            if access_key and secret_key:
                return {
                    "aws_access_key_id": access_key.strip(),
                    "aws_secret_access_key": secret_key.strip(),
                }
_dynamo_backup_tables: Dict[str, Any] = {}
def _key_schema_matches(actual: list, expected: list) -> bool:
    norm = lambda ks: {(k["AttributeName"], k["KeyType"]) for k in ks}
    return norm(actual) == norm(expected)
def get_or_create_dynamo_table(table_name: str, key_schema: list, attr_defs: list):
    if not dynamodb:
        return None
    try:
        table = dynamodb.Table(table_name)
        table.load()
        if not _key_schema_matches(table.key_schema, key_schema):
            raise ValueError(
                f"{table_name} already exists in AWS with an outdated key schema "
                f"(this happens if it was created before a recent fix) - delete the "
                f"table in the AWS DynamoDB console and try again so it can be "
                f"recreated with the correct schema"
            )
        return table
    except ClientError as e:
        if e.response["Error"]["Code"] == "ResourceNotFoundException":
            log(f"[Backups] {table_name} missing — creating it")
            table = dynamodb.create_table(
                TableName=table_name,
                KeySchema=key_schema,
                AttributeDefinitions=attr_defs,
                BillingMode="PAY_PER_REQUEST",
            )
            table.wait_until_exists()
            log(f"[Backups] {table_name} created")
            return table
        log(f"[Backups] Error accessing {table_name}: {e}")
        return None
    except ValueError:
        raise
    except Exception as e:
        log(f"[Backups] Error accessing {table_name}: {e}")
        return None
def _generic_scan(local_db) -> List[Dict[str, Any]]:
    return local_db.scan().get("Items", [])
def _generic_restore(local_db, sql_table: str, id_col: str, items: List[Dict[str, Any]], missing_only: bool = False) -> int:
    conn = local_db._get_connection()
    local_db._ensure_table_for_thread(conn)
    cursor = conn.cursor()
    if not missing_only:
        cursor.execute(f"DELETE FROM {sql_table}")
        conn.commit()
    inserted = 0
    for item in items:
        try:
            row_id = item.get(id_col)
            gpu_id = item.get("GpuId")
            key = item.get("Key")
            value = item.get("Value")
            updated_at = item.get("UpdatedAt")
            if not all([row_id, gpu_id is not None, key]):
                continue
            cursor.execute(f'''
                INSERT OR IGNORE INTO {sql_table}
                ({id_col}, GpuId, Key, Value, UpdatedAt)
                VALUES (?, ?, ?, ?, ?)
            ''', (
                row_id,
                int(gpu_id),
                str(key).strip().upper(),
                str(value) if value is not None else "",
                int(updated_at) if updated_at is not None else int(time.time()),
            ))
            if cursor.rowcount > 0:
                inserted += 1
        except Exception as e:
            log(f"[Backups] Restore insert error: {e}")
            continue
    conn.commit()
    return inserted
def _status_log_scan() -> List[Dict[str, Any]]:
    conn = local_status_log_db._get_connection()
    cursor = conn.cursor()
    cursor.execute('''
        SELECT id, rig, algo, title, details, reasons, actions, created_at
        FROM status_log_events ORDER BY id
    ''')
    items = []
    for row in cursor.fetchall():
        items.append({
            "id": row["id"],
            "rig": row["rig"],
            "algo": row["algo"],
            "title": row["title"],
            "details": row["details"],
            "reasons": row["reasons"],
            "actions": row["actions"],
            "created_at": row["created_at"],
        })
    return items
def _status_log_restore(items: List[Dict[str, Any]], missing_only: bool = False) -> int:
    conn = local_status_log_db._get_connection()
    local_status_log_db._ensure_table_for_thread(conn)
    cursor = conn.cursor()
    if not missing_only:
        cursor.execute("DELETE FROM status_log_events")
        conn.commit()
    inserted = 0
    for item in items:
        try:
            cursor.execute('''
                INSERT OR IGNORE INTO status_log_events
                (id, rig, algo, title, details, reasons, actions, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            ''', (
                item.get("id"),
                item.get("rig"),
                item.get("algo"),
                item.get("title"),
                item.get("details"),
                item.get("reasons"),
                item.get("actions"),
                item.get("created_at"),
            ))
            if cursor.rowcount > 0:
                inserted += 1
        except Exception as e:
            log(f"[Backups] Status log restore insert error: {e}")
            continue
    conn.commit()
    return inserted
def _cmd_history_scan() -> List[Dict[str, Any]]:
    conn = local_cmd_history_db._get_connection()
    cursor = conn.cursor()
    cursor.execute('SELECT id, command, created_at FROM cmd_history ORDER BY id')
    return [
        {"id": row["id"], "command": row["command"], "created_at": row["created_at"]}
        for row in cursor.fetchall()
    ]
def _cmd_history_restore(items: List[Dict[str, Any]], missing_only: bool = False) -> int:
    conn = local_cmd_history_db._get_connection()
    local_cmd_history_db._ensure_table_for_thread(conn)
    cursor = conn.cursor()
    if not missing_only:
        cursor.execute("DELETE FROM cmd_history")
        conn.commit()
    inserted = 0
    for item in items:
        try:
            cursor.execute('''
                INSERT OR IGNORE INTO cmd_history (id, command, created_at)
                VALUES (?, ?, ?)
            ''', (
                item.get("id"),
                item.get("command"),
                item.get("created_at"),
            ))
            if cursor.rowcount > 0:
                inserted += 1
        except Exception as e:
            log(f"[Backups] Cmd history restore insert error: {e}")
            continue
    conn.commit()
    return inserted
def _templates_file_path():
    return STATIC_DIR / "config" / "templates.json"
def _miners_file_path():
    return STATIC_DIR / "config" / "miners.json"
def _mappings_file_path():
    return STATIC_DIR / "config" / "mappings.json"
def _oc_args_file_path():
    return STATIC_DIR / "config" / "oc_args.json"
def migrate_mappings():
    """Older versions kept the flightsheet mappings ( algo to coin, pool coin hints, ... ) in templates.json ( flightsheet_derivation ). Moves them into
    mappings.json once: your entries win, entries you do not have are filled from the mappings.json of the repo, then flightsheet_derivation is removed
    from templates.json ( backup templates.json.bak-mappings )"""
    tpath, mpath = _templates_file_path(), _mappings_file_path()
    try:
        text = tpath.read_text(encoding="utf-8")
        tcfg = json.loads(text)
    except (OSError, ValueError):
        return
    old = tcfg.get("flightsheet_derivation") if isinstance(tcfg, dict) else None
    if not isinstance(old, dict):
        return
    try:
        new = json.loads(mpath.read_text(encoding="utf-8"))
        if not isinstance(new, dict):
            new = {}
    except (OSError, ValueError):
        new = {}
    merged = json.loads(json.dumps(old))
    for k, v in new.items():
        if k not in merged:
            merged[k] = v
        elif isinstance(v, dict) and isinstance(merged[k], dict):
            for kk, vv in v.items():
                merged[k].setdefault(kk, vv)
    try:
        write_text_atomic(mpath, json.dumps(merged, indent=4, ensure_ascii=False) + "\n")
        write_text_atomic(tpath.with_name(tpath.name + ".bak-mappings"), text)
        del tcfg["flightsheet_derivation"]
        write_text_atomic(tpath, json.dumps(tcfg, indent=4, ensure_ascii=False) + "\n")
        log(f"[Mappings] Moved the flightsheet mappings from templates.json to {mpath} ( backup: templates.json.bak-mappings )")
    except OSError as e:
        log(f"[Mappings] Could not move flightsheet_derivation into mappings.json ( {e} ), templates.json was left as it is")
def migrate_known_miners():
    """Older versions kept the known miners in templates.json ( known_miners ). Moves them into miners.json once: the miners and values you had win,
    keys you do not have are filled from the miners.json of the repo, miners only in the repo are added, then known_miners is removed from templates.json
    ( backup templates.json.bak-miners )"""
    tpath, mpath = _templates_file_path(), _miners_file_path()
    try:
        text = tpath.read_text(encoding="utf-8")
        tcfg = json.loads(text)
    except (OSError, ValueError):
        return
    old = tcfg.get("known_miners") if isinstance(tcfg, dict) else None
    if not isinstance(old, dict):
        return
    try:
        new = json.loads(mpath.read_text(encoding="utf-8"))
        if not isinstance(new, dict):
            new = {}
    except (OSError, ValueError):
        new = {}
    merged = json.loads(json.dumps(old))
    for name, d in new.items():
        if name not in merged or not isinstance(merged[name], dict) or not isinstance(d, dict):
            merged.setdefault(name, d)
            continue
        for k, v in d.items():
            merged[name].setdefault(k, v)
    try:
        write_text_atomic(mpath, json.dumps(merged, indent=4, ensure_ascii=False) + "\n")
        write_text_atomic(tpath.with_name(tpath.name + ".bak-miners"), text)
        del tcfg["known_miners"]
        write_text_atomic(tpath, json.dumps(tcfg, indent=4, ensure_ascii=False) + "\n")
        log(f"[Miners] Moved {len(old)} known miner(s) from templates.json to {mpath} ( backup: templates.json.bak-miners )")
    except OSError as e:
        log(f"[Miners] Could not move known_miners into miners.json ( {e} ), templates.json was left as it is")
class _JsonFileStub:
    def __init__(self, path):
        self._path = path
    @property
    def db_path(self):
        return self._path
def _json_file_scan(path) -> List[Dict[str, Any]]:
    if not path.exists():
        return []
    try:
        with open(path, "r", encoding="utf-8") as f:
            content = f.read()
        return [{
            "FileId": path.name,
            "Content": content,
            "UpdatedAt": int(path.stat().st_mtime),
        }]
    except Exception as e:
        log(f"[Backups] Error reading {path}: {e}")
        return []
def _json_file_restore(path, items: List[Dict[str, Any]], missing_only: bool = False) -> int:
    if not items:
        return 0
    content = items[0].get("Content")
    if content is None:
        return 0
    try:
        if missing_only and path.exists():
            return 0
        path.parent.mkdir(parents=True, exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            f.write(content)
        return 1
    except Exception as e:
        log(f"[Backups] Error restoring {path}: {e}")
        return 0
def _generic_wipe(local_db, sql_table: str) -> None:
    conn = local_db._get_connection()
    local_db._ensure_table_for_thread(conn)
    cursor = conn.cursor()
    cursor.execute(f"DELETE FROM {sql_table}")
    conn.commit()
def _status_log_wipe() -> None:
    conn = local_status_log_db._get_connection()
    local_status_log_db._ensure_table_for_thread(conn)
    cursor = conn.cursor()
    cursor.execute("DELETE FROM status_log_events")
    conn.commit()
def _cmd_history_wipe() -> None:
    conn = local_cmd_history_db._get_connection()
    local_cmd_history_db._ensure_table_for_thread(conn)
    cursor = conn.cursor()
    cursor.execute("DELETE FROM cmd_history")
    conn.commit()
def _json_file_wipe(path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write("{}")
def _num(v):
    try:
        return int(v)
    except Exception:
        return v
def _dynamo_pack_rows(items, id_col):
    """One DynamoDB item per ID: {id_col: id, "Rows": {"<GpuId>#<KEY>": {GpuId, Key, Value, UpdatedAt}}, "UpdatedAt": newest}"""
    out = {}
    for it in items:
        rid = it.get(id_col)
        key = str(it.get("Key") or "")
        if not rid or not key:
            continue
        gpu = _num(it.get("GpuId", 0))
        ts = _num(it.get("UpdatedAt") or 0)
        e = out.setdefault(rid, {id_col: rid, "Rows": {}, "UpdatedAt": 0})
        e["Rows"][f"{gpu}#{key}"] = {"GpuId": gpu, "Key": key, "Value": "" if it.get("Value") is None else str(it.get("Value")), "UpdatedAt": ts}
        if isinstance(ts, int) and ts > e["UpdatedAt"]:
            e["UpdatedAt"] = ts
    return list(out.values())
def _dynamo_unpack_rows(items, id_col):
    """Back to one row per entry ( rows of an old layout table are passed through )"""
    rows = []
    for it in items:
        rmap = it.get("Rows")
        if isinstance(rmap, dict):
            for r in rmap.values():
                rows.append({id_col: it.get(id_col), "GpuId": _num(r.get("GpuId", 0)), "Key": r.get("Key"), "Value": r.get("Value"),
                             "UpdatedAt": _num(r.get("UpdatedAt", it.get("UpdatedAt", 0)))})
        else:
            row = dict(it)
            row.pop("EntryKey", None)
            rows.append(row)
    return rows
BACKUP_TARGETS = [
    {
        "id": "flightsheets",
        "label": "Flightsheets",
        "description": "Saved flightsheets: miner, wallet, pool and args per algo",
        "file_name": "rigcontrol_flightsheets.db",
        "local_db": lambda: local_flightsheet_db,
        "scan_fn": lambda: _generic_scan(local_flightsheet_db),
        "restore_fn": lambda items, missing_only=False: _generic_restore(local_flightsheet_db, "flightsheets", "FlightsheetId", items, missing_only),
        "wipe_fn": lambda: _generic_wipe(local_flightsheet_db, "flightsheets"),
        "per_id_col": "FlightsheetId",
        "dynamo_table": "RigControlFlightsheets",
        "key_schema": [
            {"AttributeName": "FlightsheetId", "KeyType": "HASH"},
        ],
        "attr_defs": [
            {"AttributeName": "FlightsheetId", "AttributeType": "S"},
        ],
    },
    {
        "id": "overclocks",
        "label": "Overclocks",
        "description": "Saved GPU overclock profiles per algo",
        "file_name": "rigcontrol_overclocks.db",
        "local_db": lambda: local_overclock_db,
        "scan_fn": lambda: _generic_scan(local_overclock_db),
        "restore_fn": lambda items, missing_only=False: _generic_restore(local_overclock_db, "overclocks", "OverclockId", items, missing_only),
        "wipe_fn": lambda: _generic_wipe(local_overclock_db, "overclocks"),
        "per_id_col": "OverclockId",
        "dynamo_table": "RigControlOverclocks",
        "key_schema": [
            {"AttributeName": "OverclockId", "KeyType": "HASH"},
        ],
        "attr_defs": [
            {"AttributeName": "OverclockId", "AttributeType": "S"},
        ],
    },
    {
        "id": "saved_commands",
        "label": "Saved Commands",
        "description": "Saved scripts for the Send Cmd tab",
        "file_name": "rigcontrol_saved_commands.db",
        "local_db": lambda: local_saved_command_db,
        "scan_fn": lambda: _generic_scan(local_saved_command_db),
        "restore_fn": lambda items, missing_only=False: _generic_restore(local_saved_command_db, "saved_commands", "CommandId", items, missing_only),
        "wipe_fn": lambda: _generic_wipe(local_saved_command_db, "saved_commands"),
        "per_id_col": "CommandId",
        "dynamo_table": "RigControlSavedCommands",
        "key_schema": [
            {"AttributeName": "CommandId", "KeyType": "HASH"},
        ],
        "attr_defs": [
            {"AttributeName": "CommandId", "AttributeType": "S"},
        ],
    },
    {
        "id": "cmd_history",
        "label": "Send Cmd History",
        "description": "History of the commands sent to workers",
        "file_name": "rigcontrol_cmd_history.db",
        "local_db": lambda: local_cmd_history_db,
        "scan_fn": _cmd_history_scan,
        "restore_fn": lambda items, missing_only=False: _cmd_history_restore(items, missing_only),
        "wipe_fn": _cmd_history_wipe,
        "dynamo_table": "RigControlCmdHistory",
        "key_schema": [
            {"AttributeName": "id", "KeyType": "HASH"},
        ],
        "attr_defs": [
            {"AttributeName": "id", "AttributeType": "N"},
        ],
    },
    {
        "id": "watchdog_profiles",
        "label": "Watchdog Profiles",
        "description": "Saved watchdog settings profiles",
        "file_name": "rigcontrol_watchdog_profiles.db",
        "local_db": lambda: local_watchdog_profile_db,
        "scan_fn": lambda: _generic_scan(local_watchdog_profile_db),
        "restore_fn": lambda items, missing_only=False: _generic_restore(local_watchdog_profile_db, "watchdog_profiles", "WatchdogProfileId", items, missing_only),
        "wipe_fn": lambda: _generic_wipe(local_watchdog_profile_db, "watchdog_profiles"),
        "per_id_col": "WatchdogProfileId",
        "dynamo_table": "RigControlWatchdogProfiles",
        "key_schema": [
            {"AttributeName": "WatchdogProfileId", "KeyType": "HASH"},
        ],
        "attr_defs": [
            {"AttributeName": "WatchdogProfileId", "AttributeType": "S"},
        ],
    },
    {
        "id": "wallets",
        "label": "Wallets",
        "description": "Saved wallets and their algo entries",
        "file_name": "rigcontrol_wallets.db",
        "local_db": lambda: local_wallet_db,
        "scan_fn": lambda: _generic_scan(local_wallet_db),
        "restore_fn": lambda items, missing_only=False: _generic_restore(local_wallet_db, "wallets", "WalletId", items, missing_only),
        "wipe_fn": lambda: _generic_wipe(local_wallet_db, "wallets"),
        "per_id_col": "WalletId",
        "dynamo_table": "RigControlWallets",
        "key_schema": [
            {"AttributeName": "WalletId", "KeyType": "HASH"},
        ],
        "attr_defs": [
            {"AttributeName": "WalletId", "AttributeType": "S"},
        ],
    },
    {
        "id": "status_log",
        "label": "Status Log",
        "description": "Log of worker status events ( online, offline, restarts )",
        "file_name": "rigcontrol_status_log.db",
        "local_db": lambda: local_status_log_db,
        "scan_fn": _status_log_scan,
        "restore_fn": lambda items, missing_only=False: _status_log_restore(items, missing_only),
        "wipe_fn": _status_log_wipe,
        "dynamo_table": "RigControlStatusLog",
        "key_schema": [
            {"AttributeName": "id", "KeyType": "HASH"},
        ],
        "attr_defs": [
            {"AttributeName": "id", "AttributeType": "N"},
        ],
    },
    {
        "id": "server_config",
        "label": "Server Config",
        "description": "Dashboard server settings ( rigcontrol_config.json ): intervals, keys, notifications",
        "file_name": "rigcontrol_config.json",
        "local_db": lambda: _JsonFileStub(CONFIG_FILE),
        "scan_fn": lambda: _json_file_scan(CONFIG_FILE),
        "restore_fn": lambda items, missing_only=False: _json_file_restore(CONFIG_FILE, items, missing_only),
        "wipe_fn": lambda: _json_file_wipe(CONFIG_FILE),
        "dynamo_table": "RigControlServerConfig",
        "key_schema": [
            {"AttributeName": "FileId", "KeyType": "HASH"},
        ],
        "attr_defs": [
            {"AttributeName": "FileId", "AttributeType": "S"},
        ],
    },
    {
        "id": "templates",
        "label": "Templates",
        "description": "Flightsheet templates and settings help ( templates.json )",
        "file_name": "templates.json",
        "local_db": lambda: _JsonFileStub(_templates_file_path()),
        "scan_fn": lambda: _json_file_scan(_templates_file_path()),
        "restore_fn": lambda items, missing_only=False: _json_file_restore(_templates_file_path(), items, missing_only),
        "wipe_fn": lambda: _json_file_wipe(_templates_file_path()),
        "dynamo_table": "RigControlTemplates",
        "key_schema": [
            {"AttributeName": "FileId", "KeyType": "HASH"},
        ],
        "attr_defs": [
            {"AttributeName": "FileId", "AttributeType": "S"},
        ],
    },
    {
        "id": "miners",
        "label": "Miners",
        "description": "Known miners: pool format, API, install and overclock templates ( miners.json )",
        "file_name": "miners.json",
        "local_db": lambda: _JsonFileStub(_miners_file_path()),
        "scan_fn": lambda: _json_file_scan(_miners_file_path()),
        "restore_fn": lambda items, missing_only=False: _json_file_restore(_miners_file_path(), items, missing_only),
        "wipe_fn": lambda: _json_file_wipe(_miners_file_path()),
        "dynamo_table": "RigControlMiners",
        "key_schema": [
            {"AttributeName": "FileId", "KeyType": "HASH"},
        ],
        "attr_defs": [
            {"AttributeName": "FileId", "AttributeType": "S"},
        ],
    },
    {
        "id": "mappings",
        "label": "Mappings",
        "description": "Flightsheet coin mappings, algo to coin ( mappings.json )",
        "file_name": "mappings.json",
        "local_db": lambda: _JsonFileStub(_mappings_file_path()),
        "scan_fn": lambda: _json_file_scan(_mappings_file_path()),
        "restore_fn": lambda items, missing_only=False: _json_file_restore(_mappings_file_path(), items, missing_only),
        "wipe_fn": lambda: _json_file_wipe(_mappings_file_path()),
        "dynamo_table": "RigControlMappings",
        "key_schema": [
            {"AttributeName": "FileId", "KeyType": "HASH"},
        ],
        "attr_defs": [
            {"AttributeName": "FileId", "AttributeType": "S"},
        ],
    },
    {
        "id": "coins",
        "label": "Coins",
        "description": "Coins for the earnings panels: sources, fees, hardware prices ( coins.json )",
        "file_name": "coins.json",
        "local_db": lambda: _JsonFileStub(_coins_file_path()),
        "scan_fn": lambda: _json_file_scan(_coins_file_path()),
        "restore_fn": lambda items, missing_only=False: _json_file_restore(_coins_file_path(), items, missing_only),
        "wipe_fn": lambda: _json_file_wipe(_coins_file_path()),
        "dynamo_table": "RigControlCoins",
        "key_schema": [
            {"AttributeName": "FileId", "KeyType": "HASH"},
        ],
        "attr_defs": [
            {"AttributeName": "FileId", "AttributeType": "S"},
        ],
    },
    {
        "id": "profitability",
        "label": "Profitability",
        "description": "Profitability tab sub tabs and their sources ( profitability.json )",
        "file_name": "profitability.json",
        "local_db": lambda: _JsonFileStub(_profit_file_path()),
        "scan_fn": lambda: _json_file_scan(_profit_file_path()),
        "restore_fn": lambda items, missing_only=False: _json_file_restore(_profit_file_path(), items, missing_only),
        "wipe_fn": lambda: _json_file_wipe(_profit_file_path()),
        "dynamo_table": "RigControlProfitability",
        "key_schema": [
            {"AttributeName": "FileId", "KeyType": "HASH"},
        ],
        "attr_defs": [
            {"AttributeName": "FileId", "AttributeType": "S"},
        ],
    },
]
def get_backup_target(target_id: str):
    for t in BACKUP_TARGETS:
        if t["id"] == target_id:
            return t
    return None
def delete_local_target(target: dict):
    wipe_fn = target.get("wipe_fn")
    if not wipe_fn:
        return False, "No local delete handler for this target"
    try:
        wipe_fn()
        return True, None
    except Exception as e:
        log(f"[Backups] Local delete error for {target['id']}: {e}")
        return False, str(e)
def delete_dynamo_target(target: dict):
    if not dynamodb:
        return False, "Not connected to AWS DynamoDB - check accessKeys.csv and test the connection first"
    try:
        table = dynamodb.Table(target["dynamo_table"])
        table.delete()
        table.wait_until_not_exists()
        try:
            dynamodb.meta.client.describe_table(TableName=target["dynamo_table"])
        except ClientError as ce:
            if ce.response["Error"]["Code"] != "ResourceNotFoundException":
                raise
        else:
            return False, f"DynamoDB table {target['dynamo_table']} still exists after the delete"
        global flightsheets_table
        if target["dynamo_table"] == "RigControlFlightsheets":
            flightsheets_table = None
        log(f"[Backups] DynamoDB table {target['dynamo_table']} deleted")
        return True, None
    except ClientError as e:
        if e.response["Error"]["Code"] == "ResourceNotFoundException":
            return True, None
        log(f"[Backups] DynamoDB delete error for {target['id']}: {e}")
        return False, str(e)
    except Exception as e:
        log(f"[Backups] DynamoDB delete error for {target['id']}: {e}")
        return False, str(e)
def convert_dynamo_table_if_old(target: dict):
    """( status, count, error ): the five ID tables ( flightsheets, overclocks, saved commands, watchdog profiles, wallets ) hold ONE item per ID.
    A table with the old layout ( one item per row, an extra range key ) is read, kept in a json file next to the server files, deleted, recreated with
    the new key and the items written back. status: skipped | missing | ok | converted | failed ( nothing is deleted before the old items are safe in the file )"""
    col = target.get("per_id_col")
    if not col or not dynamodb:
        return "skipped", 0, None
    name = target["dynamo_table"]
    try:
        table = dynamodb.Table(name)
        table.load()
    except ClientError as e:
        if e.response["Error"]["Code"] == "ResourceNotFoundException":
            return "missing", 0, None
        return "failed", 0, str(e)
    except Exception as e:
        return "failed", 0, str(e)
    if _key_schema_matches(table.key_schema, target["key_schema"]):
        return "ok", 0, None
    try:
        old = []
        resp = table.scan()
        old.extend(resp.get("Items", []))
        while "LastEvaluatedKey" in resp:
            resp = table.scan(ExclusiveStartKey=resp["LastEvaluatedKey"])
            old.extend(resp.get("Items", []))
        items = _dynamo_pack_rows(old, col)
        keep = BASE_DIR / f"{name}.pre-convert-{int(time.time())}.json"
        keep.write_text(json.dumps(old, default=str, ensure_ascii=False), encoding="utf-8")
        log(f"[Backups] {name}: old layout, {len(old)} row(s) saved to {keep.name}, converting to {len(items)} item(s) ( one per ID )")
        table.delete()
        table.wait_until_not_exists()
        new = dynamodb.create_table(TableName=name, KeySchema=target["key_schema"], AttributeDefinitions=target["attr_defs"], BillingMode="PAY_PER_REQUEST")
        new.wait_until_exists()
        with new.batch_writer() as batch:
            for it in items:
                batch.put_item(Item=it)
        log(f"[Backups] {name}: converted, {len(items)} item(s) written")
        return "converted", len(items), None
    except Exception as e:
        log(f"[Backups] {name}: conversion failed ( {e} ), the old rows are in {name}.pre-convert-*.json next to the server files if the table was already deleted")
        return "failed", 0, str(e)
def convert_old_dynamo_tables():
    """Server start: converts the ID tables that still have the old layout ( only when AWS is set up, a missing table is not created )"""
    keys = Path(os.getenv("AWS_KEYS_CSV", os.path.join(os.path.dirname(__file__), "accessKeys.csv")))
    if not keys.exists():
        return
    global dynamodb
    if not dynamodb:
        try:
            dynamodb = boto3.resource("dynamodb", region_name=os.getenv("AWS_REGION", "us-east-1"), **load_aws_credentials_from_csv(keys))
        except Exception as e:
            log(f"[Backups] Could not connect to AWS to check the table layouts: {e}")
            return
    for t in BACKUP_TARGETS:
        if t.get("per_id_col"):
            convert_dynamo_table_if_old(t)
def _target_uses_entry_key(target: dict) -> bool:
    return any(k.get("AttributeName") == "EntryKey" for k in target["key_schema"])
def backup_target_to_dynamo(target: dict):
    if not dynamodb:
        return False, 0, "Not connected to AWS DynamoDB - check accessKeys.csv and test the connection first"
    try:
        if target.get("per_id_col"):
            _st, _n, _err = convert_dynamo_table_if_old(target)
            if _st == "failed":
                return False, 0, f"Could not convert the DynamoDB table {target['dynamo_table']} to the new layout: {_err}"
        table = get_or_create_dynamo_table(target["dynamo_table"], target["key_schema"], target["attr_defs"])
        if not table:
            return False, 0, f"Could not access or create DynamoDB table {target['dynamo_table']}"
        items = target["scan_fn"]()
        if target.get("per_id_col"):
            items = _dynamo_pack_rows(items, target["per_id_col"])
        use_entry_key = _target_uses_entry_key(target)
        count = 0
        with table.batch_writer() as batch:
            for item in items:
                clean = {k: v for k, v in item.items() if v is not None}
                if use_entry_key:
                    clean["EntryKey"] = f"{item.get('GpuId')}#{item.get('Key')}"
                batch.put_item(Item=clean)
                count += 1
        return True, count, None
    except Exception as e:
        log(f"[Backups] Backup error for {target['id']}: {e}")
        return False, 0, str(e)
def restore_target_from_dynamo(target: dict, missing_only: bool = False):
    if not dynamodb:
        return False, 0, "Not connected to AWS DynamoDB - check accessKeys.csv and test the connection first"
    try:
        if target.get("per_id_col"):
            _st, _n, _err = convert_dynamo_table_if_old(target)
            if _st == "failed":
                return False, 0, f"Could not convert the DynamoDB table {target['dynamo_table']} to the new layout: {_err}"
        table = get_or_create_dynamo_table(target["dynamo_table"], target["key_schema"], target["attr_defs"])
        if not table:
            return False, 0, f"Could not access or create DynamoDB table {target['dynamo_table']}"
        items = []
        response = table.scan()
        items.extend(response.get("Items", []))
        while "LastEvaluatedKey" in response:
            response = table.scan(ExclusiveStartKey=response["LastEvaluatedKey"])
            items.extend(response.get("Items", []))
        if target.get("per_id_col"):
            items = _dynamo_unpack_rows(items, target["per_id_col"])
        count = target["restore_fn"](items, missing_only)
        return True, count, None
    except Exception as e:
        log(f"[Backups] Restore error for {target['id']}: {e}")
        return False, 0, str(e)
def scan_dynamo_target(target: dict):
    if not dynamodb:
        return False, [], "Not connected to AWS DynamoDB - check accessKeys.csv and test the connection first"
    try:
        if target.get("per_id_col"):
            _st, _n, _err = convert_dynamo_table_if_old(target)
            if _st == "failed":
                return False, [], f"Could not convert the DynamoDB table {target['dynamo_table']} to the new layout: {_err}"
        table = get_or_create_dynamo_table(target["dynamo_table"], target["key_schema"], target["attr_defs"])
        if not table:
            return False, [], f"Could not access or create DynamoDB table {target['dynamo_table']}"
        items = []
        response = table.scan()
        items.extend(response.get("Items", []))
        while "LastEvaluatedKey" in response:
            response = table.scan(ExclusiveStartKey=response["LastEvaluatedKey"])
            items.extend(response.get("Items", []))
        if target.get("per_id_col"):
            items = _dynamo_unpack_rows(items, target["per_id_col"])
        return True, items, None
    except Exception as e:
        log(f"[Backups] DynamoDB scan error for {target['id']}: {e}")
        return False, [], str(e)
def count_dynamo_target(target: dict):
    """Read-only (exists, item_count, size_bytes, error) for the DynamoDB copy of a target.
    Never creates the table (unlike scan_dynamo_target)."""
    if not dynamodb:
        return False, None, 0, "Not connected to AWS DynamoDB - check accessKeys.csv and test the connection first"
    try:
        table = dynamodb.Table(target["dynamo_table"])
        table.load()
        size = int(table.table_size_bytes or 0)
        resp = table.scan(Select="COUNT")
        count = resp.get("Count", 0)
        while "LastEvaluatedKey" in resp:
            resp = table.scan(Select="COUNT", ExclusiveStartKey=resp["LastEvaluatedKey"])
            count += resp.get("Count", 0)
        return True, count, size, None
    except ClientError as e:
        if e.response["Error"]["Code"] == "ResourceNotFoundException":
            return False, 0, 0, None
        return False, None, 0, str(e)
    except Exception as e:
        return False, None, 0, str(e)
def check_backup_config():
    AWS_KEYS_CSV = os.getenv(
        "AWS_KEYS_CSV",
        os.path.join(os.path.dirname(__file__), "accessKeys.csv")
    )
    path = Path(AWS_KEYS_CSV)
    if not path.exists():
        return {"ok": False, "path": str(path), "message": "accessKeys.csv not found"}
    try:
        creds = load_aws_credentials_from_csv(path)
        if creds.get("aws_access_key_id") and creds.get("aws_secret_access_key"):
            masked = creds["aws_access_key_id"][:4] + "..." + creds["aws_access_key_id"][-4:]
            return {"ok": True, "path": str(path), "message": f"accessKeys.csv looks valid (key {masked})"}
        return {"ok": False, "path": str(path), "message": "accessKeys.csv found but missing access key / secret key columns"}
    except Exception as e:
        return {"ok": False, "path": str(path), "message": f"Could not parse accessKeys.csv: {e}"}
def test_dynamodb_connection():
    config_check = check_backup_config()
    if not config_check["ok"]:
        return {"ok": False, "message": config_check["message"]}
    try:
        AWS_KEYS_CSV = os.getenv(
            "AWS_KEYS_CSV",
            os.path.join(os.path.dirname(__file__), "accessKeys.csv")
        )
        creds = load_aws_credentials_from_csv(AWS_KEYS_CSV)
        client = boto3.client(
            "dynamodb",
            region_name=os.getenv("AWS_REGION", "us-east-1"),
            **creds,
        )
        resp = client.list_tables(Limit=100)
        table_names = resp.get("TableNames", [])
        backup_tables_present = [t["dynamo_table"] for t in BACKUP_TARGETS if t["dynamo_table"] in table_names]
        return {
            "ok": True,
            "message": f"Connected to AWS DynamoDB ({len(table_names)} table(s) in account, {len(backup_tables_present)} RigControl backup table(s) present)",
            "tables": table_names,
        }
    except Exception as e:
        return {"ok": False, "message": f"Connection failed: {e}"}
    raise RuntimeError("No valid AWS credentials found in CSV")
def load_all_settings():
    global BROADCAST_INTERVAL, OFFLINE_PING_INTERVAL, OFFLINE_THRESHOLD, WS_PUSH_MIN_INTERVAL, MISSED_REFRESH_THRESHOLD, notification_settings, quick_actions, telemetry_visible_groups, CMD_ACK_TIMEOUT, CMD_RETRY_MAX_AGE, fan_migrated, coins_legacy_from_config
    if CONFIG_FILE.exists():
        try:
            with open(CONFIG_FILE, "r") as f:
                config = json.load(f)
            BROADCAST_INTERVAL = float(config.get("broadcast_interval", BROADCAST_INTERVAL))
            OFFLINE_PING_INTERVAL = float(config.get("offline_ping_interval", OFFLINE_PING_INTERVAL))
            OFFLINE_THRESHOLD = float(config.get("offline_threshold", OFFLINE_THRESHOLD))
            WS_PUSH_MIN_INTERVAL = float(config.get("ws_push_min_interval", WS_PUSH_MIN_INTERVAL))
            server_flags["full_refresh"] = bool(config.get("full_refresh", True))
            MISSED_REFRESH_THRESHOLD = int(config.get("missed_refresh_threshold", MISSED_REFRESH_THRESHOLD))
            CMD_ACK_TIMEOUT = float(config.get("cmd_ack_timeout", CMD_ACK_TIMEOUT))
            CMD_RETRY_MAX_AGE = float(config.get("cmd_retry_max_age", CMD_RETRY_MAX_AGE))
            notification_settings.update(config.get("notification_settings", {}))
            service_states.update(config.get("service_states") or {})
            worker_applied.update(config.get("worker_applied") or {})
            quick_actions.update(config.get("quick_actions", {}))
            scheduler_profiles.update(config.get("scheduler_profiles") or {})
            fan_profiles.update(config.get("fan_profiles") or {})
            fan_migrated = bool(config.get("fan_migrated", False))
            miner_version_check.update(config.get("miner_version_check") or {})
            worker_mirror.update(config.get("worker_mirror") or {})
            theme_settings.update({k: v for k, v in (config.get("theme_settings") or {}).items() if k in ("save_images", "browser_only", "use_links")})
            _pc = config.get("profitability") or {}
            if isinstance(_pc.get("keys"), dict):
                profit_keys.update({str(k): str(v) for k, v in _pc["keys"].items() if v})
            if isinstance(_pc.get("calls"), dict):
                profit_calls.update({str(k): v for k, v in _pc["calls"].items() if isinstance(v, dict)})
            if isinstance(_pc.get("last"), dict):
                profit_last.update({str(k): v for k, v in _pc["last"].items() if isinstance(v, dict)})
            _cp = config.get("coin_profit")
            if isinstance(_cp, dict):
                coin_profit["enabled"] = bool(_cp.get("enabled", True))
                coin_profit["refresh_minutes"] = max(1, min(1440, int(_cp.get("refresh_minutes") or 10)))
                coin_profit.update(_coin_power_clean(_cp))
                coins_legacy_from_config = _cp.get("coins")
                try:
                    validate_coin_backups(_cp.get("backups") or {})
                    coin_profit["backups"] = _cp.get("backups") or {}
                except ValueError as e:
                    log(f"[CoinProfit] Backup sources in the config ignored: {e}")
                for _ck, _cd in (("currency_primary", "USD"), ("currency_secondary", ""), ("kwh_currency", "USD")):
                    _cv = _cp.get(_ck, _cd)
                    if _cv in COIN_CURRENCIES or (_ck == "currency_secondary" and _cv in ("", None)):
                        coin_profit[_ck] = _cv or ""
                try:
                    validate_coin_fees(_cp.get("fees") or {"miners": {}, "pools": {}})
                    coin_profit["fees"] = _cp.get("fees") or {"miners": {}, "pools": {}}
                except ValueError as e:
                    log(f"[CoinProfit] Fees in the config ignored: {e}")
                try:
                    if _cp.get("hardware"):
                        coin_profit["hardware"] = validate_coin_hardware(_cp.get("hardware"))
                except ValueError as e:
                    log(f"[CoinProfit] Hardware prices in the config ignored: {e}")
                try:
                    validate_coin_wallets(_cp.get("wallets") or {})
                    coin_profit["wallets"] = _cp.get("wallets") or {}
                except ValueError as e:
                    log(f"[CoinProfit] Coin wallets in the config ignored: {e}")
            action_notices[:] = [n for n in (config.get("action_notices") or []) if isinstance(n, dict) and n.get("text")][-20:]
            miner_version_check["enabled"] = True   # the version check is always on ( there is no switch for it any more )
            if not isinstance(miner_version_check.get("latest"), dict):
                miner_version_check["latest"] = {}
            if not isinstance(miner_version_check.get("seen"), dict):
                miner_version_check["seen"] = {}
            telemetry_visible_groups = config.get("telemetry_visible_groups", None)
            os.environ["EMAIL_ENABLED"] = str(notification_settings.get("email_enabled", True))
            os.environ["SMS_PRIMARY_ENABLED"] = str(notification_settings.get("sms_primary_enabled", False))
            os.environ["SMS_SECONDARY_ENABLED"] = str(notification_settings.get("sms_secondary_enabled", False))
            log(f"[Config] Loaded from {CONFIG_FILE}")
            log(f"[Config] Broadcast interval: {BROADCAST_INTERVAL}s")
            log(f"[Config] Offline ping interval: {OFFLINE_PING_INTERVAL}s")
            log(f"[Config] Offline threshold: {OFFLINE_THRESHOLD}s")
            log(f"[Config] WS push min interval: {WS_PUSH_MIN_INTERVAL}s")
            log(f"[Config] Missed refresh threshold: {MISSED_REFRESH_THRESHOLD}")
            log(f"[Config] Command ack timeout: {CMD_ACK_TIMEOUT}s, command retry max age: {CMD_RETRY_MAX_AGE}s")
            log(f"[Config] Email enabled: {notification_settings.get('email_enabled')}")
            log(f"[Config] SMS primary enabled: {notification_settings.get('sms_primary_enabled')}")
            log(f"[Config] SMS secondary enabled: {notification_settings.get('sms_secondary_enabled')}")
            log(f"[Config] Quick actions loaded: a={'set' if quick_actions.get('a') else 'empty'}, b={'set' if quick_actions.get('b') else 'empty'}, c={'set' if quick_actions.get('c') else 'empty'}")
            log(f"[Config] Telemetry visible groups: {telemetry_visible_groups if telemetry_visible_groups is not None else 'ALL (no filter set)'}")
            if notification_service:
                notification_service.refresh_settings()
        except Exception as e:
            log(f"[Config] Error loading config: {e}")
            save_all_settings()
    else:
        log(f"[Config] Config file not found, creating with defaults")
        save_all_settings()
_settings_save_lock = threading.Lock()
def write_text_atomic(path, text: str):
    """Writes through a temp file and renames it over the target, a crash or a second writer can not leave half a file"""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + ".tmp")
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
        f.flush()
        os.fsync(f.fileno())
    try:
        os.replace(tmp, path)
    except OSError as e:
        if e.errno not in (errno.EBUSY, errno.EXDEV, errno.EPERM, errno.EACCES):
            raise
        with open(path, "w", encoding="utf-8") as f:
            f.write(text)
            f.flush()
            os.fsync(f.fileno())
        try:
            tmp.unlink()
        except OSError:
            pass
def set_env_value(key: str, value) -> Path:
    """Sets KEY=value in the .env file ( other lines kept ), blocking file I/O, call it with asyncio.to_thread"""
    env_file = BASE_DIR / ".env"
    with _settings_save_lock:
        env_lines = []
        if env_file.exists():
            with open(env_file, "r") as f:
                env_lines = f.readlines()
        for i, line in enumerate(env_lines):
            if line.strip().startswith(key + "="):
                env_lines[i] = f"{key}={value}\n"
                break
        else:
            env_lines.append(f"{key}={value}\n")
        write_text_atomic(env_file, "".join(env_lines))
    return env_file
_last_saved_settings = None
_settings_save_task = None
def save_all_settings():
    """Blocking ( file write ), on the event loop use await save_all_settings_async()"""
    global BROADCAST_INTERVAL, OFFLINE_PING_INTERVAL, OFFLINE_THRESHOLD, WS_PUSH_MIN_INTERVAL, MISSED_REFRESH_THRESHOLD, notification_settings, quick_actions, telemetry_visible_groups, CMD_ACK_TIMEOUT, CMD_RETRY_MAX_AGE, _last_saved_settings
    try:
        config = {
            "broadcast_interval": BROADCAST_INTERVAL,
            "offline_ping_interval": OFFLINE_PING_INTERVAL,
            "offline_threshold": OFFLINE_THRESHOLD,
            "ws_push_min_interval": WS_PUSH_MIN_INTERVAL,
            "full_refresh": server_flags["full_refresh"],
            "missed_refresh_threshold": MISSED_REFRESH_THRESHOLD,
            "cmd_ack_timeout": CMD_ACK_TIMEOUT,
            "cmd_retry_max_age": CMD_RETRY_MAX_AGE,
            "notification_settings": notification_settings,
            "quick_actions": quick_actions,
            "scheduler_profiles": scheduler_profiles,
            "fan_profiles": fan_profiles,
            "fan_migrated": fan_migrated,
            "miner_version_check": miner_version_check,
            "theme_settings": {"save_images": bool(theme_settings.get("save_images", True)), "browser_only": bool(theme_settings.get("browser_only", False)), "use_links": bool(theme_settings.get("use_links", False))},
            "worker_mirror": {k: worker_mirror.get(k) for k in ("enabled", "token", "synced", "files", "error", "miners", "verify", "repo", "miners_synced", "miners_note", "auto_miners", "auto_workers", "auto_restart", "auto_containers", "needs_token", "push_exclude", "auto_exclude", "sha_skip", "repo_token", "repo_history")},
            "profitability": {"keys": dict(profit_keys), "calls": dict(profit_calls), "last": {k: v for k, v in profit_last.items() if len(str(v.get("content") or "")) <= 400000}},
            "coin_profit": _coin_profit_config(),
            "action_notices": action_notices,
            "telemetry_visible_groups": telemetry_visible_groups,
            "service_states": service_states,
            "worker_applied": worker_applied
        }
        body = json.dumps(config, indent=2, default=str)
        with _settings_save_lock:
            if body == _last_saved_settings:
                log("[Config] Settings unchanged, nothing written")
            else:
                config["last_updated"] = time.time()
                write_text_atomic(CONFIG_FILE, json.dumps(config, indent=2, default=str))
                _last_saved_settings = body
                log(f"[Config] Saved all settings to {CONFIG_FILE}")
        os.environ["BROADCAST_INTERVAL"] = str(BROADCAST_INTERVAL)
        os.environ["OFFLINE_PING_INTERVAL"] = str(OFFLINE_PING_INTERVAL)
        os.environ["OFFLINE_THRESHOLD"] = str(OFFLINE_THRESHOLD)
        os.environ["EMAIL_ENABLED"] = str(notification_settings.get("email_enabled", True))
        os.environ["SMS_PRIMARY_ENABLED"] = str(notification_settings.get("sms_primary_enabled", False))
        os.environ["SMS_SECONDARY_ENABLED"] = str(notification_settings.get("sms_secondary_enabled", False))
        if notification_service:
            notification_service.refresh_settings()
    except Exception as e:
        log(f"[Config] Error saving settings: {e}")
async def save_all_settings_async():
    await asyncio.to_thread(save_all_settings)
async def _save_settings_later():
    global _settings_save_task
    try:
        await asyncio.sleep(SETTINGS_SAVE_DELAY)
    finally:
        _settings_save_task = None
    await save_all_settings_async()
def save_settings_soon():
    """For changes nobody is waiting on ( worker reports ): one write a few seconds later covers all changes in between"""
    global _settings_save_task
    if _settings_save_task is None:
        _settings_save_task = spawn_bg(_save_settings_later())
SETTINGS_SAVE_DELAY = 5.0
def any_notification_channel_enabled() -> bool:
    return (
        notification_settings.get("email_enabled", False) or
        notification_settings.get("sms_primary_enabled", False) or
        notification_settings.get("sms_secondary_enabled", False) or
        notification_settings.get("docker_email_enabled", False) or
        notification_settings.get("docker_sms_primary_enabled", False) or
        notification_settings.get("docker_sms_secondary_enabled", False)
    )
def docker_notifications_enabled() -> bool:
    return (
        notification_settings.get("docker_email_enabled", False) or
        notification_settings.get("docker_sms_primary_enabled", False) or
        notification_settings.get("docker_sms_secondary_enabled", False)
    )
TELEMETRY_VISIBLE_GROUPS_LIMIT = False
def get_effective_visible_groups():
    if not TELEMETRY_VISIBLE_GROUPS_LIMIT:
        return None
    if telemetry_visible_groups is None:
        return None                                                 
    if docker_notifications_enabled() and "docker" not in telemetry_visible_groups:
        return telemetry_visible_groups + ["docker"]
    return telemetry_visible_groups
def _queue_offline_alert(rig_name: str, last_update: float, time_offline: float, now: float):
    """One offline alert per worker per day ( caller holds the locks )"""
    if now - rig_offline_notifications.get(rig_name, 0) <= 86400:
        return
    hours = int(time_offline // 3600)
    minutes = int((time_offline % 3600) // 60)
    subject = f"Rig Offline Alert: {rig_name}"
    message = f"Rig '{rig_name}' has been offline for {hours} hours, {minutes} minutes."
    message += f"\n\nLast seen: {time.strftime('%Y-%m-%d %H:%M:%S', time.gmtime(last_update))} UTC"
    message += f"\n\nThreshold: {int(OFFLINE_THRESHOLD//3600)}h {int((OFFLINE_THRESHOLD%3600)//60)}m"
    enqueue_notification(
        f"offline_alert:{rig_name}",
        message=message,
        subject=subject,
        email=notification_settings.get("email_enabled", True),
        sms_primary=notification_settings.get("sms_primary_enabled", False),
        sms_secondary=notification_settings.get("sms_secondary_enabled", False),
        sms_primary_number=notification_settings.get("sms_primary_number"),
        sms_secondary_number=notification_settings.get("sms_secondary_number")
    )
    rig_offline_notifications[rig_name] = now
    log(f"[Notifications] Queued offline alert for {rig_name} (offline {hours}h {minutes}m)")
def _docker_state_change(rig_name: str, info, time_offline: float, docker_channels_enabled: bool):
    """Tracks whether a worker has Docker containers running, returns ( rig, has_docker, names ) when that changed and
    should be reported ( caller holds the locks ), else None"""
    docker_list = (info or {}).get("data", {}).get("docker")
    if not isinstance(docker_list, list):
        return None
    has_docker = bool(docker_list)
    prev_state = rig_docker_state.get(rig_name)
    if prev_state is None:
        rig_docker_state[rig_name] = has_docker
        return None
    if prev_state == has_docker:
        return None
    rig_docker_state[rig_name] = has_docker
    going_offline_soon = (not has_docker) and (time_offline > OFFLINE_THRESHOLD * 0.5)
    if docker_channels_enabled and not going_offline_soon:
        names = [c.get("name", "?") for c in docker_list] if docker_list else []
        return (rig_name, has_docker, names)
    return None
def _notify_docker_changes(docker_state_changes: list, now: float, has_dashboard_client: bool):
    """One bundled email / SMS for all workers whose Docker state changed, skipped while a dashboard is open"""
    if not docker_state_changes:
        return
    changed_rig_names = ", ".join(r for r, _, _ in docker_state_changes)
    if has_dashboard_client:
        log(f"[Notifications] Docker state changed for {len(docker_state_changes)} rig(s) ({changed_rig_names}) "
            f"but a dashboard client is connected - skipping the email/SMS, state is still visible live")
        return
    if len(docker_state_changes) == 1:
        rig_name, _, _ = docker_state_changes[0]
        subject = f"Docker State Change: {rig_name}"
    else:
        subject = f"Docker State Change: {len(docker_state_changes)} rigs"
    lines = []
    for rig_name, has_docker, names in docker_state_changes:
        state_word = "now has" if has_docker else "no longer has"
        lines.append(f"Rig '{rig_name}' {state_word} Docker container(s) running.")
        lines.append(f"  Containers: {', '.join(names) if names else '(none)'}")
        lines.append("")
    message = "\n".join(lines).rstrip()
    message += f"\n\nTime: {time.strftime('%Y-%m-%d %H:%M:%S', time.gmtime(now))} UTC"
    enqueue_notification(
        "docker_state_change",
        message=message,
        subject=subject,
        email=notification_settings.get("docker_email_enabled", False),
        sms_primary=notification_settings.get("docker_sms_primary_enabled", False),
        sms_secondary=notification_settings.get("docker_sms_secondary_enabled", False),
        sms_primary_number=notification_settings.get("sms_primary_number"),
        sms_secondary_number=notification_settings.get("sms_secondary_number")
    )
    log(f"[Notifications] Queued bundled docker state change alert for {len(docker_state_changes)} rig(s): {changed_rig_names}")
def check_offline_rigs_and_notify():
    """Offline alerts for workers silent longer than OFFLINE_THRESHOLD, and Docker start / stop alerts for the others"""
    now = time.time()
    if not any_notification_channel_enabled():
        return
    docker_channels_enabled = docker_notifications_enabled()
    has_dashboard_client = len(connected_clients) > 0
    docker_state_changes = []
    with rigs_lock, rig_offline_notifications_lock, rig_docker_state_lock:
        for rig_name in set(known_rigs):
            info = rigs.get(rig_name)
            last_update = info.get("updated", 0) if info else 0
            time_offline = now - last_update
            if time_offline > OFFLINE_THRESHOLD:
                _queue_offline_alert(rig_name, last_update, time_offline, now)
            else:
                if rig_name in rig_offline_notifications:
                    del rig_offline_notifications[rig_name]
                change = _docker_state_change(rig_name, info, time_offline, docker_channels_enabled)
                if change:
                    docker_state_changes.append(change)
    if docker_channels_enabled:
        _notify_docker_changes(docker_state_changes, now, has_dashboard_client)
def build_service_restore_cmd(states):
    import re
    cmds = []
    for k in SERVICE_KEYS:
        s = (states or {}).get(k) or {}
        unit = str(s.get("service") or "")
        if not re.fullmatch(r"[A-Za-z0-9_.@:-]+", unit):
            continue
        if s.get("enabled") == "enabled":
            cmds.append(f"systemctl enable {unit}")
        elif s.get("enabled") == "disabled":
            cmds.append(f"systemctl --no-block disable --now {unit}")
    return "; ".join(cmds)
def parse_applied_cmd(command):
    import re
    out = {"flightsheets": {}, "overclocking": None}
    if not command:
        return out
    for m in re.finditer(r"/etc/rigcontrol/rig-(cpu|gpu|aux)\.json[^\n]*<<-?\s*['\"]?(\w+)['\"]?[^\n]*\n(.*?)\n\2[ \t]*(?:\n|$)", command, re.S):
        im = re.search(r'"flightsheetID"\s*:\s*"([^"]*)"', m.group(3))
        if im and im.group(1):
            out["flightsheets"][m.group(1)] = im.group(1)
    if "gpu_apply_ocs.sh" in command:
        om = re.search(r"^[ \t]*#[ \t]*overclockingID[ \t]*[=:][ \t]*(\S+)", command, re.M)
        if om:
            out["overclocking"] = om.group(1)
    return out
def note_applied_cmd(rig_name, command):
    p = parse_applied_cmd(command)
    if not p["flightsheets"] and not p["overclocking"]:
        return False
    cur = worker_applied.setdefault(rig_name, {})
    changed = False
    for svc, i in p["flightsheets"].items():
        fs = cur.setdefault("flightsheets", {})
        if fs.get(svc) != i:
            fs[svc] = i
            changed = True
    if p["overclocking"] and cur.get("overclocking") != p["overclocking"]:
        cur["overclocking"] = p["overclocking"]
        changed = True
    return changed
def remember_service_states(rig_name, data):
    if time.time() - service_restore_sent.get(rig_name, 0) < 120:
        return
    changed = False
    found = {}
    for k in SERVICE_KEYS:
        sv = data.get(k)
        if isinstance(sv, dict) and sv.get("service") and sv.get("enabled") in ("enabled", "disabled"):
            found[k] = {"service": sv["service"], "enabled": sv["enabled"]}
    if found:
        merged = {**service_states.get(rig_name, {}), **found}
        if merged != service_states.get(rig_name):
            service_states[rig_name] = merged
            changed = True
    cur = worker_applied.get(rig_name) or {}
    fsd = dict(cur.get("flightsheets") or {})
    ov = cur.get("overclocking")
    rfs = data.get("flightsheets")
    if isinstance(rfs, dict):
        for svc in ("cpu", "gpu", "aux"):
            if rfs.get(svc):
                fsd[svc] = rfs[svc]
    if data.get("overclocking"):
        ov = data["overclocking"]
    if fsd != (cur.get("flightsheets") or {}) or ov != cur.get("overclocking"):
        worker_applied[rig_name] = {"flightsheets": fsd, "overclocking": ov}
        changed = True
    if changed:
        save_settings_soon()
async def restore_services(rig_name: str, check=None):
    await asyncio.sleep(3)
    states = service_states.setdefault(rig_name, {})
    applied = worker_applied.get(rig_name) or {}
    pend = parse_applied_cmd((pending_cmds.get(rig_name) or {}).get("command"))
    bad = {}
    if isinstance(check, dict) and "flightsheets" in check:
        rep = check.get("flightsheets") or {}
        for svc in ("cpu", "gpu", "aux"):
            exp = (applied.get("flightsheets") or {}).get(svc)
            if exp and rep.get(svc) != exp and not pend["flightsheets"].get(svc):
                bad[svc] = f"{svc} flightsheet '{exp}' was applied from the dashboard but the worker has '{rep.get(svc) or 'none'}'"
        exp = applied.get("overclocking")
        if exp and check.get("overclocking") != exp and not pend["overclocking"]:
            bad.setdefault("gpu", f"overclock profile '{exp}' was applied from the dashboard but the worker has '{check.get('overclocking') or 'none'}'")
    for svc in bad:
        key = f"{svc}_service"
        states.setdefault(key, {"service": f"miner-control_{svc}.service"})["enabled"] = "disabled"
    if bad:
        await asyncio.to_thread(save_all_settings)
    cmd = build_service_restore_cmd(states)
    if cmd:
        await mqtt_publish(f"rigcontrol/{rig_name}/cmd", sign_cmd_msg(rig_name, {"id": new_cmd_id("restore"), "command": cmd}))
        log(f"[Services] {rig_name} just booted, sent its last reported enabled / disabled services: {cmd}")
    for svc, why in bad.items():
        await push_action_notice_to_ws(f"{rig_name} booted: {why}, {svc} service disabled, apply the flightsheet again and enable the service!", persist=True)
def note_service_cmd(rig_name, command):
    import re, shlex
    states = service_states.get(rig_name)
    if not states or not command:
        return []
    def norm(u):
        return u if "." in u else u + ".service"
    changed = []
    for stmt in re.split(r"[;\n&|]+", command):
        stmt = stmt.strip()
        if not stmt or stmt.startswith("#"):
            continue
        try:
            toks = shlex.split(stmt, comments=True)
        except ValueError:
            toks = stmt.split()
        if toks and toks[0] == "sudo":
            toks = toks[1:]
            while toks and toks[0].startswith("-"):
                toks = toks[1:]
        if not toks or toks[0] != "systemctl":
            continue
        rest = [x for x in toks[1:] if not x.startswith("-")]
        if len(rest) < 2 or rest[0] not in ("enable", "disable"):
            continue
        for arg in rest[1:]:
            m = re.fullmatch(r"\$\{[A-Za-z_][A-Za-z0-9_]*:-([^}]+)\}", arg)
            unit = norm(m.group(1) if m else arg)
            for k, s in states.items():
                if norm(str(s.get("service") or "")) == unit and s.get("enabled") != rest[0] + "d":
                    s["enabled"] = rest[0] + "d"
                    changed.append(f"{unit} {rest[0]}d")
    return changed
async def resend_pending_cmd(rig_name: str):
    await asyncio.sleep(3)
    pending = pending_cmds.get(rig_name)
    if not pending:
        return
    age = time.time() - pending["sent_at"]
    if CMD_RETRY_MAX_AGE > 0 and age > CMD_RETRY_MAX_AGE:
        del pending_cmds[rig_name]
        log(f"[CMD] {rig_name} has not acknowledged its last command ({pending['id']}) and it is {int(age)}s old, not re-sent")
        return
    await mqtt_publish(f"rigcontrol/{rig_name}/cmd", sign_cmd_msg(rig_name, {"id": pending["id"], "command": pending["command"]}))
    log(f"[CMD] {rig_name} is reporting in but never acknowledged {pending['id']}, re-sent the command ({int(age)}s old)")
async def handle_watchdog_alert(data: dict, now: float):
    """Watchdog alert from a worker: queues the notification and writes the status log ( database write in a thread ).
    Runs as a background task so the MQTT handler is never held up by the database"""
    wd_rig = data.get("rig", "unknown")
    wd_algo = data.get("algo", "unknown")
    wd_reasons = data.get("reasons", "")
    wd_actions = data.get("actions") or []
    wd_source = data.get("source", "mining_watchdog")
    wd_algo_label = "Term" if wd_source == "log_watcher" else ("Rule" if wd_source == "system_watchdog" else "Algorithm")
    log(f"[WATCHDOG_ALERT] {wd_rig} '{wd_algo}': {wd_reasons} (actions={wd_actions})")
    wants_email = "ACTION_EMAIL_NOTIFY" in wd_actions
    wants_sms = "ACTION_SMS_NOTIFY" in wd_actions
    notification_queued = False
    if wants_email or wants_sms:
        enqueue_notification(
            f"watchdog_alert:{wd_rig}",
            message=f"Rig '{wd_rig}' - '{wd_algo}': {wd_reasons}",
            subject=f"RigControl Watchdog Alert - {wd_rig}",
            email=wants_email,
            sms_primary=wants_sms,
            sms_secondary=wants_sms,
            sms_primary_number=notification_settings.get("sms_primary_number"),
            sms_secondary_number=notification_settings.get("sms_secondary_number"),
        )
        notification_queued = True
    sl_title = f"{wd_rig}: {wd_algo}"
    sl_details_lines = [
        f"Rig: {wd_rig}",
        f"{wd_algo_label}: {wd_algo}",
        f"Reasons: {wd_reasons or '(none given)'}",
        f"Actions requested: {', '.join(wd_actions) if wd_actions else '(none)'}",
        f"Time: {time.strftime('%Y-%m-%d %H:%M:%S', time.gmtime(now))} UTC",
    ]
    if notification_queued:
        sl_details_lines.append("Notification: queued (see server log for send result)")
    sl_details = "\n".join(sl_details_lines)
    sl_event_id = await asyncio.to_thread(
        local_status_log_db.insert_event,
        rig=wd_rig, algo=wd_algo, title=sl_title,
        details=sl_details, reasons=wd_reasons, actions=wd_actions,
    )
    if sl_event_id is not None:
        sl_event = {
            "id": sl_event_id,
            "rig": wd_rig,
            "algo": wd_algo,
            "title": sl_title,
            "created_at": time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(now)),
        }
        await push_status_log_event_to_ws(sl_event)
MQTT_IGNORED_SUFFIXES = ("/cmd", "/check", "/server", "/stats_request")
def handle_cmd_ack(data: dict, now: float):
    """A worker confirms it received a command ( stage received ) or finished a step of it"""
    rig = data.get("rig")
    stage = data.get("stage") or "received?"
    acked = pending_cmds.get(rig)
    if acked and acked["id"] == data.get("id"):
        del pending_cmds[rig]
    log(f"[CMD_ACK] {rig} id={data.get('id')} stage={stage}")
    if data.get("stage") == "received":
        executing_cmds[rig] = {
            "id": data.get("id"),
            "command": ((acked or {}).get("command") or "").strip().splitlines()[0][:80] if acked and (acked.get("command") or "").strip() else "",
            "received_at": now,
        }
def handle_cmd_response(data: dict):
    """The result of a command: forgets it as pending / running and shows it on the dashboards"""
    rig = data.get("rig")
    log(f"[CMD_RESPONSE] {rig} id={data.get('id')}")
    if str(data.get("id", "")).startswith("restore-"):
        log(f"[Services] {rig} service restore finished, returncode={data.get('returncode')}")
        return
    watcher = cmd_response_watchers.get(str(data.get("id")))
    if watcher:
        try:
            watcher(data)
        except Exception as e:
            log(f"[CMD_RESPONSE] watcher failed: {e}")
    pending = pending_cmds.get(rig)
    if pending and pending["id"] == data.get("id"):
        del pending_cmds[rig]
    running = executing_cmds.get(rig)
    if running and running["id"] == data.get("id"):
        del executing_cmds[rig]
    spawn_bg(push_cmd_response_to_ws(data))
def record_rig_report(rig_name: str, data: dict, now: float) -> bool:
    """Stores a telemetry or check report as the worker's current state, returns True when it was offline before"""
    with known_rigs_lock:
        known_rigs.add(rig_name)
    with rigs_lock, rig_offline_notifications_lock:
        was_offline = rigs.get(rig_name, {}).get("online", True) == False
        if data.get("type") == "check":
            existing = rigs.get(rig_name, {})
            existing_data = existing.get("data", data)
            merged_data = {
                **existing_data,
                "docker": data.get("docker", existing_data.get("docker")),
            }
            rigs[rig_name] = {
                **existing,
                "timestamp": int(now),
                "updated": now,
                "online": True,
                "data": merged_data,
            }
        else:
            rigs[rig_name] = {
                "timestamp": int(now),
                "updated": now,
                "telemetry_updated": now,
                "online": True,
                "data": data,
            }
        if was_offline:
            log(f"[Online] {rig_name} came back online")
            if rig_name in rig_offline_notifications:
                del rig_offline_notifications[rig_name]
    return was_offline
def follow_up_pending_cmds(rig_name: str, now: float, was_offline: bool):
    """A worker reported in: warns about a command that never reported a result, re-sends one that was never acknowledged"""
    running = executing_cmds.get(rig_name)
    if running and CMD_EXEC_WARN_AFTER > 0 and now - running["received_at"] > CMD_EXEC_WARN_AFTER:
        del executing_cmds[rig_name]
        what = f" ({running['command']})" if running.get("command") else ""
        log(f"[CMD] {rig_name} received {running['id']} but sent no result after {int(now - running['received_at'])}s")
        spawn_bg(push_action_notice_to_ws(f"{rig_name} received a command{what} but never reported a result, the agent may have restarted while it ran"))
    pending = pending_cmds.get(rig_name)
    if pending and (was_offline or now - pending["last_try"] >= CMD_ACK_TIMEOUT):
        pending["last_try"] = now
        spawn_bg(resend_pending_cmd(rig_name))
async def handle_rig_report(data: dict, now: float):
    """Telemetry or a light check from a worker"""
    rig_name = data.get("rig")
    if not rig_name or rig_name == "all":
        return
    was_offline = record_rig_report(rig_name, data, now)
    if data.get("type") != "check" and record_miner_versions(rig_name, data):
        spawn_bg(save_all_settings_async())
        spawn_bg(push_miner_updates_if_changed())
    follow_up_pending_cmds(rig_name, now, was_offline)
    if data.get("type") == "check":
        up = data.get("uptime")
        if SERVICE_RESTORE and isinstance(up, (int, float)) and up < SERVICE_RESTORE_MAX_UPTIME:
            boot = now - up
            if abs(boot - service_restore_boot.get(rig_name, -1e9)) > 120:
                service_restore_boot[rig_name] = boot
                service_restore_sent[rig_name] = time.time()
                spawn_bg(restore_services(rig_name, data))
    else:
        remember_service_states(rig_name, data)
    if connected_clients:
        request_broadcast()
async def handle_mqtt_message(topic: str, payload: bytes):
    """Handles an incoming MQTT message on the main asyncio event loop, one small handler per kind of message.
    Nothing in here waits on a database, a file or a dashboard, slow work is started as a background task"""
    if topic.endswith(MQTT_IGNORED_SUFFIXES):
        return
    try:
        data = json.loads(payload.decode("utf-8"))
        now = time.time()
        if topic.endswith("/cmd_ack") or topic.endswith("/cmd_response"):
            topic_rig = topic.split("/")[-2] if topic.count("/") >= 2 else None
            if data.get("rig") != topic_rig:
                log(f"[MQTT] ignored {topic.rsplit('/', 1)[-1]}: payload rig '{data.get('rig')}' does not match topic rig '{topic_rig}'")
                return
        if topic.endswith("/cmd_ack"):
            handle_cmd_ack(data, now)
        elif topic.endswith("/cmd_response"):
            handle_cmd_response(data)
        elif topic.endswith("/stats_response"):
            log(f"[STATS_RESPONSE] {data.get('rig')} id={data.get('id')} count={data.get('count')}")
            await handle_stats_response_chunk(data)
        elif topic.endswith("/watchdog_alert"):
            spawn_bg(handle_watchdog_alert(data, now))
        elif topic.endswith("/watchdog_log"):
            topic_rig = topic.split("/")[-2] if topic.count("/") >= 2 else None
            text = data.get("text")
            if data.get("rig") == topic_rig and isinstance(text, str) and text:
                spawn_bg(push_action_notice_to_ws(f"{topic_rig}: {text[:400]}", fail=True))
        else:
            await handle_rig_report(data, now)
    except json.JSONDecodeError:
        log(f"[MQTT] Invalid JSON in message from {topic}")
    except Exception as e:
        log(f"[MQTT] Error processing message: {e}")
def no_data_rig_data(rig_name: str, last_update: float) -> dict:
    return {
        "rig": rig_name,
        "no_data": True,
        "last_seen": last_update,
        "last_seen_formatted": time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(last_update)),
    }
def build_current_snapshot():
    # while a dashboard is open a worker that missed a refresh is pushed without its old values ( only what was
    # reported lately is sent, a lightweight check report does not count ), the stored data and the online / offline
    # state are not touched
    max_age = BROADCAST_INTERVAL + WS_PUSH_MIN_INTERVAL + 1.0 if dashboard_since > 0 else 0
    with rigs_lock:
        snapshot = {}
        now_ts = time.time()
        for rig_name, info in rigs.items():
            info_copy = info.copy()
            if "data" in info_copy:
                info_copy["data"] = info_copy["data"].copy()
                last_update = info_copy.get("updated", 0)
                if max_age and info_copy.get("online", True) and now_ts - info_copy.get("telemetry_updated", 0) > max_age:
                    info_copy["data"] = no_data_rig_data(rig_name, last_update)
            snapshot[rig_name] = info_copy
        with known_rigs_lock:
            for rig_name in known_rigs:
                if rig_name not in snapshot:
                    now = time.time()
                    snapshot[rig_name] = {
                        "timestamp": int(now),
                        "updated": now - OFFLINE_THRESHOLD - 1,
                        "online": False,
                        "data": {
                            "rig": rig_name,
                            "offline": True,
                            "last_seen": now - OFFLINE_THRESHOLD - 1,
                            "last_seen_formatted": time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(now - OFFLINE_THRESHOLD - 1))
                        },
                    }
    return snapshot
async def mqtt_publish(topic: str, payload: dict):
    if _mqtt_client_ref is None:
        log(f"[MQTT] Publish skipped (not connected yet): {topic}")
        return
    try:
        await asyncio.wait_for(_mqtt_client_ref.publish(topic, json.dumps(payload), qos=0), MQTT_PUBLISH_TIMEOUT)
    except asyncio.TimeoutError:
        log(f"[MQTT] Publish timed out after {MQTT_PUBLISH_TIMEOUT}s: {topic}")
    except Exception as e:
        log(f"[MQTT] Publish error: {e}")
async def mqtt_loop():
    """Async MQTT client task on the main event loop; auto-reconnects with a 3s backoff on error"""
    global _mqtt_client_ref
    log(f"[MQTT] Mode={MQTT_MODE} Connecting to {MQTT_BROKER}:{MQTT_PORT} ...")
    tls_params = None
    tls_insecure = False
    if MQTT_MODE == "aws":
        tls_params = aiomqtt.TLSParameters(
            ca_certs=MQTT_CA,
            certfile=MQTT_CERT,
            keyfile=MQTT_KEY,
        )
    elif MQTT_TLS:
        import ssl
        tls_params = aiomqtt.TLSParameters(
            ca_certs=MQTT_CA_FILE or None,
            certfile=MQTT_CLIENT_CERT or None,
            keyfile=MQTT_CLIENT_KEY or None,
            cert_reqs=ssl.CERT_NONE if MQTT_TLS_INSECURE else ssl.CERT_REQUIRED,
        )
        tls_insecure = MQTT_TLS_INSECURE
        log(f"[MQTT] TLS enabled (ca={MQTT_CA_FILE or 'system'}, verify={'off' if tls_insecure else 'on'})")
    keepalive = 30 if MQTT_MODE == "aws" else 60
    while not mqtt_stop.is_set():
        try:
            async with aiomqtt.Client(
                hostname=MQTT_BROKER,
                port=MQTT_PORT,
                identifier=f"rigcontrol-dashboard-{os.getpid()}",
                username=MQTT_USER if MQTT_MODE in ("local", "pi") else None,
                password=MQTT_PASS if MQTT_MODE in ("local", "pi") else None,
                tls_params=tls_params,
                tls_insecure=tls_insecure,
                keepalive=keepalive,
            ) as client:
                _mqtt_client_ref = client
                log(f"[MQTT] Connected to {MQTT_BROKER}:{MQTT_PORT}")
                await client.subscribe(MQTT_TOPIC_FILTER, qos=0)
                log(f"[MQTT] Subscribed to {MQTT_TOPIC_FILTER}")
                async for message in client.messages:
                    await handle_mqtt_message(str(message.topic), message.payload)
        except asyncio.CancelledError:
            _mqtt_client_ref = None
            raise
        except aiomqtt.MqttError as e:
            _mqtt_client_ref = None
            log(f"[MQTT] Connection error: {e} \u2014 retrying in 3s")
            await asyncio.sleep(3)
        except Exception as e:
            _mqtt_client_ref = None
            log(f"[MQTT] Unexpected error: {e} \u2014 retrying in 3s")
            await asyncio.sleep(3)
    _mqtt_client_ref = None
    log("[MQTT] Loop stopped")
_bg_tasks: set = set()
def _bg_done(task):
    _bg_tasks.discard(task)
    if not task.cancelled() and task.exception() is not None:
        log(f"[Background] task failed: {task.exception()!r}")
def spawn_bg(coro):
    """Runs a coroutine as a background task (keeps a reference so it is not garbage collected, logs a failure)"""
    task = asyncio.create_task(coro)
    _bg_tasks.add(task)
    task.add_done_callback(_bg_done)
    return task
STATS_DEFAULT_POINTS = 4000
STATS_MAX_POINTS = 10000
WS_SEND_TIMEOUT = 5.0
WS_SEND_MIN_BYTES_PER_SECOND = 1_000_000
async def _ws_send_one(ws, text):
    try:
        await asyncio.wait_for(ws.send_text(text), WS_SEND_TIMEOUT + len(text) / WS_SEND_MIN_BYTES_PER_SECOND)
        return None
    except asyncio.TimeoutError:
        return "send timed out"
    except Exception as e:
        return str(e) or type(e).__name__
async def ws_send_all(message: dict, big: bool = False) -> int:
    """Sends one message to every dashboard at the same time, the clients lock is only held to copy the list.
    A client that errors or does not take the message within WS_SEND_TIMEOUT seconds is dropped, so one stuck
    browser can not hold up the others, the MQTT handler or new connections. The time allowed grows with the size
    of the message ( a client has to take at least 1 MB a second ), big = True builds the text in a thread ( stats history
    can be hundreds of MB ). Returns how many clients got it"""
    async with clients_lock:
        clients = list(connected_clients)
    if not clients:
        return 0
    if big:
        text = await asyncio.to_thread(json.dumps, message, separators=(",", ":"), ensure_ascii=False)
    else:
        text = json.dumps(message, separators=(",", ":"), ensure_ascii=False)
    results = await asyncio.gather(*(_ws_send_one(ws, text) for ws in clients))
    dead = [(ws, why) for ws, why in zip(clients, results) if why]
    if dead:
        async with clients_lock:
            for ws, _why in dead:
                if ws in connected_clients:
                    connected_clients.remove(ws)
        for ws, why in dead:
            log(f"[WS] Dropped a client: {why}")
            if why == "send timed out":
                spawn_bg(_close_ws_quietly(ws))
    return len(clients) - len(dead)
async def _close_ws_quietly(ws):
    try:
        await ws.close()
    except Exception:
        pass
async def push_action_notice_to_ws(text: str, persist: bool = False, fail: bool = False):
    ts = time.time()
    if persist:
        action_notices.append({"text": text, "ts": ts})
        del action_notices[:-20]
        log(f"[Notice] {text}")
        await save_all_settings_async()
    await ws_send_all({"action_notice": text, "ts": ts, "fail": True} if fail else {"action_notice": text, "ts": ts})
MINER_BUILTIN_REPOS = {
    "xmrig": "xmrig/xmrig", "bzminer": "bzminer/bzminer", "wildrig-multi": "andru-kun/wildrig-multi", "wildrig-ng": "andru-kun/wildrig-ng",
    "srbminer": "doktor83/SRBMiner-Multi", "srbminer-multi": "doktor83/SRBMiner-Multi", "srbminer-gpu": "doktor83/SRBMiner-Multi",
    "srbminer-cpu": "doktor83/SRBMiner-Multi", "srbminer-multi-cpu": "doktor83/SRBMiner-Multi", "rigel": "rigelminer/rigel",
    "lolminer": "Lolliedieb/lolMiner-releases", "onezerominer": "OneZeroMiner/OneZeroMiner", "gminer": "develsoftware/GMinerRelease",
    "teamredminer": "todxx/teamredminer", "trex": "trexminer/T-Rex", "t-rex": "trexminer/T-Rex",
}
MINER_BUILTIN_STRIP_V = {"xmrig", "onezerominer", "teamredminer"}
_miner_check_running = False
def miner_repo_for(name, d):
    """( repo, strip_v ) of a known miner template: its GitHub release install_url, or the built-in table, else None"""
    m = re.match(r"^https://github\.com/([^/]+/[^/]+)/releases/download/", str((d or {}).get("install_url") or ""))
    if m:
        return m.group(1), "v%VERSION%" in str(d.get("install_url"))
    if name in MINER_BUILTIN_REPOS:
        return MINER_BUILTIN_REPOS[name], name in MINER_BUILTIN_STRIP_V
    return None
def _github_json(url):
    import urllib.request, urllib.error
    hdr = {"Accept": "application/vnd.github+json", "User-Agent": "rigcontrol-miner-version-check"}
    token = str(miner_version_check.get("github_token") or "").strip() or os.environ.get("GITHUB_TOKEN", "").strip()
    if token:
        hdr["Authorization"] = "Bearer " + token
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers=hdr), timeout=20) as r:
            return json.loads(r.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return None
        raise RuntimeError(f"HTTP {e.code}" + (" ( GitHub rate limit )" if e.code == 403 else ""))
def github_latest_tag(repo):
    j = _github_json(f"https://api.github.com/repos/{repo}/releases/latest")
    if isinstance(j, dict) and j.get("tag_name"):
        return j["tag_name"]
    rel = _github_json(f"https://api.github.com/repos/{repo}/releases?per_page=10") or []
    for r in rel:
        if not r.get("draft") and r.get("tag_name"):
            return r["tag_name"]
    return None
def github_latest_tag_with_asset(repo, asset_tpl, preferred=""):
    """Newest release tag ( of the last 10 ) that has the file the install link names ( %VERSION% in the name replaced by that release ), for miners
    whose Windows build is released later than the Linux one. preferred = the tag tried first ( the latest ). "" when none has it"""
    from urllib.parse import unquote
    rel = _github_json(f"https://api.github.com/repos/{repo}/releases?per_page=10") or []
    tags = [r for r in rel if isinstance(r, dict) and not r.get("draft") and r.get("tag_name")]
    tags.sort(key=lambda r: 0 if norm_ver(r["tag_name"]) == norm_ver(preferred) else 1)
    for r in tags:
        want = fill_version(unquote(asset_tpl), norm_ver(r["tag_name"]))
        if any(isinstance(a, dict) and a.get("name") == want for a in (r.get("assets") or [])):
            return r["tag_name"]
    return ""
def _miner_skip() -> set:
    """The miners left out of the check ( "Miners to update:" unticked ); with "only check running miners" the list is not used"""
    if miner_version_check.get("running_only"):
        return set()
    return set(str(x) for x in (miner_version_check.get("skip_miners") or []))
def _latest_versions() -> dict:
    """The latest releases found by the version check, without the miners left out of the check and the auto update ( Miner Versions tab )"""
    skip = _miner_skip()
    return {k: v for k, v in (miner_version_check.get("latest") or {}).items() if k not in skip}
def _known_miners():
    with open(_miners_file_path(), "r", encoding="utf-8") as f:
        known = json.load(f)
    return known if isinstance(known, dict) else {}
def fill_version(tpl, ver):
    """%VERSION% of an install link ( or checksum link ) of a miner template; %VERSION_DASH% = 3-9-5 and %VERSION_UNDERSCORE% = 3_9_5 for the miners that name their files that way"""
    ver = str(ver)
    return str(tpl).replace("%VERSION_DASH%", ver.replace(".", "-")).replace("%VERSION_UNDERSCORE%", ver.replace(".", "_")).replace("%VERSION%", ver)
MINER_KEY_ALIASES = {"wildrig": "wildrig-multi"}
MINER_NO_VERSION = {"", "unknown", "n/a", "na", "none", "-", "null"}
def miner_template_name(key):
    """Template name of a telemetry key ( miner_wildrig_ng -> wildrig-ng ), None for miners that cannot be checked"""
    k = key[6:] if key.startswith("miner_") else key
    if k.startswith("custom_log") or k == "rabid_miner_cpu":
        return None
    k = k.replace("_", "-")
    return MINER_KEY_ALIASES.get(k, k)
def norm_ver(v):
    return re.sub(r"^[vV]", "", str(v or "").strip())
def ver_tuple(v):
    p = re.findall(r"\d+", norm_ver(v))
    return tuple(int(x) for x in p) if p else None
def rig_excluded(rig):
    """Workers set to Exclude from totals are skipped by the miner version check"""
    with rigs_lock:
        d = (rigs.get(rig) or {}).get("data")
    return bool(isinstance(d, dict) and d.get("exclude_from_totals"))
def record_miner_versions(rig, data):
    """Keeps the miner version each worker reports, while a dashboard is open or full refresh is on ( the workers then send full telemetry ). True when something changed"""
    if (dashboard_since <= 0 and not server_flags["full_refresh"] and time.time() > version_refresh_until) or not isinstance(data, dict) or data.get("exclude_from_totals"):
        return False
    seen = miner_version_check.setdefault("seen", {})
    changed = False
    now_running = set()
    for key, val in data.items():
        if not key.startswith("miner_") or not isinstance(val, dict):
            continue
        name = miner_template_name(key)
        ver = norm_ver(val.get("miner_version"))
        if not name or ver.lower() in MINER_NO_VERSION:
            continue
        now_running.add(name)
        mine = seen.setdefault(name, {})
        if mine.get(rig) != ver:
            mine[rig] = ver
            changed = True
    for name, per in list(seen.items()):
        if isinstance(per, dict) and rig in per and name not in now_running:
            del per[rig]
            changed = True
    return changed
def miner_lookup_latest(known, names):
    """Blocking, run in a thread: latest GitHub release of the miners the workers use. Returns ( {name: version}, failed names )"""
    latest, failed, cache = {}, [], {}
    for name in names:
        d = known.get(name)
        info = miner_repo_for(name, d if isinstance(d, dict) else {})
        if not info:
            continue
        repo, strip_v = info
        if repo not in cache:
            try:
                cache[repo] = github_latest_tag(repo)
            except Exception as e:
                cache[repo] = None
                log(f"[MinerVersions] {repo}: {e}")
        tag = cache[repo]
        if not tag:
            failed.append(name)
            continue
        latest[name] = norm_ver(tag)
    return latest, failed
def miner_updates_list():
    """Workers running an older version than the latest release of their miner, from what the workers reported ( the template version is not used ).
    It clears itself once a worker reports the new version"""
    with known_rigs_lock:
        rig_names = set(known_rigs)
    try:
        known = _known_miners()
    except Exception:
        known = {}
    out = []
    latest = _latest_versions()
    for name, per_rig in sorted((miner_version_check.get("seen") or {}).items()):
        lat = latest.get(name)
        if not lat or not isinstance(per_rig, dict):
            continue
        lt = ver_tuple(lat)
        workers = []
        for rig, ver in sorted(per_rig.items()):
            if rig not in rig_names or rig_excluded(rig):
                continue
            vt = ver_tuple(ver)
            behind = (vt < lt) if (vt and lt) else (norm_ver(ver) != norm_ver(lat))
            if behind:
                workers.append({"rig": rig, "current": ver})
        if workers:
            info = miner_repo_for(name, known.get(name) if isinstance(known.get(name), dict) else {})
            out.append({"name": name, "latest": lat, "repo": info[0] if info else name, "workers": workers})
    return out
def miner_updates_shown(ups):
    """One entry per download: miners that share a release ( the srbminer ones ) are listed once, their workers joined"""
    by, out = {}, []
    for u in ups:
        key = (u.get("repo"), u["latest"])
        if key in by:
            have = {w["rig"] for w in by[key]["workers"]}
            by[key]["workers"] += [w for w in u["workers"] if w["rig"] not in have]
        else:
            by[key] = {"name": u["name"], "latest": u["latest"], "workers": list(u["workers"])}
            out.append(by[key])
    return out
def miner_templates_behind():
    """Templates are no longer compared on their own: with the auto miner update on they are updated right after each check"""
    return []
def miner_check_report():
    """One line per worker for Check now: up to date, newer available, or why it could not be compared"""
    if not miner_version_check.get("enabled"):
        return []
    with known_rigs_lock:
        rig_names = sorted(known_rigs)
    latest = _latest_versions()
    _skip = _miner_skip()
    seen = {n: v for n, v in (miner_version_check.get("seen") or {}).items() if n not in _skip}   # miners left out in "Miners to update" are not reported
    out = []
    for rig in rig_names:
        if rig_excluded(rig):
            continue
        found = False
        ctag = " - [container]" if container_miner_restart_names(rig) else ""   # the worker mines from docker containers
        for name in sorted(seen):
            ver = (seen[name] or {}).get(rig)
            if not ver:
                continue
            found = True
            lat = latest.get(name)
            if not lat:
                out.append({"rig": rig, "miner": name, "current": ver, "state": "unknown", "text": f"{rig}: {name} {ver}, could not check the latest version{ctag}"})
                continue
            vt, lt = ver_tuple(ver), ver_tuple(lat)
            behind = (vt < lt) if (vt and lt) else (norm_ver(ver) != norm_ver(lat))
            if behind:
                out.append({"rig": rig, "miner": name, "current": ver, "latest": lat, "state": "behind", "text": f"{rig}: {name} {ver} -> {lat} available{ctag}"})
            else:
                out.append({"rig": rig, "miner": name, "current": ver, "latest": lat, "state": "ok", "text": f"{rig}: {name} up to date ( {ver} ){ctag}"})
        if not found:
            out.append({"rig": rig, "state": "none", "text": f"{rig}: no miner running"})
    return out
def miner_updates_payload():
    return {"updates": miner_updates_shown(miner_updates_list()) if miner_version_check.get("enabled") else [], "workers_enabled": bool(miner_version_check.get("enabled")), "templates_checked": False, "templates": miner_templates_behind(), "checked": miner_version_check.get("checked") or 0,
            "failed": miner_version_check.get("failed") or 0}
def template_version_updates(names):
    """Templates of the checked miners whose version differs from the latest release ( for the automatic template update )"""
    try:
        known = _known_miners()
    except Exception:
        return []
    latest = _latest_versions()
    out = []
    for name in sorted(names):
        d = known.get(name)
        if name in latest and isinstance(d, dict) and str(d.get("version") or "") != latest[name]:
            out.append({"name": name, "current": str(d.get("version") or ""), "latest": latest[name]})
    return out
def miner_updates_shown_templates(tups):
    seen, out = set(), []
    for u in tups:
        key = (miner_repo_for(u["name"], {}) or (u["name"],))[0], u["latest"]
        if key not in seen:
            seen.add(key)
            out.append(u)
    return out
def apply_miner_template_versions(ups):
    """Blocking, run in a thread: writes the new versions into miners.json ( backup next to it first ), same 4 space layout the Miners tab saves"""
    path = _miners_file_path()
    with open(path, "r", encoding="utf-8") as f:
        text = f.read()
    cfg = json.loads(text)
    known = cfg
    changed = 0
    for u in ups:
        d = known.get(u["name"])
        if isinstance(d, dict) and str(d.get("version") or "") != u["latest"]:
            d["version"] = u["latest"]
            changed += 1
    if changed:
        write_text_atomic(path.with_name(path.name + ".bak-versions"), text)
        write_text_atomic(path, json.dumps(cfg, indent=4, ensure_ascii=False) + "\n")
    return changed
async def push_miner_updates():
    await ws_send_all({"miner_updates": miner_updates_payload()})
_miner_updates_last_push = ""
async def push_miner_updates_if_changed():
    """A worker reported a new miner version: tells the open dashboards when the list of outdated workers is not what they were last sent"""
    global _miner_updates_last_push
    try:
        key = json.dumps(miner_updates_payload(), sort_keys=True, default=str)
    except Exception:
        return
    if key != _miner_updates_last_push:
        _miner_updates_last_push = key
        await push_miner_updates()
async def refresh_workers_for_versions(timeout: float = 40.0) -> None:
    """Offline ping mode ( no dashboard open, Full refresh off ): the workers only send light checks, so the miner versions would be stale.
    Asks all workers for full telemetry and waits until every online worker replied ( or timeout ) before the version check uses them"""
    global version_refresh_until
    if dashboard_since > 0 or server_flags["full_refresh"]:
        return
    start = time.time()
    version_refresh_until = start + timeout + 10
    with rigs_lock:
        waiting = {n for n, r in rigs.items() if r.get("online", True) is not False}
    await mqtt_publish(CMD_ALL_TOPIC, sign_cmd_msg("all", {"id": new_cmd_id("refresh"), "command": "refresh", "source": "version_check", "visible_groups": get_effective_visible_groups()}))
    log(f"[MinerVersions] Full refresh requested from {len(waiting)} worker(s) for the version check")
    while time.time() - start < timeout:
        with rigs_lock:
            waiting = {n for n in waiting if float((rigs.get(n) or {}).get("telemetry_updated") or 0) < start}
        if not waiting:
            break
        await asyncio.sleep(1)
    version_refresh_until = 0.0
    if waiting:
        await push_action_notice_to_ws(f"Miner version check: {len(waiting)} worker(s) did not send their miner versions in time ( {', '.join(sorted(waiting))} )", fail=True)
async def check_miner_versions():
    """One check now: looks up the latest releases ( thread ), keeps them, tells the dashboards"""
    global _miner_check_running
    if _miner_check_running:
        return
    _miner_check_running = True
    try:
        miner_version_check["last_run_date"] = datetime.now().strftime("%Y-%m-%d")
        await refresh_workers_for_versions()
        known = await asyncio.to_thread(_known_miners)
        names = {n for n, per in (miner_version_check.get("seen") or {}).items() if per} if miner_version_check.get("enabled") else set()
        if (worker_mirror.get("auto_miners") or worker_mirror.get("auto_workers")) and not miner_version_check.get("running_only"):
            names |= {n for n, d in known.items() if isinstance(d, dict)}   # auto miner update on: every miner of miners.json is looked up and its template version raised before the cache sync
        _skip = _miner_skip()
        names = sorted(n for n in names if n not in _skip)   # the miners left out in the Miner Versions tab are not looked up
        latest, failed = await asyncio.to_thread(miner_lookup_latest, known, names)
        miner_version_check["latest"].update(latest)
        miner_version_check["failed"] = len(failed)
        miner_version_check["checked"] = time.time()
        await save_all_settings_async()
        ups = miner_updates_shown(miner_updates_list())
        auto_note = ""
        tups = template_version_updates(latest.keys()) if (worker_mirror.get("auto_miners") or worker_mirror.get("auto_workers")) else []   # auto miner update on: the templates of the miners found are updated first
        if tups:
            try:
                n = await asyncio.to_thread(apply_miner_template_versions, tups)
                auto_note = f", {n} template version(s) updated automatically ( backup: miners.json.bak-versions )"
                await push_action_notice_to_ws("Miner template versions updated automatically: " + ", ".join(f"{u['name']} {u['current'] or '-'} -> {u['latest']}" for u in miner_updates_shown_templates(tups)), persist=True)
            except Exception as e:
                auto_note = f", automatic template update failed: {e}"
        log(f"[MinerVersions] Checked {len(latest) + len(failed)} miner(s) in use: {len(ups)} with workers behind"
            + (f", {len(failed)} could not be checked ( {', '.join(failed)} )" if failed else "")
            + (": " + ", ".join(f"{u['name']} {u['latest']} ( {', '.join(w['rig'] + ' ' + w['current'] for w in u['workers'])} )" for u in ups) if ups else "") + auto_note)
        await push_miner_updates()
        _am, _aw = bool(worker_mirror.get("auto_miners")), bool(worker_mirror.get("auto_workers"))
        await push_action_notice_to_ws("Miner version check done. Auto update of the server cache: " + ("on" if _am else "off") + ", auto update of the workers: " + ("on" if _aw else "off"))
        if _am:
            _ok, _bad = await mirror_sync_miners_run()
            if _bad < 0:
                await push_action_notice_to_ws("Auto update of the server cache skipped: a miner sync is already running", fail=True)
        if _aw:
            await mirror_push_miners_auto()
    except Exception as e:
        log(f"[MinerVersions] Check failed: {e}")
    finally:
        _miner_check_running = False
def _parse_hhmm(s):
    m = re.match(r"^([01]\d|2[0-3]):([0-5]\d)$", str(s or ""))
    return (int(m.group(1)), int(m.group(2))) if m else (0, 0)
async def miner_version_loop():
    """Once a day at the set time ( the server's local time ), also right away when today's check was missed ( server was off )"""
    log("[MinerVersions] Loop started")
    await asyncio.sleep(30)
    while True:
        try:
            if miner_version_check.get("enabled"):
                now = datetime.now()
                if (miner_version_check.get("last_run_date") != now.strftime("%Y-%m-%d")
                        and (now.hour, now.minute) >= _parse_hhmm(miner_version_check.get("time"))):
                    await check_miner_versions()
        except asyncio.CancelledError:
            raise
        except Exception as e:
            log(f"[MinerVersions] Loop error: {e}")
        await asyncio.sleep(60)
def _coin_power_clean(src):
    """cpu_watts ( CPU model text -> watts ), cpu_default_watts, kwh_price_usd from a dict, bad values raise ValueError"""
    out = {}
    if "cpu_watts" in src:
        w = src.get("cpu_watts")
        if not isinstance(w, dict):
            raise ValueError("cpu_watts must be an object ( CPU model text: watts )")
        clean = {}
        for k, v in w.items():
            if not str(k).strip() or isinstance(v, bool) or not isinstance(v, (int, float)) or not 0 <= v <= 5000:
                raise ValueError(f"cpu_watts: '{k}' needs a number of watts ( 0 - 5000 )")
            clean[str(k).strip()] = v
        out["cpu_watts"] = clean
    if "cpu_busy_scope" in src:
        if src.get("cpu_busy_scope") not in ("rentals", "all"):
            raise ValueError("cpu_busy_scope must be rentals or all")
        out["cpu_busy_scope"] = src["cpu_busy_scope"]
    for key, hi in (("cpu_default_watts", 5000), ("cpu_idle_watts", 5000), ("kwh_price_usd", 100)):
        if key in src:
            v = src.get(key)
            if v in (None, ""):
                v = 85 if key == "cpu_idle_watts" else 0
            if isinstance(v, bool) or not isinstance(v, (int, float)) or not 0 <= v <= hi:
                raise ValueError(f"{key} must be a number 0 - {hi}")
            out[key] = v
    return out
def _coins_file_path():
    return STATIC_DIR / "config" / "coins.json"
def read_coins_file():
    """( coins, error ): static/config/coins.json is the only place the coin definitions live, coins is None when it can not be used"""
    path = _coins_file_path()
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        validate_coin_profit_coins(data)
        return data, ""
    except FileNotFoundError:
        return None, f"{path} not found"
    except (OSError, ValueError) as e:
        return None, str(e)
def write_coins_file(coins):
    write_text_atomic(_coins_file_path(), json.dumps(coins, indent=4, ensure_ascii=False) + "\n")
def load_coin_profit_coins():
    """Loads the coins from coins.json. Coins an older version saved in rigcontrol_config.json are moved into the file once ( the repo's
    values fill the keys that were empty, coins that are only in the repo are added ) and are no longer kept in the config"""
    global coins_legacy_from_config, coins_in_config
    file_coins, err = read_coins_file()
    legacy, coins_legacy_from_config = coins_legacy_from_config, None
    if legacy:
        try:
            validate_coin_profit_coins(legacy)
        except ValueError as e:
            log(f"[CoinProfit] Coins saved in the config ignored: {e}")
            legacy = None
    if legacy:
        merged = json.loads(json.dumps(legacy))
        for sym, fc in (file_coins or {}).items():
            if sym not in merged:
                merged[sym] = fc
                continue
            if not isinstance(fc, dict) or not isinstance(merged[sym], dict):
                continue
            for k, v in fc.items():
                if merged[sym].get(k) is None:
                    merged[sym][k] = v
        try:
            write_coins_file(merged)
            coins_in_config = False
            log(f"[CoinProfit] Moved {len(merged)} coin(s) from rigcontrol_config.json to {_coins_file_path()}")
            coin_profit["coins"] = merged
            save_all_settings()
        except OSError as e:
            coins_in_config = True
            log(f"[CoinProfit] Could not write coins.json ( {e} ), the coins stay in rigcontrol_config.json")
        coin_profit["coins"] = merged
    elif file_coins is not None:
        coin_profit["coins"] = file_coins
    else:
        coin_profit["coins"] = {}
        log(f"[CoinProfit] No coins loaded: {err}")
def _profit_file_path():
    return STATIC_DIR / "config" / "profitability.json"
PROFIT_ID_RE = re.compile(r"^[a-z0-9_-]{1,24}$")
def profit_sub_tabs():
    """The sub tabs of the Profitability tab from static/config/profitability.json ( a bad entry is left out and logged ), read on every request"""
    try:
        data = json.loads(_profit_file_path().read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        log(f"[Profitability] profitability.json not usable: {e}")
        return []
    out, seen = [], set()
    raw = list(data.get("sub_tabs") or []) if isinstance(data, dict) and isinstance(data.get("sub_tabs"), list) else []
    for src in (data.get("sources") if isinstance(data, dict) and isinstance(data.get("sources"), list) else []):
        tabs = src.get("tabs") if isinstance(src, dict) else None
        if not isinstance(tabs, list) or not tabs:
            log(f"[Profitability] source '{src.get('id') if isinstance(src, dict) else src}' ignored: no tabs list")
            continue
        inherit = {k: v for k, v in src.items() if k not in ("tabs", "id", "label")}
        gname = str(src.get("label") or src.get("id") or "")
        owner = None
        for tb in tabs:
            if not isinstance(tb, dict):
                raw.append(tb)
                continue
            m = dict(inherit)
            m.update(tb)
            m["group"] = gname
            if owner is None:
                owner = str(tb.get("id") or "")
            elif "shares" not in tb and owner:
                m["shares"] = owner
            raw.append(m)
    for t in raw:
        try:
            if not isinstance(t, dict):
                raise ValueError("not an object")
            sid = str(t.get("id") or "")
            if not PROFIT_ID_RE.match(sid) or sid in seen:
                raise ValueError("id must be 1-24 lower case letters, digits, - or _ and unique")
            url = str(t.get("api_url") or "")
            if not url.startswith("https://") or not _coin_url_ok(url):
                raise ValueError("api_url must be a public https address")
            kp = str(t.get("key_param") or "apiKey")
            if not re.match(r"^[A-Za-z0-9_.-]{1,40}$", kp):
                raise ValueError("key_param is not a plain parameter name")
            params = t.get("params") or {}
            if not isinstance(params, dict) or not all(re.match(r"^[A-Za-z0-9_.-]{1,40}$", str(k)) and isinstance(v, (str, int, float)) for k, v in params.items()):
                raise ValueError("params must be an object of name: text")
            names = t.get("name_fields") or ["name", "gpu", "model", "title", "id"]
            if not isinstance(names, list) or not all(isinstance(n, str) for n in names):
                raise ValueError("name_fields must be a list of text")
            try:
                interval = max(5, min(3600, int(t.get("min_interval_s") or 10)))
            except (TypeError, ValueError):
                interval = 10
            try:
                limit = max(0, min(1000000, int(t.get("call_limit") or 0)))
            except (TypeError, ValueError):
                limit = 0
            period = str(t.get("call_limit_period") or "month")
            if period not in ("day", "month", "none"):
                raise ValueError("call_limit_period must be day, month or none")
            docs = str(t.get("docs_url") or "")
            site = str(t.get("site_url") or "")
            if site and not (site.startswith("https://") and len(site) <= 300):
                site = ""
            group = str(t.get("group") or "")[:40]
            shares = str(t.get("shares") or "")
            if shares and (not PROFIT_ID_RE.match(shares) or shares == sid):
                raise ValueError("shares must be the id of another sub tab")
            logo = str(t.get("logo_url") or "")
            if logo and not (logo.startswith("https://") and len(logo) <= 300 and _coin_url_ok(logo)):
                logo = ""
            out.append({"id": sid, "label": str(t.get("label") or sid)[:40], "title": str(t.get("title") or "")[:80], "note": str(t.get("note") or "")[:1500],
                        "docs_url": docs if docs.startswith("https://") else "", "logo_url": logo, "site_url": site, "site_label": str(t.get("site_label") or "")[:100], "device": "cpu" if str(t.get("device") or "") == "cpu" else "", "shares": shares, "group": group, "api_url": url, "key_param": kp,
                        "key_label": str(t.get("key_label") or "API key")[:40], "key_placeholder": str(t.get("key_placeholder") or "")[:100],
                        "params": {str(k): str(v) for k, v in params.items()}, "filter_label": str(t.get("filter_label") or "Filter")[:40],
                        "name_fields": names, "min_interval_s": interval, "call_limit": limit, "call_limit_period": period})
            seen.add(sid)
        except ValueError as e:
            log(f"[Profitability] sub tab '{t.get('id') if isinstance(t, dict) else t}' ignored: {e}")
    owners = {t["id"] for t in out if not t["shares"]}
    for t in list(out):
        if t["shares"] and t["shares"] not in owners:
            log(f"[Profitability] sub tab '{t['id']}' ignored: shares '{t['shares']}' is not a sub tab with its own key")
            out.remove(t)
    return out
def _profit_kid(sub):
    """The sub tab whose API key and call count this one uses ( itself unless it has shares )"""
    return sub.get("shares") or sub["id"]
def profit_calls_info(sub, count_one=False):
    """{count, limit, period} of the calls made to the sub tab's api, the count starts again each day / month ( call_limit_period ), count_one adds a call"""
    now = datetime.now()
    pk = {"day": now.strftime("%Y-%m-%d"), "month": now.strftime("%Y-%m"), "none": "all"}[sub["call_limit_period"]]
    c = profit_calls.get(_profit_kid(sub))
    if not isinstance(c, dict) or c.get("period_key") != pk:
        c = {"count": 0, "period_key": pk}
        profit_calls[_profit_kid(sub)] = c
    if count_one:
        c["count"] = int(c.get("count") or 0) + 1
    return {"count": int(c.get("count") or 0), "limit": sub["call_limit"], "period": sub["call_limit_period"]}
def _profit_redact(text, key):
    text = str(text or "")
    return text.replace(key, "***") if key else text
def profit_fetch(sub, key):
    """Blocking: asks the sub tab's api with the saved key ( the key never leaves the server ), returns the result"""
    from urllib.parse import urlencode
    import urllib.request
    import urllib.error
    res = {"fetched": time.time(), "ok": False, "status": None, "message": "", "content": ""}
    params = {sub["key_param"]: key}
    kwh = _coin_kwh_usd()
    used_kwh = False
    for k, v in sub["params"].items():
        if "%KWH%" in v:
            if isinstance(kwh, (int, float)) and 0 < kwh <= 1:
                params[k] = v.replace("%KWH%", f"{kwh:g}")
                used_kwh = True
        else:
            params[k] = v
    url = sub["api_url"] + ("&" if "?" in sub["api_url"] else "?") + urlencode(params)
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "RigControl-dashboard", "Accept": "application/json"})
        with urllib.request.urlopen(req, timeout=30) as r:
            res["status"] = r.status
            raw = r.read(5_000_000).decode("utf-8", errors="replace")
        try:
            text = json.dumps(json.loads(raw), indent=2, ensure_ascii=False)
        except ValueError:
            text = raw
        if len(text) > 1_500_000:
            text = text[:1_500_000] + "\n... cut ( the response is longer )"
        res["ok"] = True
        res["content"] = text
        res["message"] = f"OK, {len(raw) // 1024 + 1} KB" + (", with the electricity price of Settings > Coins" if used_kwh else "")
    except urllib.error.HTTPError as e:
        res["status"] = e.code
        body = ""
        try:
            body = _profit_redact(e.read(400).decode("utf-8", errors="replace"), key).strip()
        except Exception:
            pass
        hint = {401: "the API key was not accepted", 403: "the API key was not accepted or has no access", 429: "too many requests, try again later"}.get(e.code, "")
        res["message"] = f"HTTP {e.code}" + (f", {hint}" if hint else "") + (f": {body}" if body else "")
    except Exception as e:
        res["message"] = _profit_redact(f"Request failed: {e}", key)
    return res
def _coin_profit_config():
    d = {"enabled": coin_profit["enabled"], "refresh_minutes": coin_profit["refresh_minutes"], "cpu_busy_scope": coin_profit.get("cpu_busy_scope", "rentals"), "cpu_watts": coin_profit["cpu_watts"], "cpu_default_watts": coin_profit["cpu_default_watts"], "cpu_idle_watts": coin_profit.get("cpu_idle_watts", 85), "kwh_price_usd": coin_profit["kwh_price_usd"], "currency_primary": coin_profit.get("currency_primary", "USD"), "currency_secondary": coin_profit.get("currency_secondary", ""), "kwh_currency": coin_profit.get("kwh_currency", "USD"), "backups": coin_profit.get("backups") or {}, "wallets": coin_profit.get("wallets") or {}, "fees": coin_profit.get("fees") or {"miners": {}, "pools": {}}, "hardware": _coin_hw()}
    if coins_in_config:
        d["coins"] = coin_profit["coins"]
    return d
def json_path_get(obj, path):
    """a.b[2].c -> value, [key=text].c picks the list item whose key is text, None when the path is not there"""
    cur = obj
    for part in re.findall(r"\[[^\]]*\]|[^.\[\]]+", str(path or "")):
        if part.startswith("[") and "=" in part:
            k, _, want = part[1:-1].partition("=")
            if not isinstance(cur, list):
                return None
            cur = next((x for x in cur if isinstance(x, dict) and str(x.get(k)) == want), None)
            if cur is None:
                return None
        elif part.startswith("["):
            try:
                i = int(part[1:-1])
            except ValueError:
                return None
            if not isinstance(cur, list) or not (-len(cur) <= i < len(cur)):
                return None
            cur = cur[i]
        else:
            if not isinstance(cur, dict) or part not in cur:
                return None
            cur = cur[part]
    return cur
def _coin_url_ok(url):
    """http / https only, no localhost or literal private addresses ( the server fetches these URLs for the dashboard )"""
    from urllib.parse import urlparse
    try:
        u = urlparse(str(url or ""))
    except Exception:
        return False
    if u.scheme not in ("http", "https") or not u.hostname:
        return False
    h = u.hostname.lower()
    if h == "localhost" or h.endswith(".localhost"):
        return False
    try:
        ip = ipaddress.ip_address(h)
        if ip.is_private or ip.is_loopback or ip.is_link_local or ip.is_reserved or ip.is_multicast or ip.is_unspecified:
            return False
    except ValueError:
        pass
    return True
def _coin_fetch_json(url):
    import urllib.request
    req = urllib.request.Request(url, headers={"User-Agent": "RigControl-dashboard", "Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=15) as r:
        return json.loads(r.read(2_000_000).decode("utf-8"))
def _coin_defs(c):
    return [c]
def _coin_specs(spec):
    """A source is one spec, or a list of specs: the first is the main one, the others are backups tried in that order"""
    if isinstance(spec, list):
        return spec
    return [spec]
_COIN_BACKUP_KEYS = ("network_hashrate_hs", "block_time_s", "reward", "price_usd")
def validate_coin_backups(b):
    """Backup sources: { SYM: { network_hashrate_hs | block_time_s | reward | price_usd: [ {value} or {url, path}, ... ] } }, tried in order after the main source in coins.json"""
    if not isinstance(b, dict):
        raise ValueError("backups must be an object ( symbol: { source: [ ... ] } )")
    for sym, srcs in b.items():
        if not isinstance(srcs, dict):
            raise ValueError(f"backups {sym}: must be an object")
        for key, lst in srcs.items():
            if key not in _COIN_BACKUP_KEYS:
                raise ValueError(f"backups {sym}: {key} is not one of {', '.join(_COIN_BACKUP_KEYS)}")
            specs = _coin_specs(lst)
            if not specs:
                raise ValueError(f"backups {sym}.{key}: the list is empty")
            for n, sp in enumerate(specs):
                lab = f"backups {sym}.{key}[{n}]"
                if not isinstance(sp, dict) or not ("value" in sp or ("url" in sp and "path" in sp)):
                    raise ValueError(f"{lab} needs value, or url and path")
                if "url" in sp and not _coin_url_ok(str(sp["url"]).replace("{wallet}", "wallet")):
                    raise ValueError(f"{lab}.url must be a public http / https address")
                for mk in ("multiplier", "divisor"):
                    if mk in sp and (isinstance(sp[mk], bool) or not isinstance(sp[mk], (int, float)) or sp[mk] <= 0):
                        raise ValueError(f"{lab}.{mk} must be a number above 0")
def validate_coin_hardware(h):
    """hardware prices: gpus { model text: price }, cpus { model text: price }, system price per worker, currency code"""
    if not isinstance(h, dict):
        raise ValueError("hardware must be an object ( gpus, cpus, system, currency )")
    out = {"gpus": {}, "cpus": {}, "systems": {}, "system": 0, "currency": "USD"}
    for k in ("gpus", "cpus", "systems"):
        m = h.get(k) or {}
        if not isinstance(m, dict):
            raise ValueError(f"hardware.{k} must be an object ( name: price )")
        for name, v in m.items():
            if not str(name).strip():
                raise ValueError(f"hardware.{k}: a name is empty")
            paid = None
            if isinstance(v, dict) and k != "systems":
                paid = v.get("paid", 0) or 0
                v = v.get("price")
                if isinstance(paid, bool) or not isinstance(paid, int) or not 0 <= paid <= 100000:
                    raise ValueError(f"hardware.{k} {name}: paid ( how many are paid off ) must be a whole number 0 - 100000")
            if isinstance(v, bool) or not isinstance(v, (int, float)) or not 0 <= v <= 10000000:
                raise ValueError(f"hardware.{k} {name}: the price must be a number 0 - 10000000")
            out[k][str(name).strip()] = {"price": v, "paid": paid} if paid else v
    sysv = h.get("system", 0) or 0
    if isinstance(sysv, bool) or not isinstance(sysv, (int, float)) or not 0 <= sysv <= 10000000:
        raise ValueError("hardware.system must be a number 0 - 10000000")
    out["system"] = sysv
    cur = str(h.get("currency") or "USD").upper()
    if cur not in COIN_CURRENCIES:
        raise ValueError(f"hardware.currency {cur} is not a known currency")
    out["currency"] = cur
    return out
def _coin_hw():
    h = coin_profit.get("hardware") or {}
    return {"gpus": h.get("gpus") or {}, "cpus": h.get("cpus") or {}, "systems": h.get("systems") or {}, "system": h.get("system") or 0, "currency": h.get("currency") or "USD"}
def validate_coin_fees(f):
    """Fees used in the profit numbers: { "miners": { miner name: { algo: fee % } }, "pools": { text in the pool address: fee % } }"""
    if not isinstance(f, dict):
        raise ValueError("fees must be an object ( miners, pools )")
    for k in f:
        if k not in ("miners", "pools"):
            raise ValueError(f"fees: {k} is not miners or pools")
    def pct(v, lab):
        if isinstance(v, bool) or not isinstance(v, (int, float)) or not 0 <= v <= 100:
            raise ValueError(f"{lab}: the fee must be a number from 0 to 100")
    miners = f.get("miners", {})
    if not isinstance(miners, dict):
        raise ValueError("fees.miners must be an object ( miner name: { algo: fee % } )")
    for name, algos in miners.items():
        if not str(name).strip() or not isinstance(algos, dict):
            raise ValueError(f"fees.miners {name}: must be an object { '{' }algo: fee %{ '}' }")
        for algo, v in algos.items():
            if not str(algo).strip():
                raise ValueError(f"fees.miners {name}: an algo name is empty")
            pct(v, f"fees.miners {name}.{algo}")
    pools = f.get("pools", {})
    if not isinstance(pools, dict):
        raise ValueError("fees.pools must be an object ( text in the pool address: fee % )")
    for text, v in pools.items():
        if not str(text).strip():
            raise ValueError("fees.pools: a pool text is empty")
        pct(v, f"fees.pools {text}")
COIN_WALLET_SOURCES = False
def validate_coin_wallets(w):
    """Wallet address per coin symbol, only used to fill {wallet} in a coin source address ( kept on the server, never in coins.json )"""
    if not isinstance(w, dict):
        raise ValueError("wallets must be an object ( symbol: address )")
    for sym, a in w.items():
        if not re.match(r"^[A-Za-z0-9._-]{1,12}$", str(sym)):
            raise ValueError(f"wallets {sym}: the symbol must be 1-12 letters / digits")
        if not isinstance(a, str) or not re.match(r"^[A-Za-z0-9:._-]{6,160}$", a.strip()):
            raise ValueError(f"wallets {sym}: the address must be 6-160 letters / digits / : . _ -")
def _coin_with_wallet(spec, wallet):
    """A source spec with {wallet} in its address replaced ( url encoded ), a clear error when there is no wallet"""
    if isinstance(spec, dict) and "{wallet}" in str(spec.get("url") or ""):
        if not wallet:
            raise ValueError("the address has {wallet} but no wallet is set for this coin ( Settings > Coins > Wallets )")
        from urllib.parse import quote
        spec = dict(spec)
        spec["url"] = spec["url"].replace("{wallet}", quote(str(wallet).strip(), safe=""))
    return spec
def _coin_reward_factor(c, cache=None, wallet=""):
    """Manual adjustment of the miner reward: reward_percent ( 100 = unchanged, a number or a source {url, path, multiplier, fallback} such as a holder share read for your wallet ) and / or reward_multiplier ( times ), for coins like Keryx where the miner share depends on what you hold"""
    f = 1.0
    rp = c.get("reward_percent")
    if isinstance(rp, dict):
        v = None
        try:
            v = _coin_source_value(_coin_with_wallet(rp, wallet), cache if cache is not None else {})
        except Exception:
            if not isinstance(rp.get("fallback"), (int, float)) or isinstance(rp.get("fallback"), bool):
                raise
        if v is None:
            if isinstance(rp.get("fallback"), (int, float)) and not isinstance(rp.get("fallback"), bool):
                v = rp["fallback"]
            else:
                raise ValueError("reward_percent: the source gave no number")
        f *= v / 100.0
    elif isinstance(rp, (int, float)) and not isinstance(rp, bool):
        f *= rp / 100.0
    if isinstance(c.get("reward_multiplier"), (int, float)) and not isinstance(c.get("reward_multiplier"), bool):
        f *= c["reward_multiplier"]
    return f
def _coin_resolve(defs, cache, backup=None, wallet=""):
    """Network hashrate, block time, reward ( coins ) and price of one coin, every value from the first source spec of its list that gives a number"""
    c = defs[0]
    src = c.get("sources") or {}
    out, errs, used = {}, [], []
    for key, specs in (("network_hashrate_hs", src.get("network_hashrate_hs")), ("block_time_s", src.get("block_time_s")),
                       ("reward_coins", src.get("reward")), ("price_usd", c.get("price_usd"))):
        val, last = None, None
        bkey = "reward" if key == "reward_coins" else key
        extra = _coin_specs((backup or {}).get(bkey)) if isinstance(backup, dict) and (backup or {}).get(bkey) is not None else []
        for i, spec in enumerate([x for x in _coin_specs(specs) if x is not None] + extra):
            try:
                v = _coin_source_value(_coin_with_wallet(spec, wallet), cache)
                if v is not None and key == "reward_coins":
                    div = float((spec.get("divisor") if isinstance(spec, dict) and spec.get("divisor") else c.get("reward_divisor")) or 1)
                    v = v / div if div else None
            except Exception as e:
                last = e
                continue
            if v is not None:
                val = v
                if i:
                    used.append(f"{key} from backup {i}")
                break
        if key == "reward_coins" and val is not None:
            try:
                fac = _coin_reward_factor(c, cache, wallet)
                out["reward_factor"] = fac
                val = val * fac
            except Exception as e:
                val = None
                errs.append(f"reward_percent: {str(e)[:150]}")
        out[key] = val
        if val is None and last is not None:
            errs.append((f"price: {str(last)[:150]}" if key == "price_usd" else str(last)[:150]))
    return out, errs, used
def validate_coin_profit_coins(coins):
    """Raises ValueError with a readable message when the coin JSON is not usable"""
    if not isinstance(coins, dict):
        raise ValueError("coins must be an object ( symbol: {...} )")
    for sym0, call in coins.items():
        if not re.match(r"^[A-Za-z0-9._-]{1,12}$", str(sym0)):
            raise ValueError(f"{sym0}: the symbol must be 1-12 letters / digits")
        for idx, c in enumerate(_coin_defs(call)):
            sym = sym0 if idx == 0 else f"{sym0} ( backup {idx} )"
            if not isinstance(c, dict):
                raise ValueError(f"{sym}: must be an object ( backups are lists inside sources, like sources.reward: [ {{main}}, {{backup}} ] )")
            algos = c.get("algos")
            if not isinstance(algos, list) or not algos or not all(isinstance(a, str) and a.strip() for a in algos):
                raise ValueError(f"{sym}: algos must be a list of algorithm names")
            wt = c.get("worker_types", ["cpu", "gpu"])
            if not isinstance(wt, list) or not wt or not all(t in ("cpu", "gpu") for t in wt):
                raise ValueError(f"{sym}: worker_types must be a list of cpu / gpu")
            src = c.get("sources")
            if not isinstance(src, dict):
                raise ValueError(f"{sym}: sources must be an object")
            for need in ("network_hashrate_hs", "block_time_s", "reward"):
                lst = src.get(need)
                if isinstance(lst, list) and not lst:
                    raise ValueError(f"{sym}: sources.{need} is an empty list ( the first is the main source, the others are backups )")
                for n, s in enumerate(_coin_specs(lst)):
                    lab = f"sources.{need}" if not isinstance(lst, list) else f"sources.{need}[{n}]"
                    if not isinstance(s, dict) or not ("value" in s or ("url" in s and "path" in s)):
                        raise ValueError(f"{sym}: {lab} needs value, or url and path")
                    if "url" in s and not _coin_url_ok(str(s["url"]).replace("{wallet}", "wallet")):
                        raise ValueError(f"{sym}: {lab}.url must be a public http / https address")
                    for mk in ("multiplier", "divisor"):
                        if mk in s and (isinstance(s[mk], bool) or not isinstance(s[mk], (int, float)) or s[mk] <= 0):
                            raise ValueError(f"{sym}: {lab}.{mk} must be a number above 0")
            plist = c.get("price_usd")
            if isinstance(plist, list) and not plist:
                raise ValueError(f"{sym}: price_usd is an empty list ( the first is the main source, the others are backups )")
            for n, p in enumerate(_coin_specs(plist)):
                lab = "price_usd" if not isinstance(plist, list) else f"price_usd[{n}]"
                if isinstance(p, dict):
                    if "url" in p and not _coin_url_ok(str(p["url"]).replace("{wallet}", "wallet")):
                        raise ValueError(f"{sym}: {lab}.url must be a public http / https address")
                elif p is not None and not isinstance(p, (int, float)):
                    raise ValueError(f"{sym}: {lab} must be a number, a source object or null")
            rp = c.get("reward_percent")
            if not COIN_WALLET_SOURCES and (isinstance(rp, dict) or "{wallet}" in json.dumps(c)):
                raise ValueError(f"{sym}: reward_percent from a source and {{wallet}} are switched off for now, use a number ( or reward_multiplier )")
            if isinstance(rp, dict):
                if not ("value" in rp or ("url" in rp and "path" in rp)):
                    raise ValueError(f"{sym}: reward_percent as a source needs value, or url and path")
                if "url" in rp and not _coin_url_ok(str(rp["url"]).replace("{wallet}", "wallet")):
                    raise ValueError(f"{sym}: reward_percent.url must be a public http / https address")
            elif "reward_percent" in c and (isinstance(rp, bool) or not isinstance(rp, (int, float)) or rp <= 0):
                raise ValueError(f"{sym}: reward_percent must be a number above 0 or a source {{url, path}}")
            if "reward_multiplier" in c and (isinstance(c["reward_multiplier"], bool) or not isinstance(c["reward_multiplier"], (int, float)) or c["reward_multiplier"] <= 0):
                raise ValueError(f"{sym}: reward_multiplier must be a number above 0")
            for k in ("reward_divisor", "pool_fee_pct"):
                if k in c and not isinstance(c[k], (int, float)):
                    raise ValueError(f"{sym}: {k} must be a number")
COIN_SCAN_PATHS = ["/api/v1/difficulty", "/api/v1/supply", "/api/v1/stats", "/api/v1/info", "/api/v1/network", "/api/stats", "/api/info", "/api/status", "/api/network", "/api/getinfo", "/api/getmininginfo", "/api/getnetworkhashps", "/api/getdifficulty", "/api/summary", "/api/supply", "/api/v1/tickers", "/api/tickers", "/api/ticker", "/api/v1/ticker", "/api/markets", "/ext/summary", "/ext/getsummary", "/api/pool/stats"]
COIN_SCAN_REL = ["difficulty", "supply", "stats", "info", "status", "network", "chain", "mining", "getinfo", "getmininginfo", "getnetworkhashps", "getdifficulty", "summary", "hashrate", "price", "ticker", "tickers", "blocks/latest"]
COIN_SCAN_KINDS = [
    ("hashrate", re.compile(r"hash.?rate|hashes.?per.?second|networkhashps|net.?hash", re.I)),
    ("block_time", re.compile(r"block.?time|target.?spacing|spacing|block.?interval|avg.?block", re.I)),
    ("reward", re.compile(r"reward|subsidy|emission|coinbase|block.?value", re.I)),
    ("price", re.compile(r"price|last_price|usd", re.I)),
    ("difficulty", re.compile(r"difficult", re.I)),
    ("height", re.compile(r"height|block.?count|last.?block|block.?number|blocks?$", re.I)),
]
def _coin_host_public(host):
    """True when every address the host name resolves to is a public one"""
    import socket
    try:
        infos = socket.getaddrinfo(host, None)
    except OSError:
        return False
    for info in infos:
        try:
            ip = ipaddress.ip_address(info[4][0].split("%")[0])
        except ValueError:
            return False
        if ip.is_private or ip.is_loopback or ip.is_link_local or ip.is_reserved or ip.is_multicast or ip.is_unspecified:
            return False
    return True
def _coin_scan_get(url, limit=1_000_000, timeout=8):
    """GET with every redirect target checked as public, returns ( final url, content type, bytes )"""
    import urllib.request, urllib.error
    from urllib.parse import urlparse, urljoin
    class _NoRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, *a, **k):
            return None
    opener = urllib.request.build_opener(_NoRedirect)
    for _ in range(5):
        if not _coin_url_ok(url) or not _coin_host_public(urlparse(url).hostname):
            raise ValueError("not a public http / https address")
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 RigControl-dashboard", "Accept": "application/json, text/html, */*"})
        try:
            with opener.open(req, timeout=timeout) as r:
                return url, r.headers.get("Content-Type", ""), r.read(limit)
        except urllib.error.HTTPError as e:
            loc = e.headers.get("Location") if e.code in (301, 302, 303, 307, 308) else None
            if not loc:
                raise
            url = urljoin(url, loc)
    raise ValueError("too many redirects")
def _coin_scan_flatten(obj, prefix="", depth=0, out=None, coin=(), sel=()):
    """( path, number ) for every numeric value, paths use the same a.b[0].c form as the coin sources, a list item that mentions the coin text gets a [key=text] path"""
    if out is None:
        out = []
    if len(out) >= 400 or depth > 6:
        return out
    if isinstance(obj, dict):
        for k, v in obj.items():
            if re.search(r"[.\[\]]", str(k)):
                continue
            _coin_scan_flatten(v, f"{prefix}.{k}" if prefix else str(k), depth + 1, out, coin, sel)
    elif isinstance(obj, list):
        hit = set()
        if sel:
            for i, v in enumerate(obj[:2000]):
                if isinstance(v, dict):
                    for sk, sv in sel:
                        v2 = v.get(sk)
                        if isinstance(v2, str) and not re.search(r"[\[\]]", v2) and (sv in v2.lower() if sv else any(t in v2.lower() for t in coin)):
                            hit.add(i)
                            _coin_scan_flatten(v, f"{prefix}[{sk}={v2}]", depth + 1, out, coin, sel)
                            break
        elif coin:
            for i, v in enumerate(obj[:2000]):
                if isinstance(v, dict):
                    for k2, v2 in v.items():
                        if isinstance(v2, str) and any(t in v2.lower() for t in coin) and not re.search(r"[\[\]]", v2) and not re.search(r"[\[\]=]", str(k2)):
                            hit.add(i)
                            _coin_scan_flatten(v, f"{prefix}[{k2}={v2}]", depth + 1, out, coin, sel)
                            break
        for i, v in enumerate(obj[:5]):
            if i not in hit:
                _coin_scan_flatten(v, f"{prefix}[{i}]", depth + 1, out, coin, sel)
    elif isinstance(obj, bool) or obj is None:
        pass
    elif isinstance(obj, (int, float)):
        out.append((prefix, obj))
    elif isinstance(obj, str) and re.match(r"^-?\d+(\.\d+)?$", obj.strip()):
        out.append((prefix, float(obj)))
    return out
COIN_SCAN_TOL = {"hashrate": 0.30, "block_time": 0.10, "price": 0.20, "reward": 0.05, "difficulty": 0.30}
COIN_SCAN_SCALES = {"difficulty": (1, 1e3, 1e6, 1e9, 1e12), "hashrate": (1, 1e3, 1e6, 1e9, 1e12), "block_time": (1,), "price": (1,), "reward": (1, 1e-4, 1e-6, 1e-8, 1e-9, 1e-10, 1e-11, 1e-12, 1e-18)}
def _coin_scan_hint_num(text, kind):
    """A typed hint like 1.5 GH/s, 120, 0.07 as a number ( hashrate in H/s ), None when empty or not a number"""
    m = re.match(r"^\s*\$?([\d][\d.,]*(?:e[+-]?\d+)?)\s*([KMGTPE]?)(?:H(?:\s*/?\s*s)?)?\s*$", str(text or ""), re.I)
    if not m:
        return None
    try:
        v = float(m.group(1).replace(",", ""))
    except ValueError:
        return None
    if kind in ("hashrate", "difficulty"):
        v *= {"": 1, "K": 1e3, "M": 1e6, "G": 1e9, "T": 1e12, "P": 1e15, "E": 1e18}[m.group(2).upper()]
    return v if v > 0 else None
def _coin_scan_name(path):
    """The key a field is named by: its last key, together with the one before it when the last one is generic ( reward.miner )"""
    segs = [x for x in re.split(r"[.\[\]]+", str(path or "")) if x and not x.isdigit() and "=" not in x]
    if not segs:
        return ""
    last = segs[-1]
    if len(segs) > 1 and re.match(r"^(miner|miner_zat|value|amount|current|last|latest|now|rate|total|avg|average|estimate|zat|atomic|raw)$", last, re.I):
        return segs[-2] + "_" + last
    return last
COIN_SCAN_UNIT_NAMES = {"reward": {"zat": 1e-8, "sat": 1e-8, "sats": 1e-8, "satoshi": 1e-8, "satoshis": 1e-8, "piconero": 1e-12, "pico": 1e-12, "gwei": 1e-9, "wei": 1e-18, "micro": 1e-6},
                        "hashrate": {"khs": 1e3, "kh": 1e3, "mhs": 1e6, "mh": 1e6, "ghs": 1e9, "gh": 1e9, "ths": 1e12, "th": 1e12, "phs": 1e15, "ph": 1e15}}
def _coin_scan_unit_from_name(kind, path):
    """The unit a field name says it is in ( next_block_reward.miner_zat: zat = 1e-8 coins, hashrate_mhs: MH/s ), 1 when the name says nothing"""
    table = COIN_SCAN_UNIT_NAMES.get(kind)
    if not table:
        return 1
    for tok in re.split(r"[^a-z0-9]+", str(path or "").lower())[::-1]:
        if tok in table:
            return table[tok]
    return 1
def _coin_scan_near(v, hints):
    """( kind, relative difference, scale ) of the closest hint the number is near, or None"""
    best = None
    if not isinstance(v, (int, float)) or v <= 0:
        return None
    for kind, h in hints.items():
        for sc in COIN_SCAN_SCALES[kind]:
            d = abs(v * sc - h) / h
            if d <= COIN_SCAN_TOL[kind]:
                if best is None or d < best[1]:
                    best = (kind, d, sc)
                break
    return best
def _coin_scan_page_numbers(html, terms=()):
    """Labelled numbers read from the page text ( fixed values, not live )"""
    text = re.sub(r"(?is)<(script|style)[^>]*>.*?</\1>", " ", html)
    text = re.sub(r"(?s)<[^>]+>", " ", text)
    text = re.sub(r"&nbsp;|\s+", " ", text)
    mult = {"": 1, "K": 1e3, "M": 1e6, "G": 1e9, "T": 1e12, "P": 1e15, "E": 1e18}
    def num(s):
        try:
            return float(s.replace(",", ""))
        except ValueError:
            return None
    found = []
    for m in re.finditer(r"hash\s*rate\W{0,15}([\d][\d.,]*)\s*([KMGTPE]?)H\s*/?\s*s", text, re.I):
        v = num(m.group(1))
        if v is not None:
            found.append({"kind": "hashrate", "url": None, "path": None, "value": v * mult[m.group(2).upper()], "label": m.group(0).strip()[:60]})
    for m in re.finditer(r"block\s*time\W{0,15}([\d][\d.,]*)\s*(seconds?|secs?|s|minutes?|mins?|m)\b", text, re.I):
        v = num(m.group(1))
        if v is not None:
            if m.group(2).lower().startswith("m"):
                v *= 60
            found.append({"kind": "block_time", "url": None, "path": None, "value": v, "label": m.group(0).strip()[:60]})
    for m in re.finditer(r"(?:block\s*)?reward\W{0,15}([\d][\d.,]*)", text, re.I):
        v = num(m.group(1))
        if v is not None:
            found.append({"kind": "reward", "url": None, "path": None, "value": v, "label": m.group(0).strip()[:60]})
    for t in terms:
        for m in re.finditer(re.escape(t) + r"\W{0,12}[A-Za-z/]{0,8}\W{0,12}\$?([\d][\d.,]*)", text, re.I):
            v = num(m.group(1))
            if v is not None:
                found.append({"kind": "other", "url": None, "path": None, "value": v, "label": m.group(0).strip()[:60]})
    return found[:24]
_COIN_IDENT_TICKER_KEYS = ("symbol", "ticker", "coin_symbol", "currency_symbol", "coin_ticker", "currency", "unit", "short_name", "shortname")
_COIN_IDENT_NAME_KEYS = ("coin_name", "coinname", "currency_name", "chain_name", "network_name", "coin", "name", "chain", "network")
def _coin_scan_identity(html, jsons):
    """Coin name / ticker guessed from the explorer page title and from name / symbol fields of the JSON answers ( a hint only, the user checks it )"""
    ident = {"name": "", "ticker": "", "from": "", "algos": []}
    algos = []
    def add_algo(v):
        if isinstance(v, str) and re.fullmatch(r"[A-Za-z][A-Za-z0-9_+.-]{1,24}", v.strip()) and v.strip().lower() not in algos:
            algos.append(v.strip().lower())
    def ok_name(v):
        return isinstance(v, str) and 2 <= len(v.strip()) <= 40 and not re.search(r"https?:|[<>{}/\\]", v) and not re.fullmatch(r"[\d\W]+", v.strip())
    def ok_tick(v):
        return isinstance(v, str) and re.fullmatch(r"[A-Za-z0-9]{2,10}", v.strip() or "") is not None and not v.strip().isdigit()
    best = {}
    def walk(o, depth, path):
        if depth > 3:
            return
        if isinstance(o, dict):
            for k, v in o.items():
                kl = str(k).lower()
                if isinstance(v, str):
                    if kl in ("algo", "algorithm", "pow", "pow_algorithm", "pow_algo", "hash_algorithm", "hashing_algorithm", "mining_algorithm", "consensus"):
                        add_algo(v)
                    if kl in _COIN_IDENT_TICKER_KEYS and ok_tick(v):
                        rank = (_COIN_IDENT_TICKER_KEYS.index(kl), depth)
                        if "t" not in best or rank < best["t"][0]:
                            best["t"] = (rank, v.strip().upper(), path)
                    if kl in _COIN_IDENT_NAME_KEYS and ok_name(v) and depth <= 2:
                        rank = (_COIN_IDENT_NAME_KEYS.index(kl), depth)
                        if "n" not in best or rank < best["n"][0]:
                            best["n"] = (rank, v.strip(), path)
                else:
                    walk(v, depth + 1, path)
        elif isinstance(o, list) and len(o) == 1:
            walk(o[0], depth + 1, path)
    for j in jsons[:12]:
        walk(j, 0, "")
    ident["algos"] = algos[:6]
    if "n" in best:
        ident["name"] = best["n"][1]
    if "t" in best:
        ident["ticker"] = best["t"][1]
    if ident["name"] or ident["ticker"]:
        ident["from"] = "the JSON fields"
    if html and (not ident["name"] or not ident["ticker"]):
        title = ""
        m = re.search(r"(?is)<meta[^>]+property=[\"']og:site_name[\"'][^>]+content=[\"']([^\"']+)", html) or re.search(r"(?is)<title[^>]*>(.*?)</title>", html)
        if m:
            title = re.sub(r"\s+", " ", re.sub(r"&amp;", "&", m.group(1))).strip()
        if title:
            tm = re.search(r"\(([A-Za-z0-9]{2,8})\)", title)
            if tm and not ident["ticker"]:
                ident["ticker"] = tm.group(1).upper()
            if not ident["name"]:
                for piece in re.split(r"\s[|\-\u2013\u2014:\u00b7]\s|\|", title):
                    piece = re.sub(r"\(([A-Za-z0-9]{2,8})\)", "", piece)
                    piece = re.sub(r"(?i)\b(block\s*explorer|explorer|blockchain|home|homepage|network|stats|statistics|official|web\s*site|website|welcome( to)?)\b", "", piece)
                    piece = re.sub(r"\s+", " ", piece).strip(" -|:")
                    if ok_name(piece):
                        ident["name"] = piece
                        break
            if ident["name"] or ident["ticker"]:
                ident["from"] = (ident["from"] + " and " if ident["from"] else "") + "the page title"
    return ident
def coin_scan_site(site, coin="", name="", hints=None):
    """Reads an explorer page, looks for JSON API addresses in it and its scripts plus the usual explorer paths, and lists the numbers that look like network hashrate / block time / reward / price"""
    from urllib.parse import urlparse, urljoin
    coin = tuple(dict.fromkeys(t for t in (str(coin or "").strip().lower()[:40], str(name or "").strip().lower()[:40]) if t))
    hint_nums = {}
    for k in ("hashrate", "block_time", "reward", "price", "difficulty"):
        n = _coin_scan_hint_num((hints or {}).get(k), k)
        if n:
            hint_nums[k] = n
    height = None
    try:
        height = float(str((hints or {}).get("height") or "").replace(",", "").strip() or 0) or None
    except ValueError:
        height = None
    height_urls = {}
    sel = []
    kw_fields = []
    for tok in re.split(r"[\s,;]+", str((hints or {}).get("price_keys") or "").strip()):
        if not tok:
            continue
        if "=" in tok:
            sk, _, sv = tok.partition("=")
            if sk:
                sel.append((sk, sv.lower()))
        else:
            kw_fields.append(tok.lower())
    notes = []
    start = time.time()
    import urllib.error
    try:
        page_url, ctype, data = _coin_scan_get(site)
    except urllib.error.HTTPError as e:
        page_url, ctype, data = site, "", b""
        notes.append(f"The address answered HTTP {e.code}, its sub paths were tried anyway")
    body = data.decode("utf-8", "replace")
    p = urlparse(page_url)
    origin = f"{p.scheme}://{p.netloc}"
    urls = []
    def add(u):
        if len(u) < 400 and not re.search(r"[${}<>\\\s]|\.(js|css|png|jpe?g|svg|gif|ico|woff2?|ttf|map)(\?|$)", u, re.I) and u not in urls:
            urls.append(u)
    candidates = []
    ident_jsons = []
    page_json = None
    if "json" in ctype.lower() or body.lstrip()[:1] in ("{", "["):
        try:
            page_json = json.loads(body)
        except ValueError:
            page_json = None
    base = page_url.split("?")[0].rstrip("/")
    def add_relative():
        if p.path.strip("/"):
            for name in COIN_SCAN_REL:
                add(f"{base}/{name}")
    if page_json is not None:
        add(page_url)
        def walk(o, depth=0):
            if depth > 4:
                return
            if isinstance(o, dict):
                for v in o.values():
                    walk(v, depth + 1)
            elif isinstance(o, list):
                for v in o[:50]:
                    walk(v, depth + 1)
            elif isinstance(o, str) and 3 < len(o) < 300:
                if re.match(r"^https?://", o):
                    add(o)
                elif re.match(r"^/[A-Za-z0-9_./-]+$", o) and "api" in o.lower():
                    add(origin + o)
        walk(page_json)
        add_relative()
        for path in COIN_SCAN_PATHS:
            add(origin + path)
    else:
        add_relative()
        scripts = []
        for m in list(re.finditer(r"<script[^>]+src=[\"']([^\"']+)[\"']", body, re.I)) + list(re.finditer(r"<link[^>]+href=[\"']([^\"']+\.m?js)(?:\?[^\"']*)?[\"']", body, re.I)):
            s = urljoin(page_url, m.group(1))
            if urlparse(s).netloc == p.netloc and s not in scripts:
                scripts.append(s)
        texts = [body]
        for s in scripts[:8]:
            if time.time() - start > 25:
                break
            try:
                texts.append(_coin_scan_get(s, limit=2_500_000, timeout=8)[2].decode("utf-8", "replace"))
            except Exception:
                pass
        chunks = []
        for t in texts[1:]:
            for m in re.finditer(r"[\"'`]((?:\./|/)?[A-Za-z0-9_./-]*[A-Za-z0-9_-]\.m?js)[\"'`]", t):
                cu = urljoin(page_url if m.group(1).startswith("/") else (scripts[0] if scripts else page_url), m.group(1))
                if urlparse(cu).netloc == p.netloc and cu not in scripts and cu not in chunks and len(chunks) < 10:
                    chunks.append(cu)
        for cu in chunks:
            if time.time() - start > 32:
                break
            try:
                texts.append(_coin_scan_get(cu, limit=2_500_000, timeout=6)[2].decode("utf-8", "replace"))
            except Exception:
                pass
        for t in texts:
            for m in re.finditer(r"[\"'`]((?:https?:)?//[^\"'`\s]+|/[A-Za-z0-9_./-]*(?:api|ext)[A-Za-z0-9_./?=&-]*)(?:[\"'`]|(?=\$\{))", t):
                u = re.split(r"[$`{]", m.group(1))[0].rstrip("?&=/") if re.search(r"[$`{]", m.group(1)) else m.group(1)
                if "api" not in u.lower() and "/ext/" not in u.lower():
                    continue
                if u.startswith("//"):
                    u = p.scheme + ":" + u
                elif u.startswith("/"):
                    u = origin + u
                add(u)
        bases = []
        rel_paths = []
        for t in texts:
            for m in re.finditer(r"[\"'`](https?://[A-Za-z0-9.-]+(?::\d+)?)/?[\"'`]", t):
                b = m.group(1)
                if b not in bases and urlparse(b).netloc != p.netloc and re.search(r"api|web|rpc|backend|data", b, re.I):
                    bases.append(b)
            for m in re.finditer(r"[\"'`}](/(?:web|api|v\d|rest|json|public|data|analytics|stats|chain|network|market|blocks?|info|overview|summary|supply|miners?|pool|explorer|tickers?|price)(?:/[A-Za-z0-9_.-]+){0,4})(?:[\"'`?$#]|\Z)", t):
                rp = m.group(1)
                if len(rp) < 80 and rp not in rel_paths and not re.search(r"\.(js|css|png|svg|html?)(\?|$)", rp, re.I):
                    rel_paths.append(rp)
        host = p.hostname or ""
        if host and not host.startswith("api.") and not re.match(r"^[\d.]+$", host):
            apib = f"{p.scheme}://api.{host.split('www.', 1)[-1]}"
            if apib not in bases:
                bases.append(apib)
        rel_paths.sort(key=lambda r: 0 if re.search(r"hash|stat|network|analytic|market|price|block|info|chain", r, re.I) else 1)
        prefixes = []
        for t in texts:
            for m in re.finditer(r"[\"'`](/(?:web|api|rest|public|v\d+|api/v\d+))/?[\"'`]", t):
                if m.group(1) not in prefixes:
                    prefixes.append(m.group(1))
        pre_list = prefixes[:3] if prefixes else ["/web", "/api"]
        for rp in rel_paths[:10]:
            for b in bases[:2] + [origin]:
                add(b + rp)
                if not any(rp == q or rp.startswith(q + "/") for q in pre_list + ["/web", "/api"]):
                    for q in pre_list:
                        add(b + q + rp)
        if prefixes:
            notes.append("Path prefixes read from the scripts: " + ", ".join(prefixes[:3]))
        if rel_paths or bases:
            notes.append("Read from the page scripts: " + (f"paths {', '.join(rel_paths[:6])}" if rel_paths else "no API paths") + "; " + (f"API hosts {', '.join(bases[:3])}" if bases else "no API hosts"))
        elif scripts:
            notes.append(f"The {len(scripts)} script file(s) of the page held no API paths or hosts")
        for path in COIN_SCAN_PATHS:
            add(origin + path)
        candidates += _coin_scan_page_numbers(body, coin)
    from urllib.parse import quote
    kw_urls = set()
    n_before = len(urls)
    for t in coin:
        q = quote(t, safe="")
        for tpl in ("/api/coins/{t}", "/api/coin/{t}", "/api/v1/coins/{t}", "/api/v1/{t}/stats", "/api/{t}/stats", "/api/v1/{t}", "/api/{t}", "/api/network/{t}", "/api/stats/{t}"):
            add(origin + tpl.format(t=q))
        if p.path.strip("/"):
            add(f"{base}/{q}")
    kw_urls = set(urls[n_before:])
    if coin:
        urls.sort(key=lambda u: 0 if any(t in u.lower() for t in coin) else 1)
    others = []
    fetched = []
    tried = 0
    for u in urls:
        if tried >= 70 or time.time() - start > 60:
            notes.append("Stopped early ( request or time limit )")
            break
        if u not in kw_urls:
            tried += 1
        try:
            if page_json is not None and u == page_url:
                j = page_json
            else:
                _, _, raw = _coin_scan_get(u, limit=2_000_000, timeout=6)
                j = json.loads(raw.decode("utf-8", "replace"))
        except Exception:
            continue
        leaves = _coin_scan_flatten(j, coin=coin, sel=tuple(sel))
        if not leaves:
            continue
        fetched.append(u)
        ident_jsons.append(j)
        if height:
            hit = [(pa, v) for pa, v in leaves if isinstance(v, (int, float)) and abs(v - height) <= max(50, height * 0.02)]
            if hit:
                height_urls[u] = hit[0][0]
        for path, v in leaves:
            nr = _coin_scan_near(v, hint_nums) if hint_nums else None
            if nr:
                candidates.append({"kind": nr[0], "url": u, "path": path, "value": v, "near": round(nr[1], 4), "scale": nr[2]})
                continue
            lastkey = ([x for x in re.split(r"[.\[\]]+", path) if x and not x.isdigit() and "=" not in x] or [""])[-1].lower()
            if kw_fields and v > 0 and any(fld == lastkey or fld in lastkey for fld in kw_fields):
                candidates.append({"kind": "price", "url": u, "path": path, "value": v, "keyfield": True})
                continue
            for kind, rx in COIN_SCAN_KINDS:
                if rx.search(_coin_scan_name(path)) and (kind != "price" or v > 0):
                    cand = {"kind": kind, "url": u, "path": path, "value": v}
                    un = _coin_scan_unit_from_name(kind, path)
                    if un != 1:
                        cand["scale"] = un
                        cand["unit_name"] = True
                    candidates.append(cand)
                    break
            else:
                if len(others) < 200:
                    others.append({"kind": "other", "url": u, "path": path, "value": v})
    unit_mult = {"K": 1e3, "M": 1e6, "G": 1e9, "T": 1e12, "P": 1e15}.get(str((hints or {}).get("hashrate_unit") or "").strip().upper()[:1], 1)
    try:
        reward_exp = int(str((hints or {}).get("reward_unit") or "0").strip() or 0)
    except ValueError:
        reward_exp = 0
    if 0 < reward_exp <= 18 and "reward" not in hint_nums:
        for c in candidates:
            if c.get("kind") == "reward" and c.get("url") and "near" not in c and "unit_name" not in c:
                c["scale"] = 10.0 ** -reward_exp
    if any(c.get("kind") == "reward" and c.get("near") is not None and c.get("scale") == 1 for c in candidates):
        candidates = [c for c in candidates if not (c.get("kind") == "reward" and c.get("near") is not None and c.get("scale") != 1)]
    if unit_mult != 1 and "hashrate" not in hint_nums:
        for c in candidates:
            if c.get("kind") == "hashrate" and c.get("url") and "near" not in c and "unit_name" not in c:
                c["scale"] = unit_mult
    if "difficulty" in hint_nums:
        bt = hint_nums.get("block_time")
        diff_c = [c for c in candidates if c.get("kind") == "difficulty" and "near" in c]
        candidates = [c for c in candidates if c.get("kind") != "difficulty"]
        if diff_c and bt:
            for c in diff_c:
                candidates.append({"kind": "hashrate", "url": c["url"], "path": c["path"], "value": c["value"], "near": c["near"], "scale": c["scale"] / bt, "derived": "difficulty"})
            notes.append("Hashrate entries marked difficulty are the difficulty divided by the block time ( right for CryptoNote / RandomX style coins, a Bitcoin style difficulty needs another factor )")
        elif diff_c:
            notes.append(f"A number close to your difficulty was found ( {diff_c[0]['path']} ) but it needs a block time hint to be used as the hashrate")
    if hint_nums:
        for c in candidates:
            if c.get("kind") == "other" and "near" not in c:
                nr = _coin_scan_near(c["value"], hint_nums)
                if nr:
                    c.update({"kind": nr[0], "near": round(nr[1], 4), "scale": nr[2]})
    def _near_key(c):
        return c["near"] if "near" in c else 9
    if any(c.get("kind") == "hashrate" and c.get("near") is not None and c.get("scale") == 1 for c in candidates):
        candidates = [c for c in candidates if not (c.get("kind") == "hashrate" and c.get("near") is not None and c.get("scale") != 1)]
    for c in candidates + others:
        if c.get("url") in height_urls:
            c["chain"] = True
    for u, pa in height_urls.items():
        notes.append(f"Block height found at {pa} in {u}, the numbers from that address are marked and listed first")
    if height and not height_urls:
        notes.append("The block height hint did not match anything, so it was ignored")
    def _kw(c):
        return any(t in (str(c.get("path") or "") + " " + str(c.get("url") or "") + " " + str(c.get("label") or "")).lower() for t in coin)
    kw_on = bool(coin) and any(_kw(c) for c in candidates + others)
    if coin and not kw_on:
        notes.append("The coin name / ticker did not match anything useful, so it was ignored")
    elif coin:
        notes.append("Keywords used: " + ", ".join(coin))
    def _depth(c):
        p = c.get("path")
        return 99 if p is None else p.count(".") + p.count("[")
    def _name_score(c):
        toks = set(re.split(r"[^a-z0-9]+", str(c.get("path") or "").lower()))
        score = len(toks & {"node", "pool", "miner", "miners", "worker", "workers", "local", "my", "own", "peer", "peers", "share", "shares", "window", "avg", "average"}) - len(toks & {"network", "net", "global", "current"})
        if c.get("kind") == "reward":
            score -= (1 if "miner" in toks else 0)
            score -= (2 if "current" in toks else 0) + (1 if "next" in toks else 0)
            score += 2 if toks & {"max", "maximum", "min", "minimum", "initial", "total", "cap", "halving", "final", "start", "genesis"} else 0
        return score
    def _plain(c):
        segs = [x for x in re.split(r"[.\[\]]+", str(c.get("path") or "")) if x and not x.isdigit() and "=" not in x]
        last = segs[-1].lower() if segs else ""
        return 0 if last in {"hashrate": ("hashrate", "network_hashrate"), "block_time": ("block_time", "blocktime", "block_time_s"), "reward": ("block_reward", "reward"), "price": ("price", "price_usd", "last_price")}.get(c.get("kind"), ()) else 1
    for c in candidates:
        if c.get("kind") == "hashrate" and c.get("url") and "derived" not in c:
            d = next((x for x in candidates if x.get("kind") == "difficulty" and x.get("url") == c["url"] and not x.get("near") and x.get("value")), None)
            b = next((x for x in candidates if x.get("kind") == "block_time" and x.get("url") == c["url"] and x.get("value")), None)
            if d and b:
                expect = d["value"] / b["value"]
                if expect > 0 and abs(c["value"] * c.get("scale", 1) - expect) / expect <= 0.25:
                    c["consistent"] = True
    def _minerfirst(c):
        return 0 if c.get("kind") == "reward" and "miner" in set(re.split(r"[^a-z0-9]+", str(c.get("path") or "").lower())) else 1
    def _keyrank(c):
        hit_sel = any(f"[{sk}=" in str(c.get("path") or "") for sk, _ in sel)
        return 0 if c.get("keyfield") and hit_sel else (1 if c.get("keyfield") or hit_sel else 2)
    def _current(c):
        return 0 if "current" in set(re.split(r"[^a-z0-9]+", str(c.get("path") or "").lower())) else 1
    def _key(c):
        return (0 if "near" in c else 1, c.get("near", 9), _keyrank(c), 0 if c.get("chain") else 1, _minerfirst(c), 0 if c.get("consistent") else 1, _current(c), _plain(c), 0 if (kw_on and _kw(c)) else 1, _name_score(c), _depth(c), len(_coin_scan_name(c.get("path"))))
    candidates.sort(key=_key)
    others.sort(key=_key)
    merged = []
    seen_val = {}
    for c in candidates:
        k = (c.get("kind"), c.get("value"), c.get("scale", 1))
        if c.get("kind") in ("hashrate", "block_time", "reward", "price") and k in seen_val:
            first = seen_val[k]
            if len(first.setdefault("same", [])) < 4:
                first["same"].append(c.get("path") if c.get("url") == first.get("url") else f"{c.get('path')} ( {c.get('url')} )")
            continue
        seen_val[k] = c
        merged.append(c)
    candidates = merged
    per = {}
    out = []
    for c in candidates:
        per[c["kind"]] = per.get(c["kind"], 0) + 1
        if per[c["kind"]] <= 15:
            out.append(c)
    if not fetched:
        notes.append("No JSON API address was found on that page. The numbers may be filled in by the page's JavaScript from an address that is not written in its files, try the browser developer tools ( Network tab ) and paste the address into the coin JSON.")
    try:
        ident = _coin_scan_identity(body if page_json is None else "", ident_jsons)
    except Exception:
        ident = {"name": "", "ticker": "", "from": "", "algos": []}
    return {"site": page_url, "fetched": fetched, "tried": tried, "candidates": out, "others": others, "notes": notes, "ident": ident}
def _coin_source_value(spec, cache):
    if not isinstance(spec, dict):
        return spec if isinstance(spec, (int, float)) else None
    if "url" in spec:
        url = spec["url"]
        if url not in cache:
            cache[url] = _coin_fetch_json(url)
        v = json_path_get(cache[url], spec.get("path"))
    else:
        v = spec.get("value")
    if isinstance(v, str):
        v = float(v)
    if not isinstance(v, (int, float)) or isinstance(v, bool):
        return None
    mult = spec.get("multiplier")
    if isinstance(mult, (int, float)) and not isinstance(mult, bool) and mult > 0:
        v = v * mult
    return v
coin_fx: dict = {}
COIN_CURRENCY_NAMES = {'USD': 'US Dollar', 'CAD': 'Canadian Dollar', 'EUR': 'Euro', 'GBP': 'British Pound', 'AUD': 'Australian Dollar', 'BRL': 'Brazilian Real', 'CHF': 'Swiss Franc', 'CNY': 'Chinese Yuan', 'CZK': 'Czech Koruna', 'DKK': 'Danish Krone', 'HKD': 'Hong Kong Dollar', 'HUF': 'Hungarian Forint', 'IDR': 'Indonesian Rupiah', 'ILS': 'Israeli Shekel', 'INR': 'Indian Rupee', 'ISK': 'Icelandic Krona', 'JPY': 'Japanese Yen', 'KRW': 'South Korean Won', 'MXN': 'Mexican Peso', 'MYR': 'Malaysian Ringgit', 'NOK': 'Norwegian Krone', 'NZD': 'New Zealand Dollar', 'PHP': 'Philippine Peso', 'PLN': 'Polish Zloty', 'RON': 'Romanian Leu', 'SEK': 'Swedish Krona', 'SGD': 'Singapore Dollar', 'THB': 'Thai Baht', 'TRY': 'Turkish Lira', 'ZAR': 'South African Rand'}
COIN_CURRENCIES = tuple(COIN_CURRENCY_NAMES)
COIN_FX_SOURCES = (("https://api.frankfurter.dev/v1/latest?base=USD&symbols=" + ",".join(c for c in COIN_CURRENCIES if c != "USD"), "frankfurter.dev ( ECB )"), ("https://open.er-api.com/v6/latest/USD", "open.er-api.com"))
def _coin_fx_refresh(force=False):
    """Live exchange rates ( units per 1 USD ) from free sources without a key, at most once an hour, old rates are kept when both sources fail"""
    if not force and coin_fx.get("rates") and time.time() - float(coin_fx.get("fetched") or 0) < 3600:
        return
    for url, name in COIN_FX_SOURCES:
        try:
            j = _coin_fetch_json(url)
            raw = j.get("rates") or {}
            rates = {"USD": 1.0}
            for c in COIN_CURRENCIES:
                v = raw.get(c)
                if c != "USD" and isinstance(v, (int, float)) and not isinstance(v, bool) and v > 0:
                    rates[c] = float(v)
            if len(rates) > 2:
                coin_fx.clear()
                coin_fx.update({"rates": rates, "fetched": time.time(), "source": name, "error": ""})
                return
        except Exception as e:
            coin_fx["error"] = f"{name}: {str(e)[:100]}"
def _coin_kwh_usd():
    """The electricity price in USD per kWh: the typed price is in coin_profit kwh_currency"""
    typed = float(coin_profit.get("kwh_price_usd") or 0)
    cur = coin_profit.get("kwh_currency") or "USD"
    if cur == "USD" or typed <= 0:
        return typed
    rate = (coin_fx.get("rates") or {}).get(cur)
    return typed / rate if rate else typed
def coin_profit_refresh_sync():
    """Fetches every coin's sources once ( a URL used by several sources is fetched once ) and keeps the result in coin_profit_state, a coin with backup definitions uses them in order for every value the earlier ones could not give. The coins and the exchange rates are fetched at the same time so one slow site does not hold up the others"""
    from concurrent.futures import ThreadPoolExecutor
    cache = {}
    def one(sym, c):
        st = {"fetched": time.time(), "error": ""}
        try:
            res, errs, used = _coin_resolve(_coin_defs(c), cache, (coin_profit.get("backups") or {}).get(sym), (coin_profit.get("wallets") or {}).get(sym, ""))
            st.update(res)
            st["backup_used"] = used
            if None in (res["network_hashrate_hs"], res["block_time_s"], res["reward_coins"]) and not any(not e.startswith("price:") for e in errs):
                errs.append("a source did not return a number")
            st["error"] = "; ".join(errs)[:300]
        except Exception as e:
            st["error"] = str(e)[:200]
        return sym, st
    def fx():
        try:
            _coin_fx_refresh()
        except Exception:
            pass
    coins = list((coin_profit.get("coins") or {}).items())
    new_state = {}
    with ThreadPoolExecutor(max_workers=8) as pool:
        fxf = pool.submit(fx)
        futs = [pool.submit(one, sym, c) for sym, c in coins]
        for f in futs:
            sym, st = f.result()
            new_state[sym] = st
        fxf.result()
    coin_profit_state.clear()
    coin_profit_state.update(new_state)
    coin_profit["last_run"] = time.time()
def coin_profit_payload():
    coins = {}
    for sym, c in (coin_profit.get("coins") or {}).items():
        st = coin_profit_state.get(sym) or {}
        c = _coin_defs(c)[0]
        coins[sym] = {"reward_factor": st.get("reward_factor") if isinstance(st.get("reward_factor"), (int, float)) else 1, "backup_used": st.get("backup_used") or [], "name": c.get("name") or sym, "algos": c.get("algos") or [], "worker_types": c.get("worker_types") or ["cpu", "gpu"], "last_hashrate": c.get("last_hashrate") if isinstance(c.get("last_hashrate"), dict) else {},
                      "pool_fee_pct": float(c.get("pool_fee_pct") or 0),
                      "network_hashrate_hs": st.get("network_hashrate_hs"), "block_time_s": st.get("block_time_s"),
                      "reward_coins": st.get("reward_coins"), "price_usd": st.get("price_usd"),
                      "fetched": st.get("fetched") or 0, "error": st.get("error") or ("not fetched yet" if not st else "")}
    return {"currencies": COIN_CURRENCY_NAMES, "currency": {"primary": coin_profit.get("currency_primary", "USD"), "secondary": coin_profit.get("currency_secondary", ""), "kwh": coin_profit.get("kwh_currency", "USD")}, "kwh_price": coin_profit.get("kwh_price_usd") or 0, "fx": dict(coin_fx), "fees": coin_profit.get("fees") or {"miners": {}, "pools": {}}, "hardware": _coin_hw(), "enabled": bool(coin_profit.get("enabled")), "refresh_minutes": coin_profit.get("refresh_minutes"), "coins": coins,
            "cpu_watts": coin_profit.get("cpu_watts") or {}, "cpu_default_watts": coin_profit.get("cpu_default_watts") or 0, "cpu_busy_scope": coin_profit.get("cpu_busy_scope", "rentals"), "cpu_idle_watts": coin_profit.get("cpu_idle_watts", 85), "kwh_price_usd": _coin_kwh_usd(), "kwh_price": coin_profit.get("kwh_price_usd") or 0, "currency": {"primary": coin_profit.get("currency_primary", "USD"), "secondary": coin_profit.get("currency_secondary", ""), "kwh": coin_profit.get("kwh_currency", "USD")}}
async def coin_profit_loop():
    """Refreshes the coin numbers every refresh_minutes while the feature is on"""
    log("[CoinProfit] Loop started")
    await asyncio.sleep(3)
    while True:
        try:
            if coin_profit.get("enabled"):
                every = max(1, int(coin_profit.get("refresh_minutes") or 10)) * 60
                if time.time() - float(coin_profit.get("last_run") or 0) >= every:
                    await asyncio.to_thread(coin_profit_refresh_sync)
        except asyncio.CancelledError:
            raise
        except Exception as e:
            log(f"[CoinProfit] Loop error: {e}")
        await asyncio.sleep(30)
async def push_cmd_response_to_ws(resp: dict):
    message = {"cmd_response": resp}
    await ws_send_all(message)
async def push_stats_response_to_ws(resp: dict):
    message = {"stats_response": resp}
    await ws_send_all(message, big=True)
async def push_stats_response_progress_to_ws(req_id: str, rig: Optional[str], chunk_index: int, chunk_count: int):
    """Sends a "receiving chunk N of M" progress update to the dashboard while a chunked stats response is"""
    message = {"stats_response_progress": {
        "id": req_id, "rig": rig, "chunk_index": chunk_index, "chunk_count": chunk_count,
    }}
    await ws_send_all(message)
async def handle_stats_response_chunk(data: dict):
    """Reassembles chunked stats_response MQTT messages into one complete response before forwarding to"""
    chunk_count = data.get("chunk_count")
    if not chunk_count or chunk_count <= 1:
        spawn_bg(push_stats_response_to_ws(data))
        return
    req_id = data.get("id", "unknown")
    chunk_index = data.get("chunk_index", 0)
    now = time.time()
    async with stats_response_chunk_lock:
        stale_ids = [
            rid for rid, buf in stats_response_chunk_buffers.items()
            if now - buf["first_seen"] > STATS_CHUNK_STALE_SECONDS
        ]
        for rid in stale_ids:
            stale_buf = stats_response_chunk_buffers.pop(rid)
            log(f"[STATS_RESPONSE] Dropping incomplete chunk assembly for {rid}: "
                f"got {len(stale_buf['chunks'])}/{stale_buf['chunk_count']} chunk(s), gave up after {STATS_CHUNK_STALE_SECONDS}s")
        buf = stats_response_chunk_buffers.setdefault(req_id, {
            "chunks": {},
            "chunk_count": chunk_count,
            "first_seen": now,
            "meta": data,
        })
        buf["chunks"][chunk_index] = data.get("entries", [])
        buf["chunk_count"] = chunk_count
        received = len(buf["chunks"])
        total = buf["chunk_count"]
        if received < total:
            log(f"[STATS_RESPONSE] {data.get('rig')} id={req_id} chunk {chunk_index + 1}/{total} received ({received}/{total} so far)")
            spawn_bg(push_stats_response_progress_to_ws(req_id, data.get("rig"), chunk_index, total))
            return
        stats_response_chunk_buffers.pop(req_id, None)
    merged_entries = []
    for idx in range(buf["chunk_count"]):
        merged_entries.extend(buf["chunks"].get(idx, []))
    meta = buf["meta"]
    merged_response = {
        "id": req_id,
        "rig": meta.get("rig"),
        "timestamp": meta.get("timestamp"),
        "days": meta.get("days"),
        "limit": meta.get("limit"),
        "start_date": meta.get("start_date"),
        "count": meta.get("count", len(merged_entries)),
        "entries": merged_entries,
    }
    log(f"[STATS_RESPONSE] {merged_response.get('rig')} id={req_id} all {buf['chunk_count']} chunk(s) received, {len(merged_entries)} entries - forwarding to dashboard")
    spawn_bg(push_stats_response_to_ws(merged_response))
async def push_status_log_event_to_ws(event: dict):
    message = {"status_log_event": event}
    await ws_send_all(message)
OFFLINE_CHECK_INTERVAL = 5.0
def offline_rig_data(rig_name: str, last_update: float) -> dict:
    return {
        "rig": rig_name,
        "offline": True,
        "last_seen": last_update,
        "last_seen_formatted": time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(last_update)),
        "previously_had_data": True,
    }
def dashboard_offline_after() -> float:
    """Seconds without a report after which a worker shows as offline while a dashboard is open ( shorter than
    OFFLINE_THRESHOLD, which is used for the alerts and when no dashboard is open ): a few missed refreshes"""
    return min(OFFLINE_THRESHOLD, (MISSED_REFRESH_THRESHOLD + 1) * BROADCAST_INTERVAL)
def mark_stale_rigs(now: float) -> int:
    """Marks workers that stopped reporting as offline, one rule for both cases: OFFLINE_THRESHOLD, or the shorter
    dashboard_offline_after() while a dashboard is open ( counted from the time the dashboard opened, so workers
    get a full window to answer the first refresh ). Returns how many were marked"""
    since = dashboard_since
    limit = dashboard_offline_after() if since > 0 else OFFLINE_THRESHOLD
    marked = []
    with known_rigs_lock, rigs_lock:
        for rig_name in list(known_rigs):
            info = rigs.get(rig_name)
            if not info or not info.get("online", True):
                continue
            last_update = info.get("updated", 0)
            if now - (max(last_update, since) if since > 0 else last_update) > limit:
                info["online"] = False
                info["data"] = offline_rig_data(rig_name, last_update)
                marked.append((rig_name, now - last_update))
    for rig_name, age in marked:
        log(f"[Offline] {rig_name} marked offline, no report for {int(age)}s ( limit {int(limit)}s )")
    return len(marked)
async def _run_sweep_safe():
    try:
        await run_periodic_maintenance_sweep()
    except Exception as e:
        log(f"[Maintenance Sweep] Error during sweep: {e}")
async def scheduler_loop():
    """The one periodic task: asks the workers to report ( refresh while a dashboard is open, a light check when none
    is and notifications are on ), marks silent workers offline, sends the offline / docker alerts and runs the
    maintenance sweep. One second tick, cancelled on shutdown, nothing in it waits on the database or a socket
    except the MQTT publish ( which has a timeout )"""
    global last_refresh_ts, last_offline_ping_ts, _last_periodic_sweep_ts
    log("[Scheduler] Loop started")
    last_check = 0.0
    try:
        while True:
            now = time.time()
            if dashboard_since > 0:
                if now - last_refresh_ts >= BROADCAST_INTERVAL:
                    last_refresh_ts = now
                    schedule_push(WS_PUSH_MIN_INTERVAL)
                    await mqtt_publish(
                        CMD_ALL_TOPIC,
                        sign_cmd_msg("all", {
                            "id": new_cmd_id("refresh"),
                            "command": "refresh",
                            "source": "broadcast",
                            "visible_groups": get_effective_visible_groups()
                        })
                    )
                    log(f"[MQTT] Refresh requested (interval: {BROADCAST_INTERVAL}s)")
            elif server_flags["full_refresh"]:
                if now - last_refresh_ts >= BROADCAST_INTERVAL:
                    last_refresh_ts = now
                    await mqtt_publish(
                        CMD_ALL_TOPIC,
                        sign_cmd_msg("all", {
                            "id": new_cmd_id("refresh"),
                            "command": "refresh",
                            "source": "full_refresh",
                            "visible_groups": get_effective_visible_groups()
                        })
                    )
            elif any_notification_channel_enabled() and now - last_offline_ping_ts >= OFFLINE_PING_INTERVAL:
                last_offline_ping_ts = now
                await mqtt_publish(CHECK_ALL_TOPIC, signed_check_msg("offline_ping"))
                log("[Offline Ping] Sent lightweight check to all rigs")
            if now - last_check >= OFFLINE_CHECK_INTERVAL:
                last_check = now
                if mark_stale_rigs(now) and dashboard_since > 0:
                    request_broadcast()
                check_offline_rigs_and_notify()
            if now - _last_periodic_sweep_ts >= PERIODIC_SWEEP_INTERVAL_SECONDS:
                _last_periodic_sweep_ts = now
                spawn_bg(_run_sweep_safe())
            await asyncio.sleep(1.0)
    except asyncio.CancelledError:
        log("[Scheduler] Loop cancelled")
        raise
    except Exception as e:
        log(f"[Scheduler] Error in loop: {e}")
    finally:
        log("[Scheduler] Loop stopped")
async def run_periodic_maintenance_sweep():
    """Runs one pass of the periodic maintenance sweep, cleaning up stale IP histories, expired tokens"""
    now = time.time()
    log("[Maintenance Sweep] Starting periodic cleanup pass")
    window_start = now - UNLOCK_ATTEMPTS_WINDOW_SECONDS
    stale_ips = []
    with _unlock_lock:
        for ip, attempts in list(_unlock_attempts_by_ip.items()):
            fresh = [t for t in attempts if t > window_start]
            if fresh:
                _unlock_attempts_by_ip[ip] = fresh
            else:
                stale_ips.append(ip)
        for ip in stale_ips:
            _unlock_attempts_by_ip.pop(ip, None)
    if stale_ips:
        log(f"[Maintenance Sweep] Removed {len(stale_ips)} stale unlock-attempt IP entries")
    expired_tokens = [tok for tok, exp in list(_unlock_tokens.items()) if exp <= now]
    for tok in expired_tokens:
        _unlock_tokens.pop(tok, None)
    if expired_tokens:
        log(f"[Maintenance Sweep] Removed {len(expired_tokens)} expired unlock token(s)")
    stale_chunk_ids = []
    async with stats_response_chunk_lock:
        stale_chunk_ids = [
            rid for rid, buf in stats_response_chunk_buffers.items()
            if now - buf["first_seen"] > STATS_CHUNK_STALE_SECONDS
        ]
        for rid in stale_chunk_ids:
            stale_buf = stats_response_chunk_buffers.pop(rid)
            log(f"[Maintenance Sweep] Dropped abandoned stats chunk buffer {rid}: "
                f"got {len(stale_buf['chunks'])}/{stale_buf['chunk_count']} chunk(s)")
    total_closed = 0
    for db in (local_flightsheet_db, local_overclock_db, local_saved_command_db,
               local_watchdog_profile_db, local_status_log_db, local_wallet_db):
        total_closed += await asyncio.to_thread(db._conns.sweep_idle, DB_CONNECTION_IDLE_TIMEOUT_SECONDS)
    log(f"[Maintenance Sweep] Pass complete (stale_ips={len(stale_ips)}, "
        f"expired_tokens={len(expired_tokens)}, stale_chunk_buffers={len(stale_chunk_ids)}, "
        f"idle_connections_closed={total_closed})")
def schedule_push(delay: float):
    """One snapshot push after delay seconds, several requests inside that time share the one push"""
    global ws_broadcast_pending
    if not ws_broadcast_pending:
        ws_broadcast_pending = True
        spawn_bg(_delayed_broadcast(delay))
def request_broadcast():
    global last_ws_push
    if ws_broadcast_pending:
        return
    now = time.time()
    elapsed = now - last_ws_push
    if elapsed >= WS_PUSH_MIN_INTERVAL:
        last_ws_push = now
        spawn_bg(broadcast_snapshot())
        return
    schedule_push(WS_PUSH_MIN_INTERVAL - elapsed)
async def _delayed_broadcast(delay: float):
    global ws_broadcast_pending
    try:
        await asyncio.sleep(delay)
        # a push may have gone out while waiting ( a report that arrived first ), keep the minimum gap to it
        gap = WS_PUSH_MIN_INTERVAL - (time.time() - last_ws_push)
        if gap > 0:
            await asyncio.sleep(gap)
        await broadcast_snapshot()
    finally:
        ws_broadcast_pending = False
async def broadcast_snapshot():
    global last_ws_push
    snapshot = build_current_snapshot()
    last_ws_push = time.time()
    sent = await ws_send_all({"rigs": snapshot})
    log(f"[WS Broadcast] Sent snapshot of {len(snapshot)} rig(s) to {sent} client(s)")
@router.websocket("/ws")
async def websocket_endpoint(websocket: WebSocket):
    global ws_connection_count, dashboard_since, last_refresh_ts
    if ws_connection_count >= MAX_WS_CONNECTIONS:
        await websocket.close(code=1008)
        log(f"[WS] Connection rejected - max connections reached ({MAX_WS_CONNECTIONS})")
        return
    await websocket.accept()
    ws_connection_count += 1
    async with clients_lock:
        connected_clients.append(websocket)
        first_client = len(connected_clients) == 1
        if first_client:
            dashboard_since = time.time()
    log(f"[WS] Client connected (total: {len(connected_clients)})")
    for _n in list(action_notices):
        try:
            await websocket.send_json({"action_notice": _n["text"], "ts": _n["ts"]})
        except Exception:
            break
    try:
        await websocket.send_json({"miner_updates": miner_updates_payload()})
    except Exception:
        pass
    try:
        await websocket.send_json({"coin_profit": coin_profit_payload()})
    except Exception:
        pass
    if first_client:
        last_refresh_ts = time.time()
        schedule_push(WS_PUSH_MIN_INTERVAL)
        await mqtt_publish(
            CMD_ALL_TOPIC,
            sign_cmd_msg("all", {
                "id": new_cmd_id("refresh"),
                "command": "refresh",
                "source": "ws_first_client",
                "visible_groups": get_effective_visible_groups()
            })
        )
        log("[MQTT] Refresh requested (first WS client)")
    try:
        await websocket.send_json({"rigs": build_current_snapshot()})
        log("[WS] Sent initial snapshot")
    except Exception as e:
        log(f"[WS] Error sending initial snapshot: {e}")
    try:
        while True:
            try:
                message = await websocket.receive_text()
                log(f"[WS] Received unexpected message: {message}")
            except WebSocketDisconnect:
                log("[WS] Client disconnected (receive detected)")
                break
            except Exception as e:
                log(f"[WS] Error receiving: {e}")
                break
    except Exception as e:
        log(f"[WS] Outer exception: {e}")
    finally:
        ws_connection_count = max(0, ws_connection_count - 1)
        async with clients_lock:
            if websocket in connected_clients:
                connected_clients.remove(websocket)
            last_client = len(connected_clients) == 0
            if last_client:
                dashboard_since = 0.0
        log(f"[WS] Client removed (remaining: {len(connected_clients)})")
        if last_client:
            log("[WS] Last dashboard closed, the scheduler goes back to the offline checks")
@router.get("/")
def serve_root():
    index = STATIC_DIR / "index.html"
    if not index.exists():
        return {"error": "static/index.html missing in container"}
    return FileResponse(index, headers={
        "Cache-Control": "no-cache, no-store, must-revalidate",
        "Pragma": "no-cache",
        "Expires": "0",
    })
@router.get("/rigs")
def get_rigs():
    with rigs_lock:
        snapshot = dict(rigs)
    return {"rigs": snapshot}
@router.post("/refresh")
async def refresh_all():
    await mqtt_publish(
        CMD_ALL_TOPIC,
        sign_cmd_msg("all", {
            "id": new_cmd_id("refresh"),
            "command": "refresh",
            "source": "manual",
            "visible_groups": get_effective_visible_groups()
        })
    )
    return {"status": "refresh sent"}
@router.post("/reset")
async def reset_known_rigs():
    global last_refresh_ts
    last_refresh_ts = time.time()
    with known_rigs_lock, rigs_lock, rig_online_status_lock, rig_offline_notifications_lock:
        known_rigs.clear()
        rigs.clear()
        rig_online_status.clear()
        rig_offline_notifications.clear()
    await mqtt_publish(
        CMD_ALL_TOPIC,
        sign_cmd_msg("all", {
            "id": new_cmd_id("refresh"),
            "command": "refresh",
            "source": "reset",
            "visible_groups": get_effective_visible_groups()
        })
    )
    log("[Reset] Cleared known rigs, telemetry, and online status (user request)")
    await broadcast_snapshot()
    return {"status": "reset complete"}
# ---------------------------------------------------------------------------
# Worker update mirror: when switched on ( Settings > Server > Worker updates ) the update commands for the workers
# download from this server instead of GitHub. The server keeps a verified copy of the repo ( every file is checked against
# the repo SHA256SUMS ); on Update Agent it first only fetches the small SHA256SUMS and compares it with its copy,
# the repo is downloaded only when something changed.
# ---------------------------------------------------------------------------
MIRROR_CMD_REPO, MIRROR_CMD_BRANCH = "greenfirn/RigControl-public", "main"   # the repo the dashboard's own update commands name
def _parse_update_location(loc: str) -> Optional[Tuple[str, str]]:
    m = re.match(r"^([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)(?:@([A-Za-z0-9_./-]+))?$", str(loc or "").strip())
    return (m.group(1), m.group(2) or "main") if m else None
# the default update location: RIGCONTROL_UPDATE_LOCATION ( .env, passed by docker-compose ), the Settings > Workers > Updates box overrides it
MIRROR_REPO, MIRROR_BRANCH = _parse_update_location(os.getenv("RIGCONTROL_UPDATE_LOCATION", "")) or (MIRROR_CMD_REPO, MIRROR_CMD_BRANCH)
def _update_location_text(repo: str, branch: str) -> str:
    return repo + ("" if branch == "main" else "@" + branch)
MIRROR_PORT = os.getenv("RIGCONTROL_MIRROR_PORT", "8081").strip()
MIRROR_HOST = (os.getenv("RIGCONTROL_MIRROR_HOST", "").strip() or str(MQTT_BROKER or "").strip())
MIRROR_DIR = BASE_DIR / "mirror"
MIRROR_RAW = "https://raw.githubusercontent.com/greenfirn/RigControl-public/main"   # what the dashboard's update commands use ( they are rewritten whatever the update location is )
def mirror_source() -> Tuple[str, str]:
    """( owner/repo, branch ) the mirror and Update Server download from: Settings > Workers > Updates > update location, else the default ( .env )"""
    return _parse_update_location(str(worker_mirror.get("repo") or "")) or (MIRROR_REPO, MIRROR_BRANCH)
MIRROR_ENV_PASS = "CURL_CA_BUNDLE,RIGCONTROL_RAW_BASE,RIGCONTROL_SUMS_URL,MINER_CONTROL_RAW,MINER_CONTROL_SUMS_URL,RIGCONTROL_WATCHDOG_RAW_BASE,RIGCONTROL_RAW,RIGCONTROL_RAW_ROOT,RIGCONTROL_ZIP_URL"
mirror_lock = threading.Lock()
def _repo_history_add(loc: str) -> None:
    """Update locations that passed Save ( newest first, 20 at most ): the dropdown next to the Update location box"""
    hist = [str(x) for x in (worker_mirror.get("repo_history") or []) if str(x) and str(x) != loc]
    worker_mirror["repo_history"] = ([loc] + hist)[:20]
def _repo_token() -> str:
    """The token for the Update location repo: the one saved in the dashboard ( rigcontrol_config.json ), else PRIVATE_UPDATE_TOKEN from .env,
    else the general GitHub token ( saved one, else GITHUB_TOKEN from .env )"""
    return (str(worker_mirror.get("repo_token") or "").strip() or os.environ.get("PRIVATE_UPDATE_TOKEN", "").strip()
            or str(miner_version_check.get("github_token") or "").strip() or os.environ.get("GITHUB_TOKEN", "").strip())
def _mirror_token() -> str:
    if not str(worker_mirror.get("token") or ""):
        worker_mirror["token"] = secrets.token_urlsafe(24)
    return worker_mirror["token"]
def _mirror_http_get(url: str, token: str = "", accept: str = "") -> bytes:
    import urllib.request
    hdr = {"User-Agent": "rigcontrol-worker-mirror"}
    if accept:
        hdr["Accept"] = accept
    if token:
        hdr["Authorization"] = "Bearer " + token
        mm = re.match(r"^https://raw\.githubusercontent\.com/([^/]+/[^/]+)/([^/]+)/(.+)$", url)
        if mm:
            # a private repo: raw.githubusercontent.com does not take every token, the contents api does ( file as it is )
            url = f"https://api.github.com/repos/{mm.group(1)}/contents/{mm.group(3)}?ref={mm.group(2)}"
            hdr["Accept"] = "application/vnd.github.raw"
    with urllib.request.urlopen(urllib.request.Request(url, headers=hdr), timeout=60) as r:
        return r.read()
def _mirror_sha_ok(data: bytes, want: str) -> bool:
    want = want.lower()
    if hashlib.sha256(data).hexdigest() == want:
        return True
    if b"\0" not in data[:8000] and b"\r\n" in data:
        return hashlib.sha256(data.replace(b"\r\n", b"\n")).hexdigest() == want
    return False
def _mirror_parse_sums(text: str) -> Dict[str, str]:
    sums: Dict[str, str] = {}
    for line in text.splitlines():
        m = re.match(r"^([0-9a-fA-F]{64})\s+\*?(\S.*)$", line.strip())
        if m:
            p = re.sub(r"^(?:\./)+", "", m.group(2).strip())   # only a leading ./ ( lstrip would also eat the dot of .gitattributes )
            if p and not p.startswith("/") and ".." not in p.split("/"):
                sums[p] = m.group(1).lower()
    return sums
def mirror_sync_blocking(force: bool = False) -> Dict[str, Any]:
    """Make MIRROR_DIR/current equal to the repo; raises RuntimeError with a short reason on any failure"""
    import io, shutil, zipfile
    with mirror_lock:
        # the token is sent only when Save found that this location needs it ( worker_mirror["needs_token"] )
        gh_token = _repo_token() if worker_mirror.get("needs_token") else ""
        src_repo, src_branch = mirror_source()
        try:
            sums_bytes = _mirror_http_get(f"https://raw.githubusercontent.com/{src_repo}/{src_branch}/SHA256SUMS", gh_token)
        except Exception as e:
            raise RuntimeError(f"cannot fetch SHA256SUMS from GitHub ( {e} )")
        cur = MIRROR_DIR / "current"
        have = cur / "SHA256SUMS"
        if not force and have.is_file() and have.read_bytes() == sums_bytes:
            worker_mirror.update({"synced": time.time(), "error": "", "changed": False})
            return {"changed": False, "files": worker_mirror.get("files", 0)}
        sums = _mirror_parse_sums(sums_bytes.decode("utf-8", "replace"))
        sums.pop("SHA256SUMS", None)
        if not sums:
            raise RuntimeError("SHA256SUMS from GitHub lists no files")
        try:
            if gh_token:
                blob = _mirror_http_get(f"https://api.github.com/repos/{src_repo}/zipball/{src_branch}", gh_token, "application/vnd.github+json")
            else:
                blob = _mirror_http_get(f"https://github.com/{src_repo}/archive/refs/heads/{src_branch}.zip")
        except Exception as e:
            raise RuntimeError(f"cannot download the repo zip from GitHub ( {e} )")
        try:
            zf = zipfile.ZipFile(io.BytesIO(blob))
        except Exception as e:
            raise RuntimeError(f"downloaded repo zip is not valid ( {e} )")
        names = {}
        for n in zf.namelist():
            if n.endswith("/"):
                continue
            parts = n.split("/", 1)
            if len(parts) == 2:
                names[parts[1]] = n
        stamp = time.strftime("%Y%m%d-%H%M%S")
        new = MIRROR_DIR / f"new-{stamp}"
        shutil.rmtree(new, ignore_errors=True)
        try:
            for rel, want in sums.items():
                if rel not in names and rel.rsplit("/", 1)[-1] in (".gitattributes", ".gitignore"):
                    continue   # git settings files: not part of a GitHub download of every repo and not needed by the workers
                if rel not in names:
                    raise RuntimeError(f"{rel} is listed in SHA256SUMS but missing in the repo zip ( was it pushed after running make-sha256sums? )")
                data = zf.read(names[rel])
                if not _mirror_sha_ok(data, want):
                    raise RuntimeError(f"{rel} does not match SHA256SUMS ( repo and SHA256SUMS out of step )")
                dest = new / rel
                dest.parent.mkdir(parents=True, exist_ok=True)
                dest.write_bytes(data)
            (new / "SHA256SUMS").write_bytes(sums_bytes)
            old = MIRROR_DIR / f"old-{stamp}"
            if cur.exists():
                cur.rename(old)
            new.rename(cur)
            shutil.rmtree(old, ignore_errors=True)
        except Exception:
            shutil.rmtree(new, ignore_errors=True)
            raise
        worker_mirror.update({"synced": time.time(), "files": len(sums), "error": "", "changed": True})
        return {"changed": True, "files": len(sums)}
_mirror_fresh_running: Optional[asyncio.Future] = None
async def mirror_ensure_fresh(force: bool = False, label: str = "Worker update mirror") -> Optional[str]:
    """None when the mirror is ready, else the reason it is not. Commands that arrive while a check is running ( the commands of one Update Agent click ) wait for that one check, a later command always starts its own"""
    global _mirror_fresh_running
    if _mirror_fresh_running is not None:
        return await asyncio.shield(_mirror_fresh_running)
    fut = asyncio.ensure_future(_mirror_ensure_fresh_run(force, label))
    _mirror_fresh_running = fut
    try:
        return await asyncio.shield(fut)
    finally:
        if _mirror_fresh_running is fut:
            _mirror_fresh_running = None
async def _mirror_ensure_fresh_run(force: bool, label: str) -> Optional[str]:
    try:
        res = await asyncio.to_thread(mirror_sync_blocking, force)
        await push_action_notice_to_ws(f"{label}: " + (f"updated from GitHub ( {res['files']} files )" if res.get("changed") else "already has the latest files ( SHA256SUMS unchanged )"))
        await save_all_settings_async()
        return None
    except Exception as e:
        worker_mirror["error"] = str(e)
        await save_all_settings_async()
        return str(e)
def mirror_base_url() -> str:
    return f"https://{MIRROR_HOST}:{MIRROR_PORT}{BASE_PATH}/mirror/{_mirror_token()}"
def mirror_rewrite(command: str) -> str:
    """Command for the workers with every download pointed at this server"""
    base = mirror_base_url()
    for wcmd in ("windows.agent.update", "windows.agent.check"):
        if re.match(r"^" + re.escape(wcmd) + r"(\s|$)", command.strip()):   # the command itself, not windows.agent.update.log
            return wcmd + " " + base
    mt = re.match(r"^(windows\.tools\.update\s+(?:rigtune|py-nvtool))$", command.strip())   # one tool into the agent folder
    if mt:
        return mt.group(1) + " " + base
    out = command.replace(MIRROR_RAW, base)
    pre = ('[ -f /etc/rigcontrol/ca.crt ] || { echo "mirror update: /etc/rigcontrol/ca.crt is missing on this worker ( copy the server ca.crt there ), nothing was done"; exit 1; }\n'
           f'export CURL_CA_BUNDLE=/etc/rigcontrol/ca.crt RIGCONTROL_RAW_BASE={base}/rigcontrol_agent/ubuntu RIGCONTROL_SUMS_URL={base}/SHA256SUMS '
           f'MINER_CONTROL_RAW={base}/Miner-scripts/Miner-control MINER_CONTROL_SUMS_URL={base}/SHA256SUMS RIGCONTROL_WATCHDOG_RAW_BASE={base}/watchdog RIGCONTROL_RAW={base} '
           f'RIGCONTROL_RAW_ROOT={base} RIGCONTROL_ZIP_URL={base}/_repo.zip\n')
    lines = out.split("\n")
    i = 0
    while i < len(lines) and lines[i].startswith("#"):
        i += 1
    out = "\n".join(lines[:i] + [pre.rstrip("\n")] + lines[i:])
    return out.replace("sudo bash", f"sudo --preserve-env={MIRROR_ENV_PASS} bash")
def mirror_wants(command: str) -> bool:
    c = str(command)
    if "rigcontrol_dashboard_server_pi/" in c:
        # Update Server and the server compare: they use GitHub or the Update location directly, but when the Update location is a private repo ( it needs the token )
        # they download from this server's copy of the repo instead, so the token never goes into a command
        return False   # a private Update location is downloaded directly on the worker with the token read there ( server_update_rewrite )
    if not worker_mirror.get("enabled"):
        return False
    if re.match(r"^windows\.agent\.(update|check)(\s|$)", c.strip()):   # not windows.agent.update.log
        return " " not in c.strip()
    if re.match(r"^windows\.tools\.update\s+(rigtune|py-nvtool)$", c.strip()):
        return True
    return MIRROR_RAW in c
def _probe_location(repo: str, branch: str) -> Tuple[bool, str]:
    """( private, error ): SHA256SUMS of a repo downloads without a token ( public ) or with the update location token ( private ), else the error text"""
    url = f"https://raw.githubusercontent.com/{repo}/{branch}/SHA256SUMS"
    try:
        _mirror_http_get(url, "")
        return False, ""
    except Exception as e:
        err = str(e)
    tok = _repo_token()
    if tok:
        try:
            _mirror_http_get(url, tok)
            return True, ""
        except Exception as e:
            err += f"; with the token: {e}"
    return False, f"SHA256SUMS could not be downloaded ( {err} )" + ("" if tok else ", if the repo is private save a token in Settings > Server > Tokens")
def server_update_rewrite(command: str, override: Optional[Tuple[str, str, bool]] = None) -> str:
    """Update Server / server compare commands use the update location ( Settings > Workers > Updates ) when it is not the default: the download links change and install.sh gets the raw base and the zip link through its RIGCONTROL_RAW_ROOT / RIGCONTROL_ZIP_URL"""
    # override = ( repo, branch, private ): the update location chosen in the Update Server dialog for this update only
    repo, branch = (override[0], override[1]) if override else mirror_source()
    private = override[2] if override else bool(worker_mirror.get("needs_token"))
    if ((repo, branch) == (MIRROR_CMD_REPO, MIRROR_CMD_BRANCH) and not private) or "rigcontrol_dashboard_server_pi/" not in command or MIRROR_RAW not in command:
        return command
    raw = f"https://raw.githubusercontent.com/{repo}/{branch}"
    out = command.replace(MIRROR_RAW, raw)
    pre = f"export RIGCONTROL_RAW_ROOT={raw} RIGCONTROL_ZIP_URL=https://github.com/{repo}/archive/refs/heads/{branch}.zip"
    if private:
        # private repo: the token is read on the worker from the dashboard container itself ( same order as _repo_token ), it is never in the command text.
        # the downloads of the command go to the GitHub API with it, install.sh gets it in RIGCONTROL_TOKEN
        out = re.sub(r'curl -fsSL "?' + re.escape(raw) + r'/([^"\s)|]+)"?', r"ghget \1", out)
        py = ("import json,os;c=json.load(open('/app/rigcontrol_config.json'));w=c.get('worker_mirror') or {};m=c.get('miner_version_check') or {};"
              "print(w.get('repo_token') or os.environ.get('PRIVATE_UPDATE_TOKEN') or m.get('github_token') or os.environ.get('GITHUB_TOKEN') or '')")
        ghget = ('ghget() { local p="$1"; shift; curl -fsSL --retry 2 -H "Authorization: Bearer $RIGCONTROL_TOKEN" -H "Accept: application/vnd.github.raw" '
                 f'"https://api.github.com/repos/{repo}/contents/$p?ref={branch}" "$@"; }}')
        pre = (f"RIGCONTROL_TOKEN=$(sudo docker exec rigcontrol-ws python3 -c \"{py}\" 2>/dev/null)\n"
               '[ -n "$RIGCONTROL_TOKEN" ] || { echo "no token for the private Update location found ( Settings > Server > Tokens, or PRIVATE_UPDATE_TOKEN in .env ), nothing was done"; exit 1; }\n'
               f"export RIGCONTROL_TOKEN\n{ghget}\n" + pre)
    lines = out.split("\n")
    i = 0
    while i < len(lines) and lines[i].startswith("#"):
        i += 1
    out = "\n".join(lines[:i] + [pre] + lines[i:])
    return out.replace("sudo bash", "sudo --preserve-env=RIGCONTROL_RAW_ROOT,RIGCONTROL_ZIP_URL" + (",RIGCONTROL_TOKEN" if private else "") + " bash")
@router.get("/api/docs-file")
async def docs_file(repo: str, path: str):
    """A .md page of an update location for Settings > Docs ( public repo without a token, private with the update location token ): the dashboard page can not send the token itself"""
    loc = _parse_update_location(repo)
    if not loc:
        raise HTTPException(400, "the repo must look like owner/repo ( or owner/repo@branch )")
    if not re.match(r"^[A-Za-z0-9_.\-/ ]+\.md$", path) or ".." in path.split("/"):
        raise HTTPException(400, "only .md pages can be opened")
    url = f"https://raw.githubusercontent.com/{loc[0]}/{loc[1]}/{path.replace(' ', '%20')}"
    try:
        data = await asyncio.to_thread(_mirror_http_get, url, "")
    except Exception as e:
        tok = _repo_token()
        if not tok:
            raise HTTPException(502, f"could not load it ( {e} ), if the repo is private save a token in Settings > Server > Tokens")
        try:
            data = await asyncio.to_thread(_mirror_http_get, url, tok)
        except Exception as e2:
            raise HTTPException(502, f"could not load it ( {e}; with the token: {e2} )")
    return Response(content=data, media_type="text/plain; charset=utf-8")
@router.post("/api/worker-mirror/test-location")
async def worker_mirror_test_location(request: Request):
    """Looks at the saved update location: its SHA256SUMS must download and list the install scripts. Tries without the GitHub Token first, then with it:
    the answer is saved ( needs_token ) and decides whether the mirror sync sends the token"""
    repo, branch = mirror_source()
    try:
        body = await request.json()
    except Exception:
        body = {}
    body = body if isinstance(body, dict) else {}
    typed_tok = str(body.get("token") or "").strip()   # Test token: the token and / or repo typed in the GitHub Token tab, nothing is saved
    loc = re.sub(r"\.git$", "", re.sub(r"^https?://(?:www\.)?github\.com/", "", str(body.get("repo") or "").strip()).rstrip("/"))
    if loc:
        parsed = _parse_update_location(loc)
        if not parsed:
            return {"ok": False, "needs_token": False, "message": "the repo must look like owner/repo ( or owner/repo@branch )"}
        repo, branch = parsed
    typed = bool(typed_tok or loc)   # nothing is saved when something was typed
    tok = typed_tok or _repo_token()
    where = repo + ("" if branch == "main" else "@" + branch)
    url = f"https://raw.githubusercontent.com/{repo}/{branch}/SHA256SUMS"
    data, how, err = None, "", ""
    try:
        data = await asyncio.to_thread(_mirror_http_get, url, "")
        how = "public, no token needed"
        if not typed:
            worker_mirror["needs_token"] = False
    except Exception as e:
        err = str(e)
    if data is None and tok:
        try:
            data = await asyncio.to_thread(_mirror_http_get, url, tok)
            how = "private, works with the token ( test only, nothing saved )" if typed else "private, works with the GitHub Token ( saved: the token is used for this location )"
            if not typed:
                worker_mirror["needs_token"] = True
        except Exception as e:
            err += f"; with the GitHub Token: {e}"
    if data is None:
        if not typed:
            worker_mirror["needs_token"] = False
            await save_all_settings_async()
        return {"ok": False, "needs_token": False, "message": f"{where}: SHA256SUMS could not be downloaded ( {err} )" + ( "" if tok else ". If the repo is private, save a GitHub Token in Settings > Server > Tokens ( Update location token ) and test again" ) + ( ". 404 means: the repo or branch name is wrong, the repo has no SHA256SUMS at its top level ( run tools\\make-sha256sums.bat and push ), or the token cannot read this repo ( classic token: repo scope, fine-grained: this repo with Contents: Read )" if "404" in err else "" ) + "."}
    if not typed:
        await save_all_settings_async()
    sums = _mirror_parse_sums(data.decode("utf-8", "replace"))
    if not sums:
        return {"ok": False, "needs_token": bool(worker_mirror.get("needs_token")), "message": f"{where}: SHA256SUMS has no files in it ( run tools\\make-sha256sums.bat and push )"}
    need = ["rigcontrol_dashboard_server_pi/install.sh", "rigcontrol_agent/install.sh"]
    missing = [n for n in need if n not in sums]
    if missing:
        return {"ok": False, "needs_token": bool(worker_mirror.get("needs_token")), "message": f"{where}: SHA256SUMS lists {len(sums)} files but not {', '.join(missing)}"}
    _repo_history_add(where)   # a repo that passed a test ( Save or the Test token button ) goes into the Update location dropdown
    await save_all_settings_async()
    return {"ok": True, "needs_token": bool(worker_mirror.get("needs_token")), "message": f"{where}: OK, {how}. SHA256SUMS lists {len(sums)} files, the install scripts are in it"}
def mirror_repo_zip() -> Optional[Path]:
    """The mirror's copy of the repo as one zip ( top folder like a GitHub zip ) for install.sh --update, rebuilt when SHA256SUMS changed"""
    import zipfile
    cur = MIRROR_DIR / "current"
    sums = cur / "SHA256SUMS"
    if not sums.is_file():
        return None
    key = hashlib.sha256(sums.read_bytes()).hexdigest()[:16]
    out = MIRROR_DIR / f"repo-{key}.zip"
    if out.is_file():
        return out
    for old in MIRROR_DIR.glob("repo-*.zip"):
        old.unlink(missing_ok=True)
    tmp = MIRROR_DIR / f"repo-{key}.tmp"
    with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as zf:
        for f in sorted(cur.rglob("*")):
            if f.is_file():
                rel = f.relative_to(cur).as_posix()
                zi = zipfile.ZipInfo("RigControl-public-main/" + rel, date_time=time.gmtime(f.stat().st_mtime)[:6])
                zi.compress_type = zipfile.ZIP_DEFLATED
                zi.external_attr = (0o755 if rel.endswith(".sh") else 0o644) << 16
                zf.writestr(zi, f.read_bytes())
    tmp.replace(out)
    return out
@router.get("/mirror/{token}/_repo.zip")
async def mirror_repo_zip_route(token: str):
    if not (worker_mirror.get("enabled") or worker_mirror.get("needs_token")) or not secrets.compare_digest(token, str(worker_mirror.get("token") or "x")):
        raise HTTPException(status_code=404, detail="not found")
    f = await asyncio.to_thread(mirror_repo_zip)
    if not f:
        raise HTTPException(status_code=404, detail="not found")
    return FileResponse(f, media_type="application/zip", filename="repo.zip")
@router.get("/mirror/{token}/{path:path}")
async def mirror_file(token: str, path: str):
    if not (worker_mirror.get("enabled") or worker_mirror.get("needs_token")) or not secrets.compare_digest(token, str(worker_mirror.get("token") or "x")):
        raise HTTPException(status_code=404, detail="not found")
    root = (MIRROR_DIR / "current").resolve()
    f = (root / path).resolve()
    if root not in f.parents or not f.is_file():
        raise HTTPException(status_code=404, detail="not found")
    return FileResponse(f, media_type="application/octet-stream")
# ---------------------------------------------------------------------------
# Miner download cache ( Settings > Server > Worker updates > miners ): the Ubuntu workers ask this server for the miner archive
# ( Miner-scripts/lib/01-miner_install.sh ); the server downloads it from the miner's host once, keeps it and serves it to every worker.
# Only https links to hosts of the miner templates ( or github.com / gitlab.com ) are fetched. The worker still checks the sha256 itself.
# ---------------------------------------------------------------------------
MIRROR_MINERS_KEEP = int(os.getenv("RIGCONTROL_MIRROR_MINERS_KEEP", "2") or 2)
MIRROR_MINER_MAX = 3 * 1024 * 1024 * 1024
mirror_miner_locks: Dict[str, threading.Lock] = {}
mirror_miner_locks_guard = threading.Lock()
def _mirror_miner_hosts() -> set:
    from urllib.parse import urlparse
    hosts = {"github.com", "gitlab.com"}
    try:
        for d in _known_miners().values():
            for k in ("install_url", "install_url_windows"):
                h = urlparse(str((d or {}).get(k) or "")).hostname
                if h:
                    hosts.add(h.lower())
    except Exception as e:
        log(f"[Mirror] could not read miners.json for the allowed hosts: {e}")
    return hosts
def _mirror_miner_group(url: str) -> str:
    from urllib.parse import urlparse
    p = urlparse(url)
    return p.netloc + re.sub(r"v?\d+(?:\.\d+)+(?:-[A-Za-z]+\d*)?", "#", p.path)
def _mirror_miner_check_url(url: str) -> str:
    import socket
    from urllib.parse import urlparse
    p = urlparse(url)
    if p.scheme != "https" or not p.hostname or p.username or p.password:
        return "only plain https links are mirrored"
    if p.hostname.lower() not in _mirror_miner_hosts():
        return f"{p.hostname} is not a host of a miner template"
    try:
        for ai in socket.getaddrinfo(p.hostname, 443, proto=socket.IPPROTO_TCP):
            ip = ipaddress.ip_address(ai[4][0])
            if ip.is_private or ip.is_loopback or ip.is_link_local or ip.is_reserved:
                return f"{p.hostname} resolves to a private address"
    except Exception as e:
        return f"{p.hostname} can not be resolved ( {e} )"
    return ""
def _mirror_miner_expected(url: str, sha_url: str) -> Tuple[str, str]:
    """( sha256, where it came from ) the miner's host publishes for url, ( "", reason ) when there is none"""
    import urllib.request
    from urllib.parse import unquote, quote
    fname = unquote(url.split("?")[0].rsplit("/", 1)[-1])
    why = "no checksum link and not a GitHub release"
    m = re.match(r"^https://github\.com/([^/]+)/([^/]+)/releases/download/([^/]+)/([^/?#]+)", url)
    if m:
        owner, repo, tag, _f = (unquote(x) for x in m.groups())
        try:
            tok = str(miner_version_check.get("github_token") or "").strip() or os.environ.get("GITHUB_TOKEN", "").strip()
            doc = json.loads(_mirror_http_get(f"https://api.github.com/repos/{owner}/{repo}/releases/tags/{quote(tag)}", tok, "application/vnd.github+json").decode("utf-8", "replace"))
            for a in doc.get("assets") or []:
                d = str(a.get("digest") or "")
                if a.get("name") == fname and d.lower().startswith("sha256:") and re.fullmatch(r"[0-9a-fA-F]{64}", d[7:]):
                    return d[7:].lower(), "GitHub release digest"
            why = "GitHub gives no digest for the file"
        except Exception as e:
            why = f"GitHub digest not available ( {e} )"
    if sha_url:
        bad = _mirror_miner_check_url(sha_url)
        if bad:
            return "", f"checksum link refused ( {bad} )"
        try:
            text = _mirror_http_get(sha_url).decode("utf-8", "replace")
            for ln in text.splitlines():
                mm = re.match(r"^\s*([0-9a-fA-F]{64})\s+\*?(\S+)\s*$", ln)
                if mm and os.path.basename(mm.group(2)) == fname:
                    return mm.group(1).lower(), "published checksum file"
            mm = re.search(r"\b([0-9a-fA-F]{64})\b", text)
            if mm:
                return mm.group(1).lower(), "published checksum file"
            return "", "the checksum file has no sha256 in it"
        except Exception as e:
            return "", f"checksum file not available ( {e} )"
    return "", why
def _mirror_sha_skipped(url: str) -> str:
    """name of the miner ( miners.json ) in the server's sha256 skip list that this download belongs to, "" when it is verified as usual"""
    skip = set(str(x) for x in (worker_mirror.get("sha_skip") or []))
    if not skip:
        return ""
    try:
        known = _known_miners()
    except Exception:
        return ""
    for name in sorted(skip):
        d = known.get(name)
        if not isinstance(d, dict):
            continue
        rp = miner_repo_for(name, d)
        if rp and re.match(r"^https://github\.com/" + re.escape(rp[0]) + r"/", url, re.I):
            return name
        for k in ("install_url", "install_url_windows"):
            pre = str(d.get(k) or "").split("%")[0]
            if len(pre) > 20 and url.startswith(pre):
                return name
    return ""
def _mirror_miner_keep(url: str) -> int:
    """how many versions of this miner the server cache keeps: "cache_keep" of the miner in miners.json ( 1 = the latest only ), else MIRROR_MINERS_KEEP"""
    try:
        known = _known_miners()
    except Exception:
        return MIRROR_MINERS_KEEP
    best = 0
    for name, d in known.items():
        if not isinstance(d, dict):
            continue
        try:
            n = int(d.get("cache_keep") or 0)
        except (TypeError, ValueError):
            n = 0
        if n < 1:
            continue
        rp = miner_repo_for(name, d)
        hit = bool(rp and re.match(r"^https://github\.com/" + re.escape(rp[0]) + r"/", url, re.I))
        for k in ("install_url", "install_url_windows"):
            pre = str(d.get(k) or "").split("%")[0]
            if len(pre) > 20 and url.startswith(pre):
                hit = True
        if hit:
            best = n if not best else min(best, n)
    return best or MIRROR_MINERS_KEEP
def _mirror_miner_check(blob: Path, meta: Path, url: str, sha_url: str, required: bool) -> Tuple[Path, str]:
    _sk = _mirror_sha_skipped(url)
    if _sk:
        return blob, f"not sha256 checked ( {_sk} is in the server's sha256 skip list )"
    expected, src = _mirror_miner_expected(url, sha_url)
    j = json.loads(meta.read_text(encoding="utf-8"))
    if expected:
        if expected != j.get("sha256"):
            blob.unlink(missing_ok=True)
            meta.unlink(missing_ok=True)
            raise RuntimeError(f"sha256 of the download does not match the {src} ( expected {expected}, got {j.get('sha256')} ), refused")
        j["verified"] = True
        meta.write_text(json.dumps(j), encoding="utf-8")
        return blob, f"sha256 verified ( {src} )"
    if required:
        raise RuntimeError(f"no sha256 to check it against ( {src} ) and the worker requires one")
    return blob, f"UNVERIFIED ( {src} )"
def mirror_miner_fetch_blocking(url: str, sha_url: str = "", required: bool = False) -> Tuple[Path, str]:
    """( file, note ): the file is checked against the sha256 the miner's host publishes, a mismatch or ( required ) no sha256 refuses it"""
    import urllib.request, shutil
    key = hashlib.sha256(url.encode()).hexdigest()[:40]
    d = MIRROR_DIR / "miners"
    d.mkdir(parents=True, exist_ok=True)
    blob, meta = d / f"{key}.bin", d / f"{key}.json"
    with mirror_miner_locks_guard:
        lock = mirror_miner_locks.setdefault(key, threading.Lock())
    with lock:
        if blob.is_file() and blob.stat().st_size > 0:
            os.utime(blob, None)
            try:
                if json.loads(meta.read_text(encoding="utf-8")).get("verified"):
                    return blob, "verified"
            except Exception:
                pass
            return _mirror_miner_check(blob, meta, url, sha_url, required)
        part = d / f"{key}.part"
        h = hashlib.sha256()
        size = 0
        req = urllib.request.Request(url, headers={"User-Agent": "rigcontrol-worker-mirror"})
        try:
            with urllib.request.urlopen(req, timeout=60) as r, open(part, "wb") as out:
                while True:
                    chunk = r.read(1024 * 256)
                    if not chunk:
                        break
                    size += len(chunk)
                    if size > MIRROR_MINER_MAX:
                        raise RuntimeError("file is larger than 3 GB")
                    h.update(chunk)
                    out.write(chunk)
            if size == 0:
                raise RuntimeError("empty download")
        except Exception:
            try:
                part.unlink()
            except OSError:
                pass
            raise
        part.replace(blob)
        meta.write_text(json.dumps({"url": url, "group": _mirror_miner_group(url), "size": size, "sha256": h.hexdigest(), "ts": time.time(), "verified": False}), encoding="utf-8")
        result = _mirror_miner_check(blob, meta, url, sha_url, required)
        # keep the newest MIRROR_MINERS_KEEP versions of each miner ( same link apart from the version number )
        group = _mirror_miner_group(url)
        same = []
        for m in d.glob("*.json"):
            try:
                j = json.loads(m.read_text(encoding="utf-8"))
            except Exception:
                continue
            if j.get("group") == group:
                same.append((float(j.get("ts") or 0), m))
        for _, m in sorted(same, reverse=True)[_mirror_miner_keep(url):]:
            m.with_suffix(".bin").unlink(missing_ok=True)
            m.unlink(missing_ok=True)
        return result
@router.get("/mirror/status")
async def mirror_public_status():
    return {"miners": bool(worker_mirror.get("miners")), "auto_miners": bool(worker_mirror.get("auto_miners")), "auto_workers": bool(worker_mirror.get("auto_workers")), "auto_restart": bool(worker_mirror.get("auto_restart")), "auto_containers": bool(worker_mirror.get("auto_containers")), "push_exclude": list(worker_mirror.get("push_exclude") or []), "sha_skip": list(worker_mirror.get("sha_skip") or []), "auto_exclude": list(_auto_exclude_default() if worker_mirror.get("auto_exclude") is None else worker_mirror.get("auto_exclude")), "verify": bool(worker_mirror.get("verify"))}
mirror_latest_cache: Dict[str, Tuple[float, str]] = {}
def _mirror_latest_repos() -> set:
    repos = {str(r).lower() for r in MINER_BUILTIN_REPOS.values()}
    try:
        for name, d in _known_miners().items():
            rp = miner_repo_for(name, d)
            if rp:
                repos.add(rp[0].lower())
    except Exception:
        pass
    return repos
@router.get("/mirror/latest")
async def mirror_latest(repo: str = "", asset: str = ""):
    """The latest release tag of a miner repo ( what the worker's miner install asks GitHub for ), looked up by the server, cached 10 minutes"""
    if not worker_mirror.get("miners"):
        raise HTTPException(status_code=403, detail="miner mirror is off")
    if not re.match(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", repo) or repo.lower() not in _mirror_latest_repos():
        raise HTTPException(status_code=403, detail="not a miner repo of the templates")
    if asset and not re.match(r"^[A-Za-z0-9._%+-]{1,200}$", asset):
        raise HTTPException(status_code=400, detail="bad asset name")
    ckey = repo.lower() + ("|" + asset if asset else "")
    hit = mirror_latest_cache.get(ckey)
    if hit and time.time() - hit[0] < 600:
        return {"tag": hit[1]}
    try:
        if asset:
            j = await asyncio.to_thread(github_latest_tag_with_asset, repo, asset, "")
            j = {"tag_name": j}
        else:
            j = await asyncio.to_thread(_github_json, f"https://api.github.com/repos/{repo}/releases/latest")
    except Exception as e:
        await push_action_notice_to_ws(f"Miner mirror: latest release of {repo} could not be looked up: {e}", fail=True)
        raise HTTPException(status_code=502, detail=f"GitHub lookup failed: {e}")
    tag = str((j or {}).get("tag_name") or "") if isinstance(j, dict) else ""
    if tag:
        mirror_latest_cache[ckey] = (time.time(), tag)
    return {"tag": tag}
@router.get("/mirror/miner")
async def mirror_miner(u: str = "", s: str = "", r: int = 0):
    if not worker_mirror.get("miners"):
        raise HTTPException(status_code=403, detail="miner mirror is off")
    bad = _mirror_miner_check_url(u)
    if bad:
        await push_action_notice_to_ws(f"Miner mirror refused {u[:120]}: {bad}", fail=True)
        raise HTTPException(status_code=403, detail=bad)
    name = u.rsplit("/", 1)[-1] or "miner"
    try:
        had = (MIRROR_DIR / "miners" / f"{hashlib.sha256(u.encode()).hexdigest()[:40]}.bin").is_file()
        if not had:
            await push_action_notice_to_ws(f"Miner mirror: downloading {name} to the server for the workers")
        blob, note = await asyncio.to_thread(mirror_miner_fetch_blocking, u, s.strip(), bool(r))
    except Exception as e:
        await push_action_notice_to_ws(f"Miner mirror could not provide {u[:160]}: {e}", fail=True)
        raise HTTPException(status_code=502, detail=f"server could not provide the miner: {e}")
    if note.startswith("UNVERIFIED"):
        await push_action_notice_to_ws(f"Miner mirror: {name} {note}", fail=True)
    elif not had:
        await push_action_notice_to_ws(f"Miner mirror: {name} {note}")
    return FileResponse(blob, media_type="application/octet-stream", filename=name)
@router.get("/api/worker-mirror")
async def worker_mirror_status():
    return {"enabled": bool(worker_mirror.get("enabled")), "repo_token_set": bool(worker_mirror.get("repo_token")), "repo_history": list(worker_mirror.get("repo_history") or []), "repo_token_env": bool(os.environ.get("PRIVATE_UPDATE_TOKEN", "").strip()), "auto_miners": bool(worker_mirror.get("auto_miners")), "auto_workers": bool(worker_mirror.get("auto_workers")), "auto_restart": bool(worker_mirror.get("auto_restart")), "auto_containers": bool(worker_mirror.get("auto_containers")), "push_exclude": list(worker_mirror.get("push_exclude") or []), "auto_exclude": list(_auto_exclude_default() if worker_mirror.get("auto_exclude") is None else worker_mirror.get("auto_exclude")), "miners": bool(worker_mirror.get("miners")), "verify": bool(worker_mirror.get("verify")), "synced": worker_mirror.get("synced") or 0, "miners_synced": worker_mirror.get("miners_synced") or 0, "miners_note": worker_mirror.get("miners_note") or "", "files": worker_mirror.get("files") or 0,
            "error": worker_mirror.get("error") or "", "repo": _update_location_text(*mirror_source()), "default_repo": _update_location_text(MIRROR_REPO, MIRROR_BRANCH), "needs_token": bool(worker_mirror.get("needs_token")), "host": MIRROR_HOST, "port": MIRROR_PORT}
@router.put("/api/worker-mirror")
async def worker_mirror_set(payload: dict):
    if "enabled" in payload:
        worker_mirror["enabled"] = bool(payload.get("enabled"))
    if "miners" in payload:
        worker_mirror["miners"] = bool(payload.get("miners"))
    if "verify" in payload:
        worker_mirror["verify"] = bool(payload.get("verify"))
    if "auto_miners" in payload:
        worker_mirror["auto_miners"] = bool(payload.get("auto_miners"))
    if "auto_workers" in payload:
        worker_mirror["auto_workers"] = bool(payload.get("auto_workers"))
    if "auto_restart" in payload:
        worker_mirror["auto_restart"] = bool(payload.get("auto_restart"))
    if "auto_containers" in payload:
        worker_mirror["auto_containers"] = bool(payload.get("auto_containers"))
    if isinstance(payload.get("push_exclude"), list):
        worker_mirror["push_exclude"] = sorted({str(x) for x in payload["push_exclude"] if str(x)})
    if isinstance(payload.get("sha_skip"), list):
        worker_mirror["sha_skip"] = sorted({str(x) for x in payload["sha_skip"] if re.match(r"^[A-Za-z0-9_.\-]{1,80}$", str(x))})[:300]
    if isinstance(payload.get("auto_exclude"), list):
        worker_mirror["auto_exclude"] = sorted({str(x) for x in payload["auto_exclude"] if str(x)})
    if payload.get("repo_history_remove"):
        worker_mirror["repo_history"] = [x for x in (worker_mirror.get("repo_history") or []) if x != str(payload.get("repo_history_remove"))]
    if "repo_token" in payload:
        worker_mirror["repo_token"] = str(payload.get("repo_token") or "").strip()
        worker_mirror["needs_token"] = False   # Save finds it again
    if "repo" in payload:
        loc = str(payload.get("repo") or "").strip()
        loc = re.sub(r"^https?://(?:www\.)?github\.com/", "", loc).rstrip("/")
        loc = re.sub(r"\.git$", "", loc)
        if loc and not re.match(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+(?:@[A-Za-z0-9_./-]+)?$", loc):
            raise HTTPException(status_code=400, detail="update location must look like owner/repo ( or owner/repo@branch )")
        new_repo = "" if loc == _update_location_text(MIRROR_REPO, MIRROR_BRANCH) else loc
        if new_repo != str(worker_mirror.get("repo") or ""):
            worker_mirror["needs_token"] = False   # found for the old location, Save finds it again
        worker_mirror["repo"] = new_repo
    if worker_mirror.get("enabled"):
        _mirror_token()
    await save_all_settings_async()
    return await worker_mirror_status()
def _mirror_target_version(url_tpl, ver):
    """The version of a GitHub release link: the newest release that has the file the link names ( the latest, else an older one ), ver when it cannot be looked up"""
    m = re.match(r"^https://github\.com/([^/]+/[^/]+)/releases/download/[^/]+/([^/?#]+)$", url_tpl)
    if not m:
        return ver
    try:
        tag = github_latest_tag_with_asset(m.group(1), m.group(2), ver)
    except Exception as e:
        log(f"[Mirror] release lookup for {m.group(1)} failed: {e}")
        return ver
    return norm_ver(tag) if tag else ver
def mirror_miner_targets() -> List[Tuple[str, str, str]]:
    """( miner, link, checksum link ) of every miner template with a download link ( Linux and Windows ), the newest known version"""
    out = []
    try:
        known = _known_miners()
    except Exception:
        return out
    latest = _latest_versions()
    looked_up: Dict[Tuple[str, str], str] = {}   # one release lookup per link and version ( srbminer, trex ... share one )
    by_url: Dict[str, list] = {}   # download link -> [ template names that use it, checksum link ]
    for name, d in sorted(known.items()):
        if not isinstance(d, dict):
            continue
        ver0 = norm_ver(str(d.get("version") or latest.get(name) or "").strip())   # the template version: miners.json is the one source ( it is updated to the latest release just before the sync when the auto update is on )
        for k, sk in (("install_url", "install_sha256_url"), ("install_url_windows", "install_sha256_url_windows")):
            url = str(d.get(k) or "").strip()
            if not url or (not ver0 and "%VERSION" in url):
                continue
            if "%VERSION" in url:
                if (url, ver0) not in looked_up:
                    looked_up[(url, ver0)] = _mirror_target_version(url, ver0)
                ver = looked_up[(url, ver0)]
            else:
                ver = ver0
            url = fill_version(url, ver)
            if url in by_url:
                by_url[url][0].append(name)   # the same download of another template ( srbminer-cpu / -gpu, trex / t-rex ): once, all names kept
                continue
            sha = fill_version(str(d.get(sk) or "").strip().replace("%INSTALL_URL%", url), ver)
            by_url[url] = [[name], sha]
    for url, (names, sha) in by_url.items():
        out.append(("/".join(names), url, sha))
    return out
mirror_miners_running = {"on": False}
async def mirror_sync_miners_run() -> Tuple[int, int]:
    """Downloads and verifies the miners of the miner templates into the server cache; ( ok, failed ). ( 0, -1 ) when one is already running"""
    if mirror_miners_running["on"]:
        return 0, -1
    mirror_miners_running["on"] = True
    ok = bad = 0
    try:
        targets = mirror_miner_targets()
        _md = MIRROR_DIR / "miners"
        _files = [p for p in _md.glob("*.bin")] if _md.is_dir() else []
        await push_action_notice_to_ws(f"Miner mirror: syncing {len(targets)} miner downloads to the server ( cache folder {_md}: {len(_files)} file(s), {sum(p.stat().st_size for p in _files) // (1024 * 1024)} MB )")
        for name, url, sha in targets:
            _had = (_md / f"{hashlib.sha256(url.encode()).hexdigest()[:40]}.bin").is_file()
            bad_url = _mirror_miner_check_url(url)
            try:
                if bad_url:
                    raise RuntimeError(bad_url)
                try:
                    _blob, note = await asyncio.wait_for(asyncio.to_thread(mirror_miner_fetch_blocking, url, sha, False), 420)
                except asyncio.TimeoutError:
                    raise RuntimeError("no answer from the download after 7 minutes, skipped")
                ok += 1
                if note.startswith("UNVERIFIED"):
                    await push_action_notice_to_ws(f"Miner mirror: {name} {note}", fail=True)
                elif not _had:
                    await push_action_notice_to_ws(f"Miner mirror: {ok + bad}/{len(targets)} {name} {url.rsplit('/', 1)[-1]} downloaded, ok")
            except Exception as e:
                bad += 1
                await push_action_notice_to_ws(f"Miner mirror: {name} {url.rsplit('/', 1)[-1]} failed: {e}", fail=True)
        worker_mirror["miners_synced"] = time.time()
        worker_mirror["miners_note"] = f"{ok} ok" + (f", {bad} failed" if bad else "")
        await save_all_settings_async()
        await push_action_notice_to_ws(f"Miner mirror: sync done, {worker_mirror['miners_note']}", fail=bool(bad))
    finally:
        mirror_miners_running["on"] = False
    return ok, bad
def worker_agent_kind(rig: str) -> Optional[str]:
    """Same as the dashboard's detectAgentKind: windows, full ( Linux ), pi, None = offline or no data"""
    r = rigs.get(rig) or {}
    d = r.get("data")
    if r.get("online", True) is False or not isinstance(d, dict) or d.get("offline") or d.get("no_data"):
        return None
    hi = d.get("host_info") if isinstance(d.get("host_info"), dict) else {}
    if str(d.get("platform") or "").lower() == "windows" or str(hi.get("os") or "").lower().startswith("windows"):
        return "windows"
    if hi or isinstance(d.get("osn_info"), dict):
        return "full"
    return "pi"
def push_miners_command(restart: bool, behind: Optional[List[str]] = None) -> str:
    """Installs the miner of every miner-control slot flightsheet on the worker ( MC_INSTALL_ONLY ). With restart: the miner-control service is restarted
    only when a new version was installed, the service is running and it is not waiting for a container miner. The first line of the answer is
    RESULT: updated=n current=n skipped=n failed=n ( slots ), the exit code is not 0 when a slot failed"""
    tail = 'if echo "$out" | grep -q \'==== Installing \'; then if ! systemctl is-active --quiet "miner-control_$s.service"; then echo "miner updated, miner-control_$s.service is not running, not started"; elif [ "$(cat /run/rigcontrol/"$s"_mc_mode 2>/dev/null)" = waiting ]; then echo "miner updated, a container miner is running ( miner-control is waiting ), miner-control not restarted"; else echo "miner updated, restarting miner-control_$s.service"; sudo systemctl restart "miner-control_$s.service"; fi; else echo "miner already up to date, not restarted"; fi' if restart else 'echo "not restarted ( restart option off )"'
    bn = " ".join(sorted({re.sub(r"[^a-z0-9]", "", str(n).lower()) for n in (behind or []) if re.sub(r"[^a-z0-9]", "", str(n).lower())}))   # names of the miners found behind: a running slot whose flightsheet miner is not one of them is not installed
    return 'BN="' + bn + '"; nu=0; nc=0; nf=0; ns=0; R=""; for s in cpu gpu aux; do u=/etc/systemd/system/miner-control_$s.service; [ -f "$u" ] || continue; o=$(sed -n \'s/^Environment="OC_FILE=\\(.*\\)"/\\1/p\' "$u" | head -n1); [ -f "$o" ] || continue; systemctl is-active --quiet "miner-control_$s.service" && [ "$(cat /run/rigcontrol/"$s"_mc_mode 2>/dev/null)" != waiting ] || { ns=$((ns+1)); continue; }; if [ -n "$BN" ]; then j="$o"; [ "${o%.json}" = "$o" ] && j="${o%.conf}.json"; m=$(jq -r \'(.items[0].miner_alt // "") as $a | if ($a|length)>0 then $a else (.items[0].miner // "") end\' "$j" 2>/dev/null | tr \'A-Z\' \'a-z\' | tr -cd \'a-z0-9\'); hit=0; if [ -n "$m" ] && [ "$m" != custom ]; then for b in $BN; do case "$m" in "$b"*) hit=1;; esac; case "$b" in "$m"*) hit=1;; esac; done; fi; [ "$hit" = 1 ] || { ns=$((ns+1)); continue; }; fi; R="$R== $s ( $o ) =="$\'\\n\'; if out=$(sudo env MC_INSTALL_ONLY=1 OC_FILE="$o" MINER_CONTROL_CONF=/etc/rigcontrol/miner-control.conf /usr/local/bin/miner-control.sh 2>&1); then R="$R$(echo "$out" | tail -n 25)"$\'\\n\'; if echo "$out" | grep -q \'==== Installing \'; then nu=$((nu+1)); elif echo "$out" | grep -q \'skipping install\'; then ns=$((ns+1)); else nc=$((nc+1)); fi; R="$R$(' + tail + ')"$\'\\n\'; else R="$R$(echo "$out" | tail -n 25)"$\'\\n\'"miner install failed for $s, not restarted"$\'\\n\'; nf=$((nf+1)); fi; done; echo "RESULT: updated=$nu current=$nc skipped=$ns failed=$nf"; printf \'%s\\n\' "$R"; [ "$nf" -eq 0 ]'
def container_miner_restart_names(rig: str) -> List[str]:
    """Same rule as the dashboard's restart of container miners ( containerRestartTargets, mode all ): a Linux worker that mines from docker containers ( no active miner-control service, a miner reporting algorithms ) gives the names of its containers that run a miner ( the agent flags them )"""
    r = rigs.get(rig) or {}
    d = r.get("data")
    if r.get("online", True) is False or not isinstance(d, dict) or d.get("offline") or d.get("no_data"):
        return []
    if worker_agent_kind(rig) not in ("full", "pi"):
        return []
    for k in ("cpu", "gpu", "aux"):
        svc = d.get(f"{k}_service")
        if isinstance(svc, dict) and svc.get("state") == "active" and svc.get("mc_mode") != "waiting":
            return []
    mining = any(str(k).startswith("miner_") and isinstance(v, dict) and v.get("algorithms") for k, v in d.items())
    if not mining:
        return []
    ok = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_.-]*$")
    # only the containers the agent reports as running a miner ( "miner" in the docker list, set by an updated agent ); without it nothing is restarted
    return [str(c.get("name")) for c in (d.get("docker") or []) if isinstance(c, dict) and c.get("miner") and ok.match(str(c.get("name") or ""))]
cmd_response_watchers: Dict[str, Any] = {}
def _auto_reply_digest(stdout: str, stderr: str) -> str:
    keys = ("RESULT:", "miner updated", "already up to date", "not restarted", "install failed", "restarting", "not running", "container miner", "no current", "ERROR", "FAILED")
    lines = [l.strip() for l in str(stdout or "").splitlines() if l.strip() and not l.startswith("[RAW EXECUTION]")]
    pick = [l for l in lines if any(k in l for k in keys)] or lines[-2:]
    if not pick:
        err = [l.strip() for l in str(stderr or "").splitlines() if l.strip()]
        pick = err[-1:]
    return " | ".join(pick[:6])[:300]
async def auto_send_watched(label: str, rigs: List[str], command: str, timeout: int = 900, notes: Optional[Dict[str, str]] = None) -> Tuple[int, int, int]:
    """Sends a command from the server itself and posts one Action Output line per worker reply and, when all replied ( or after timeout seconds ), a summary; ( ok, failed, no reply )"""
    cmd_id = new_cmd_id("auto")
    waiting = set(rigs)
    results: Dict[str, bool] = {}
    tot = {"updated": 0, "current": 0, "skipped": 0, "failed": 0, "seen": 0}   # sums of the RESULT: lines of a miner install
    done = asyncio.Event()
    def on_reply(data: dict):
        rig = data.get("rig")
        if rig not in waiting:
            return
        waiting.discard(rig)
        rc = data.get("returncode")
        mres = re.search(r"RESULT: updated=(\d+) current=(\d+) skipped=(\d+) failed=(\d+)", str(data.get("stdout") or ""))
        if mres:
            tot["seen"] += 1
            for k, v in zip(("updated", "current", "skipped", "failed"), mres.groups()):
                tot[k] += int(v)
        ok = rc == 0
        results[rig] = ok
        text = f"{label} - {rig}: " + ("OK" if ok else f"failed ( exit {rc} )")
        digest = _auto_reply_digest(data.get("stdout") or "", data.get("stderr") or "")
        note = (notes or {}).get(rig)
        if ok and mres and int(mres.group(1)) == 0 and int(mres.group(4)) == 0:
            if not waiting:
                done.set()
            return   # a miner install that changed nothing and did not fail: no line for this worker
        spawn_bg(push_action_notice_to_ws(text + (f": {digest}" if digest else "") + (f" | {note}" if note else ""), fail=not ok))
        if not waiting:
            done.set()
    cmd_response_watchers[cmd_id] = on_reply
    try:
        res = await send_command({"rigs": list(rigs), "command": command, "id": cmd_id})
        if isinstance(res, dict) and res.get("error"):
            await push_action_notice_to_ws(f"{label} not sent: {res['error']}", fail=True)
            return 0, 0, len(rigs)
        try:
            await asyncio.wait_for(done.wait(), timeout)
        except asyncio.TimeoutError:
            pass
    finally:
        cmd_response_watchers.pop(cmd_id, None)
    ok = sum(1 for v in results.values() if v)
    bad = len(results) - ok
    none = len(rigs) - len(results)
    miner_sum = ( f" - miners ( slots ): {tot['updated']} updated, {tot['current']} already up to date" + ( f", {tot['skipped']} not running or without a miner" if tot["skipped"] else "" ) + ( f", {tot['failed']} failed" if tot["failed"] else "" ) ) if tot["seen"] else ""
    await push_action_notice_to_ws(f"{label} done: {ok} OK, {bad} failed" + miner_sum + (f", {none} did not reply ( offline, the command is re-sent when they report in )" if none else ""), fail=bool(bad or none))
    return ok, bad, none
def _auto_exclude_default() -> list:
    """Miner Versions worker list not saved yet: the Push to workers list plus the worker that runs the dashboard ( reports the rigcontrol-ws container ) left out"""
    out = set(worker_mirror.get("push_exclude") or [])
    for n, info in list(rigs.items()):
        try:
            dk = ((info or {}).get("data") or {}).get("docker") or []
            if any(isinstance(c, dict) and str(c.get("name") or "").lower() == "rigcontrol-ws" for c in dk):
                out.add(n)
        except Exception:
            pass
    return sorted(out)


async def mirror_push_miners_auto() -> None:
    """After the cache sync: install the miners on the Linux workers that are online and not left out in the Miner Versions tab worker list"""
    _ax = worker_mirror.get("auto_exclude")   # own worker list of the Miner Versions tab ( not set yet: the old Push to workers list )
    skip = set(_auto_exclude_default() if _ax is None else _ax)
    targets = sorted(r for r in list(rigs.keys()) if r not in skip and worker_agent_kind(r) in ("full", "pi", "windows"))
    if not targets:
        await push_action_notice_to_ws("Auto miner update: no online worker to update")
        return
    # only the workers whose running miner reports an older version than the latest release ( what the Miner Versions tab lists )
    _behind = {w["rig"] for u in miner_updates_list() for w in u["workers"]}
    _ok = [r for r in targets if r in _behind]
    if _ok and len(_ok) < len(targets):   # nobody behind: the one line below is enough
        _known_v = {r for per in (miner_version_check.get("seen") or {}).values() if isinstance(per, dict) for r in per}
        _rest = [r for r in targets if r not in _behind]
        _unk = sum(1 for r in _rest if r not in _known_v)
        await push_action_notice_to_ws(f"Auto miner update: {len(_rest) - _unk} up to date" + (f", {_unk} version not known" if _unk else ""))
    targets = _ok
    if not targets:
        await push_action_notice_to_ws("Auto miner update: no worker is behind, nothing to install")
        return
    restart = bool(worker_mirror.get("auto_restart"))
    containers = restart and bool(worker_mirror.get("auto_containers"))
    await push_action_notice_to_ws(f"Auto miner update: installing the miners on {len(targets)} worker(s)" + ( ", restarting where a new version was installed" + (" ( and the container miners )" if containers else "") if restart else ", no restart"))
    async def run():
        try:
            notes = {}
            if containers:
                for rig in targets:
                    names = container_miner_restart_names(rig)
                    if names:
                        notes[rig] = "Container restart: " + ", ".join(names) + " ( EXPERIMENTAL, only when the container miner reports an older version than the latest release )"
            _lin = [r for r in targets if worker_agent_kind(r) != "windows"]
            _win = [r for r in targets if worker_agent_kind(r) == "windows"]
            if _lin:
                await auto_send_watched("Auto miner update" + (" ( Linux )" if _win else ""), _lin, push_miners_command(restart, sorted({u["name"] for u in miner_updates_list() for w in u["workers"] if w["rig"] in _lin})), notes=notes)
            if _win:
                # Windows: the miner-control of the worker installs ( and with restart restarts the running slot ) only the miners that are behind
                _wn = sorted({re.sub(r"[^A-Za-z0-9._+-]", "", u["name"]) for u in miner_updates_list() for w in u["workers"] if w["rig"] in _win})
                await auto_send_watched("Auto miner update ( Windows )", _win, f"windows.miners.update restart={1 if restart else 0} miners={','.join(_wn)}")
            if containers:
                # the container miner has its own version ( what the miner in the container reports ), not the one of the install above
                behind = {w["rig"]: f"{u['name']} {w['current']} -> {u['latest']}" for u in miner_updates_list() for w in u["workers"]}
                for rig in targets:
                    names = container_miner_restart_names(rig)
                    if names and rig not in behind:
                        if not any(isinstance(v, dict) and rig in v for v in (miner_version_check.get("seen") or {}).values()):
                            await push_action_notice_to_ws(f"{rig}: container miner version not known, not restarted - [container]")
                    elif names:
                        await push_action_notice_to_ws(f"EXPERIMENTAL auto miner update: restarting the container miners on {rig} with sudo docker restart: {', '.join(names)} ( {behind[rig]} )", persist=True, fail=True)
                        await auto_send_watched("Auto miner update ( container miners )", [rig], "sudo docker restart " + " ".join(names), timeout=300)
        except Exception as e:
            log(f"[Mirror] auto miner update failed: {e}")
    spawn_bg(run())
@router.post("/api/worker-mirror/sync-miners")
async def worker_mirror_sync_miners():
    ok, bad = await mirror_sync_miners_run()
    if bad < 0:
        return {"ok": False, "error": "a miner sync is already running"}
    out = await worker_mirror_status()
    out["ok"] = bad == 0
    return out
@router.post("/api/worker-mirror/check")
async def worker_mirror_check():
    """One SHA256SUMS check ( the repo is downloaded when it changed ) for a dialog that sends several updates: its commands carry # MIRROR_CHECKED=1 and do not check again"""
    if not worker_mirror.get("enabled"):
        return {"enabled": False, "ok": True}
    err = await mirror_ensure_fresh(label="Worker update mirror")
    return {"enabled": True, "ok": err is None, "error": err or ""}
@router.post("/api/worker-mirror/sync")
async def worker_mirror_sync():
    err = await mirror_ensure_fresh(force=True)
    out = await worker_mirror_status()
    out["ok"] = err is None
    return out
@router.post("/command")
async def send_command(payload: dict):
    rigs_list = payload.get("rigs", [])
    command = payload.get("command")
    if not command or not rigs_list:
        return {"error": "missing rigs or command"}
    cmd_id = str(payload.get("id") or "")
    if not re.match(r"^auto-\d+-\d+$", cmd_id):
        cmd_id = new_cmd_id("cmd")   # taken before any await ( mirror check ): workers refuse a command older than the last one they ran
    override = None
    mirror_checked = bool(re.search(r"^# MIRROR_CHECKED=1\r?$", command, re.M))   # the dialog checked the repo once for all its commands ( /api/worker-mirror/check )
    if mirror_checked:
        command = re.sub(r"^# MIRROR_CHECKED=1\r?\n?", "", command, count=1, flags=re.M)
    _ul = re.search(r"^# UPDATE_LOCATION=(.*?)\r?$", command, re.M)
    if _ul:
        # Update Server dialog: an update location for this update only ( the saved Update location setting is not changed )
        command = re.sub(r"^# UPDATE_LOCATION=.*\r?\n?", "", command, count=1, flags=re.M)
        _loc = _parse_update_location(_ul.group(1).strip())
        if _ul.group(1).strip() and "rigcontrol_dashboard_server_pi/" in command:
            if not _loc:
                return {"error": "the update location must look like owner/repo ( or owner/repo@branch )"}
            _private, _err = await asyncio.to_thread(_probe_location, _loc[0], _loc[1])
            if _err:
                await push_action_notice_to_ws(f"Update location {_update_location_text(*_loc)}: {_err}, nothing was sent", fail=True)
                return {"error": f"update location {_update_location_text(*_loc)}: {_err}"}
            override = (_loc[0], _loc[1], _private)
    if not mirror_wants(command):
        command = server_update_rewrite(command, override)
    if mirror_wants(command):
        is_server_cmd = "rigcontrol_dashboard_server_pi/" in str(command)
        label = "Server update, private repo copy on this server" if is_server_cmd else "Worker update mirror"
        mirror_err = None if mirror_checked else await mirror_ensure_fresh(label=label)
        if mirror_err:
            await push_action_notice_to_ws(f"{label} failed, nothing was sent: " + mirror_err, fail=True)
            return {"error": ("copy of the private repo could not be updated: " if is_server_cmd else "mirror sync failed: ") + mirror_err}
        command = mirror_rewrite(command)
    msg = {"id": cmd_id, "command": command}
    for rig in rigs_list:
        topic = f"rigcontrol/{rig}/cmd"
        pending_cmds[rig] = {"id": cmd_id, "command": command, "sent_at": time.time(), "last_try": time.time()}
        _svc_changes = note_service_cmd(rig, command)
        if note_applied_cmd(rig, command) or _svc_changes:
            await asyncio.to_thread(save_all_settings)
        if _svc_changes:
            if rigs.get(rig, {}).get("online", True) == False:
                await push_action_notice_to_ws(f"{rig} is offline: {', '.join(_svc_changes)}, applied when it boots!")
        await mqtt_publish(topic, sign_cmd_msg(rig, msg))
        log(f"[CMD] Sent command to {rig}: {command!r}")
    return {
        "status": "sent",
        "id": cmd_id,
        "rigs": rigs_list
    }
@router.post("/api/stats/request")
async def request_stats_history(payload: dict):
    rig = payload.get("rig")
    req_id = payload.get("id")
    days = payload.get("days", 1)
    limit = payload.get("limit")
    start_date = payload.get("start_date")
    try:
        limit = int(limit) if limit is not None else STATS_DEFAULT_POINTS
    except (TypeError, ValueError):
        limit = STATS_DEFAULT_POINTS
    if limit < 1 or limit > STATS_MAX_POINTS:
        limit = STATS_MAX_POINTS
    if not rig or not req_id:
        raise HTTPException(status_code=400, detail="missing rig or id")
    try:
        days = round(float(days), 4)
        if not days >= 0.0417:
            days = 0.0417
        if days == int(days):
            days = int(days)
    except (TypeError, ValueError):
        days = 1
    if start_date is not None:
        try:
            datetime.fromisoformat(str(start_date).replace("Z", "+00:00"))
        except (TypeError, ValueError):
            log(f"[STATS_REQUEST] Ignoring invalid start_date from client: {start_date!r}")
            start_date = None
    msg = {"id": req_id, "days": days}
    if limit is not None:
        msg["limit"] = limit
    if start_date:
        msg["start_date"] = start_date
    topic = f"rigcontrol/{rig}/stats_request"
    msg["sid"] = new_cmd_id("stats")
    await mqtt_publish(topic, sign_msg(rig, msg, "stats_request", {"id": req_id, "days": days, "limit": limit, "start_date": start_date or None}, id_field="sid"))
    log(f"[STATS_REQUEST] Sent to {rig}: days={days} limit={limit} start_date={start_date} id={req_id}")
    return {"status": "sent", "id": req_id, "rig": rig, "days": days, "start_date": start_date}
@router.post("/api/stats/control")
async def stats_control_for_rigs(payload: dict):
    rigs_list = payload.get("rigs", [])
    if not rigs_list:
        raise HTTPException(status_code=400, detail="missing rigs")
    msg = {}
    if "enabled" in payload and payload.get("enabled") is not None:
        msg["enabled"] = bool(payload.get("enabled"))
    if "interval_seconds" in payload and payload.get("interval_seconds") is not None:
        try:
            secs = int(payload.get("interval_seconds"))
            if secs >= 5:
                msg["interval_seconds"] = secs
        except (TypeError, ValueError):
            pass
    if "max_history_days" in payload and payload.get("max_history_days") is not None:
        try:
            days = int(payload.get("max_history_days"))
            if days >= 1:
                msg["max_history_days"] = days
        except (TypeError, ValueError):
            pass
    if not msg:
        raise HTTPException(status_code=400, detail="no valid settings provided")
    for rig in rigs_list:
        smsg = sign_server_msg(rig, "stats_control", msg)
        await mqtt_publish(f"rigcontrol/{rig}/server", smsg)
    log(f"[STATS_CONTROL] Sent to {len(rigs_list)} rig(s) {rigs_list}: {msg}")
    return {"status": "sent", "rigs": rigs_list, "settings": msg}
@router.get("/api/flightsheets")
def get_flightsheets():
    if USE_AWS_DB:
        if not flightsheets_table:
            log(f"[FS GET AWS] DynamoDB table not available")
            return []
        try:
            resp = flightsheets_table.scan()
            items = resp.get("Items", [])
            while "LastEvaluatedKey" in resp:
                resp = flightsheets_table.scan(ExclusiveStartKey=resp["LastEvaluatedKey"])
                items.extend(resp.get("Items", []))
            items = _dynamo_unpack_rows(items, "FlightsheetId")
            log(f"[FS GET AWS] Returning {len(items)} flightsheet items")
            return items
        except Exception as e:
            log(f"[FS GET AWS ERROR] Exception: {e}")
            return []
    else:
        try:
            resp = local_flightsheet_db.scan()
            items = resp.get("Items", [])
            log(f"[FS GET LOCAL] Returning {len(items)} flightsheet items")
            return items
        except Exception as e:
            log(f"[FS GET LOCAL ERROR] Exception: {e}")
            return []
@router.put("/api/flightsheets/{flightsheet_id}")
def put_flightsheet(flightsheet_id: str, payload: FlightSheetPutIn):
    log(f"[FS PUT] Saving flightsheet: {flightsheet_id}")
    now = int(time.time())
    if USE_AWS_DB:
        if not flightsheets_table:
            raise HTTPException(503, "AWS Flightsheets table not available")
        deleted = delete_flightsheet_if_exists(flightsheet_id)
        rows = [{"FlightsheetId": flightsheet_id, "GpuId": int(e.gpu), "Key": e.key.strip().upper(), "Value": e.value, "UpdatedAt": now} for e in payload.entries]
        for packed in _dynamo_pack_rows(rows, "FlightsheetId"):
            flightsheets_table.put_item(Item=packed)
        inserted = len(rows)
        log(f"[FS PUT AWS] Saved {inserted} entries for flightsheet {flightsheet_id}")
        try:
            local_deleted, local_inserted = local_flightsheet_db.put_flightsheet(
                flightsheet_id, payload.entries, now
            )
            log(f"[FS PUT LOCAL BACKUP] Also saved {local_inserted} entries locally")
        except Exception as e:
            log(f"[FS PUT LOCAL BACKUP ERROR] {e}")
    else:
        try:
            deleted, inserted = local_flightsheet_db.put_flightsheet(
                flightsheet_id, payload.entries, now
            )
            log(f"[FS PUT LOCAL] Saved {inserted} entries for flightsheet {flightsheet_id}")
        except Exception as e:
            log(f"[FS PUT LOCAL ERROR] Exception: {e}")
            raise HTTPException(500, f"Failed to save flightsheet: {e}")
    return {
        "status": "ok",
        "deleted": deleted if 'deleted' in locals() else 0,
        "inserted": inserted if 'inserted' in locals() else 0,
    }
@router.delete("/api/flightsheets/{flightsheet_id}")
def delete_flightsheet(flightsheet_id: str):
    log(f"[FS DELETE] Deleting flightsheet: {flightsheet_id}")
    if USE_AWS_DB:
        if not flightsheets_table:
            raise HTTPException(503, "AWS Flightsheets table not available")
        try:
            deleted = delete_flightsheet_if_exists(flightsheet_id)
            try:
                local_deleted = local_flightsheet_db.delete_flightsheet(flightsheet_id)
                log(f"[FS DELETE LOCAL CLEANUP] Also deleted {local_deleted} entries from local DB")
            except Exception as e:
                log(f"[FS DELETE LOCAL CLEANUP ERROR] {e}")
            log(f"[FS DELETE AWS] Deleted {deleted} entries for flightsheet {flightsheet_id}")
            return {
                "status": "deleted",
                "flightsheet_id": flightsheet_id,
                "deleted_count": deleted
            }
        except Exception as e:
            log(f"[FS DELETE AWS ERROR] Error: {e}")
            raise HTTPException(500, f"Failed to delete flightsheet: {e}")
    else:
        try:
            deleted = local_flightsheet_db.delete_flightsheet(flightsheet_id)
            log(f"[FS DELETE LOCAL] Deleted {deleted} entries for flightsheet {flightsheet_id}")
            return {
                "status": "deleted",
                "flightsheet_id": flightsheet_id,
                "deleted_count": deleted
            }
        except Exception as e:
            log(f"[FS DELETE LOCAL ERROR] Error: {e}")
            raise HTTPException(500, f"Failed to delete flightsheet: {e}")
@router.get("/api/overclocks")
def get_overclocks():
    try:
        resp = local_overclock_db.scan()
        items = resp.get("Items", [])
        log(f"[OC GET LOCAL] Returning {len(items)} overclock items")
        return items
    except Exception as e:
        log(f"[OC GET LOCAL ERROR] Exception: {e}")
        return []
@router.put("/api/overclocks/{overclock_id}")
def put_overclock(overclock_id: str, payload: OverclockPutIn):
    log(f"[OC PUT] Saving overclock: {overclock_id}")
    now = int(time.time())
    try:
        deleted, inserted = local_overclock_db.put_overclock(
            overclock_id, payload.entries, now
        )
        log(f"[OC PUT LOCAL] Saved {inserted} entries for overclock {overclock_id}")
    except Exception as e:
        log(f"[OC PUT LOCAL ERROR] Exception: {e}")
        raise HTTPException(500, f"Failed to save overclock: {e}")
    return {
        "status": "ok",
        "deleted": deleted,
        "inserted": inserted,
    }
@router.delete("/api/overclocks/{overclock_id}")
def delete_overclock(overclock_id: str):
    log(f"[OC DELETE] Deleting overclock: {overclock_id}")
    try:
        deleted = local_overclock_db.delete_overclock(overclock_id)
        log(f"[OC DELETE LOCAL] Deleted {deleted} entries for overclock {overclock_id}")
        return {
            "status": "deleted",
            "overclock_id": overclock_id,
            "deleted_count": deleted
        }
    except Exception as e:
        log(f"[OC DELETE LOCAL ERROR] Error: {e}")
        raise HTTPException(500, f"Failed to delete overclock: {e}")
@router.get("/api/saved-commands")
def get_saved_commands():
    try:
        resp = local_saved_command_db.scan()
        items = resp.get("Items", [])
        log(f"[CMD GET LOCAL] Returning {len(items)} saved command items")
        return items
    except Exception as e:
        log(f"[CMD GET LOCAL ERROR] Exception: {e}")
        return []
@router.put("/api/saved-commands/{command_id}")
def put_saved_command(command_id: str, payload: SavedCommandPutIn):
    log(f"[CMD PUT] Saving command: {command_id}")
    now = int(time.time())
    try:
        deleted, inserted = local_saved_command_db.put_command(command_id, payload.entries, now)
        log(f"[CMD PUT LOCAL] Saved {inserted} entries for command {command_id}")
    except Exception as e:
        log(f"[CMD PUT LOCAL ERROR] Exception: {e}")
        raise HTTPException(500, f"Failed to save command: {e}")
    return {
        "status": "ok",
        "deleted": deleted,
        "inserted": inserted,
    }
@router.delete("/api/saved-commands/{command_id}")
def delete_saved_command(command_id: str):
    log(f"[CMD DELETE] Deleting command: {command_id}")
    try:
        deleted = local_saved_command_db.delete_command(command_id)
        log(f"[CMD DELETE LOCAL] Deleted {deleted} entries for command {command_id}")
        return {
            "status": "deleted",
            "command_id": command_id,
            "deleted_count": deleted
        }
    except Exception as e:
        log(f"[CMD DELETE LOCAL ERROR] Error: {e}")
        raise HTTPException(500, f"Failed to delete command: {e}")
@router.get("/api/cmd-history")
def get_cmd_history():
    try:
        items = local_cmd_history_db.list_entries()
        log(f"[CMDHISTORY GET] Returning {len(items)} history entries")
        return items
    except Exception as e:
        log(f"[CMDHISTORY GET ERROR] Exception: {e}")
        return []
@router.post("/api/cmd-history")
def post_cmd_history(payload: CmdHistoryEntryIn):
    command = (payload.command or "").strip()
    if not command:
        raise HTTPException(400, "command is required")
    try:
        new_id = local_cmd_history_db.insert_entry(command)
        return {"status": "ok", "id": new_id}
    except Exception as e:
        log(f"[CMDHISTORY POST ERROR] Exception: {e}")
        raise HTTPException(500, f"Failed to record command history: {e}")
@router.delete("/api/cmd-history")
def delete_cmd_history(ids: str = None, clear_all: bool = False):
    if clear_all:
        try:
            deleted = local_cmd_history_db.clear_all()
            log(f"[CMDHISTORY DELETE] Cleared all history ({deleted} entries)")
            return {"status": "deleted", "deleted_count": deleted}
        except Exception as e:
            log(f"[CMDHISTORY DELETE ERROR] Exception: {e}")
            raise HTTPException(500, f"Failed to clear command history: {e}")
    if not ids:
        raise HTTPException(400, "ids or clear_all=true is required")
    try:
        id_list = [int(x) for x in ids.split(",") if x.strip()]
    except ValueError:
        raise HTTPException(400, "ids must be a comma-separated list of integers")
    if not id_list:
        raise HTTPException(400, "No ids provided")
    try:
        deleted = local_cmd_history_db.delete_entries(id_list)
        log(f"[CMDHISTORY DELETE] Deleted {deleted}/{len(id_list)} requested entries")
        return {"status": "deleted", "deleted_count": deleted, "requested_count": len(id_list)}
    except Exception as e:
        log(f"[CMDHISTORY DELETE ERROR] Exception: {e}")
        raise HTTPException(500, f"Failed to delete command history: {e}")
@router.get("/api/wallets")
def get_wallets():
    try:
        resp = local_wallet_db.scan()
        items = resp.get("Items", [])
        log(f"[Wallet GET LOCAL] Returning {len(items)} wallet items")
        return items
    except Exception as e:
        log(f"[Wallet GET LOCAL ERROR] Exception: {e}")
        return []
@router.put("/api/wallets/{wallet_id}")
def put_wallet(wallet_id: str, payload: WalletPutIn):
    log(f"[Wallet PUT] Saving wallet: {wallet_id}")
    now = int(time.time())
    try:
        deleted, inserted = local_wallet_db.put_wallet(
            wallet_id, payload.entries, now
        )
        log(f"[Wallet PUT LOCAL] Saved {inserted} entries for wallet {wallet_id}")
    except Exception as e:
        log(f"[Wallet PUT LOCAL ERROR] Exception: {e}")
        raise HTTPException(500, f"Failed to save wallet: {e}")
    return {
        "status": "ok",
        "deleted": deleted,
        "inserted": inserted,
    }
@router.delete("/api/wallets/{wallet_id}")
def delete_wallet(wallet_id: str):
    log(f"[Wallet DELETE] Deleting wallet: {wallet_id}")
    try:
        deleted = local_wallet_db.delete_wallet(wallet_id)
        log(f"[Wallet DELETE LOCAL] Deleted {deleted} entries for wallet {wallet_id}")
        return {
            "status": "deleted",
            "wallet_id": wallet_id,
            "deleted_count": deleted
        }
    except Exception as e:
        log(f"[Wallet DELETE LOCAL ERROR] Error: {e}")
        raise HTTPException(500, f"Failed to delete wallet: {e}")
@router.get("/api/watchdog-profiles")
def get_watchdog_profiles():
    try:
        resp = local_watchdog_profile_db.scan()
        items = resp.get("Items", [])
        log(f"[WD GET LOCAL] Returning {len(items)} watchdog profile items")
        return items
    except Exception as e:
        log(f"[WD GET LOCAL ERROR] Exception: {e}")
        return []
@router.put("/api/watchdog-profiles/{profile_id}")
def put_watchdog_profile(profile_id: str, payload: WatchdogProfilePutIn):
    log(f"[WD PUT] Saving watchdog profile: {profile_id}")
    now = int(time.time())
    try:
        deleted, inserted = local_watchdog_profile_db.put_profile(
            profile_id, payload.entries, now
        )
        log(f"[WD PUT LOCAL] Saved {inserted} entries for watchdog profile {profile_id}")
    except Exception as e:
        log(f"[WD PUT LOCAL ERROR] Exception: {e}")
        raise HTTPException(500, f"Failed to save watchdog profile: {e}")
    return {
        "status": "ok",
        "deleted": deleted,
        "inserted": inserted,
    }
@router.delete("/api/watchdog-profiles/{profile_id}")
def delete_watchdog_profile(profile_id: str):
    log(f"[WD DELETE] Deleting watchdog profile: {profile_id}")
    try:
        deleted = local_watchdog_profile_db.delete_profile(profile_id)
        log(f"[WD DELETE LOCAL] Deleted {deleted} entries for watchdog profile {profile_id}")
        return {
            "status": "deleted",
            "profile_id": profile_id,
            "deleted_count": deleted
        }
    except Exception as e:
        log(f"[WD DELETE LOCAL ERROR] Error: {e}")
        raise HTTPException(500, f"Failed to delete watchdog profile: {e}")
@router.get("/api/status-log")
def get_status_log(rig: Optional[str] = None, limit: int = 200, offset: int = 0, title_q: Optional[str] = None, content_q: Optional[str] = None, title_q_exclude: Optional[str] = None, content_q_exclude: Optional[str] = None, severity_include: Optional[str] = None, severity_exclude: Optional[str] = None):
    try:
        sev_inc = [s for s in (severity_include or "").split(",") if s]
        sev_exc = [s for s in (severity_exclude or "").split(",") if s]
        title_exc = bool(title_q_exclude)
        content_exc = bool(content_q_exclude)
        items = local_status_log_db.list_events(rig=rig or None, limit=limit, offset=offset, title_q=title_q or None, content_q=content_q or None, title_q_exclude=title_exc, content_q_exclude=content_exc, severity_include=sev_inc, severity_exclude=sev_exc)
        total = local_status_log_db.count_filtered(rig=rig or None, title_q=title_q or None, content_q=content_q or None, title_q_exclude=title_exc, content_q_exclude=content_exc, severity_include=sev_inc, severity_exclude=sev_exc)
        return {"items": items, "total": total, "limit": limit, "offset": offset}
    except Exception as e:
        log(f"[STATUSLOG GET ERROR] Exception: {e}")
        return []
@router.get("/api/status-log-counts")
def get_status_log_counts():
    try:
        return local_status_log_db.count_by_rig()
    except Exception as e:
        log(f"[STATUSLOG COUNTS ERROR] Exception: {e}")
        return {}
@router.get("/api/status-log-severity")
def get_status_log_severity():
    try:
        return local_status_log_db.severity_flags_by_rig()
    except Exception as e:
        log(f"[STATUSLOG SEVERITY ERROR] Exception: {e}")
        return {}
@router.get("/api/status-log/{event_id}")
def get_status_log_entry(event_id: int):
    try:
        entry = local_status_log_db.get_event(event_id)
        if entry is None:
            raise HTTPException(404, f"Status log entry {event_id} not found")
        return entry
    except HTTPException:
        raise
    except Exception as e:
        log(f"[STATUSLOG GET ENTRY ERROR] Exception: {e}")
        raise HTTPException(500, f"Failed to load status log entry: {e}")
_status_log_add_lock = asyncio.Lock()
@router.post("/api/status-log")
async def add_status_log_entry(payload: dict):
    """A reply to a command from a worker, kept in the Status Log ( one entry per reply, per worker, tagged [HISTORY], plus [WARN] etc. when given )"""
    rig = str(payload.get("rig") or "").strip()[:120]
    if not rig:
        raise HTTPException(400, "rig is required")
    sev = str(payload.get("severity") or "").upper()
    if sev not in ("WARN", "IMPORTANT", "CRITICAL"):
        sev = ""
    summary = str(payload.get("title") or "command reply").strip()[:200]
    details = str(payload.get("details") or "")[:20000]
    title = f"{rig}: [HISTORY] " + (f"[{sev}] " if sev else "") + summary
    try:
        # one at a time: many workers answer a command together ( an agent update on every worker ) and parallel inserts into the sqlite file failed with "database is locked"
        async with _status_log_add_lock:
            new_id = None
            for attempt in range(4):
                try:
                    new_id = await asyncio.to_thread(
                        local_status_log_db.insert_event,
                        rig=rig, algo="command", title=title, details=details, reasons="", actions=[],
                    )
                    break
                except Exception as e:
                    if attempt == 3 or "locked" not in str(e).lower():
                        raise
                    await asyncio.sleep(0.3 * (attempt + 1))
    except Exception as e:
        log(f"[STATUSLOG ADD ERROR] Exception: {e}")
        raise HTTPException(500, f"Failed to add status log entry: {e}")
    if new_id is None:
        raise HTTPException(500, "Failed to add status log entry")
    await push_status_log_event_to_ws({
        "id": new_id, "rig": rig, "algo": "command", "title": title,
        "created_at": time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime()), "no_link": True,
    })
    return {"id": new_id, "title": title}
@router.delete("/api/status-log")
def delete_status_log_entries(ids: str):
    try:
        id_list = [int(x) for x in ids.split(",") if x.strip()]
    except ValueError:
        raise HTTPException(400, "ids must be a comma-separated list of integers")
    if not id_list:
        raise HTTPException(400, "No ids provided")
    try:
        deleted = local_status_log_db.delete_events(id_list)
        log(f"[STATUSLOG DELETE] Deleted {deleted}/{len(id_list)} requested entries")
        return {"status": "deleted", "deleted_count": deleted, "requested_count": len(id_list)}
    except Exception as e:
        log(f"[STATUSLOG DELETE ERROR] Exception: {e}")
        raise HTTPException(500, f"Failed to delete status log entries: {e}")
@router.post("/api/set-interval")
async def set_refresh_interval(payload: dict):
    global BROADCAST_INTERVAL
    interval_seconds = payload.get("interval_seconds")
    if not isinstance(interval_seconds, (int, float)):
        raise HTTPException(
            status_code=400,
            detail="interval_seconds must be a number"
        )
    if interval_seconds < 1 or interval_seconds > 3600:
        raise HTTPException(
            status_code=400,
            detail="interval_seconds must be between 1 and 3600 seconds"
        )
    old_interval = BROADCAST_INTERVAL
    BROADCAST_INTERVAL = float(interval_seconds)
    os.environ["BROADCAST_INTERVAL"] = str(interval_seconds)
    log(f"[Interval] Changed broadcast interval from {old_interval}s to {BROADCAST_INTERVAL}s")
    await save_all_settings_async()
    async with clients_lock:
        clients = list(connected_clients)
    if clients:
        message = {
            "interval_changed": True,
            "old_interval": old_interval,
            "new_interval": BROADCAST_INTERVAL,
            "timestamp": time.time()
        }
        for ws in clients:
            try:
                await ws.send_json(message)
            except:
                pass
    return {
        "status": "success",
        "old_interval": old_interval,
        "new_interval": BROADCAST_INTERVAL,
        "message": f"Refresh interval set to {BROADCAST_INTERVAL} seconds"
    }
@router.post("/api/save-interval")
async def save_refresh_interval(payload: dict):
    interval_seconds = payload.get("interval_seconds")
    if not isinstance(interval_seconds, (int, float)):
        raise HTTPException(
            status_code=400,
            detail="interval_seconds must be a number"
        )
    if interval_seconds < 1 or interval_seconds > 3600:
        raise HTTPException(
            status_code=400,
            detail="interval_seconds must be between 1 and 3600 seconds"
        )
    try:
        env_file = await asyncio.to_thread(set_env_value, "BROADCAST_INTERVAL", interval_seconds)
        log(f"[Interval] Saved interval {interval_seconds}s to {env_file}")
        await save_all_settings_async()
        return {
            "status": "success",
            "message": f"Interval {interval_seconds}s saved to config file",
            "config_file": str(env_file)
        }
    except Exception as e:
        log(f"[Interval] Failed to save interval to file: {e}")
        raise HTTPException(
            status_code=500,
            detail=f"Failed to save interval to config file: {str(e)}"
        )
@router.post("/api/set-full-refresh")
async def set_full_refresh(payload: dict):
    enabled = payload.get("enabled")
    if not isinstance(enabled, bool):
        raise HTTPException(status_code=400, detail="enabled must be true or false")
    server_flags["full_refresh"] = enabled
    log(f"[Refresh] Full refresh with no dashboard open: {'on' if enabled else 'off'}")
    await save_all_settings_async()
    return {"status": "success", "enabled": enabled}
@router.post("/api/set-offline-ping-interval")
async def set_offline_ping_interval(payload: dict):
    global OFFLINE_PING_INTERVAL
    interval_seconds = payload.get("interval_seconds")
    if not isinstance(interval_seconds, (int, float)):
        raise HTTPException(
            status_code=400,
            detail="interval_seconds must be a number"
        )
    if interval_seconds < 10 or interval_seconds > 86400:
        raise HTTPException(
            status_code=400,
            detail="interval_seconds must be between 10 (10 sec) and 86400 (24 hours) seconds"
        )
    old_interval = OFFLINE_PING_INTERVAL
    OFFLINE_PING_INTERVAL = float(interval_seconds)
    os.environ["OFFLINE_PING_INTERVAL"] = str(interval_seconds)
    log(f"[Offline Ping] Changed interval from {old_interval}s to {OFFLINE_PING_INTERVAL}s")
    await save_all_settings_async()
    async with clients_lock:
        clients = list(connected_clients)
    if clients:
        message = {
            "offline_ping_interval_changed": True,
            "old_interval": old_interval,
            "new_interval": OFFLINE_PING_INTERVAL,
            "timestamp": time.time()
        }
        for ws in clients:
            try:
                await ws.send_json(message)
            except:
                pass
    return {
        "status": "success",
        "old_interval": old_interval,
        "new_interval": OFFLINE_PING_INTERVAL,
        "message": f"Offline ping interval set to {OFFLINE_PING_INTERVAL} seconds"
    }
@router.post("/api/save-offline-ping-interval")
async def save_offline_ping_interval(payload: dict):
    interval_seconds = payload.get("interval_seconds")
    if not isinstance(interval_seconds, (int, float)):
        raise HTTPException(
            status_code=400,
            detail="interval_seconds must be a number"
        )
    if interval_seconds < 10 or interval_seconds > 86400:
        raise HTTPException(
            status_code=400,
            detail="interval_seconds must be between 10 (10 sec) and 86400 (24 hours) seconds"
        )
    try:
        env_file = await asyncio.to_thread(set_env_value, "OFFLINE_PING_INTERVAL", interval_seconds)
        log(f"[Offline Ping] Saved interval {interval_seconds}s to {env_file}")
        await save_all_settings_async()
        return {
            "status": "success",
            "message": f"Offline ping interval {interval_seconds}s saved to config file",
            "config_file": str(env_file)
        }
    except Exception as e:
        log(f"[Offline Ping] Failed to save interval to file: {e}")
        raise HTTPException(
            status_code=500,
            detail=f"Failed to save interval to config file: {str(e)}"
        )
@router.post("/api/trigger-offline-ping")
async def trigger_offline_ping(payload: dict = None):
    global last_offline_ping_ts
    log(f"[Offline Ping] Manually triggered refresh ping")
    await mqtt_publish(
        CHECK_ALL_TOPIC,
        signed_check_msg("manual_offline_ping")
    )
    last_offline_ping_ts = time.time()
    return {
        "status": "success",
        "message": "Sent manual liveness check to all rigs"
    }
@router.post("/api/set-offline-threshold")
async def set_offline_threshold(payload: dict):
    global OFFLINE_THRESHOLD
    threshold_seconds = payload.get("threshold_seconds")
    if not isinstance(threshold_seconds, (int, float)):
        raise HTTPException(
            status_code=400,
            detail="threshold_seconds must be a number"
        )
    if threshold_seconds < 30 or threshold_seconds > 86400:
        raise HTTPException(
            status_code=400,
            detail="threshold_seconds must be between 30 (30 sec) and 86400 (24 hours) seconds"
        )
    old_threshold = OFFLINE_THRESHOLD
    OFFLINE_THRESHOLD = float(threshold_seconds)
    os.environ["OFFLINE_THRESHOLD"] = str(threshold_seconds)
    log(f"[Offline Threshold] Changed from {old_threshold}s to {OFFLINE_THRESHOLD}s")
    await save_all_settings_async()
    async with clients_lock:
        clients = list(connected_clients)
    if clients:
        message = {
            "offline_threshold_changed": True,
            "old_threshold": old_threshold,
            "new_threshold": OFFLINE_THRESHOLD,
            "timestamp": time.time()
        }
        for ws in clients:
            try:
                await ws.send_json(message)
            except:
                pass
    return {
        "status": "success",
        "old_threshold": old_threshold,
        "new_threshold": OFFLINE_THRESHOLD,
        "message": f"Offline notification threshold set to {OFFLINE_THRESHOLD} seconds"
    }
@router.post("/api/save-offline-threshold")
async def save_offline_threshold(payload: dict):
    threshold_seconds = payload.get("threshold_seconds")
    if not isinstance(threshold_seconds, (int, float)):
        raise HTTPException(
            status_code=400,
            detail="threshold_seconds must be a number"
        )
    if threshold_seconds < 30 or threshold_seconds > 86400:
        raise HTTPException(
            status_code=400,
            detail="threshold_seconds must be between 30 (30 sec) and 86400 (24 hours) seconds"
        )
    try:
        env_file = await asyncio.to_thread(set_env_value, "OFFLINE_THRESHOLD", threshold_seconds)
        log(f"[Offline Threshold] Saved threshold {threshold_seconds}s to {env_file}")
        await save_all_settings_async()
        return {
            "status": "success",
            "message": f"Offline threshold {threshold_seconds}s saved to config file",
            "config_file": str(env_file)
        }
    except Exception as e:
        log(f"[Offline Threshold] Failed to save threshold to file: {e}")
        raise HTTPException(
            status_code=500,
            detail=f"Failed to save threshold to config file: {str(e)}"
        )
@router.get("/api/offline-threshold")
async def get_offline_threshold():
    return {
        "offline_threshold": OFFLINE_THRESHOLD,
        "threshold_seconds": OFFLINE_THRESHOLD,
        "threshold_human": f"{int(OFFLINE_THRESHOLD // 3600)}h {int((OFFLINE_THRESHOLD % 3600) // 60)}m"
    }
def _mask_sms_numbers(settings: dict, request: Request) -> dict:
    if has_dashboard_access(request):
        return settings
    masked = dict(settings)
    for k in ("sms_primary_number", "sms_secondary_number"):
        if masked.get(k):
            masked[k] = ""
    masked["sms_numbers_hidden"] = True
    return masked
@router.get("/api/notification-settings")
async def get_notification_settings(request: Request):
    return _mask_sms_numbers(notification_settings, request)
@router.post("/api/debug-notification-apply")
async def debug_notification_apply(payload: dict):
    log(f"[Debug] Received notification settings payload: {json.dumps(payload, indent=2)}")
    fields_present = list(payload.keys())
    log(f"[Debug] Fields present in payload: {fields_present}")
    log(f"[Debug] sms_primary_enabled value: {payload.get('sms_primary_enabled', 'NOT PRESENT')}")
    log(f"[Debug] sms_secondary_enabled value: {payload.get('sms_secondary_enabled', 'NOT PRESENT')}")
    log(f"[Debug] sms_primary_number value: {payload.get('sms_primary_number', 'NOT PRESENT')}")
    log(f"[Debug] sms_secondary_number value: {payload.get('sms_secondary_number', 'NOT PRESENT')}")
    return {
        "status": "debug",
        "received_payload": payload,
        "current_settings": notification_settings
    }
def run_sms_enable_test(prev):
    """Blocking ( Twilio call ): texts each number whose SMS switch was just turned on, and turns the switch off again if the text fails"""
    result = {"tested": [], "failed": [], "errors": {}}
    if not notification_service:
        return result
    channels = (
        ("primary", ("sms_primary_enabled", "docker_sms_primary_enabled"), notification_service.send_sms, "sms_primary_number"),
        ("secondary", ("sms_secondary_enabled", "docker_sms_secondary_enabled"), notification_service.send_sms_secondary, "sms_secondary_number"),
    )
    for label, flags, send, number_key in channels:
        newly = [k for k in flags if notification_settings.get(k) and not prev.get(k)]
        if not newly:
            continue
        ok = False
        try:
            ok = bool(send("RigControl: SMS notifications were just turned on. If you got this text, SMS is working.", notification_settings.get(number_key)))
        except Exception as e:
            log(f"[Notifications] SMS test ({label}) error: {e}")
        result["tested"].append(label)
        if not ok:
            for k in newly:
                notification_settings[k] = False
            result["failed"].append(label)
            result["errors"][label] = (getattr(notification_service, "last_sms_error", "") or "unknown error")[:400]
            log(f"[Notifications] SMS test ({label}) failed, SMS turned off again")
        else:
            log(f"[Notifications] SMS test ({label}) sent")
    if result["failed"]:
        try:
            save_all_settings()
        except Exception as e:
            log(f"[Notifications] Could not save settings after a failed SMS test: {e}")
    return result
@router.post("/api/notification-settings")
async def update_notification_settings(settings: NotificationSettings):
    global notification_settings
    prev_settings = dict(notification_settings)
    log(f"[Notifications] Received settings: email_enabled={settings.email_enabled}, "
        f"sms_primary_enabled={settings.sms_primary_enabled}, "
        f"sms_secondary_enabled={settings.sms_secondary_enabled}")
    if settings.sms_primary_enabled and not settings.sms_primary_number:
        log("[Notifications] Warning: Primary SMS enabled but no phone number provided")
        settings.sms_primary_enabled = False
    if settings.sms_secondary_enabled and not settings.sms_secondary_number:
        log("[Notifications] Warning: Secondary SMS enabled but no phone number provided")
        settings.sms_secondary_enabled = False
    if settings.sms_primary_number:
        cleaned = ''.join(filter(str.isdigit, settings.sms_primary_number))
        if cleaned != settings.sms_primary_number:
            log(f"[Notifications] Cleaned primary number: {settings.sms_primary_number} -> {cleaned}")
            settings.sms_primary_number = cleaned
    if settings.sms_secondary_number:
        cleaned = ''.join(filter(str.isdigit, settings.sms_secondary_number))
        if cleaned != settings.sms_secondary_number:
            log(f"[Notifications] Cleaned secondary number: {settings.sms_secondary_number} -> {cleaned}")
            settings.sms_secondary_number = cleaned
    try:
        settings_dict = settings.model_dump(exclude_none=True)
    except AttributeError:
        settings_dict = settings.dict(exclude_none=True)
    log(f"[Notifications] Updating with: {json.dumps(settings_dict, indent=2)}")
    notification_settings.update(settings_dict)
    await save_all_settings_async()
    sms_test = await asyncio.to_thread(run_sms_enable_test, prev_settings)
    log(f"[Notifications] Settings updated successfully")
    log(f"[Notifications] Current settings: email={notification_settings.get('email_enabled')}, "
        f"sms_primary={notification_settings.get('sms_primary_enabled')} ({notification_settings.get('sms_primary_number')}), "
        f"sms_secondary={notification_settings.get('sms_secondary_enabled')} ({notification_settings.get('sms_secondary_number')})")
    return {
        "status": "success",
        "message": "Notification settings updated",
        "sms_test": sms_test,
        "settings": notification_settings
    }
@router.get("/api/notification-status")
async def get_notification_status(request: Request):
    status = {
        "file_settings": _mask_sms_numbers(notification_settings, request),
        "service_initialized": notification_service is not None,
        "twilio_configured": notification_service.twilio_client is not None if notification_service else False,
        "smtp_configured": bool(notification_service.smtp_username and notification_service.smtp_password) if notification_service else False,
        "email_recipient_count": len(notification_service.email_recipient) if notification_service else 0,
        "notification_file_exists": NOTIFICATION_SETTINGS_FILE.exists(),
        "notification_file_path": str(NOTIFICATION_SETTINGS_FILE),
        "environment_variables": {
            "EMAIL_ENABLED": os.getenv("EMAIL_ENABLED"),
            "SMS_PRIMARY_ENABLED": os.getenv("SMS_PRIMARY_ENABLED"),
            "SMS_SECONDARY_ENABLED": os.getenv("SMS_SECONDARY_ENABLED"),
            "TWILIO_ACCOUNT_SID_set": bool(os.getenv("TWILIO_ACCOUNT_SID")),
            "GMAIL_USERNAME_set": bool(os.getenv("GMAIL_USERNAME")),
        }
    }
    return status
BACKUP_REQUEST_DIR = BASE_DIR / "backup-request"
@router.post("/api/backup-to-zip")
async def backup_to_zip(request: Request):
    """The Backup to zip button: asks the host ( a systemd path unit watching backup-request/request, set up by install.sh --update --all ) to
    stop this server, check the files, zip the rigcontrol-server folder into the home folder and start the server again"""
    if not BACKUP_REQUEST_DIR.is_dir():
        raise HTTPException(status_code=400, detail="the backup folder is not mounted in the container, run the server update once with --update --all")
    req = BACKUP_REQUEST_DIR / "request"
    if req.exists():
        raise HTTPException(status_code=409, detail="a backup was already requested")
    try:
        try:
            body = await request.json()
        except Exception:
            body = {}
        include_ha = bool(body.get("include_ha_docker")) if isinstance(body, dict) else False
        req.write_text(str(int(time.time())) + "\ninclude_ha_docker=" + ("1" if include_ha else "0") + "\n")
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"could not write the backup request: {e}")
    log("[Backup to zip] requested, the host stops this server, zips the folder and starts it again")
    return {"status": "requested", "message": "Backup requested: the server stops, zips its folder into your home folder and starts again"}
async def report_backup_result():
    """After the server is back: the result the host script left in backup-request/result.txt goes to Action Output once"""
    await asyncio.sleep(5)
    try:
        p = BACKUP_REQUEST_DIR / "result.txt"
        if not p.is_file():
            return
        text = p.read_text(errors="replace").strip()
        p.replace(BACKUP_REQUEST_DIR / "result.reported.txt")
        lines = [x.strip() for x in text.splitlines() if x.strip()]
        if lines:
            await push_action_notice_to_ws("Backup to zip: " + lines[0], persist=True, fail=not lines[0].startswith("ok"))
            for extra in lines[1:]:
                await push_action_notice_to_ws(extra, persist=True, fail=False)
    except Exception as e:
        log(f"[Backup to zip] could not report the result: {e}")
@router.post("/api/test-notification")
async def test_notification():
    subject = "RigControl Test Notification"
    message = "This is a test notification from RigControl Dashboard. "
    message += "If you're receiving this, your notification settings are working correctly."
    results = await asyncio.to_thread(
        notification_service.send_notification,
        message=message,
        subject=subject,
        email=notification_settings["email_enabled"],
        sms_primary=notification_settings["sms_primary_enabled"],
        sms_secondary=notification_settings["sms_secondary_enabled"],
        sms_primary_number=notification_settings["sms_primary_number"],
        sms_secondary_number=notification_settings["sms_secondary_number"]
    )
    return {
        "status": "success",
        "message": "Test notification sent",
        "results": results,
        "settings_used": {
            "email_enabled": notification_settings["email_enabled"],
            "sms_primary_enabled": notification_settings["sms_primary_enabled"],
            "sms_secondary_enabled": notification_settings["sms_secondary_enabled"]
        }
    }
@router.post("/api/notifications/on")
async def turn_notifications_on():
    global notification_settings
    prev_settings = dict(notification_settings)
    email_configured = bool(notification_service.smtp_username and notification_service.smtp_password) if notification_service else False
    notification_settings["email_enabled"] = email_configured
    notification_settings["sms_primary_enabled"] = bool(notification_settings.get("sms_primary_number"))
    notification_settings["sms_secondary_enabled"] = bool(notification_settings.get("sms_secondary_number"))
    await save_all_settings_async()
    sms_test = await asyncio.to_thread(run_sms_enable_test, prev_settings)
    enabled_types = []
    if notification_settings["email_enabled"]:
        enabled_types.append("email")
    if notification_settings["sms_primary_enabled"]:
        enabled_types.append("primary SMS")
    if notification_settings["sms_secondary_enabled"]:
        enabled_types.append("secondary SMS")
    enabled_count = len(enabled_types)
    log(f"[Notifications] Turned ON: {enabled_count} type(s) enabled - {', '.join(enabled_types) if enabled_types else 'none (not configured)'}")
    return {
        "status": "success",
        "message": f"Notifications turned ON ({enabled_count} type(s) enabled)",
        "enabled": True,
        "sms_test": sms_test,
        "enabled_types": enabled_types,
        "settings": {
            "email_enabled": notification_settings.get("email_enabled"),
            "sms_primary_enabled": notification_settings.get("sms_primary_enabled"),
            "sms_secondary_enabled": notification_settings.get("sms_secondary_enabled")
        }
    }
@router.post("/api/notifications/off")
async def turn_notifications_off():
    global notification_settings
    notification_settings["email_enabled"] = False
    notification_settings["sms_primary_enabled"] = False
    notification_settings["sms_secondary_enabled"] = False
    await save_all_settings_async()
    log(f"[Notifications] Turned OFF: all notifications disabled")
    return {
        "status": "success",
        "message": "Notifications turned OFF",
        "enabled": False,
        "settings": {
            "email_enabled": notification_settings.get("email_enabled"),
            "sms_primary_enabled": notification_settings.get("sms_primary_enabled"),
            "sms_secondary_enabled": notification_settings.get("sms_secondary_enabled")
        }
    }
@router.get("/api/offline-rigs")
async def get_offline_rigs():
    now = time.time()
    offline_rigs = []
    with rigs_lock, known_rigs_lock:
        for rig_name in known_rigs:
            info = rigs.get(rig_name)
            last_update = info.get("updated", 0) if info else 0
            time_offline = now - last_update
            if time_offline > OFFLINE_THRESHOLD:
                hours = int(time_offline // 3600)
                minutes = int((time_offline % 3600) // 60)
                offline_rigs.append({
                    "rig_name": rig_name,
                    "last_seen": last_update,
                    "last_seen_formatted": time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(last_update)),
                    "time_offline_seconds": int(time_offline),
                    "time_offline_human": f"{hours}h {minutes}m",
                    "notification_sent": rig_name in rig_offline_notifications,
                    "last_notification": rig_offline_notifications.get(rig_name, None)
                })
    return {
        "offline_rigs": offline_rigs,
        "count": len(offline_rigs),
        "threshold_seconds": OFFLINE_THRESHOLD
    }
@router.get("/api/quick-actions")
async def get_quick_actions():
    return quick_actions
@router.put("/api/quick-actions")
async def update_quick_actions(payload: QuickActionsIn):
    global quick_actions
    quick_actions = {
        "a": payload.a or "",
        "b": payload.b or "",
        "c": payload.c or ""
    }
    await save_all_settings_async()
    log(f"[Quick Actions] Updated: a={'set' if quick_actions['a'] else 'empty'}, "
        f"b={'set' if quick_actions['b'] else 'empty'}, "
        f"c={'set' if quick_actions['c'] else 'empty'}")
    return {
        "status": "success",
        "message": "Quick actions updated",
        "quick_actions": quick_actions
    }
@router.delete("/api/action-notices")
async def clear_action_notices():
    """Clear in the dashboard's Action Output: the kept server notices are dropped too, so they are not shown again on the next open"""
    action_notices.clear()
    await save_all_settings_async()
    return {"status": "success"}
@router.get("/api/theme-settings")
def get_theme_settings():
    return {"save_images": bool(theme_settings.get("save_images", True)), "browser_only": bool(theme_settings.get("browser_only", False)), "use_links": bool(theme_settings.get("use_links", False))}
@router.put("/api/theme-settings")
async def put_theme_settings(payload: dict):
    if "save_images" in payload:
        theme_settings["save_images"] = bool(payload.get("save_images"))
    if "use_links" in payload:
        theme_settings["use_links"] = bool(payload.get("use_links"))
    if "browser_only" in payload:
        theme_settings["browser_only"] = bool(payload.get("browser_only"))
    await save_all_settings_async()
    return {"ok": True, "save_images": bool(theme_settings.get("save_images", True)), "browser_only": bool(theme_settings.get("browser_only", False)), "use_links": bool(theme_settings.get("use_links", False))}
@router.get("/api/miner-version-check")
async def get_miner_version_check():
    return {"enabled": bool(miner_version_check.get("enabled")), "auto_update": bool(worker_mirror.get("auto_miners") or worker_mirror.get("auto_workers")), "check_templates": False, "github_token_set": bool(str(miner_version_check.get("github_token") or "").strip()), "time": miner_version_check.get("time") or "00:00",
            "skip_miners": list(miner_version_check.get("skip_miners") or []),
            "running_only": bool(miner_version_check.get("running_only")),
            "running": _miner_check_running, **miner_updates_payload()}
@router.put("/api/miner-version-check")
async def put_miner_version_check(payload: dict):
    t = str(payload.get("time") or "00:00")
    if not re.match(r"^([01]\d|2[0-3]):[0-5]\d$", t):
        raise HTTPException(400, "time must be HH:MM ( 24 hour )")
    miner_version_check["enabled"] = True
    miner_version_check["time"] = t
    if "running_only" in payload:
        miner_version_check["running_only"] = bool(payload.get("running_only"))
    if isinstance(payload.get("skip_miners"), list):
        miner_version_check["skip_miners"] = sorted({str(x) for x in payload["skip_miners"] if re.match(r"^[A-Za-z0-9_.\-]{1,80}$", str(x))})[:300]
    await save_all_settings_async()
    log(f"[MinerVersions] Settings: {'on' if miner_version_check['enabled'] else 'off'}, daily at {t}")
    return {"status": "success", "enabled": miner_version_check["enabled"], "time": t}
@router.get("/api/build")
async def get_dashboard_build():
    """A short id of the dashboard files ( size and change time of the page, script and style ), an open page compares it to its own to offer a reload after an update"""
    import hashlib
    parts = []
    for rel in ("index.html", "js/app.js", "css/app.css"):
        try:
            st = (STATIC_DIR / rel).stat()
            parts.append(f"{rel}:{st.st_size}:{int(st.st_mtime)}")
        except OSError:
            parts.append(f"{rel}:missing")
    return JSONResponse({"build": hashlib.sha1("|".join(parts).encode()).hexdigest()[:12]}, headers={"Cache-Control": "no-cache, no-store, must-revalidate"})
@router.get("/api/coin-profit")
async def get_coin_profit():
    return coin_profit_payload()
@router.get("/api/coin-profit/config")
async def get_coin_profit_config():
    return {"enabled": bool(coin_profit.get("enabled")), "refresh_minutes": coin_profit.get("refresh_minutes"), "coins": coin_profit.get("coins") or {}, "backups": coin_profit.get("backups") or {}, "wallets": coin_profit.get("wallets") or {}, "fees": coin_profit.get("fees") or {"miners": {}, "pools": {}}, "hardware": _coin_hw(),
            "cpu_watts": coin_profit.get("cpu_watts") or {}, "cpu_default_watts": coin_profit.get("cpu_default_watts") or 0, "cpu_busy_scope": coin_profit.get("cpu_busy_scope", "rentals"), "cpu_idle_watts": coin_profit.get("cpu_idle_watts", 85), "kwh_price_usd": _coin_kwh_usd(), "kwh_price": coin_profit.get("kwh_price_usd") or 0, "currency": {"primary": coin_profit.get("currency_primary", "USD"), "secondary": coin_profit.get("currency_secondary", ""), "kwh": coin_profit.get("kwh_currency", "USD")}}
@router.put("/api/coin-profit/config")
async def put_coin_profit_config(payload: dict):
    coins = payload.get("coins")
    try:
        validate_coin_profit_coins(coins)
        backups = payload.get("backups")
        if backups is not None:
            validate_coin_backups(backups)
        wallets = payload.get("wallets")
        if wallets is not None:
            validate_coin_wallets(wallets)
        fees = payload.get("fees")
        if fees is not None:
            validate_coin_fees(fees)
        hardware = payload.get("hardware")
        if hardware is not None:
            hardware = validate_coin_hardware(hardware)
        minutes = int(payload.get("refresh_minutes") or 10)
        power = _coin_power_clean(payload)
    except (ValueError, TypeError) as e:
        raise HTTPException(400, str(e))
    if not 1 <= minutes <= 1440:
        raise HTTPException(400, "refresh_minutes must be 1 - 1440")
    global coins_in_config
    try:
        await asyncio.to_thread(write_coins_file, coins)
    except OSError as e:
        raise HTTPException(500, f"Could not write coins.json: {e}")
    coins_in_config = False
    coin_profit["enabled"] = bool(payload.get("enabled"))
    coin_profit["refresh_minutes"] = minutes
    coin_profit["coins"] = coins
    if backups is not None:
        coin_profit["backups"] = backups
    if wallets is not None:
        coin_profit["wallets"] = wallets
    if fees is not None:
        coin_profit["fees"] = fees
    if hardware is not None:
        coin_profit["hardware"] = hardware
    coin_profit.update(power)
    coin_profit["last_run"] = 0
    await save_all_settings_async()
    log(f"[CoinProfit] Settings: {'on' if coin_profit['enabled'] else 'off'}, every {minutes} min, {len(coins)} coin(s)")
    if coin_profit["enabled"]:
        await asyncio.to_thread(coin_profit_refresh_sync)
    return {"status": "success", **coin_profit_payload()}
@router.put("/api/coin-profit/kwh")
async def put_coin_profit_kwh(payload: dict):
    """The one electricity price ( USD per kWh ) used by the coin panels and sent as the power cost to the Profitability sub tabs"""
    try:
        power = _coin_power_clean({"kwh_price_usd": (payload or {}).get("kwh_price_usd")})
    except (ValueError, TypeError) as e:
        raise HTTPException(400, str(e))
    coin_profit["kwh_price_usd"] = power["kwh_price_usd"]
    await save_all_settings_async()
    log(f"[CoinProfit] Electricity price set to {power['kwh_price_usd']} {coin_profit.get('kwh_currency', 'USD')} per kWh")
    return coin_profit_payload()
COIN_LH_LOCK = threading.Lock()
def _coin_last_hashrate_apply(values):
    """values: { SYM: { model: H/s per single CPU / GPU } }. A model's last known hashrate in coins.json is replaced with the new value ( the dashboard sends it once per miner start, after the miner has been up for a minute ), nothing is written when the value is the same. Returns how many values were written"""
    changed = 0
    with COIN_LH_LOCK:
        coins = coin_profit.get("coins") or {}
        for sym, models in (values or {}).items():
            c = coins.get(sym)
            if not isinstance(c, dict) or not isinstance(models, dict):
                continue
            lh = c.get("last_hashrate")
            for model, hs in models.items():
                model = str(model).strip()[:80]
                if not model or isinstance(hs, bool) or not isinstance(hs, (int, float)) or not (0 < float(hs) < 1e24):
                    continue
                if not isinstance(lh, dict):
                    lh = {}
                old = lh.get(model)
                if isinstance(old, (int, float)) and not isinstance(old, bool) and old == round(float(hs), 3):
                    continue
                lh[model] = round(float(hs), 3)
                c["last_hashrate"] = lh
                changed += 1
        if changed:
            try:
                write_coins_file(coins)
            except OSError as e:
                log(f"[CoinProfit] Could not write the last known hashrates to coins.json: {e}")
    return changed
@router.put("/api/coin-profit/last-hashrate")
async def put_coin_profit_last_hashrate(payload: dict):
    """The dashboard sends the hashrate per single CPU / GPU model it measures on the workers, the server keeps it in coins.json ( last_hashrate ) under the coin"""
    n = await asyncio.to_thread(_coin_last_hashrate_apply, (payload or {}).get("values") or {})
    if n:
        log(f"[CoinProfit] Last known hashrate: {n} value(s) updated in coins.json")
    return {"status": "success", "updated": n}
@router.put("/api/coin-profit/currency")
async def put_coin_profit_currency(payload: dict):
    """Primary currency ( the dashboard values ), secondary currency ( shown next to it in the tooltips, empty = none ) and the currency the electricity price is typed in"""
    payload = payload or {}
    primary = str(payload.get("primary") or coin_profit.get("currency_primary") or "USD").upper()
    secondary = str(payload.get("secondary") if payload.get("secondary") is not None else coin_profit.get("currency_secondary") or "").upper()
    kwh = str(payload.get("kwh") or coin_profit.get("kwh_currency") or "USD").upper()
    for c, ok_empty in ((primary, False), (secondary, True), (kwh, False)):
        if not (c in COIN_CURRENCIES or (ok_empty and c == "")):
            raise HTTPException(400, f"{c}: not one of {', '.join(COIN_CURRENCIES)}")
    coin_profit["currency_primary"] = primary
    coin_profit["currency_secondary"] = secondary
    coin_profit["kwh_currency"] = kwh
    await asyncio.to_thread(_coin_fx_refresh)
    await save_all_settings_async()
    log(f"[CoinProfit] Currency: primary {primary}, secondary {secondary or 'none'}, electricity price in {kwh}")
    return coin_profit_payload()
@router.post("/api/coin-profit/run")
async def run_coin_profit():
    await asyncio.to_thread(coin_profit_refresh_sync)
    return coin_profit_payload()
@router.post("/api/coin-profit/evaluate")
async def evaluate_coin_profit(payload: dict):
    """Reads the sources of one coin definition ( not saved ) and returns the numbers the coin panels would use, for the Add/Edit coin test area"""
    coin = (payload or {}).get("coin")
    try:
        validate_coin_profit_coins({"TEST": coin})
        if isinstance((payload or {}).get("backup"), dict):
            validate_coin_backups({"TEST": payload["backup"]})
    except (ValueError, TypeError) as e:
        raise HTTPException(400, str(e))
    def run():
        defs = _coin_defs(coin)
        bk = (payload or {}).get("backup")
        wl = (coin_profit.get("wallets") or {}).get(str((payload or {}).get("symbol") or ""), "")
        out, errs, used = _coin_resolve(defs, {}, bk if isinstance(bk, dict) else None, wl)
        out["pool_fee_pct"] = float(defs[0].get("pool_fee_pct") or 0)
        out.setdefault("reward_factor", 1)
        for e in errs:
            if e.startswith("reward_percent:"):
                out["reward_error"] = e
        if used:
            out["backup_used"] = used
        if out.get("price_usd") is None and any(e.startswith("price:") for e in errs):
            out["price_error"] = next(e for e in errs if e.startswith("price:"))[7:]
        return out
    try:
        res = await asyncio.to_thread(run)
    except Exception as e:
        raise HTTPException(502, f"A source could not be read ( {e} )")
    res["kwh_price_usd"] = _coin_kwh_usd()
    return res
@router.post("/api/coin-profit/scan")
async def scan_coin_site(payload: dict):
    """Looks at an explorer web page ( and optionally a different price site ) and lists the API fields / page numbers that look like network hashrate, block time, reward and price"""
    payload = payload or {}
    def norm(u):
        u = str(u or "").strip()
        if not u:
            return ""
        if not re.match(r"^https?://", u, re.I):
            u = "https://" + u
        if not _coin_url_ok(u):
            raise HTTPException(400, "The address must be a public http / https address")
        return u
    url = norm(payload.get("url"))
    price_url = norm(payload.get("price_url"))
    if not url and not price_url:
        raise HTTPException(400, "Give an explorer address, a price site address, or both")
    coin = str(payload.get("coin") or "")
    name = str(payload.get("name") or "")
    hints = payload.get("hints") if isinstance(payload.get("hints"), dict) else {}
    try:
        res = await asyncio.to_thread(coin_scan_site, url, coin, name, hints) if url else {"site": "", "fetched": [], "tried": 0, "candidates": [], "others": [], "notes": []}
    except Exception as e:
        raise HTTPException(502, f"Could not read that page ( {e} )")
    if price_url:
        try:
            pr = await asyncio.to_thread(coin_scan_site, price_url, coin, name, {"price": (hints or {}).get("price"), "price_keys": (hints or {}).get("price_keys")})
        except Exception as e:
            res["notes"].append(f"Price site: could not read it ( {e} )")
            pr = None
        if pr:
            if url:
                res["candidates"] = [c for c in res["candidates"] if c.get("kind") != "price"]
            for c in pr["candidates"] + pr["others"]:
                c["site"] = "price"
                if c.get("kind") != "price":
                    c["kind"] = "other"
            res["candidates"] += [c for c in pr["candidates"] if c.get("kind") == "price"]
            res["others"] = (res["others"] + [c for c in pr["candidates"] if c.get("kind") != "price"] + pr["others"])[:300]
            res["fetched"] = res["fetched"] + pr["fetched"]
            res["tried"] += pr["tried"]
            res["notes"] += ["Price site: " + n for n in pr["notes"]]
            if not url:
                res["site"] = pr["site"]
    log(f"[CoinProfit] Scanned {res['site'] or price_url}: {len(res['fetched'])} JSON address(es), {len(res['candidates'])} candidate(s)")
    return res
@router.get("/api/github-latest-tag")
async def get_github_latest_tag(repo: str):
    """Latest release tag of a GitHub repo, looked up by the server so the saved GitHub token is used ( the Miners tab Miner version update uses it )"""
    if not re.match(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", repo or ""):
        raise HTTPException(400, "repo must look like owner/name")
    try:
        tag = await asyncio.to_thread(github_latest_tag, repo)
    except Exception as e:
        raise HTTPException(502, str(e))
    return {"repo": repo, "tag": tag}
@router.put("/api/miner-version-check/token")
async def put_miner_version_token(payload: dict):
    """GitHub token that raises the API rate limit, saved in rigcontrol_config.json, an empty value removes it, it is never sent back"""
    tok = str((payload or {}).get("token") or "").strip()
    if tok and (len(tok) > 400 or not re.match(r"^[A-Za-z0-9_-]+$", tok)):
        raise HTTPException(400, "that does not look like a GitHub token ( letters, digits, _ and - only )")
    miner_version_check["github_token"] = tok
    await save_all_settings_async()
    log(f"[MinerVersions] GitHub token {'saved' if tok else 'removed'}")
    return {"status": "success", "github_token_set": bool(tok)}
def github_token_test(tok):
    """Blocking: asks GitHub for the rate limit with the token ( no token = anonymous ), returns ( ok, text )"""
    import urllib.request, urllib.error
    hdr = {"Accept": "application/vnd.github+json", "User-Agent": "rigcontrol-miner-version-check"}
    if tok:
        hdr["Authorization"] = "Bearer " + tok
    try:
        with urllib.request.urlopen(urllib.request.Request("https://api.github.com/rate_limit", headers=hdr), timeout=20) as r:
            core = (json.loads(r.read().decode("utf-8")).get("resources") or {}).get("core") or {}
        who = "token accepted" if tok else "no token, anonymous"
        return True, f"GitHub: {who}, {core.get('remaining', '?')} of {core.get('limit', '?')} requests left this hour"
    except urllib.error.HTTPError as e:
        if e.code == 401:
            return False, "GitHub rejected the token ( bad or expired )"
        return False, f"GitHub answered HTTP {e.code}"
    except Exception as e:
        return False, f"Could not reach GitHub ( {e} )"
@router.post("/api/miner-version-check/token/test")
async def test_miner_version_token(payload: dict):
    """Tests the token typed in the box, or the saved one when the box is empty"""
    tok = str((payload or {}).get("token") or "").strip() or str(miner_version_check.get("github_token") or "").strip() or os.environ.get("GITHUB_TOKEN", "").strip()
    if tok and not re.match(r"^[A-Za-z0-9_-]+$", tok):
        return {"ok": False, "text": "That does not look like a GitHub token ( letters, digits, _ and - only )"}
    ok, text = await asyncio.to_thread(github_token_test, tok)
    return {"ok": ok, "text": text}
@router.post("/api/miner-version-check/token/apply")
async def apply_miner_version_token(payload: dict):
    """Sends the saved GitHub token to the chosen workers: sets GITHUB_TOKEN in /etc/rigcontrol/rigcontrol-agent.conf ( removes it when no token is saved ).
    The token is only built into the command here, it is not logged and the command is not kept for a re-send"""
    rigs_list = [str(r) for r in ((payload or {}).get("rigs") or []) if r]
    if not rigs_list:
        raise HTTPException(400, "no workers selected")
    tok = str(miner_version_check.get("github_token") or "").strip()
    conf = "/etc/rigcontrol/rigcontrol-agent.conf"
    if tok:
        if not re.match(r"^[A-Za-z0-9_-]+$", tok):
            raise HTTPException(400, "the saved token has characters that cannot be sent, save it again")
        command = (f"sudo touch {conf} && sudo sed -i '/^GITHUB_TOKEN=/d' {conf} && echo 'GITHUB_TOKEN={tok}' | sudo tee -a {conf} > /dev/null"
                   f" && echo 'GITHUB_TOKEN saved in {conf}'")
    else:
        command = (f"if [ -f {conf} ]; then sudo sed -i '/^GITHUB_TOKEN=/d' {conf}; fi; echo 'GITHUB_TOKEN removed from {conf}'")
    cmd_id = new_cmd_id("cmd")
    msg = {"id": cmd_id, "command": command}
    for rig in rigs_list:
        await mqtt_publish(f"rigcontrol/{rig}/cmd", sign_cmd_msg(rig, msg))
    log(f"[MinerVersions] GitHub token {'sent to' if tok else 'removal sent to'} {len(rigs_list)} worker(s): {', '.join(rigs_list)}")
    return {"status": "sent", "id": cmd_id, "rigs": rigs_list, "removed": not tok}
@router.post("/api/miner-version-check/run")
async def run_miner_version_check():
    await check_miner_versions()
    return {"status": "success", "report": miner_check_report(), **miner_updates_payload()}
@router.get("/api/schedules")
async def get_schedules():
    return list(scheduler_profiles.values())
@router.put("/api/schedules/{schedule_id}")
async def put_schedule(schedule_id: str, payload: SchedulePutIn):
    name = payload.name.strip()
    if not name:
        raise HTTPException(400, "Schedule name is required")
    scheduler_profiles[schedule_id] = {
        "id": schedule_id,
        "name": name,
        "apply_to": [str(x) for x in payload.apply_to],
        "rows": payload.rows,
        "updated": int(time.time()),
    }
    await save_all_settings_async()
    log(f"[Schedules] Saved {schedule_id} ( {name}, {len(payload.rows)} rows )")
    return {"status": "ok", "id": schedule_id}
@router.delete("/api/schedules/{schedule_id}")
async def delete_schedule(schedule_id: str):
    existed = scheduler_profiles.pop(schedule_id, None) is not None
    await save_all_settings_async()
    log(f"[Schedules] Deleted {schedule_id} ( existed: {existed} )")
    return {"status": "deleted", "id": schedule_id, "deleted_count": 1 if existed else 0}
@router.get("/api/fan-profiles")
async def get_fan_profiles():
    return {"profiles": list(fan_profiles.values()), "migrated": fan_migrated}
@router.put("/api/fan-profiles/{fan_id}")
async def put_fan_profile(fan_id: str, payload: FanProfilePutIn):
    name = payload.name.strip()
    if not name:
        raise HTTPException(400, "Fan name is required")
    fan_profiles[fan_id] = {
        "id": fan_id,
        "name": name,
        "apply_to": [str(x) for x in payload.apply_to],
        "apply_algo": (payload.apply_algo or "").strip(),
        "default_fan": (payload.default_fan or "").strip(),
        "service": {str(k): str(v).strip() for k, v in (payload.service or {}).items() if str(v).strip() != ""},
        "service_apply": bool(payload.service_apply),
        "rows": payload.rows,
        "updated": int(time.time()),
    }
    await save_all_settings_async()
    log(f"[Fan] Saved {fan_id} ( {name}, {len(payload.rows)} rows )")
    return {"status": "ok", "id": fan_id}
@router.delete("/api/fan-profiles/{fan_id}")
async def delete_fan_profile(fan_id: str):
    existed = fan_profiles.pop(fan_id, None) is not None
    await save_all_settings_async()
    log(f"[Fan] Deleted {fan_id} ( existed: {existed} )")
    return {"status": "deleted", "id": fan_id, "deleted_count": 1 if existed else 0}
@router.post("/api/fan-profiles-migrated")
async def set_fan_migrated():
    global fan_migrated
    fan_migrated = True
    await save_all_settings_async()
    return {"status": "ok", "migrated": True}
@router.get("/api/telemetry-columns")
async def get_telemetry_columns():
    return {"visible_groups": telemetry_visible_groups}
@router.put("/api/telemetry-columns")
async def update_telemetry_columns(payload: TelemetryColumnsIn):
    global telemetry_visible_groups
    telemetry_visible_groups = payload.visible_groups
    await save_all_settings_async()
    log(f"[Telemetry Columns] Visible groups updated: "
        f"{telemetry_visible_groups if telemetry_visible_groups is not None else 'ALL (filter cleared)'}")
    return {
        "status": "success",
        "message": "Telemetry column filter updated",
        "visible_groups": telemetry_visible_groups
    }
@asynccontextmanager
async def lifespan(app: FastAPI):
    global mqtt_stop, mqtt_task, scheduler_task, miner_version_task, coin_profit_task, dashboard_since, last_offline_ping_ts
    load_all_settings()
    migrate_known_miners()
    migrate_mappings()
    load_coin_profit_coins()
    async with clients_lock:
        connected_clients.clear()
    dashboard_since = 0.0
    scheduler_task = None
    last_offline_ping_ts = time.time()
    log("[Startup] Dashboard server starting - state cleaned")
    start_notification_workers()
    mqtt_stop = asyncio.Event()
    mqtt_task = asyncio.create_task(mqtt_loop())
    try:
        THEMES_DIR.mkdir(parents=True, exist_ok=True)
        theme_count = len(list(THEMES_DIR.glob("*.json")))
        log(f"[ColorSchemes] Themes folder ready at {THEMES_DIR.resolve()} ({theme_count} json file(s) found)")
    except Exception as e:
        log(f"[ColorSchemes] Could not create/scan {THEMES_DIR}: {e}")
    log(f"[Config] Broadcast interval: {BROADCAST_INTERVAL}s")
    log(f"[Config] Offline ping interval: {OFFLINE_PING_INTERVAL}s ({int(OFFLINE_PING_INTERVAL//3600)}h {int((OFFLINE_PING_INTERVAL%3600)//60)}m)")
    log(f"[Config] Offline threshold: {OFFLINE_THRESHOLD}s ({int(OFFLINE_THRESHOLD//3600)}h {int((OFFLINE_THRESHOLD%3600)//60)}m)")
    log(f"[Config] Email enabled: {notification_settings.get('email_enabled')}")
    log(f"[Config] SMS primary enabled: {notification_settings.get('sms_primary_enabled')}")
    log(f"[Config] SMS secondary enabled: {notification_settings.get('sms_secondary_enabled')}")
    initialize_local_database()
    try:
        oc_resp = local_overclock_db.scan()
        log(f"[LocalDB Init] Overclocks database ready with {len(oc_resp.get('Items', []))} entries")
    except Exception as e:
        log(f"[LocalDB Init] Error checking overclocks database: {e}")
    try:
        wallet_resp = local_wallet_db.scan()
        log(f"[LocalDB Init] Wallets database ready with {len(wallet_resp.get('Items', []))} entries")
    except Exception as e:
        log(f"[LocalDB Init] Error checking wallets database: {e}")
    try:
        wdprofile_resp = local_watchdog_profile_db.scan()
        log(f"[LocalDB Init] Watchdog Profiles database ready with {len(wdprofile_resp.get('Items', []))} entries")
    except Exception as e:
        log(f"[LocalDB Init] Error checking watchdog profiles database: {e}")
    try:
        sl_items = local_status_log_db.list_events(limit=5000)
        log(f"[LocalDB Init] Status Log database ready with {len(sl_items)} entries")
    except Exception as e:
        log(f"[LocalDB Init] Error checking status log database: {e}")
    spawn_bg(asyncio.to_thread(convert_old_dynamo_tables))
    spawn_bg(report_backup_result())
    scheduler_task = asyncio.create_task(scheduler_loop())
    miner_version_task = asyncio.create_task(miner_version_loop())
    coin_profit_task = asyncio.create_task(coin_profit_loop())
    yield
    log("[Shutdown] Dashboard server stopping")
    stop_notification_workers()
    if mqtt_stop:
        mqtt_stop.set()
    if mqtt_task:
        mqtt_task.cancel()
        mqtt_task = None
    if scheduler_task:
        scheduler_task.cancel()
        scheduler_task = None
    if miner_version_task:
        miner_version_task.cancel()
        miner_version_task = None
    if coin_profit_task:
        coin_profit_task.cancel()
        coin_profit_task = None
    log("[Shutdown] Closing SQLite connections across all threads...")
    local_flightsheet_db.close_all()
    local_overclock_db.close_all()
    local_saved_command_db.close_all()
    local_cmd_history_db.close_all()
    local_watchdog_profile_db.close_all()
    local_status_log_db.close_all()
    local_wallet_db.close_all()
    log("[Shutdown] Dashboard server shutdown complete")
class BackupTargetsIn(BaseModel):
    files: List[str]
    missing_only: bool = False
    source: str = "local"                                                      
def _path_exists_and_size(path):
    try:
        return path.exists(), (path.stat().st_size if path.exists() else 0)
    except Exception:
        return False, 0
@router.get("/api/backups/files")
async def list_backup_files(source: str = "local"):
    out = []
    if source == "dynamo":
        if not dynamodb:
            await asyncio.to_thread(initialize_aws_dynamodb)
        for t in BACKUP_TARGETS:
            exists, count, size, err = await asyncio.to_thread(count_dynamo_target, t)
            if err:
                log(f"[Backups] Error counting DynamoDB {t['id']}: {err}")
            out.append({
                "id": t["id"],
                "label": t["label"],
                "description": t.get("description", ""),
                "file_name": t["dynamo_table"],
                "exists": exists,
                "size_bytes": size,
                "item_count": count,
                "dynamo_table": t["dynamo_table"],
                "source": "dynamo",
                "error": err,
            })
        return out
    for t in BACKUP_TARGETS:
        local_db = t["local_db"]()
        path = local_db.db_path
        path_exists, size = await asyncio.to_thread(_path_exists_and_size, path)
        try:
            _rows = await asyncio.to_thread(t["scan_fn"])
            if t.get("per_id_col"):
                count = len({r.get(t["per_id_col"]) for r in _rows if r.get(t["per_id_col"])})
            else:
                count = len(_rows)
        except Exception as e:
            count = None
            log(f"[Backups] Error counting {t['id']}: {e}")
        out.append({
            "id": t["id"],
            "label": t["label"],
            "description": t.get("description", ""),
            "file_name": t["file_name"],
            "exists": path.exists(),
            "size_bytes": size,
            "item_count": count,
            "dynamo_table": t["dynamo_table"],
            "source": "local",
        })
    return out
@router.get("/api/backups/preview/{file_id}")
async def preview_backup_file(file_id: str, source: str = "local"):
    target = get_backup_target(file_id)
    if not target:
        raise HTTPException(404, f"Unknown backup file: {file_id}")
    if source == "dynamo":
        if not dynamodb:
            await asyncio.to_thread(initialize_aws_dynamodb)
        ok, items, error = await asyncio.to_thread(scan_dynamo_target, target)
        if not ok:
            raise HTTPException(502, error or f"Failed to read {file_id} from DynamoDB")
        return {"id": target["id"], "label": target["label"], "source": "dynamo", "items": items}
    try:
        items = await asyncio.to_thread(target["scan_fn"])
        return {"id": target["id"], "label": target["label"], "source": "local", "items": items}
    except Exception as e:
        raise HTTPException(500, f"Failed to read {file_id}: {e}")
@router.get("/api/backups/check-config")
async def backups_check_config():
    return await asyncio.to_thread(check_backup_config)
@router.post("/api/backups/test-connection")
async def backups_test_connection():
    return await asyncio.to_thread(test_dynamodb_connection)
@router.post("/api/backups/backup")
async def backups_backup(payload: BackupTargetsIn):
    if not dynamodb:
        await asyncio.to_thread(initialize_aws_dynamodb)
    results = []
    for file_id in payload.files:
        target = get_backup_target(file_id)
        if not target:
            results.append({"id": file_id, "ok": False, "count": 0, "error": "Unknown backup file"})
            continue
        ok, count, error = await asyncio.to_thread(backup_target_to_dynamo, target)
        log(f"[Backups] Backup {file_id}: ok={ok} count={count} error={error}")
        results.append({"id": file_id, "ok": ok, "count": count, "error": error})
    return {"results": results}
@router.post("/api/backups/restore")
async def backups_restore(payload: BackupTargetsIn):
    if not dynamodb:
        await asyncio.to_thread(initialize_aws_dynamodb)
    results = []
    for file_id in payload.files:
        target = get_backup_target(file_id)
        if not target:
            results.append({"id": file_id, "ok": False, "count": 0, "error": "Unknown backup file"})
            continue
        ok, count, error = await asyncio.to_thread(restore_target_from_dynamo, target, payload.missing_only)
        log(f"[Backups] Restore {file_id}: ok={ok} count={count} error={error} missing_only={payload.missing_only}")
        results.append({"id": file_id, "ok": ok, "count": count, "error": error})
    return {"results": results}
@router.post("/api/backups/delete")
async def backups_delete(payload: BackupTargetsIn):
    if payload.source == "dynamo" and not dynamodb:
        await asyncio.to_thread(initialize_aws_dynamodb)
    results = []
    for file_id in payload.files:
        target = get_backup_target(file_id)
        if not target:
            results.append({"id": file_id, "ok": False, "error": "Unknown backup file"})
            continue
        if payload.source == "dynamo":
            ok, error = await asyncio.to_thread(delete_dynamo_target, target)
        else:
            ok, error = await asyncio.to_thread(delete_local_target, target)
        log(f"[Backups] Delete {file_id} (source={payload.source}): ok={ok} error={error}")
        results.append({"id": file_id, "ok": ok, "error": error})
    return {"results": results}
@router.post("/api/backups/import-accesskeys")
async def import_access_keys(file: UploadFile = File(...)):
    AWS_KEYS_CSV = os.getenv(
        "AWS_KEYS_CSV",
        os.path.join(os.path.dirname(__file__), "accessKeys.csv")
    )
    try:
        contents = await file.read()
        await asyncio.to_thread(Path(AWS_KEYS_CSV).write_bytes, contents)
        log(f"[Backups] Saved uploaded accessKeys.csv ({len(contents)} bytes) to {AWS_KEYS_CSV}")
        check = await asyncio.to_thread(check_backup_config)
        return {"ok": check["ok"], "message": check["message"], "path": AWS_KEYS_CSV}
    except Exception as e:
        log(f"[Backups] Error saving uploaded accessKeys.csv: {e}")
        raise HTTPException(500, f"Failed to save accessKeys.csv: {e}")
@router.get("/api/templates-config")
async def get_templates_config():
    """Raw text of static/config/templates.json, for the Settings modal's Templates tab"""
    path = STATIC_DIR / "config" / "templates.json"
    if not path.exists():
        raise HTTPException(404, "templates.json not found")
    try:
        content = await asyncio.to_thread(path.read_text, encoding="utf-8")
    except Exception as e:
        raise HTTPException(500, f"Failed to read templates.json: {e}")
    return {"ok": True, "content": content}
@router.post("/api/templates-config/save")
async def save_templates_config(payload: dict):
    """Writes the Settings modal's Templates tab content back to static/config/templates.json on disk"""
    content = payload.get("content")
    if content is None or not isinstance(content, str) or not content.strip():
        raise HTTPException(400, "content is required")
    try:
        json.loads(content)
    except json.JSONDecodeError as e:
        raise HTTPException(400, f"Not valid JSON: {e}")
    path = STATIC_DIR / "config" / "templates.json"
    try:
        await asyncio.to_thread(write_text_atomic, path, content)
    except Exception as e:
        raise HTTPException(500, f"Failed to save templates.json: {e}")
    log(f"[Templates] Saved {path}")
    await push_miner_updates()
    return {"ok": True}
@router.get("/api/miners-config")
async def get_miners_config():
    """Raw text of static/config/miners.json, for the Settings modal's Miners tab"""
    path = _miners_file_path()
    if not path.exists():
        raise HTTPException(404, "miners.json not found")
    try:
        content = await asyncio.to_thread(path.read_text, encoding="utf-8")
    except Exception as e:
        raise HTTPException(500, f"Failed to read miners.json: {e}")
    return {"ok": True, "content": content}
@router.post("/api/miners-config/save")
async def save_miners_config(payload: dict):
    """Writes the Settings modal's Miners tab content back to static/config/miners.json on disk"""
    content = payload.get("content")
    if content is None or not isinstance(content, str) or not content.strip():
        raise HTTPException(400, "content is required")
    try:
        data = json.loads(content)
    except json.JSONDecodeError as e:
        raise HTTPException(400, f"Not valid JSON: {e}")
    if not isinstance(data, dict) or not all(isinstance(v, dict) for v in data.values()):
        raise HTTPException(400, "miners.json must be an object with one object per miner")
    path = _miners_file_path()
    try:
        await asyncio.to_thread(write_text_atomic, path, content)
    except Exception as e:
        raise HTTPException(500, f"Failed to save miners.json: {e}")
    log(f"[Miners] Saved {path}")
    await push_miner_updates()
    return {"ok": True}
@router.get("/api/mappings-config")
async def get_mappings_config():
    """Raw text of static/config/mappings.json, for the Settings modal's Mappings tab"""
    path = _mappings_file_path()
    if not path.exists():
        raise HTTPException(404, "mappings.json not found")
    try:
        content = await asyncio.to_thread(path.read_text, encoding="utf-8")
    except Exception as e:
        raise HTTPException(500, f"Failed to read mappings.json: {e}")
    return {"ok": True, "content": content}
@router.post("/api/mappings-config/save")
async def save_mappings_config(payload: dict):
    """Writes the Settings modal's Mappings tab content back to static/config/mappings.json on disk"""
    content = payload.get("content")
    if content is None or not isinstance(content, str) or not content.strip():
        raise HTTPException(400, "content is required")
    try:
        data = json.loads(content)
    except json.JSONDecodeError as e:
        raise HTTPException(400, f"Not valid JSON: {e}")
    if not isinstance(data, dict) or not all(isinstance(v, (dict, list)) for v in data.values()):
        raise HTTPException(400, "mappings.json must be an object, each entry an object or a list")
    path = _mappings_file_path()
    try:
        await asyncio.to_thread(write_text_atomic, path, content)
    except Exception as e:
        raise HTTPException(500, f"Failed to save mappings.json: {e}")
    log(f"[Mappings] Saved {path}")
    return {"ok": True}
@router.get("/api/oc-args-config")
async def get_oc_args_config():
    """Raw text of static/config/oc_args.json ( miner overclock flags ), for the Settings modal's Mappings tab"""
    path = _oc_args_file_path()
    if not path.exists():
        raise HTTPException(404, "oc_args.json not found")
    try:
        content = await asyncio.to_thread(path.read_text, encoding="utf-8")
    except Exception as e:
        raise HTTPException(500, f"Failed to read oc_args.json: {e}")
    return {"ok": True, "content": content}
@router.post("/api/oc-args-config/save")
async def save_oc_args_config(payload: dict):
    """Writes the Settings modal's Mappings tab oc_args.json content back to static/config/oc_args.json on disk"""
    content = payload.get("content")
    if content is None or not isinstance(content, str) or not content.strip():
        raise HTTPException(400, "content is required")
    try:
        data = json.loads(content)
    except json.JSONDecodeError as e:
        raise HTTPException(400, f"Not valid JSON: {e}")
    if not isinstance(data, dict) or not all(isinstance(v, dict) for k, v in data.items() if not str(k).startswith("_")):
        raise HTTPException(400, "oc_args.json must be an object, each miner an object ( keys starting with _ are notes )")
    path = _oc_args_file_path()
    try:
        await asyncio.to_thread(write_text_atomic, path, content)
    except Exception as e:
        raise HTTPException(500, f"Failed to save oc_args.json: {e}")
    log(f"[OC args] Saved {path}")
    return {"ok": True}
def _profit_find(sid):
    for t in profit_sub_tabs():
        if t["id"] == sid:
            return t
    raise HTTPException(404, f"No Profitability sub tab '{sid}' in profitability.json")
@router.get("/api/profitability")
async def get_profitability():
    """The sub tabs from profitability.json with whether a key is saved and the last result of each ( the keys are never sent back )"""
    tabs = await asyncio.to_thread(profit_sub_tabs)
    return {"sub_tabs": [dict(t, key_set=bool(str(profit_keys.get(_profit_kid(t)) or "").strip()), last=profit_last.get(t["id"]), calls=profit_calls_info(t)) for t in tabs]}
@router.put("/api/profitability/{sid}/key")
async def put_profitability_key(sid: str, payload: dict):
    """Saves the API key of a sub tab in rigcontrol_config.json, an empty value removes it"""
    sub = _profit_find(sid)
    if sub.get("shares"):
        raise HTTPException(400, f"This sub tab uses the API key of '{sub['shares']}'")
    key = str((payload or {}).get("key") or "").strip()
    if key and not re.match(r"^[A-Za-z0-9_.-]{8,200}$", key):
        raise HTTPException(400, "that does not look like an API key ( letters, digits, . _ - only, 8 - 200 characters )")
    if key:
        profit_keys[sid] = key
    else:
        profit_keys.pop(sid, None)
        profit_last.pop(sid, None)
    await save_all_settings_async()
    log(f"[Profitability] {sid}: API key {'saved' if key else 'removed'}")
    return {"status": "success", "key_set": bool(key)}
@router.post("/api/profitability/{sid}/refresh")
async def refresh_profitability(sid: str):
    """Fetches the sub tab's api with the saved key and keeps the result"""
    sub = _profit_find(sid)
    key = str(profit_keys.get(_profit_kid(sub)) or "").strip()
    if not key:
        raise HTTPException(400, "Save an API key first" + (f" ( in the '{sub['shares']}' sub tab )" if sub.get("shares") else ""))
    if profit_busy.get(sid):
        raise HTTPException(429, "A refresh is already running")
    if time.time() - float(profit_last_try.get(sid) or 0) < sub["min_interval_s"]:
        raise HTTPException(429, f"Wait {sub['min_interval_s']} seconds between refreshes")
    profit_busy[sid] = True
    profit_last_try[sid] = time.time()
    calls = profit_calls_info(sub, count_one=True)
    try:
        res = await asyncio.to_thread(profit_fetch, sub, key)
    finally:
        profit_busy[sid] = False
    profit_last[sid] = res
    await save_all_settings_async()
    log(f"[Profitability] {sid}: refresh {calls['count']}{'/' + str(calls['limit']) if calls['limit'] else ''}: {res['message']}")
    return {"key_set": True, "last": res, "calls": calls}
@router.get("/sw.js")
async def dashboard_service_worker():
    js = (
        "self.addEventListener('install', () => self.skipWaiting());\n"
        "self.addEventListener('activate', (event) => event.waitUntil(clients.claim()));\n"
        "// Deliberately no 'fetch' listener - everything passes through to network.\n"
    )
    return Response(
        content=js,
        media_type="application/javascript",
        headers={"Cache-Control": "no-cache, no-store, must-revalidate"},
    )
@router.post("/api/set-advanced-server-settings")
async def set_advanced_server_settings(payload: dict):
    global WS_PUSH_MIN_INTERVAL, MISSED_REFRESH_THRESHOLD, CMD_ACK_TIMEOUT, CMD_RETRY_MAX_AGE
    ws_push_min_interval = payload.get("ws_push_min_interval")
    missed_refresh_threshold = payload.get("missed_refresh_threshold")
    if not isinstance(ws_push_min_interval, (int, float)):
        raise HTTPException(status_code=400, detail="ws_push_min_interval must be a number")
    if ws_push_min_interval < 0.1 or ws_push_min_interval > 10:
        raise HTTPException(status_code=400, detail="ws_push_min_interval must be between 0.1 and 10 seconds")
    if not isinstance(missed_refresh_threshold, (int, float)):
        raise HTTPException(status_code=400, detail="missed_refresh_threshold must be a number")
    if missed_refresh_threshold < 1 or missed_refresh_threshold > 10:
        raise HTTPException(status_code=400, detail="missed_refresh_threshold must be between 1 and 10")
    cmd_ack_timeout = payload.get("cmd_ack_timeout", CMD_ACK_TIMEOUT)
    cmd_retry_max_age = payload.get("cmd_retry_max_age", CMD_RETRY_MAX_AGE)
    if not isinstance(cmd_ack_timeout, (int, float)) or cmd_ack_timeout < 2 or cmd_ack_timeout > 120:
        raise HTTPException(status_code=400, detail="cmd_ack_timeout must be between 2 and 120 seconds")
    if not isinstance(cmd_retry_max_age, (int, float)) or cmd_retry_max_age != 0 and (cmd_retry_max_age < 30 or cmd_retry_max_age > 3600):
        raise HTTPException(status_code=400, detail="cmd_retry_max_age must be 0 (no limit) or between 30 and 3600 seconds")
    old_ws_push_min_interval = WS_PUSH_MIN_INTERVAL
    old_missed_refresh_threshold = MISSED_REFRESH_THRESHOLD
    WS_PUSH_MIN_INTERVAL = float(ws_push_min_interval)
    MISSED_REFRESH_THRESHOLD = int(missed_refresh_threshold)
    CMD_ACK_TIMEOUT = float(cmd_ack_timeout)
    CMD_RETRY_MAX_AGE = float(cmd_retry_max_age)
    log(f"[Advanced Settings] WS push min interval changed from {old_ws_push_min_interval}s to {WS_PUSH_MIN_INTERVAL}s")
    log(f"[Advanced Settings] Missed refresh threshold changed from {old_missed_refresh_threshold} to {MISSED_REFRESH_THRESHOLD}")
    log(f"[Advanced Settings] Command ack timeout {CMD_ACK_TIMEOUT}s, command retry max age {CMD_RETRY_MAX_AGE}s")
    await save_all_settings_async()
    return {
        "status": "success",
        "ws_push_min_interval": WS_PUSH_MIN_INTERVAL,
        "missed_refresh_threshold": MISSED_REFRESH_THRESHOLD,
        "cmd_ack_timeout": CMD_ACK_TIMEOUT,
        "cmd_retry_max_age": CMD_RETRY_MAX_AGE,
        "message": f"WS push min interval set to {WS_PUSH_MIN_INTERVAL}s, missed refresh threshold set to {MISSED_REFRESH_THRESHOLD}"
    }
@router.get("/api/pending-cmds")
async def get_pending_cmds():
    now = time.time()
    items = []
    for rig, p in pending_cmds.items():
        lines = (p.get("command") or "").strip().splitlines()
        items.append({"rig": rig, "id": p["id"], "command": (lines[0] if lines else "")[:80], "age_s": int(now - p["sent_at"])})
    return {"pending": items}
@router.post("/api/clear-pending-cmds")
async def clear_pending_cmds(payload: dict):
    rig = payload.get("rig")
    if rig in (None, "", "all"):
        cleared = len(pending_cmds)
        pending_cmds.clear()
        log(f"[CMD] Cleared the waiting command of all workers ({cleared})")
    else:
        cleared = 1 if pending_cmds.pop(rig, None) else 0
        log(f"[CMD] Cleared the waiting command of {rig} ({cleared})")
    return {"status": "success", "cleared": cleared}
@router.get("/api/config")
def get_config(request: Request):
    return {
        "basePath": BASE_PATH,
        "broadcast_interval": BROADCAST_INTERVAL,
        "full_refresh": server_flags["full_refresh"],
        "offline_ping_interval": OFFLINE_PING_INTERVAL,
        "offline_threshold": OFFLINE_THRESHOLD,
        "ws_push_min_interval": WS_PUSH_MIN_INTERVAL,
        "missed_refresh_threshold": MISSED_REFRESH_THRESHOLD,
        "cmd_ack_timeout": CMD_ACK_TIMEOUT,
        "cmd_retry_max_age": CMD_RETRY_MAX_AGE,
        "notification_settings": notification_settings,
        "view_only": not has_dashboard_access(request),
        "is_local": is_local_request(request),
    }
class NoCacheStaticFiles(StaticFiles):
    async def get_response(self, path: str, scope):
        response = await super().get_response(path, scope)
        response.headers["Cache-Control"] = "no-cache, no-store, must-revalidate"
        response.headers["Pragma"] = "no-cache"
        response.headers["Expires"] = "0"
        return response
THEMES_DIR = BASE_DIR / "themes"
def sanitize_theme_filename(name: str) -> str:
    cleaned = re.sub(r'[\\/:*?"<>|\x00-\x1f]', "", name).strip()
    cleaned = re.sub(r"\s+", " ", cleaned)
    return cleaned or "Untitled Scheme"
def _parse_theme_file(path: Path):
    try:
        with open(path, "r") as f:
            parsed = json.load(f)
    except Exception as e:
        log(f"[ColorSchemes] Error reading theme file {path.name}: {e}")
        return None
    if not isinstance(parsed, dict) or not parsed:
        log(f"[ColorSchemes] Skipping {path.name}: not a non-empty JSON object")
        return None
    if isinstance(parsed.get("data"), dict):
        name = str(parsed.get("name") or path.stem)
        data = parsed["data"]
    elif len(parsed) == 1 and isinstance(next(iter(parsed.values())), dict):
        name = str(next(iter(parsed.keys())))
        data = next(iter(parsed.values()))
    else:
        name = path.stem
        data = parsed
    if not isinstance(data, dict) or not data:
        log(f"[ColorSchemes] Skipping {path.name}: no usable color/size entries")
        return None
    return name, data
def load_theme_folder_schemes() -> dict:
    themes: Dict[str, Any] = {}
    try:
        if not THEMES_DIR.exists():
            return themes
        for path in sorted(THEMES_DIR.glob("*.json")):
            result = _parse_theme_file(path)
            if result is None:
                continue
            name, data = result
            themes[name] = data
    except Exception as e:
        log(f"[ColorSchemes] Error scanning {THEMES_DIR}: {e}")
    return themes
def find_theme_file_for_name(name: str) -> Optional[Path]:
    try:
        if not THEMES_DIR.exists():
            return None
        for path in sorted(THEMES_DIR.glob("*.json")):
            result = _parse_theme_file(path)
            if result is None:
                continue
            file_name, _data = result
            if file_name == name:
                return path
    except Exception as e:
        log(f"[ColorSchemes] Error scanning {THEMES_DIR} for '{name}': {e}")
    return None
class ColorSchemeSaveIn(BaseModel):
    name: str
    data: Dict[str, Any]
@router.get("/api/color-schemes")
def get_color_schemes():
    return load_theme_folder_schemes()
_THEME_IMAGE_TYPES = {".svg": "image/svg+xml", ".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".webp": "image/webp", ".gif": "image/gif"}
@router.get("/api/theme-images")
def list_theme_images():
    """Banner and wallpaper images in themes/banners ( subfolders included ), for the dropdowns in the theme editor"""
    base = THEMES_DIR / "banners"
    out = []
    try:
        if base.is_dir():
            for p in sorted(base.rglob("*")):
                if p.is_file() and p.suffix.lower() in _THEME_IMAGE_TYPES:
                    out.append(p.relative_to(base).as_posix())
    except Exception as e:
        log(f"[ColorSchemes] Error scanning {base}: {e}")
    # which theme an image belongs to: by the address of a saved copy ( the file name ends with a hash of the address ) or by the path on the server. When several themes use the same image the most recently saved theme file wins
    themes: Dict[str, List[str]] = {}
    try:
        import urllib.parse
        by_key: Dict[str, str] = {}
        by_path: Dict[str, str] = {}
        files = []
        for tp in THEMES_DIR.glob("*.json"):
            try:
                files.append((tp.stat().st_mtime, tp.name, tp))
            except Exception:
                pass
        for _mt, _fn, tp in sorted(files):   # oldest first, a later theme overwrites an earlier one
            parsed = _parse_theme_file(tp)
            if not parsed or not isinstance(parsed[1], dict):
                continue
            tname, tdata = parsed
            for k in ("wallpaperUrl", "infoBannerUrl"):
                u = tdata.get(k)
                if not isinstance(u, str) or not u:
                    continue
                if u.startswith(("http://", "https://")):
                    by_key[hashlib.sha1(u.strip().encode("utf-8")).hexdigest()[:10]] = tname
                m = re.search(r"/api/theme-image\?path=([^&]+)$", u)
                if m:
                    by_path[urllib.parse.unquote(m.group(1))] = tname
        for img in out:
            name = by_path.get(img)
            m = re.search(r"-([0-9a-f]{10})\.[A-Za-z0-9]+$", img)
            if m and not name and m.group(1) in by_key:
                name = by_key[m.group(1)]
            if name:
                themes[img] = [name]
    except Exception as e:
        log(f"[ColorSchemes] Error matching themes to images: {e}")
    return {"images": out, "themes": themes}
class ThemeImageSaveIn(BaseModel):
    kind: str = "banner"
    url: str = ""
    data: str = ""
    overwrite: bool = False   # a wallpaper / banner the user just loaded replaces the saved file of the same name, a theme applying it only fills in a missing one
_THEME_IMAGE_MAX = 20 * 1024 * 1024
_THEME_IMAGE_EXT_BY_TYPE = {"image/svg+xml": ".svg", "image/png": ".png", "image/jpeg": ".jpg", "image/webp": ".webp", "image/gif": ".gif"}
def _theme_image_host_is_public(host: str) -> bool:
    import socket
    try:
        infos = socket.getaddrinfo(host, None)
    except Exception:
        return False
    for info in infos:
        ip = ipaddress.ip_address(info[4][0])
        if ip.is_private or ip.is_loopback or ip.is_link_local or ip.is_reserved or ip.is_multicast or ip.is_unspecified:
            return False
    return bool(infos)
@router.post("/api/theme-images")
def save_theme_image(payload: ThemeImageSaveIn):
    """Keep a copy of a wallpaper / banner on the server ( themes/banners/saved ): from an image URL ( the server downloads it, public hosts only ) or from an uploaded data URL, so it never has to be loaded from the internet again. Returns the path for /api/theme-image"""
    import base64
    import urllib.request
    import urllib.parse
    kind = "wallpaper" if payload.kind == "wallpaper" else "banner"
    dest_dir = THEMES_DIR / "banners" / "saved"
    raw = b""
    ctype = ""
    key = ""
    stem = kind
    if payload.url:
        url = payload.url.strip()
        pu = urllib.parse.urlparse(url)
        if pu.scheme not in ("http", "https") or not pu.hostname:
            raise HTTPException(status_code=400, detail="Only http(s) image URLs can be saved")
        key = hashlib.sha1(url.encode("utf-8")).hexdigest()[:10]
        stem = re.sub(r"[^A-Za-z0-9._-]+", "-", Path(pu.path).stem)[:30].strip("-._") or kind
        if dest_dir.is_dir() and not payload.overwrite:
            for existing in dest_dir.glob(f"{kind}-*-{key}.*"):
                return {"status": "ok", "path": "saved/" + existing.name, "existing": True}
        class _Redirect(urllib.request.HTTPRedirectHandler):
            def redirect_request(self, req, fp, code, msg, headers, newurl):
                ph = urllib.parse.urlparse(newurl)
                if ph.scheme not in ("http", "https") or not ph.hostname or not _theme_image_host_is_public(ph.hostname):
                    raise HTTPException(status_code=400, detail="The image URL redirects to a address that is not allowed")
                return super().redirect_request(req, fp, code, msg, headers, newurl)
        if not _theme_image_host_is_public(pu.hostname):
            raise HTTPException(status_code=400, detail="That address is not a public host")
        try:
            opener = urllib.request.build_opener(_Redirect)
            with opener.open(urllib.request.Request(url, headers={"User-Agent": "RigControl"}), timeout=20) as r:
                ctype = (r.headers.get("Content-Type") or "").split(";")[0].strip().lower()
                raw = r.read(_THEME_IMAGE_MAX + 1)
        except HTTPException:
            raise
        except Exception as e:
            raise HTTPException(status_code=502, detail=f"Could not download the image: {e}")
    elif payload.data.startswith("data:"):
        m = re.match(r"^data:([\w.+/-]+);base64,(.*)$", payload.data, re.S)
        if not m:
            raise HTTPException(status_code=400, detail="Unsupported image data")
        ctype = m.group(1).lower()
        try:
            raw = base64.b64decode(m.group(2), validate=False)
        except Exception:
            raise HTTPException(status_code=400, detail="Image data is not valid base64")
        key = hashlib.sha1(raw).hexdigest()[:10]
    else:
        raise HTTPException(status_code=400, detail="Give an image url or data")
    if len(raw) > _THEME_IMAGE_MAX:
        raise HTTPException(status_code=413, detail="The image is bigger than 20 MB")
    ext = _THEME_IMAGE_EXT_BY_TYPE.get(ctype)
    if not ext or not raw:
        raise HTTPException(status_code=400, detail=f"Not a supported image type ( {ctype or 'unknown'} ): svg, png, jpg, webp or gif")
    try:
        dest_dir.mkdir(parents=True, exist_ok=True)
        name = f"{kind}-{stem}-{key}{ext}"
        target = dest_dir / name
        if payload.overwrite or not target.exists():
            tmp = target.with_name(name + ".tmp")
            tmp.write_bytes(raw)
            os.replace(tmp, target)
            if payload.overwrite:   # an older copy of the same address with another file type is replaced too
                for stale in dest_dir.glob(f"{kind}-*-{key}.*"):
                    if stale.name != name:
                        try:
                            stale.unlink()
                        except Exception:
                            pass
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Could not write {dest_dir}: {e}")
    log(f"[ColorSchemes] Saved {kind} image {name} ( {len(raw)} bytes )")
    return {"status": "ok", "path": "saved/" + name, "existing": False}
@router.get("/api/theme-image")
def get_theme_image(path: str):
    base = (THEMES_DIR / "banners").resolve()
    try:
        f = (base / path).resolve()
    except Exception:
        raise HTTPException(status_code=404, detail="Image not found")
    if base not in f.parents or not f.is_file() or f.suffix.lower() not in _THEME_IMAGE_TYPES:
        raise HTTPException(status_code=404, detail="Image not found")
    return FileResponse(f, media_type=_THEME_IMAGE_TYPES[f.suffix.lower()], headers={"Cache-Control": "no-cache"})
@router.post("/api/color-schemes")
def save_color_scheme(payload: ColorSchemeSaveIn):
    name = payload.name.strip()
    if not name:
        raise HTTPException(status_code=400, detail="Scheme name cannot be empty")
    try:
        THEMES_DIR.mkdir(parents=True, exist_ok=True)
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Could not create {THEMES_DIR.resolve()}: {e}")
    target_path = find_theme_file_for_name(name)
    if target_path is None:
        base_filename = sanitize_theme_filename(name)
        target_path = THEMES_DIR / f"{base_filename}.json"
        suffix = 2
        while target_path.exists():
            target_path = THEMES_DIR / f"{base_filename}_{suffix}.json"
            suffix += 1
    try:
        tmp_path = target_path.with_name(target_path.name + ".tmp")
        with open(tmp_path, "w") as f:
            json.dump({name: payload.data}, f, indent=2, default=str)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp_path, target_path)
    except Exception as e:
        log(f"[ColorSchemes] Error saving {target_path}: {e}")
        raise HTTPException(
            status_code=500,
            detail=(
                f"Could not write {target_path.resolve()}: {e}. "
                f"If {THEMES_DIR.name}/ is supposed to be a mounted volume, check that the "
                f"mount is actually active and the container user can write to it."
            ),
        )
    result = _parse_theme_file(target_path)
    if result is None or result[0] != name:
        log(f"[ColorSchemes] Save reported success but re-reading {target_path} did not confirm '{name}'")
        raise HTTPException(
            status_code=500,
            detail=(
                f"Save appeared to succeed but re-reading {target_path.resolve()} did not "
                f"confirm '{name}'. This usually means {THEMES_DIR.name}/ isn't the persistent "
                f"volume you think it is."
            ),
        )
    log(f"[ColorSchemes] Saved scheme '{name}' -> {target_path.resolve()}")
    return {"status": "ok", "name": name, "file": target_path.name}
@router.delete("/api/color-schemes/{name}")
def delete_color_scheme(name: str):
    theme_path = find_theme_file_for_name(name)
    if theme_path is not None:
        try:
            theme_path.unlink()
            log(f"[ColorSchemes] Deleted theme file {theme_path.name} (scheme '{name}')")
            return {"status": "ok", "name": name, "file": theme_path.name}
        except PermissionError as e:
            log(f"[ColorSchemes] Permission denied deleting {theme_path}: {e}")
            raise HTTPException(
                status_code=500,
                detail=(
                    f"Found '{name}' in {THEMES_DIR.name}/{theme_path.name} but the server "
                    f"doesn't have permission to delete it - check the host folder/volume "
                    f"permissions for {THEMES_DIR.name}/."
                ),
            )
        except Exception as e:
            log(f"[ColorSchemes] Error deleting theme file {theme_path}: {e}")
            raise HTTPException(
                status_code=500,
                detail=f"Found '{name}' in {THEMES_DIR.name}/{theme_path.name} but couldn't delete it: {e}",
            )
    raise HTTPException(status_code=404, detail=f"Color scheme '{name}' not found")
@router.post("/api/view-only/request-code")
async def request_unlock_code(payload: dict, request: Request):
    global _unlock_code, _unlock_code_expires, _unlock_code_last_sent
    if has_dashboard_access(request):
        return {"status": "already_unlocked"}
    ip_error = _check_and_record_ip_attempt(_client_ip(request))
    if ip_error:
        log(f"[ViewOnly] Unlock code request rejected - IP over attempt quota ({_client_ip(request)})")
        return JSONResponse(status_code=429, content={"status": "error", "detail": ip_error})
    requested_email = str(payload.get("email") or "").strip().lower()
    if not requested_email:
        return JSONResponse(status_code=400, content={
            "status": "error",
            "detail": "Enter the email address configured for this dashboard",
        })
    with _unlock_lock:
        now = time.time()
        wait_left = UNLOCK_CODE_COOLDOWN - (now - _unlock_code_last_sent)
        if wait_left > 0:
            return JSONResponse(status_code=429, content={
                "status": "error",
                "detail": f"Please wait {int(wait_left)}s before requesting another code",
            })
        if not notification_service or not (
            notification_service.smtp_username and notification_service.smtp_password
        ) or not notification_service.email_recipient:
            return JSONResponse(status_code=400, content={
                "status": "error",
                "detail": "Email isn't configured on the server (SMTP credentials/recipients) - can't send an unlock code",
            })
        configured_emails = {e.strip().lower() for e in notification_service.email_recipient}
        if requested_email not in configured_emails:
            _unlock_code_last_sent = now
            log(f"[ViewOnly] Unlock code request rejected - email not recognized ({_client_ip(request)})")
            return JSONResponse(status_code=403, content={
                "status": "error",
                "detail": "Email not recognized",
            })
        code = secrets.token_hex(8)
        _unlock_code = code
        _unlock_code_expires = now + UNLOCK_CODE_TTL
        _unlock_code_last_sent = now
    client_ip = _client_ip(request)
    sent = await asyncio.to_thread(
        notification_service.send_email,
        "RigControl Dashboard - Remote Unlock Code",
        (
            f"An unlock code was requested for the RigControl dashboard from IP {client_ip}.\n\n"
            f"Code: {code}\n\n"
            f"This code expires in {UNLOCK_CODE_TTL // 60} minutes and can only be used once.\n"
            f"If you didn't request this, ignore it - view-only mode stays in effect."
        ),
        None,
        True,
    )
    if not sent:
        return JSONResponse(status_code=500, content={
            "status": "error",
            "detail": "Failed to send unlock code email - check server logs",
        })
    log(f"[ViewOnly] Unlock code requested from {client_ip}, emailed to {len(notification_service.email_recipient)} recipient(s)")
    return {"status": "sent"}
@router.post("/api/view-only/verify-code")
async def verify_unlock_code(payload: dict, request: Request, response: Response):
    global _unlock_code, _unlock_code_expires
    code = str(payload.get("code") or "").strip()
    if not code:
        return JSONResponse(status_code=400, content={"status": "error", "detail": "Missing code"})
    ip_error = _check_and_record_ip_attempt(_client_ip(request))
    if ip_error:
        log(f"[ViewOnly] Unlock verify rejected - IP over attempt quota ({_client_ip(request)})")
        return JSONResponse(status_code=429, content={"status": "error", "detail": ip_error})
    with _unlock_lock:
        valid = (
            _unlock_code is not None
            and secrets.compare_digest(code.lower(), _unlock_code.lower())
            and time.time() <= _unlock_code_expires
        )
        if valid:
            _unlock_code = None
            _unlock_code_expires = 0.0
    if not valid:
        return JSONResponse(status_code=400, content={"status": "error", "detail": "Invalid or expired code"})
    token = secrets.token_urlsafe(32)
    _unlock_tokens[token] = time.time() + UNLOCK_TOKEN_TTL
    response.set_cookie(
        key=UNLOCK_COOKIE_NAME,
        value=token,
        max_age=UNLOCK_TOKEN_TTL,
        httponly=True,
        secure=True,
        samesite="lax",
    )
    client_ip = _client_ip(request)
    log(f"[ViewOnly] Unlocked for {client_ip}, expires in {UNLOCK_TOKEN_TTL // 3600}h")
    return {"status": "unlocked"}
@router.post("/api/view-only/logout")
async def logout_unlock(request: Request, response: Response):
    token = request.cookies.get(UNLOCK_COOKIE_NAME)
    if token:
        _unlock_tokens.pop(token, None)
    response.delete_cookie(key=UNLOCK_COOKIE_NAME, httponly=True, secure=True, samesite="lax")
    log(f"[ViewOnly] Logged out {_client_ip(request)}")
    return {"status": "logged_out"}
app = FastAPI(lifespan=lifespan)
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)
@app.middleware("http")
async def view_only_gate(request: Request, call_next):
    if request.method in VIEW_ONLY_MUTATING_METHODS:
        path = request.url.path
        if BASE_PATH and path.startswith(BASE_PATH):
            path = path[len(BASE_PATH):] or "/"
        if path not in VIEW_ONLY_EXEMPT_PATHS and not has_dashboard_access(request):
            return JSONResponse(
                status_code=403,
                content={
                    "error": "view_only",
                    "detail": "This dashboard is in view-only mode for remote connections - connect from the local network to make changes.",
                },
            )
    return await call_next(request)
@app.get("/favicon.ico", include_in_schema=False)
async def favicon():
    return FileResponse(STATIC_DIR / "favicon.ico", media_type="image/x-icon")
if BASE_PATH:
    app.include_router(router, prefix=BASE_PATH)
    app.mount(
        f"{BASE_PATH}/static",
        NoCacheStaticFiles(directory=STATIC_DIR),
        name="static"
    )
else:
    app.include_router(router)
    app.mount(
        "/static",
        NoCacheStaticFiles(directory=STATIC_DIR),
        name="static"
    )
if __name__ == "__main__":
    uvicorn.run(app, host=API_BIND, port=API_PORT, log_level="info", proxy_headers=False)
