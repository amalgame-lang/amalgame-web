#!/usr/bin/env bash
# ws_route_e2e.sh <server> <port> <async|threads|https> <cert> <key>
# WebSocket routes on a real connection (v0.45.0, #46): tests/ws_route_server.am
# serves GET /hello and the WebSocket route /live/:room on the same port.
set -u
BIN="$1"; PORT="$2"; MODE="$3"; CERT="${4:-}"; KEY="${5:-}"
"$BIN" "$PORT" "$MODE" "$CERT" "$KEY" > "${BIN}.$MODE.log" 2>&1 &
PID=$!
trap 'kill $PID 2>/dev/null' EXIT
python3 - "$PORT" "$MODE" <<'PY'
import base64, os, socket, ssl, struct, sys, time
port, mode = int(sys.argv[1]), sys.argv[2]
fails = 0
def check(c, label):
    global fails
    print(("[PASS] " if c else "[FAIL] ") + "ws route e2e " + mode + ": " + label)
    if not c: fails += 1

def conn():
    for _ in range(100):
        try:
            s = socket.create_connection(("127.0.0.1", port), timeout=5)
            if mode == "https":
                ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
                ctx.check_hostname = False; ctx.verify_mode = ssl.CERT_NONE
                s = ctx.wrap_socket(s, server_hostname="localhost")
            return s
        except OSError:
            time.sleep(0.1)
    raise SystemExit("server did not start")

def read_head(s):
    head = b""
    while not head.endswith(b"\r\n\r\n"):
        b = s.recv(1)
        if not b: break
        head += b
    return head.decode(errors="replace")

def http_get(path):
    s = conn()
    s.sendall(f"GET {path} HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n".encode())
    data = b""
    while True:
        b = s.recv(4096)
        if not b: break
        data += b
    s.close()
    head, _, body = data.decode(errors="replace").partition("\r\n\r\n")
    return head, body

def frame(text):
    p = text.encode(); m = os.urandom(4)
    return bytes([0x81, 0x80 | len(p)]) + m + bytes(b ^ m[i % 4] for i, b in enumerate(p))

def recv(s):
    h = b""
    while len(h) < 2:
        b = s.recv(2 - len(h))
        if not b: return None, b""
        h += b
    n = h[1] & 0x7F
    d = b""
    while len(d) < n: d += s.recv(n - len(d))
    return h[0] & 0x0F, d

def upgrade(path):
    key = base64.b64encode(os.urandom(16)).decode()
    return (f"GET {path} HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
            f"Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n").encode()

h, b = http_get("/hello")
check(h.startswith("HTTP/1.1 200") and b == "hello", "HTTP route")
s = conn()
s.sendall(upgrade("/live/blue?token=ok"))
head = read_head(s)
check(head.startswith("HTTP/1.1 101"), "upgrade on the app's port -> 101")
s.sendall(frame("hi"))
check(recv(s) == (1, b"blue:hi"), "handler sees the acceptor's state (path param)")
t0 = time.time(); h, b = http_get("/hello"); dt = time.time() - t0
check(b == "hello" and dt < 1.5, "HTTP served while a session is open (%.0f ms)" % (dt * 1000))
r = conn(); r.sendall(upgrade("/live/blue")); head = read_head(r)
check(head.startswith("HTTP/1.1 401"), "acceptor refusal -> 401")
r.close()
w = conn(); w.sendall(upgrade("/live/red?token=ok") + frame("early")); head = read_head(w)
check(head.startswith("HTTP/1.1 101") and recv(w) == (1, b"red:early"), "a frame sent with the request is kept")
w.close()
h, _ = http_get("/live/blue?token=ok")
check(h.startswith("HTTP/1.1 400"), "the route without an upgrade -> 400")
s.sendall(frame("stop"))
op, d = recv(s)
check(op == 8 and d[:2] == struct.pack(">H", 1000), "Close 1000 from the handler")
s.close()
sys.exit(1 if fails else 0)
PY
