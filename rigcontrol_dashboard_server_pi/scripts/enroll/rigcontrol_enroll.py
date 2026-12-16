#!/usr/bin/env python3
"""RigControl worker enrollment service (start it only when adding workers).

Prints a one-time code, then signs a worker's certificate request (CSR) with the
broker CA when the worker presents that code. The worker's private key never leaves
the worker. The service listens on 127.0.0.1 only, Caddy (:8081, LAN only) proxies
/enroll/* to it. It stops by itself after COUNT enrollments, after TIMEOUT seconds,
or after too many wrong codes.

  GET  /enroll/ca     public CA certificate (the worker checks its sha256 fingerprint)
  POST /enroll/sign   {"code": "...", "name": "<worker name>", "csr": "<PEM>"}
                      -> {"name", "client_crt", "ca_crt", "mqtt_user", "mqtt_pass", "mqtt_port"}
                      (the broker login comes from MQTT_USER / MQTT_PASS / MQTT_PORT in the .env file)

Needs only python3 and openssl. Certificate folder: --cert-dir or CERT_DIR
(ca.crt, ca.key, server.crt). Signed certificates are also kept in <cert-dir>/clients/.
"""
import argparse
import calendar
import hashlib
import hmac
import http.server
import json
import os
import re
import secrets
import socketserver
import subprocess
import sys
import tempfile
import time

CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,62}$")
RESERVED_NAMES = {"all", "ca", "server", "rigcontrol-dashboard", "zigbee2mqtt"}
MAX_BODY = 16384
MAX_LEAF_DAYS = 36500


def read_env_file(path):
    """minimal KEY=VALUE reader for the docker .env file"""
    out = {}
    with open(path) as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            k, v = line.split("=", 1)
            v = v.strip()
            if len(v) >= 2 and v[0] == v[-1] and v[0] in "\"'":
                v = v[1:-1]
            out[k.strip()] = v
    return out


def log(msg):
    print(f"[enroll] {msg}", flush=True)


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def new_code():
    raw = "".join(secrets.choice(CODE_ALPHABET) for _ in range(12))
    return "-".join(raw[i:i + 4] for i in range(0, 12, 4))


def norm_code(code):
    return re.sub(r"[^A-Z0-9]", "", str(code).upper())


def ca_fingerprint(ca_pem_path):
    r = run(["openssl", "x509", "-in", ca_pem_path, "-noout", "-fingerprint", "-sha256"])
    if r.returncode != 0:
        raise RuntimeError("cannot read ca.crt: " + r.stderr.strip())
    return r.stdout.strip().split("=", 1)[1].replace(":", "").lower()


def ca_days_left(ca_pem_path):
    r = run(["openssl", "x509", "-in", ca_pem_path, "-noout", "-checkend", "0"])
    if r.returncode != 0:
        raise RuntimeError("the CA certificate has expired")
    r = run(["openssl", "x509", "-in", ca_pem_path, "-noout", "-enddate"])
    end = r.stdout.strip().split("=", 1)[1]
    secs = calendar.timegm(time.strptime(end.strip(), "%b %d %H:%M:%S %Y %Z")) - int(time.time())
    return max(1, secs // 86400 - 1)


def server_ip(cert_dir):
    r = run(["openssl", "x509", "-in", os.path.join(cert_dir, "server.crt"), "-noout", "-ext", "subjectAltName"])
    m = re.search(r"IP Address:(\d+\.\d+\.\d+\.\d+)", r.stdout)
    return m.group(1) if m else None


def sign_csr(cert_dir, name, csr_pem):
    """validate the CSR and sign it, returns the certificate PEM"""
    ca_crt = os.path.join(cert_dir, "ca.crt")
    ca_key = os.path.join(cert_dir, "ca.key")
    with tempfile.TemporaryDirectory() as td:
        csr = os.path.join(td, "w.csr")
        crt = os.path.join(td, "w.crt")
        ext = os.path.join(td, "w.ext")
        with open(csr, "w") as f:
            f.write(csr_pem)
        r = run(["openssl", "req", "-in", csr, "-noout", "-verify"])
        if r.returncode != 0:
            raise ValueError("certificate request signature is invalid")
        r = run(["openssl", "req", "-in", csr, "-noout", "-text"])
        if r.returncode != 0:
            raise ValueError("certificate request could not be read")
        text = r.stdout
        if "rsaEncryption" in text:
            m = re.search(r"Public-Key: \((\d+) bit\)", text)
            if not m or int(m.group(1)) < 2048:
                raise ValueError("RSA key must be at least 2048 bit")
        elif "id-ecPublicKey" not in text:
            raise ValueError("unsupported key type (use RSA 2048+ or EC)")
        days = min(MAX_LEAF_DAYS, ca_days_left(ca_crt))
        with open(ext, "w") as f:
            f.write("basicConstraints=CA:FALSE\nkeyUsage=digitalSignature\nextendedKeyUsage=clientAuth\n")
        r = run(["openssl", "x509", "-req", "-in", csr, "-CA", ca_crt, "-CAkey", ca_key, "-CAcreateserial",
                 "-out", crt, "-days", str(days), "-sha256", "-extfile", ext, "-subj", f"/CN={name}"])
        if r.returncode != 0:
            raise RuntimeError("signing failed: " + r.stderr.strip())
        r = run(["openssl", "verify", "-CAfile", ca_crt, "-purpose", "sslclient", crt])
        if r.returncode != 0:
            raise RuntimeError("signed certificate did not verify: " + r.stdout.strip() + r.stderr.strip())
        with open(crt) as f:
            return f.read(), days


class State:
    def __init__(self, args, cert_dir):
        self.args = args
        self.cert_dir = cert_dir
        self.creds = {}
        self.code = norm_code(new_code())
        self.done = 0
        self.failures = 0
        self.stop = False
        self.deadline = time.time() + args.timeout


class Handler(http.server.BaseHTTPRequestHandler):
    server_version = "rigcontrol-enroll"
    sys_version = ""
    protocol_version = "HTTP/1.0"

    def log_message(self, fmt, *a):
        log(self.address_string() + " " + (fmt % a))

    def _send(self, status, body, ctype="application/json"):
        data = body if isinstance(body, bytes) else body.encode()
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def _json(self, status, obj):
        self._send(status, json.dumps(obj))

    def do_GET(self):
        st = self.server.state
        if self.path.split("?")[0] == "/enroll/ca":
            try:
                with open(os.path.join(st.cert_dir, "ca.crt"), "rb") as f:
                    self._send(200, f.read(), "text/plain")
            except OSError:
                self._json(500, {"error": "ca.crt not readable"})
            return
        self._json(404, {"error": "not found"})

    def do_POST(self):
        st = self.server.state
        if self.path.split("?")[0] != "/enroll/sign":
            self._json(404, {"error": "not found"})
            return
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            length = 0
        if length <= 0 or length > MAX_BODY:
            self._json(400, {"error": "bad request size"})
            return
        try:
            req = json.loads(self.rfile.read(length))
            code, name, csr = str(req["code"]), str(req["name"]), str(req["csr"])
        except Exception:
            self._json(400, {"error": "expected JSON with code, name, csr"})
            return
        if not hmac.compare_digest(norm_code(code).encode(), st.code.encode()):
            st.failures += 1
            log(f"wrong code ({st.failures}/{st.args.max_failures})")
            time.sleep(1)
            if st.failures >= st.args.max_failures:
                log("too many wrong codes, stopping")
                st.stop = True
            self._json(403, {"error": "invalid code"})
            return
        if not NAME_RE.match(name) or name.lower() in RESERVED_NAMES:
            self._json(400, {"error": "invalid worker name (letters, digits, . _ - only)"})
            return
        try:
            crt, days = sign_csr(st.cert_dir, name, csr)
            with open(os.path.join(st.cert_dir, "ca.crt")) as f:
                ca_pem = f.read()
        except ValueError as e:
            self._json(400, {"error": str(e)})
            return
        except Exception as e:
            log(f"error: {e}")
            self._json(500, {"error": "signing failed, see the enrollment log on the server"})
            return
        clients = os.path.join(st.cert_dir, "clients")
        os.makedirs(clients, exist_ok=True)
        with open(os.path.join(clients, name + ".crt"), "w") as f:
            f.write(crt)
        os.chmod(os.path.join(clients, name + ".crt"), 0o644)
        st.done += 1
        log(f"signed certificate for '{name}' ({days} days), enrollment {st.done}/{st.args.count}")
        self._json(200, {"name": name, "client_crt": crt, "ca_crt": ca_pem, **st.creds})
        if st.done >= st.args.count:
            st.code = secrets.token_hex(16)
            st.stop = True


class Server(socketserver.TCPServer):
    allow_reuse_address = True
    request_queue_size = 4


def main():
    ap = argparse.ArgumentParser(description="RigControl worker enrollment service")
    ap.add_argument("--cert-dir", default=os.environ.get("CERT_DIR", ""), help="folder with ca.crt, ca.key, server.crt")
    ap.add_argument("--env-file", default=os.environ.get("ENROLL_ENV_FILE", ""), help="the server .env with MQTT_USER / MQTT_PASS / MQTT_PORT handed to the worker")
    ap.add_argument("--port", type=int, default=int(os.environ.get("ENROLL_PORT", "8766")))
    ap.add_argument("--timeout", type=int, default=int(os.environ.get("ENROLL_TIMEOUT", "600")), help="seconds before the service stops by itself")
    ap.add_argument("--count", type=int, default=int(os.environ.get("ENROLL_COUNT", "1")), help="workers to enroll before stopping")
    ap.add_argument("--max-failures", type=int, default=5)
    ap.add_argument("--server", default=os.environ.get("ENROLL_SERVER", ""), help="server ip shown in the command (default: read from server.crt)")
    ap.add_argument("--install-url", default="https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install-certs.sh")
    args = ap.parse_args()

    cert_dir = args.cert_dir
    if not cert_dir or not os.path.isdir(cert_dir):
        sys.exit("error: certificate folder not found, set --cert-dir or CERT_DIR (the folder with ca.crt and ca.key)")
    for f in ("ca.crt", "ca.key"):
        if not os.path.isfile(os.path.join(cert_dir, f)):
            sys.exit(f"error: {os.path.join(cert_dir, f)} not found")
    if os.geteuid() != 0 and not os.access(os.path.join(cert_dir, "ca.key"), os.R_OK):
        sys.exit("error: cannot read ca.key, run as root")
    if not args.env_file or not os.path.isfile(args.env_file):
        sys.exit("error: .env file not found, set --env-file or ENROLL_ENV_FILE (it supplies MQTT_USER / MQTT_PASS for the worker)")
    env = read_env_file(args.env_file)
    if not env.get("MQTT_USER") or not env.get("MQTT_PASS") or env.get("MQTT_PASS") == "CHANGE_ME":
        sys.exit(f"error: MQTT_USER / MQTT_PASS are not set in {args.env_file}")
    fp = ca_fingerprint(os.path.join(cert_dir, "ca.crt"))
    ca_days_left(os.path.join(cert_dir, "ca.crt"))
    ip = args.server or server_ip(cert_dir) or "SERVER_IP"

    st = State(args, cert_dir)
    st.creds = {"mqtt_user": env["MQTT_USER"], "mqtt_pass": env["MQTT_PASS"], "mqtt_port": env.get("MQTT_PORT", "8883")}
    srv = Server(("127.0.0.1", args.port), Handler)
    srv.state = st
    srv.timeout = 1

    shown = "-".join(st.code[i:i + 4] for i in range(0, 12, 4))
    log("worker enrollment is ON (this service stops by itself)")
    log(f"one-time code: {shown}   valid {args.timeout // 60} min, {args.count} worker(s)")
    log(f"ca sha256: {fp}")
    log("run on the worker (after install.sh, step 1, works):")
    base, _, rel = args.install_url.partition("/rigcontrol_agent/")
    rpath = "rigcontrol_agent/" + rel
    sums = base + "/SHA256SUMS"
    log(f'f=$(mktemp); curl -fsSL "{args.install_url}" -o "$f" && echo "$(curl -fsSL {sums} | awk \'$2=="{rpath}" {{print $1}}\')  $f" | sha256sum -c - && sudo bash "$f" --server {ip} --code {shown} --ca-sha256 {fp}; rc=$?; rm -f "$f"; (exit $rc)')
    while not st.stop and time.time() < st.deadline:
        srv.handle_request()
    srv.server_close()
    if st.done >= args.count:
        log("all workers enrolled, enrollment is OFF")
    elif st.failures >= args.max_failures:
        log("stopped: too many wrong codes, enrollment is OFF")
        sys.exit(1)
    else:
        log("timed out, enrollment is OFF")


if __name__ == "__main__":
    main()
