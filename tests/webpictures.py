#!/usr/bin/env python3
# The plugin's WebPictures without the web: pictures that are there are found, nothing else is asked for or written.
# Usage: tests/webpictures.py [folder with Umbra/Windows in it]
import os, shutil, subprocess, sys, tempfile
from PIL import Image
plug = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/.local/lib/umbra")
qml = shutil.which("qml6") or "/usr/lib/qt6/bin/qml"
if not os.path.exists(plug + "/Umbra/Windows/libumbrawindows.so"): sys.exit("The plugin is not built: quickshell/plugin/build.sh")
work = tempfile.mkdtemp(); d = work + "/.cache/umbra/online/"; os.makedirs(d)
Image.new("RGB", (300, 169), (255, 255, 255)).save(d + "white.jpg"); Image.new("RGB", (300, 169)).save(d + "black.jpg"); Image.new("RGB", (1100, 619), (128, 0, 0)).save(d + "big-sharp.jpg")
before = sorted(os.listdir(d))
open(work + "/t.qml", "w").write('''import QtQuick
import Umbra.Windows
Item {
    WebPictures { id: w; onSmallReady: (id, file, light) => console.log("SMALL", id, file.split("/").pop(), light); onSharpReady: (id, file) => console.log("SHARP", id, file.split("/").pop()) }
    Component.onCompleted: {
        const no = ["http://w.wallhaven.cc/a.jpg", "https://example.com/a.jpg", "file:///etc/passwd", "https://w.wallhaven.cc.example.com/a.jpg", "https://127.0.0.1:1/a.jpg", ""]
        w.small([{ id: "white", small: "" }, { id: "black", small: "" }, { id: "big", small: "" }, { id: "../out", small: "https://w.wallhaven.cc/a.jpg" }].concat(no.map((u, i) => ({ id: "no" + i, small: u }))))
        w.look([{ id: "big", url: "" }, { id: "a/b", url: "https://w.wallhaven.cc/a.jpg" }].concat(no.map((u, i) => ({ id: "no" + i, url: u }))))
    }
    Timer { interval: 1200; running: true; onTriggered: { w.stop(); Qt.exit(0) } }
}''')
r = subprocess.run([qml, work + "/t.qml"], env=dict(os.environ, HOME=work, QML_IMPORT_PATH=plug, QT_QPA_PLATFORM="offscreen", QT_FORCE_STDERR_LOGGING="1"), capture_output=True, text=True, timeout=20)
got = sorted(l.split("qml: ")[-1] for l in r.stderr.splitlines() if "SMALL" in l or "SHARP" in l)
want = ["SHARP big big-sharp.jpg", "SMALL big big-sharp.jpg 50", "SMALL black black.jpg 0", "SMALL white white.jpg 100"]
left = sorted(os.listdir(d)); shutil.rmtree(work)
if got != want or left != before or r.returncode: sys.exit(f"wrong: {got}\n{left}\n{r.stderr}")
print("web pictures: all right")
