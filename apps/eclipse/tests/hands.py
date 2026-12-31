#!/usr/bin/env python3
"""A keyboard and a mouse for the hidden session, spoken straight to its compositor.
Reads lines: "key ctrl+shift+n", "text abc", "move X Y", "down 1", "up 1". Answers "ok" to each."""
import array, ctypes, os, socket, struct, sys, time

path = os.environ["WAYLAND_DISPLAY"]
if not path.startswith("/"):
    path = os.path.join(os.environ["XDG_RUNTIME_DIR"], path)
# Never the real desktop.
assert path.startswith("/tmp/"), "only for tests/hidden.sh"
s = socket.socket(socket.AF_UNIX); s.connect(path)
ids = 1
def new():
    global ids; ids += 1; return ids
def text(t):
    b = t.encode() + b"\0"; return struct.pack("=I", len(b)) + b + b"\0" * (-len(b) % 4)
def send(obj, op, body=b"", fd=None):
    m = struct.pack("=II", obj, (8 + len(body)) << 16 | op) + body
    s.sendmsg([m], [(socket.SOL_SOCKET, socket.SCM_RIGHTS, array.array("i", [fd]))] if fd is not None else [])
buf = b""; found = {}
def settle():
    global buf
    cb = new(); send(1, 0, struct.pack("=I", cb))
    while True:
        while len(buf) >= 8:
            obj, so = struct.unpack_from("=II", buf); size, op = so >> 16, so & 0xffff
            if len(buf) < size: break
            body, buf = buf[8:size], buf[size:]
            if obj == 2 and op == 0:
                name, n = struct.unpack_from("=II", body); found[body[8:8 + n - 1].decode()] = name
            if obj == 1 and op == 0: sys.exit(f"the compositor says: {body[12:]}")
            if obj == cb: return
        buf += s.recv(65536)
new(); send(1, 1, struct.pack("=I", 2)); settle()
def bind(name, version=1):
    i = new(); send(2, 0, struct.pack("=I", found[name]) + text(name) + struct.pack("=II", version, i)); return i
seat = bind("wl_seat"); km = bind("zwp_virtual_keyboard_manager_v1"); pm = bind("zwlr_virtual_pointer_manager_v1")
kb, mouse = new(), new()
send(km, 0, struct.pack("=II", seat, kb)); send(pm, 0, struct.pack("=II", seat, mouse))
x = ctypes.CDLL("libxkbcommon.so.0")
for f in ("xkb_context_new", "xkb_keymap_new_from_names", "xkb_keymap_get_as_string"): getattr(x, f).restype = ctypes.c_void_p
x.xkb_keymap_new_from_names.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_int]; x.xkb_keymap_get_as_string.argtypes = [ctypes.c_void_p, ctypes.c_int]
class Names(ctypes.Structure): _fields_ = [(n, ctypes.c_char_p) for n in ("rules", "model", "layout", "variant", "options")]
names = Names(b"evdev", b"pc105", b"us", None, None)
keymap = ctypes.string_at(x.xkb_keymap_get_as_string(x.xkb_keymap_new_from_names(x.xkb_context_new(0), ctypes.addressof(names), 0), 1)) + b"\0"
fd = os.memfd_create("keymap"); os.write(fd, keymap); send(kb, 0, struct.pack("=II", 1, len(keymap)), fd); settle()

KEYS = {"esc": 1, "backspace": 14, "tab": 15, "enter": 28, "space": 57, "left": 105, "right": 106, "up": 103, "down": 108, "delete": 111, "home": 102, "end": 107,
        "pageup": 104, "pagedown": 109, "grave": 41, "minus": 12, "comma": 51, "-": 12, "plus": 13, ".": 52, "/": 53, " ": 57} | {f"f{i}": 58 + i for i in range(1, 11)} | {"f11": 87}
for row, first in (("1234567890", 2), ("qwertyuiop", 16), ("asdfghjkl", 30), ("zxcvbnm", 44)):
    KEYS |= {c: first + i for i, c in enumerate(row)}
MODS = {"shift": (42, 1), "ctrl": (29, 4), "alt": (56, 8)}
now = lambda: int(time.monotonic() * 1000) & 0xffffffff
def press(combo):
    *mods, key = combo.split("+"); mask = 0
    for m in mods:
        send(kb, 1, struct.pack("=III", now(), MODS[m][0], 1)); mask |= MODS[m][1]; send(kb, 2, struct.pack("=IIII", mask, 0, 0, 0))
    for state in (1, 0): send(kb, 1, struct.pack("=III", now(), KEYS[key], state)); settle()
    for m in reversed(mods):
        send(kb, 1, struct.pack("=III", now(), MODS[m][0], 0)); mask &= ~MODS[m][1]; send(kb, 2, struct.pack("=IIII", mask, 0, 0, 0))
for line in sys.stdin:
    what, _, rest = line.rstrip("\n").partition(" ")
    if what == "key": press(rest)
    elif what == "text":
        for c in rest: press("shift+grave" if c == "~" else "shift+" + c.lower() if c.isupper() else c)
    elif what == "move":
        a, b = map(int, rest.split()); send(mouse, 1, struct.pack("=IIIII", now(), a, b, 1920, 1080)); send(mouse, 4)
    elif what in ("down", "up"):
        send(mouse, 2, struct.pack("=III", now(), 0x110 + int(rest) - 1, what == "down")); send(mouse, 4)
    settle(); print("ok", flush=True)
