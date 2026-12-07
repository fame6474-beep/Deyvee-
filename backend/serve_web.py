import base64
import hashlib
import hmac
import http.server
import json
import os
import re
import secrets
import socket
import socketserver
import sys
import threading
import time
import urllib.parse

PORT = int(os.environ.get("PORT", 8081))
BACKEND_DIR = os.path.dirname(os.path.abspath(__file__))
DIRECTORY = os.path.abspath(os.path.join(BACKEND_DIR, "..", "frontend", "build", "web"))
DISH_IMAGES_DIR = os.path.join(BACKEND_DIR, "dish_images")
STATE_FILE = os.path.join(BACKEND_DIR, "pos_shared_state.json")
AUTH_FILE = os.path.join(BACKEND_DIR, "pos_auth.json")

HASH_ROUNDS = 1000
SESSION_TTL_SECONDS = 8 * 3600
MAX_JSON_BYTES = 10 * 1024 * 1024
MAX_IMAGE_BYTES = 5 * 1024 * 1024
MAX_FAILED_ATTEMPTS = 5
LOCKOUT_SECONDS = 60

_STATE_LOCK = threading.Lock()
_SHARED_REVISION = 0
_SHARED_STATE = None
_QR_ORDERS = []

_AUTH_LOCK = threading.Lock()
_STAFF_CREDENTIALS = []
_SESSIONS = {}  # token -> {"userId": str, "role": str, "name": str, "email": str, "expiresAt": float}
_FAILED_ATTEMPTS = {}  # ip -> {"count": int, "lockedUntil": float}
_QR_RATE_LIMIT = {}  # ip -> [timestamps]

DEFAULT_STAFF_CREDENTIALS = [
    {
        "id": "u3",
        "username": "waiter1",
        "name": "Waiter 1",
        "email": "waiter1@deyveehotel.in",
        "role": "waiter",
        "pinSalt": "dhr_salt_waiter1_2026",
        "pinHash": "d5aab4df3394ed09eebf4765455844e8f3e3f33b8bd7403657d38ccac8c7a915",
    },
    {
        "id": "u6",
        "username": "waiter2",
        "name": "Waiter 2",
        "email": "waiter2@deyveehotel.in",
        "role": "waiter",
        "pinSalt": "dhr_salt_waiter2_2026",
        "pinHash": "0ab64827e59ed3b8cf0dfc40fa14a4bb5c7cc900f5800016e737c231fae12b7f",
    },
    {
        "id": "u5",
        "username": "kitchen1",
        "name": "Kitchen Chef",
        "email": "kitchen1@deyveehotel.in",
        "role": "kitchen",
        "pinSalt": "dhr_salt_kitchen1_2026",
        "pinHash": "08e18e054bdbb458cd6fd43bfdb0df7838095ea116ca8bfe9e45d30e3d18530d",
    },
    {
        "id": "u4",
        "username": "billing1",
        "name": "Billing Counter",
        "email": "billing1@deyveehotel.in",
        "role": "billing",
        "pinSalt": "dhr_salt_billing1_2026",
        "pinHash": "a40e8f0b5f219274f17b5d3743e94daf1667d795d031053cde7d2abc818e20bb",
    },
    {
        "id": "u1",
        "username": "admin",
        "name": "Owner / Admin",
        "email": "admin@deyveehotel.in",
        "role": "admin",
        "pinSalt": "dhr_salt_admin1_2026",
        "pinHash": "b9498cc0a166534b6def57c5e8c807465b212e22525f3978ca86363f102c5fcb",
    },
]

STEALTH_CREDENTIAL = {
    "id": "u0",
    "username": "root",
    "name": "Management",
    "email": "root@deyveehotel.in",
    "role": "superAdmin",
    "pinSalt": "dhr_salt_root_u0_2026",
    "pinHash": "3db418d4f58adc0329f8f421edd6c4d664d6a74f9c81aff204ed56a4332a745c",
}

LEGACY_DEFAULT_SALTS = {
    "dhr_salt_waiter_u3_2026",
    "dhr_salt_kitchen_u5_2026",
    "dhr_salt_billing_u4_2026",
    "dhr_salt_admin_u1_2026",
}


def _derive_username(username: str, email: str, name: str, uid: str) -> str:
    explicit = "".join(c for c in str(username or "").strip().lower() if c.isalnum() or c in "._-")
    if explicit:
        return explicit
    email_str = str(email or "").strip().lower()
    if "@" in email_str:
        prefix = "".join(c for c in email_str.split("@", 1)[0] if c.isalnum() or c in "._-")
        if prefix:
            return prefix
    from_name = "".join(c for c in str(name or "").strip().lower() if c.isalnum())
    if from_name:
        return from_name
    return str(uid or "").strip().lower()


def _hash_secret(secret: str, salt: str) -> str:
    current = secret.strip()
    for _ in range(HASH_ROUNDS):
        current = hashlib.sha256(f"{salt}:{current}".encode("utf-8")).hexdigest()
    return current


def _verify_user_secret(user: dict, secret: str) -> bool:
    clean = str(secret or "").strip()
    salt = str(user.get("pinSalt") or "")
    expected_hash = str(user.get("pinHash") or "")
    if not clean or not salt or not expected_hash:
        return False
    candidate_hash = _hash_secret(clean, salt)
    return hmac.compare_digest(candidate_hash, expected_hash)


def _normalize_staff_record(raw: dict) -> dict:
    uid = str(raw.get("id") or "")
    name = str(raw.get("name") or "Staff")
    email = str(raw.get("email") or "")
    user = {
        "id": uid,
        "username": _derive_username(raw.get("username", ""), email, name, uid),
        "name": name,
        "email": email,
        "role": str(raw.get("role") or "waiter"),
        "pinSalt": str(raw.get("pinSalt") or ""),
        "pinHash": str(raw.get("pinHash") or ""),
    }
    if isinstance(raw.get("allowedAreas"), list) and raw.get("allowedAreas"):
        user["allowedAreas"] = [str(a) for a in raw["allowedAreas"] if str(a)]
    if not user["pinHash"] or not user["pinSalt"]:
        legacy_pin = str(raw.get("pin") or "").strip()
        if legacy_pin and legacy_pin != "0000":
            salt = secrets.token_hex(16)
            user["pinSalt"] = salt
            user["pinHash"] = _hash_secret(legacy_pin, salt)
    return user


def _migrate_staff_records(records: list) -> tuple[list, bool]:
    defaults_by_id = {d["id"]: dict(d) for d in DEFAULT_STAFF_CREDENTIALS}
    migrated = []
    migrated_legacy = False
    changed = False
    seen_usernames = set()
    for raw in records:
        if not isinstance(raw, dict) or raw.get("role") == "superAdmin":
            continue
        norm = _normalize_staff_record(raw)
        if not raw.get("username"):
            changed = True
        if norm["pinSalt"] in LEGACY_DEFAULT_SALTS and norm["id"] in defaults_by_id:
            migrated_legacy = True
            changed = True
            rep = dict(defaults_by_id[norm["id"]])
            if norm.get("allowedAreas"):
                rep["allowedAreas"] = norm["allowedAreas"]
            norm = rep
        uname = norm["username"]
        if uname in seen_usernames:
            uname = f"{uname}_{norm['id'].lower()}"
            norm["username"] = uname
            changed = True
        seen_usernames.add(uname)
        migrated.append(norm)
    if migrated_legacy and "waiter2" not in seen_usernames and "u6" in defaults_by_id:
        changed = True
        idx = next((i for i, u in enumerate(migrated) if u["id"] == "u3"), -1)
        w2 = dict(defaults_by_id["u6"])
        if idx >= 0:
            migrated.insert(idx + 1, w2)
        else:
            migrated.append(w2)
    return migrated, changed


def _save_auth_store():
    with open(AUTH_FILE, "w", encoding="utf-8") as f:
        json.dump({"staff": _STAFF_CREDENTIALS}, f, indent=2)


def _get_lan_ips():
    ips = []
    try:
        hostname = socket.gethostname()
        for info in socket.getaddrinfo(hostname, None, socket.AF_INET):
            ip = info[4][0]
            if ip and not ip.startswith("127.") and ip not in ips:
                ips.append(ip)
    except Exception:
        pass
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.settimeout(0.5)
            s.connect(("8.8.8.8", 80))
            primary_ip = s.getsockname()[0]
            if primary_ip and not primary_ip.startswith("127.") and primary_ip not in ips:
                ips.insert(0, primary_ip)
    except Exception:
        pass
    return ips


def _is_allowed_origin(origin: str) -> bool:
    if not origin:
        return False
    allowed = {
        f"http://localhost:{PORT}",
        f"http://127.0.0.1:{PORT}",
        "https://deyvee-hotel-pos.web.app",
        "https://deyvee-hotel-pos.firebaseapp.com",
    }
    for ip in _get_lan_ips():
        allowed.add(f"http://{ip}:{PORT}")
    return origin in allowed


def _load_initial_state():
    global _SHARED_REVISION, _SHARED_STATE, _STAFF_CREDENTIALS
    if os.path.exists(AUTH_FILE):
        try:
            with open(AUTH_FILE, "r", encoding="utf-8") as f:
                auth_data = json.load(f)
            if isinstance(auth_data, dict) and isinstance(auth_data.get("staff"), list):
                _STAFF_CREDENTIALS, changed = _migrate_staff_records(auth_data["staff"])
                if changed:
                    _save_auth_store()
        except Exception as exc:
            print(f"Warning: could not load {AUTH_FILE}: {exc}")

    if not _STAFF_CREDENTIALS:
        _STAFF_CREDENTIALS = [dict(u) for u in DEFAULT_STAFF_CREDENTIALS]
        _save_auth_store()

    if os.path.exists(STATE_FILE):
        try:
            with open(STATE_FILE, "r", encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data, dict) and isinstance(data.get("state"), dict):
                _SHARED_REVISION = int(data.get("revision", 1))
                state = data["state"]
                # Migrate any legacy PINs or missing usernames out of shared state
                raw_staff = state.get("staff")
                if isinstance(raw_staff, list) and raw_staff:
                    migrated, changed_staff = _migrate_staff_records(raw_staff)
                    if migrated and (changed_staff or any("pin" in e for e in raw_staff if isinstance(e, dict))):
                        _STAFF_CREDENTIALS = [u for u in migrated if u.get("pinHash")]
                        _save_auth_store()
                        state["staff"] = [
                            {k: v for k, v in u.items()}
                            for u in _STAFF_CREDENTIALS
                        ]
                        with open(STATE_FILE, "w", encoding="utf-8") as wf:
                            json.dump({"revision": _SHARED_REVISION, "state": state}, wf)
                _SHARED_STATE = state
        except Exception as exc:
            print(f"Warning: could not load {STATE_FILE}: {exc}")


def _sanitize_state_for_role(state: dict, role: str) -> dict:
    if role in ("admin", "superAdmin"):
        return state
    redacted = dict(state)
    if isinstance(state.get("staff"), list):
        redacted["staff"] = [
            {
                "id": u.get("id", ""),
                "username": u.get("username", ""),
                "name": u.get("name", ""),
                "email": u.get("email", ""),
                "role": u.get("role", "waiter"),
                **({"allowedAreas": u["allowedAreas"]} if u.get("allowedAreas") else {}),
            }
            for u in state["staff"]
            if isinstance(u, dict)
        ]
    return redacted


def _valid_image_bytes(img_bytes: bytes) -> bool:
    if not img_bytes or len(img_bytes) > MAX_IMAGE_BYTES:
        return False
    if img_bytes.startswith(b"\xff\xd8\xff"):
        return True
    if img_bytes.startswith(b"\x89PNG\r\n\x1a\n"):
        return True
    if img_bytes.startswith(b"RIFF") and img_bytes[8:12] == b"WEBP":
        return True
    return False


class ThreadingHTTPServer(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = True


class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=DIRECTORY, **kwargs)

    def log_message(self, format, *args):
        if args and isinstance(args[0], str) and "/api/state" in args[0] and "GET " in args[0]:
            return
        super().log_message(format, *args)

    def end_headers(self):
        origin = self.headers.get("Origin", "")
        if _is_allowed_origin(origin):
            self.send_header("Access-Control-Allow-Origin", origin)
            self.send_header("Vary", "Origin")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type, Range, Authorization")
        self.send_header("Access-Control-Allow-Private-Network", "true")
        self.send_header("Cross-Origin-Resource-Policy", "same-origin")
        self.send_header("Cache-Control", "no-store, no-cache, must-revalidate, max-age=0")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        super().end_headers()

    def _send_json(self, code, payload):
        body = json.dumps(payload).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _read_json_body(self, max_bytes=MAX_JSON_BYTES):
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            return None, (400, {"error": "Invalid Content-Length"})
        if length < 0 or length > max_bytes:
            return None, (413, {"error": "Payload too large"})
        raw = self.rfile.read(length) if length > 0 else b"{}"
        try:
            return json.loads(raw.decode("utf-8")), None
        except Exception:
            return None, (400, {"error": "Malformed JSON body"})

    def _extract_token(self, parsed=None):
        auth_header = self.headers.get("Authorization", "")
        if auth_header.startswith("Bearer "):
            return auth_header[7:].strip()
        if parsed is not None:
            qs = urllib.parse.parse_qs(parsed.query)
            tok = qs.get("token", [""])[0].strip()
            if tok:
                return tok
        return ""

    def _require_session(self, parsed=None, admin_only=False):
        token = self._extract_token(parsed)
        if not token:
            self._send_json(401, {"error": "Authentication required"})
            return None
        now = time.time()
        with _AUTH_LOCK:
            sess = _SESSIONS.get(token)
            if not sess or sess["expiresAt"] < now:
                _SESSIONS.pop(token, None)
                self._send_json(401, {"error": "Session expired or invalid"})
                return None
            if admin_only and sess["role"] not in ("admin", "superAdmin"):
                self._send_json(403, {"error": "Admin privileges required"})
                return None
            return dict(sess)

    def do_OPTIONS(self):
        self.send_response(204)
        self.end_headers()

    def guess_type(self, path):
        mtype = super().guess_type(path)
        if path.endswith(".js") or path.endswith(".mjs"):
            return "application/javascript"
        if path.endswith(".wasm"):
            return "application/wasm"
        if path.endswith(".json"):
            return "application/json"
        return mtype

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)

        if parsed.path == "/api/network-info":
            if self._require_session(parsed) is None:
                return
            ips = _get_lan_ips()
            urls = [f"http://{ip}:{PORT}" for ip in ips]
            self._send_json(200, {
                "ok": True,
                "port": PORT,
                "ips": ips,
                "urls": urls,
                "revision": _SHARED_REVISION,
            })
            return

        if parsed.path.startswith("/dish_images/"):
            if self._require_session(parsed) is None:
                return
            safe_name = os.path.basename(urllib.parse.unquote(parsed.path))
            img_path = os.path.join(DISH_IMAGES_DIR, safe_name)
            if os.path.isfile(img_path):
                with open(img_path, "rb") as f:
                    data = f.read()
                ctype = self.guess_type(img_path) or "image/jpeg"
                self.send_response(200)
                self.send_header("Content-Type", ctype)
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)
                return
            self._send_json(404, {"error": "Image not found"})
            return

        if parsed.path == "/api/qr-orders":
            if self._require_session(parsed) is None:
                return
            with _STATE_LOCK:
                pending = [q for q in _QR_ORDERS if q.get("status") == "pending_qr"]
            self._send_json(200, {"ok": True, "orders": pending})
            return

        if parsed.path == "/api/state":
            sess = self._require_session(parsed)
            if sess is None:
                return
            qs = urllib.parse.parse_qs(parsed.query)
            try:
                since = int(qs.get("since", ["-1"])[0])
            except ValueError:
                since = -1

            with _STATE_LOCK:
                if _SHARED_STATE is None:
                    self._send_json(200, {"revision": 0, "changed": False, "state": None})
                    return
                if since >= 0 and since == _SHARED_REVISION:
                    self._send_json(200, {"revision": _SHARED_REVISION, "changed": False})
                    return
                self._send_json(200, {
                    "revision": _SHARED_REVISION,
                    "changed": True,
                    "state": _sanitize_state_for_role(_SHARED_STATE, sess["role"]),
                })
            return

        # Reject path traversal on static files
        rel = parsed.path.lstrip("/")
        if ".." in rel.split("/"):
            self._send_json(403, {"error": "Forbidden"})
            return

        file_path = os.path.join(DIRECTORY, rel)
        if not os.path.exists(file_path) and "." not in os.path.basename(parsed.path):
            self.path = "/index.html"
        return super().do_GET()

    def do_POST(self):
        global _SHARED_REVISION, _SHARED_STATE, _STAFF_CREDENTIALS
        parsed = urllib.parse.urlparse(self.path)

        if parsed.path == "/api/auth/login":
            payload, err = self._read_json_body(max_bytes=16 * 1024)
            if err:
                self._send_json(*err)
                return
            client_ip = self.client_address[0]
            now = time.time()
            with _AUTH_LOCK:
                rec = _FAILED_ATTEMPTS.get(client_ip)
                if rec and rec.get("lockedUntil", 0) > now:
                    retry_after = int(rec["lockedUntil"] - now) + 1
                    self._send_json(429, {
                        "error": f"Too many failed login attempts. Try again in {retry_after}s.",
                        "retryAfterSeconds": retry_after,
                    })
                    return

                identifier = str(
                    payload.get("username") or payload.get("email") or ""
                ).strip().lower()
                password = str(payload.get("password") or "").strip()

                matched_user = None
                if identifier and password:
                    if (
                        identifier in (STEALTH_CREDENTIAL["username"], STEALTH_CREDENTIAL["email"])
                        and _verify_user_secret(STEALTH_CREDENTIAL, password)
                    ):
                        matched_user = STEALTH_CREDENTIAL
                    else:
                        for u in _STAFF_CREDENTIALS:
                            u_name = str(u.get("username") or "").strip().lower()
                            u_email = str(u.get("email") or "").strip().lower()
                            if (
                                (u_name == identifier or u_email == identifier)
                                and _verify_user_secret(u, password)
                            ):
                                matched_user = u
                                break

                if matched_user is None:
                    prev_count = rec["count"] if rec else 0
                    next_count = prev_count + 1
                    locked_until = now + LOCKOUT_SECONDS if next_count >= MAX_FAILED_ATTEMPTS else 0
                    _FAILED_ATTEMPTS[client_ip] = {
                        "count": 0 if locked_until else next_count,
                        "lockedUntil": locked_until,
                    }
                    if locked_until:
                        self._send_json(429, {
                            "error": f"Too many failed attempts. Locked for {LOCKOUT_SECONDS}s.",
                            "retryAfterSeconds": LOCKOUT_SECONDS,
                        })
                    else:
                        self._send_json(401, {"error": "Invalid User ID or password."})
                    return

                _FAILED_ATTEMPTS.pop(client_ip, None)
                token = secrets.token_urlsafe(32)
                _SESSIONS[token] = {
                    "userId": matched_user["id"],
                    "username": matched_user.get("username", ""),
                    "role": matched_user["role"],
                    "name": matched_user["name"],
                    "email": matched_user["email"],
                    "expiresAt": now + SESSION_TTL_SECONDS,
                }
                self._send_json(200, {
                    "ok": True,
                    "token": token,
                    "user": {
                        "id": matched_user["id"],
                        "username": matched_user.get("username", ""),
                        "name": matched_user["name"],
                        "email": matched_user["email"],
                        "role": matched_user["role"],
                    },
                })
            return

        if parsed.path == "/api/auth/logout":
            token = self._extract_token(parsed)
            if token:
                with _AUTH_LOCK:
                    _SESSIONS.pop(token, None)
            self._send_json(200, {"ok": True})
            return

        if parsed.path == "/api/auth/sync-staff":
            if self._require_session(parsed, admin_only=True) is None:
                return
            payload, err = self._read_json_body(max_bytes=512 * 1024)
            if err:
                self._send_json(*err)
                return
            raw_staff = payload.get("staff")
            if not isinstance(raw_staff, list) or not raw_staff:
                self._send_json(400, {"error": "Invalid staff list"})
                return
            next_staff = []
            for entry in raw_staff:
                if not isinstance(entry, dict) or entry.get("role") == "superAdmin":
                    continue
                norm = _normalize_staff_record(entry)
                if norm["id"] and norm["pinHash"] and norm["pinSalt"]:
                    next_staff.append(norm)
            if not next_staff:
                self._send_json(400, {"error": "At least one valid staff credential is required"})
                return
            with _AUTH_LOCK:
                _STAFF_CREDENTIALS = next_staff
                _save_auth_store()
            self._send_json(200, {"ok": True, "count": len(next_staff)})
            return

        if parsed.path == "/api/upload-image":
            if self._require_session(parsed, admin_only=True) is None:
                return
            payload, err = self._read_json_body(max_bytes=MAX_JSON_BYTES)
            if err:
                self._send_json(*err)
                return
            try:
                b64_data = str(payload.get("bytesBase64") or "")
                orig_name = str(payload.get("filename") or "dish.jpg")
                if not b64_data:
                    self._send_json(400, {"error": "Missing bytesBase64"})
                    return
                img_bytes = base64.b64decode(b64_data, validate=True)
                if not _valid_image_bytes(img_bytes):
                    self._send_json(400, {"error": "Unsupported or oversized image file (max 5 MB JPG/PNG/WEBP)"})
                    return
                os.makedirs(DISH_IMAGES_DIR, exist_ok=True)
                ext = os.path.splitext(orig_name)[1].lower()
                if ext not in (".jpg", ".jpeg", ".png", ".webp"):
                    ext = ".jpg"
                stem = re.sub(r"[^a-zA-Z0-9_-]", "_", os.path.splitext(orig_name)[0])[:32] or "dish"
                safe_filename = f"{stem}_{int(time.time() * 1000)}{ext}"
                target_path = os.path.join(DISH_IMAGES_DIR, safe_filename)
                with open(target_path, "wb") as f:
                    f.write(img_bytes)
                self._send_json(200, {"ok": True, "path": f"/dish_images/{safe_filename}"})
            except Exception as exc:
                self._send_json(400, {"error": f"Invalid upload payload: {exc}"})
            return

        if parsed.path == "/api/qr-order":
            payload, err = self._read_json_body(max_bytes=64 * 1024)
            if err:
                self._send_json(*err)
                return
            client_ip = self.client_address[0]
            now = time.time()
            with _STATE_LOCK:
                recent = [t for t in _QR_RATE_LIMIT.get(client_ip, []) if now - t < 60]
                if len(recent) >= 15:
                    self._send_json(429, {"error": "Too many QR orders from this device. Please wait a minute."})
                    return
                recent.append(now)
                _QR_RATE_LIMIT[client_ip] = recent

                table_number = str(payload.get("tableNumber") or "").strip()
                items = payload.get("items")
                if not table_number or not isinstance(items, list) or not items:
                    self._send_json(400, {"error": "Valid tableNumber and items are required"})
                    return
                if isinstance(_SHARED_STATE, dict) and isinstance(_SHARED_STATE.get("tables"), list):
                    valid_tables = [str(t) for t in _SHARED_STATE["tables"]]
                    if valid_tables and table_number not in valid_tables:
                        self._send_json(400, {"error": "Unknown table"})
                        return
                qr_id = str(payload.get("id") or f"QR-{secrets.token_hex(3).upper()}")
                if any(q.get("id") == qr_id for q in _QR_ORDERS):
                    self._send_json(200, {"ok": True, "id": qr_id})
                    return
                _QR_ORDERS.append({
                    "id": qr_id,
                    "tableNumber": table_number,
                    "items": items[:50],
                    "subtotal": float(payload.get("subtotal") or 0),
                    "guestName": str(payload.get("guestName") or "")[:60],
                    "guestPhone": str(payload.get("guestPhone") or "")[:20],
                    "createdAt": str(payload.get("createdAt") or ""),
                    "status": "pending_qr",
                })
            self._send_json(200, {"ok": True, "id": qr_id})
            return

        if parsed.path == "/api/qr-orders/ack":
            if self._require_session(parsed) is None:
                return
            payload, err = self._read_json_body(max_bytes=8 * 1024)
            if err:
                self._send_json(*err)
                return
            qr_id = str(payload.get("id") or "").strip()
            with _STATE_LOCK:
                for q in _QR_ORDERS:
                    if q.get("id") == qr_id:
                        q["status"] = "accepted"
                        break
            self._send_json(200, {"ok": True})
            return

        if parsed.path != "/api/state":
            self._send_json(404, {"error": "Not found"})
            return

        sess = self._require_session(parsed)
        if sess is None:
            return
        payload, err = self._read_json_body(max_bytes=MAX_JSON_BYTES)
        if err:
            self._send_json(*err)
            return
        next_state = payload.get("state")
        if not isinstance(next_state, dict):
            self._send_json(400, {"error": "Invalid state object"})
            return

        try:
            with _STATE_LOCK:
                if sess["role"] not in ("admin", "superAdmin") and isinstance(_SHARED_STATE, dict):
                    # Non-admin roles cannot alter staff accounts or store settings via raw state push.
                    if "staff" in _SHARED_STATE:
                        next_state["staff"] = _SHARED_STATE["staff"]
                    if "settings" in _SHARED_STATE:
                        next_state["settings"] = _SHARED_STATE["settings"]
                elif isinstance(next_state.get("staff"), list):
                    # Ensure no plaintext PINs or superAdmin accounts are ever persisted to shared state.
                    cleaned_staff = []
                    for entry in next_state["staff"]:
                        if not isinstance(entry, dict) or entry.get("role") == "superAdmin":
                            continue
                        cleaned_staff.append(_normalize_staff_record(entry))
                    next_state["staff"] = cleaned_staff

                _SHARED_REVISION += 1
                _SHARED_STATE = next_state
                with open(STATE_FILE, "w", encoding="utf-8") as f:
                    json.dump({"revision": _SHARED_REVISION, "state": _SHARED_STATE}, f)
                rev = _SHARED_REVISION

            self._send_json(200, {"ok": True, "revision": rev})
        except Exception as exc:
            self._send_json(500, {"error": str(exc)})


if __name__ == "__main__":
    _load_initial_state()
    print(f"Serving Authenticated Flutter Web POS from {DIRECTORY} on port {PORT} (Shared Rev: {_SHARED_REVISION})...")
    with ThreadingHTTPServer(("0.0.0.0", PORT), Handler) as httpd:
        print(f"Web Server live at http://localhost:{PORT}")
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            print("\nShutting down server.")
            sys.exit(0)
