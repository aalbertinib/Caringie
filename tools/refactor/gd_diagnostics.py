"""Every GDScript error and warning of the project, as the editor shows them.

usage: python -I tools/refactor/gd_diagnostics.py <godot executable> [port]
Starts the editor headless with its language server, opens each scripts/**/*.gd and
prints the diagnostics it publishes: `path:line: severity CODE: message`. Exit 1 if any.
"""
import json
import socket
import subprocess
import sys
import time
from pathlib import Path

godot = sys.argv[1]
port = int(sys.argv[2]) if len(sys.argv) > 2 else 6018
root = Path.cwd().resolve()
proc = subprocess.Popen([godot, "--headless", "--editor", "--path", str(root), "--lsp-port", str(port)],
                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
sock = None
for _ in range(120):
    try:
        sock = socket.create_connection(("127.0.0.1", port), timeout=2)
        break
    except OSError:
        time.sleep(1)
if sock is None:
    proc.kill()
    sys.exit("language server did not start")
sock.settimeout(1.0)
buf = b""
seq = 0


def send(method, params, is_request=True):
    global seq
    msg = {"jsonrpc": "2.0", "method": method, "params": params}
    if is_request:
        seq += 1
        msg["id"] = seq
    body = json.dumps(msg).encode("utf-8")
    sock.sendall(b"Content-Length: %d\r\n\r\n" % len(body) + body)


def read_messages(seconds):
    global buf
    out, end = [], time.time() + seconds
    while time.time() < end:
        try:
            chunk = sock.recv(65536)
            if not chunk:
                break
            buf += chunk
        except socket.timeout:
            pass
        while b"\r\n\r\n" in buf:
            head, rest = buf.split(b"\r\n\r\n", 1)
            n = int([l for l in head.split(b"\r\n") if l.lower().startswith(b"content-length")][0].split(b":")[1])
            if len(rest) < n:
                break
            out.append(json.loads(rest[:n].decode("utf-8")))
            buf = rest[n:]
    return out


uri_root = root.as_uri()
send("initialize", {"processId": None, "rootUri": uri_root, "capabilities": {}})
read_messages(3)
send("initialized", {}, False)
files = sorted(Path("scripts").rglob("*.gd"))
for f in files:
    uri = (root / f).as_uri()
    send("textDocument/didOpen", {"textDocument": {"uri": uri, "languageId": "gdscript", "version": 1,
                                                   "text": f.read_text(encoding="utf-8")}}, False)
diags = {}
for m in read_messages(25 + len(files)):
    if m.get("method") == "textDocument/publishDiagnostics":
        diags[m["params"]["uri"]] = m["params"]["diagnostics"]
proc.kill()
count = 0
for uri in sorted(diags):
    rel = uri[len(uri_root) + 1:]
    for d in diags[uri]:
        count += 1
        sev = {1: "error", 2: "warning", 3: "info", 4: "hint"}.get(d.get("severity"), "?")
        print("%s:%d: %s %s: %s" % (rel, d["range"]["start"]["line"] + 1, sev, d.get("code", ""), d["message"]))
print("%d diagnostics in %d files (%d scripts opened, %d reported)" % (count, sum(1 for u in diags if diags[u]), len(files), len(diags)))
sys.exit(1 if count else 0)
