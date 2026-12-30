#!/usr/bin/env python3
"""Shows the song on your Discord profile, over the Discord app's own local socket.
   discord-status.py APP_ID   reads one activity (JSON, or null) per line and prints "on" or "off" when the link changes."""
import json, os, select, socket, struct, sys, time, uuid

APP = sys.argv[1]
RUN = os.environ.get("XDG_RUNTIME_DIR") or "/tmp"
PLACES = ["", "app/com.discordapp.Discord", ".flatpak/dev.vencord.Vesktop/xdg-run", "snap.discord"]


def say(sock, op, obj):
    data = json.dumps(obj).encode()
    sock.sendall(struct.pack("<ii", op, len(data)) + data)
    head = take(sock, 8)
    return json.loads(take(sock, struct.unpack("<ii", head)[1]) or b"{}")


def take(sock, n):
    out = b""
    while len(out) < n:
        part = sock.recv(n - len(out))
        if not part: raise OSError("closed")
        out += part
    return out


def connect():
    for place in PLACES:
        for i in range(10):
            sock = socket.socket(socket.AF_UNIX); sock.settimeout(5)
            try:
                sock.connect(os.path.join(RUN, place, f"discord-ipc-{i}"))
                if say(sock, 0, {"v": 1, "client_id": APP}).get("evt") == "READY": return sock
            except (OSError, ValueError): pass
            sock.close()
    return None


def main():
    sock, want, sent, tried, buf = None, None, object(), 0.0, b""
    while True:
        if select.select([0], [], [], 5)[0]:
            part = os.read(0, 65536)
            if not part: return
            buf += part
            *lines, buf = buf.split(b"\n")
            if lines: want = json.loads(lines[-1])
        if not sock and want is not None and time.time() - tried > 10:
            tried, sock = time.time(), connect()
            if sock: sent = object(); print("on", flush=True)
        if sock and want != sent:
            try:
                say(sock, 1, {"cmd": "SET_ACTIVITY", "args": {"pid": os.getppid(), "activity": want}, "nonce": str(uuid.uuid4())}); sent = want
            except (OSError, ValueError):
                sock.close(); sock = None; print("off", flush=True)


main()
