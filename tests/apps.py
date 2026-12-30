#!/usr/bin/env python3
# The plugin's AppUse has to give the launcher the same numbers as app_rank.py, from made-up data in a throwaway folder.
# Usage: tests/apps.py [folder with Umbra/Windows in it]
import datetime, json, math, os, random, shutil, sqlite3, subprocess, sys, tempfile, time
here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rank = here + "/quickshell/umbra/modules/launcher/app_rank.py"
plug = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/.local/lib/umbra")
qml = shutil.which("qml6") or "/usr/lib/qt6/bin/qml"
if not os.path.exists(plug + "/Umbra/Windows/libumbrawindows.so"): sys.exit("The plugin is not built: quickshell/plugin/build.sh")
work = tempfile.mkdtemp(); env = dict(os.environ, HOME=work, QS_STATE_APPLAUNCHER=work + "/a", QS_STATE_FOCUSTIME=work + "/f", QML_IMPORT_PATH=plug, QT_QPA_PLATFORM="offscreen", QT_FORCE_STDERR_LOGGING="1")
for d in ("/a", "/f"): os.makedirs(work + d)
stats = work + "/a/launch_stats.json"; bad = 0

def plugin(what):
    open(work + "/t.qml", "w").write('import QtQuick\nimport Umbra.Windows\nItem { AppUse { id: a } Component.onCompleted: { %s; Qt.exit(0) } }' % what)
    r = subprocess.run([qml, work + "/t.qml"], env=env, capture_output=True, text=True, timeout=20); return r.stderr
def scores():
    out = plugin('const t = Date.now(); let s; for (let i = 0; i < 20; i++) s = a.scores(); console.log("TOOK", (Date.now() - t) / 20); console.log("GOT" + JSON.stringify(s))')
    if "GOT" not in out: sys.exit(out)
    return json.loads(out.split("GOT", 1)[1].split("\n")[0]), float(out.split("TOOK ", 1)[1].split("\n")[0])
def same(a, b): return a.keys() == b.keys() and all(same(a[k], b[k]) if isinstance(b[k], dict) else math.isclose(a[k], b[k], rel_tol=1e-9) for k in b)
def compare(name):
    global bad
    t = time.perf_counter(); py = json.loads(subprocess.run(["python3", rank, "--rank"], env=env, capture_output=True, text=True).stdout); t = (time.perf_counter() - t) * 1000
    cpp, ms = scores(); ok = same(cpp, py); bad += not ok
    print(f"{'same' if ok else 'DIFFERENT':10}{name}: {sum(map(len, py.values()))} numbers, {t:.0f} ms before, {ms:.1f} ms now")
    if not ok: print(py, cpp, sep="\n")

random.seed(4); today = datetime.date.today(); day = lambda n: (today - datetime.timedelta(days=n)).isoformat()
compare("nothing there yet")
json.dump({"Files": {day(0): 3, day(9): 2}, "Naïve „app“ 日本": {day(70): 5, day(1): 1}, "Old": 7, "Odd": {"no date": 3, day(2): 1}, "Later": {day(-2): 4}}, open(stats, "w")); compare("starts")
db = sqlite3.connect(work + "/f/focustime.db"); db.execute("CREATE TABLE focus_log (app_class TEXT, log_date TEXT, seconds INTEGER)"); db.execute("CREATE TABLE focus_hourly (app_class TEXT, log_date TEXT, hour INTEGER, seconds INTEGER)")
for _ in range(6000):
    app = random.choice(["Kitty", "kitty", "org.Example.App", "", None, "Émile"] + [f"app{i}" for i in range(40)]); d = day(random.randrange(80)); s = random.randrange(4000)
    db.execute("INSERT INTO focus_log VALUES (?,?,?)", (app, d, s)); db.execute("INSERT INTO focus_hourly VALUES (?,?,?,?)", (app, d, random.randrange(24), s))
db.commit(); compare("starts and use")

# the same starts written by both, in turn: nothing gets lost
before = json.load(open(stats)); copy = work + "/a2"; os.makedirs(copy); shutil.copy(stats, copy)
for name in ("Files", "New \"one\"", "Old", "Naïve „app“ 日本"):
    subprocess.run(["python3", rank, "--log-launch", "--name", name], env=dict(env, QS_STATE_APPLAUNCHER=copy)); plugin("a.started(%s)" % json.dumps(name))
a, b = json.load(open(stats)), json.load(open(copy + "/launch_stats.json")); ok = a == b; bad += not ok; print("same" if ok else f"DIFFERENT\n{a}\n{b}", "     what is written")
open(stats, "w").write("{broken"); plugin('a.started("Files")'); ok = json.load(open(stats)) == {"Files": {day(0): 1}} and open(stats + ".broken").read() == "{broken"; bad += not ok; print("fine" if ok else "LOST", "     a file that can't be read is kept beside")
shutil.rmtree(work); sys.exit(1 if bad else 0)
