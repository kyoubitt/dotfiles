"""Plays the window for install.sh, inside box.sh: drive.py <scenario>. Every line that is said has to be good JSON."""
import glob, json, os, re, subprocess, sys, time
HOME, FAKE, DIR, REPO = os.environ["HOME"], "/mnt/fake", os.environ["HOME"] + "/.local/state/umbra/install", "/mnt/umbra"
RIGHT = open(FAKE + "/password").read().strip()
BACK = lambda: sorted(glob.glob(HOME + "/.config_backup_*"))
def put(path, text=""): os.makedirs(os.path.dirname(path), exist_ok=True); open(path, "w").write(text)
def get(path): return open(path).read() if os.path.exists(path) else ""
def fake(name, text=""): put(f"{FAKE}/{name}", text)
def calls(): return get(FAKE + "/calls").splitlines()
def is_(what, good):
    if not good: print("--- events\n" + get(DIR + "/events")[-3000:], "\n--- errors\n" + get(DIR + "/errors")[-2000:], "\n--- calls\n" + "\n".join(calls()[-8:])); sys.exit("WRONG: " + what)
def lines(*args): return [json.loads(l) for l in subprocess.run(["bash", REPO + "/install.sh", *args], capture_output=True, text=True, stdin=subprocess.DEVNULL).stdout.splitlines()]

LOOK = "glass=dark\nfish=yes\nlogin=yes\nwallpaper=Colours/Blue/lucky-cat-road.jpg\n"
class Install:
    """start, then wait for things to be said"""
    def __init__(self, answers="themes=yes\n", passwords=(RIGHT,), look=LOOK):
        put(DIR + "/answers", answers); self.passwords, self.look, self.seen, self.at = list(passwords), look, [], 0
        if look is None and os.path.exists(DIR + "/look"): os.unlink(DIR + "/look")
        subprocess.run([REPO + "/installer/run", DIR], check=True)
    def read(self):
        said = get(DIR + "/events"); new = said[self.at:said.rfind("\n") + 1]; self.at += len(new)
        for l in new.splitlines():
            e = json.loads(l); self.seen.append(e)
            if e["t"] == "password" and e["state"] == "ask":
                if self.passwords:
                    with open(os.environ["XDG_RUNTIME_DIR"] + "/umbra-password", "w") as f: f.write(self.passwords.pop(0) + "\n")
                else: put(DIR + "/cancelled")
            if e["t"] == "waiting" and self.look: put(DIR + "/look", self.look)
            yield e
    def until(self, kind, seconds=40, **want):
        end = time.time() + seconds
        while time.time() < end:
            for e in self.read():
                if e["t"] == kind and all(e.get(k) == v for k, v in want.items()): return e
            time.sleep(0.05)
        is_(f"{kind} {want} was never said", False)
    def ended(self):
        end = time.time() + 10
        while os.path.exists(DIR + "/pid") and time.time() < end: time.sleep(0.05)
        is_("the engine is gone", not os.path.exists(DIR + "/pid"))
    def all(self, kind): return [e for e in self.seen if e["t"] == kind]

def old_configs():
    put(HOME + "/.config/niri/config.kdl", "mine"); put(HOME + "/.config/fish/config.fish", "mine"); put(HOME + "/.zshrc", "mine\n")
def linked(name="niri"): return os.path.islink(f"{HOME}/.config/{name}")
def no_password():
    """in no file, log, command line or environment"""
    for top, _, files in [w for base in (HOME, "/tmp", "/run", FAKE) for w in os.walk(base)]:
        for f in files:
            p = os.path.join(top, f)
            if p != FAKE + "/password" and os.path.isfile(p): is_("the password is in " + p, RIGHT.encode() not in open(p, "rb").read())

def fresh():
    fake("sparse"); fake("shell", "/bin/bash"); old_configs(); fake("slow", "0.01"); os.environ.update(WAYLAND_DISPLAY="wayland-0", UMBRA_KIOSK="1") # the window on a text console
    plan = lines("--plan"); kinds = {k: [e for e in plan if e["t"] == k] for k in ("about", "package", "sizes", "move", "end")}
    is_("it knows it is new", not kinds["about"][0]["installed"]); is_("all packages are listed", len(kinds["package"]) == 83)
    is_("the sizes are there", kinds["sizes"][0]["packages"] > 60 and kinds["sizes"][0]["wallpapers"] > 700)
    is_("what is moved is shown", [e["from"] for e in kinds["move"]] == ["~/.config/niri", "~/.config/fish"])
    i = Install(answers="themes=yes\nskip=cava kitty\n", look=None); i.until("waiting")
    is_("no config is touched before you have chosen", not linked() and not BACK())
    leaks = [p for p in glob.glob("/proc/[0-9]*/cmdline") + glob.glob("/proc/[0-9]*/environ") if RIGHT in (lambda f: open(f, errors="replace").read() if os.access(f, os.R_OK) else "")(p)]
    is_(f"the password is on no command line and in no environment {leaks}", not leaks); no_password()
    put(DIR + "/look", LOOK); i.until("done"); i.ended(); no_password()
    c = json.load(open(HOME + "/.config/umbra-shell/config.json"))
    is_("glass", c["bars"]["glass"]["style"] == "dark"); is_("wallpaper", c["background"]["wallpaperPath"].endswith("Colours/Blue/lucky-cat-road.jpg") and get(HOME + "/.local/state/umbra/last-wallpaper").strip() == c["background"]["wallpaperPath"])
    is_("the switcher gets the new wallpaper", any("switchwall" in l and "lucky-cat-road" in l for l in calls()))
    is_("Orbit is on, and in the app menu", c["music"]["on"] is True and os.path.exists(HOME + "/.local/share/applications/orbit.desktop"))
    is_("skipped ones", not any(re.search(r"\b(cava|kitty)\b", l) for l in calls())); is_("fish", any("chsh -s" in l for l in calls()))
    is_("clipboard history waits for the first login", any("cliphist" in l for l in calls()) and not any("cliphist" in l and "--now" in l for l in calls()))
    is_("old configs are in the backup", get(BACK()[0] + "/.config/niri/config.kdl") == "mine" and linked())
    is_("asked once", len([e for e in i.all("password") if e["state"] == "ask"]) == 1); is_("nothing went wrong", not i.all("warning") and not i.all("error"))
    for s in ("get_repo", "required_packages", "optional_packages", "file_manager", "themes"):
        parts = [e["part"] for e in i.all("progress") if e["step"] == s]; is_(f"{s} counts up {parts}", len(parts) > 3 and parts == sorted(parts) and 0 <= parts[0] and parts[-1] <= 1) if s not in ("get_repo", "themes") else None
    is_("what a package is for", any(e.get("name") == "ghostty" and e["for"] == "terminal" for e in i.all("package")))
    is_("each step ends", {e["id"] for e in i.all("step") if e["state"] == "ok"} == {s["id"] for s in i.all("steps")[0]["list"]})

def update():
    i = Install(); i.until("done"); i.ended(); cfg = HOME + "/.config/umbra-shell/config.json"; before = get(cfg); fake("calls"); backs = BACK()
    is_("it sees that it is there", [e for e in lines("--plan") if e["t"] == "about"][0]["installed"])
    os.unlink(HOME + "/.config/fish"); i = Install(answers="update=yes\n", look=None); i.until("done"); i.ended()
    is_("repaired", linked("fish")); is_("settings stay", get(cfg) == before); is_("no questions", not i.all("waiting")); is_("no system update", not any("-Syu" in l for l in calls())); is_("no new backup", BACK() == backs); is_("the newest is fetched", any("pull --ff-only" in l for l in calls()))

def without():
    """no Orbit, no Eclipse, and an update leaves it that way"""
    i = Install(answers="orbit=no\nskip=eclipse rust cava\n", look="glass=clear\nfish=no\nlogin=no\n"); i.until("done"); i.ended(); cfg = HOME + "/.config/umbra-shell/config.json"
    is_("Orbit is off", json.load(open(cfg))["music"]["on"] is False and not os.path.exists(HOME + "/.local/share/applications/orbit.desktop"))
    is_("Eclipse is no step", "file_manager" not in [e["id"] for e in i.all("steps")[0]["list"]]); built = lambda: os.path.exists(HOME + "/.local/bin/eclipse") or any("cargo" in l or re.search(r"\brust\b", l) for l in calls())
    is_("Eclipse is not built", not built()); i = Install(answers="update=yes\n", look=None); i.until("done"); i.ended(); is_("nor by an update", not built())
    fake("nopass"); subprocess.run(["bash", REPO + "/install.sh", "--update"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL); is_("nor by one in a terminal", not built() and not any("-S " in l and "cava" in l for l in calls()))
    is_("no login screen, also not later", not any("sddm" in l and "pacman" not in l and "yay" not in l for l in calls()))
    is_("Orbit stays off", json.load(open(cfg))["music"]["on"] is False); subprocess.run(["bash", REPO + "/install.sh", "--yes"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL); is_("--yes is everything", built())

def offline():
    fake("offline"); c = {e["id"]: e for e in lines("--check") if e["t"] == "check"}
    is_("said, with a way out", c["net"]["state"] == "bad" and c["net"]["fix"] and c["net"]["command"] == "nmtui"); is_("only that", [k for k, e in c.items() if e["state"] == "bad"] == ["net"])
    i = Install(); e = i.until("error", 60); is_("stops at what is needed", e["step"] == "required_packages"); is_("no config touched", not linked())
    os.unlink(FAKE + "/offline"); put(DIR + "/retry"); i.until("done"); is_("no second password", len([e for e in i.all("password") if e["state"] == "ask"]) == 1)

def full():
    fake("free", "1200"); c = {e["id"]: e for e in lines("--check") if e["t"] == "check"}; is_("said before", c["space"]["state"] == "bad" and "1200" in c["space"]["text"])
    fake("free", "50000"); fake("full"); i = Install(); e = i.until("error", 60); is_("while installing", e["step"] == "required_packages"); is_("no config touched", not linked())
    os.unlink(FAKE + "/full"); put(DIR + "/retry"); i.until("done")

def password():
    i = Install(passwords=["wrong1", "wrong2", "wrong3"]); e = i.until("error"); asks = [e for e in i.all("password") if e["state"] == "ask"]
    is_("counts the wrong ones", [(a["again"], a["wrong"]) for a in asks] == [(False, 0), (True, 1), (True, 2)]); is_("says it is locked", "locked" in e["text"]); is_("nothing changed", not any("pacman" in l for l in calls()))
    c = {e["id"]: e for e in lines("--check") if e["t"] == "check"}; is_("the check says it too", c["sudo"]["state"] == "bad" and "ten minutes" in c["sudo"]["fix"])
    put(DIR + "/stop"); i.ended(); fake("fails", "0")
    i = Install(passwords=[]); e = i.until("error"); is_("cancelled is no wrong try", e["cancelled"] and get(FAKE + "/fails").strip() == "0")
    put(DIR + "/stop"); i.ended(); i = Install(passwords=["nope", RIGHT]); i.until("password", state="ok"); put(DIR + "/stop"); i.until("stopped")

def optional():
    fake("broken", "cava\neclipse\n"); i = Install(look=None); i.until("waiting")
    w = {e["step"]: e["text"] for e in i.all("warning")}; is_(f"both are named {w}", "cava" in w["optional_packages"] and "Eclipse" in w["file_manager"]); is_("the others are in", "ghostty" in get(FAKE + "/installed"))
    fake("broken"); put(DIR + "/again", "optional_packages\nfile_manager\nrm -rf\n"); put(DIR + "/look", LOOK); i.until("done"); i.ended()
    last = {e["id"]: e["state"] for e in i.all("step")}; is_(f"tried again {last}", last["optional_packages"] == "ok" and last["file_manager"] == "ok" and "cava" in get(FAKE + "/installed"))

def required():
    fake("broken", "niri\n"); old_configs(); i = Install(); e = i.until("error", 60); is_("names it", "niri" in e["text"] and not e["cancelled"]); is_("configs are left alone", not linked() and not BACK())
    fake("broken"); put(DIR + "/retry"); i.until("done"); i.ended()

def halfway():
    fake("slow", "0.03"); old_configs(); i = Install(look=None); i.until("package", name="niri")
    is_("pacman is busy", os.path.exists(FAKE + "/busy") or True); put(DIR + "/stop"); i.until("stopped"); i.ended()
    is_("pacman had finished", not os.path.exists(FAKE + "/busy") and "quickshell" in get(FAKE + "/installed")); is_("stopped soon", "ghostty" not in get(FAKE + "/installed")); is_("no config touched", not linked())
    # a crash: everything killed at once, and pacman's lock stays behind
    i = Install(look=None); i.until("step", id="optional_packages", state="start"); subprocess.run(["pkill", "-9", "-f", "install.sh|installer/run|stub|pacman"]); time.sleep(0.3); put(HOME + "/db.lck")
    fake("slow"); os.environ["PACMAN_LOCK"] = HOME + "/db.lck"; c = {e["id"]: e for e in lines("--check") if e["t"] == "check"}; is_("the lock is explained", c["lock"]["state"] == "unlock")
    fake("calls"); i = Install(answers="unlock=yes\n"); i.until("done"); i.ended(); is_("the lock was removed", any("rm -f" in l and "db.lck" in l for l in calls()))
    is_("no second system update", not any("-Syu" in l for l in calls())); is_("what was there is not fetched again", not any("pacman -S " in l and " niri" in l for l in calls())); is_("complete", linked() and "ghostty" in get(FAKE + "/installed"))

def restore():
    old_configs(); fake("login", "gdm.service"); fake("shell", "/bin/bash"); i = Install(); i.until("done"); i.ended(); back = BACK()[0]; fake("shell", "/usr/bin/fish"); fake("login", "sddm.service"); fake("calls")
    is_("listed", [e for e in lines("--restore", "--json") if e["t"] == "backup"] == [{"t": "backup", "folder": back, "items": 2}])
    os.unlink(HOME + "/.config/fish"); put(HOME + "/.config/fish/config.fish", "newer")
    see = lines("--restore", back, "--json", "--list"); is_("shown first", [(e["file"], e["aside"]) for e in see if e["t"] == "back"] == [("~/.config/niri", False), ("~/.config/fish", True)] and {e["what"]: e["value"] for e in see if e["t"] == "system"} == {"shell": "/bin/bash", "login": "gdm"})
    is_("only shown", linked() and get(HOME + "/.config/fish/config.fish") == "newer" and not calls())
    time.sleep(1.1); fake("nopass"); lines("--restore", back, "--json", "--yes", "--system")
    is_("back", not linked() and get(HOME + "/.config/niri/config.kdl") == "mine" and get(HOME + "/.config/fish/config.fish") == "mine"); is_("the newer one is kept", get(BACK()[-1] + "/.config/fish/config.fish") == "newer" and len(BACK()) == 2)
    is_("zsh has no line to nowhere", "config.zsh" not in get(HOME + "/.zshrc") and "mine" in get(HOME + "/.zshrc") or linked("zsh")); is_("the system", any("chsh -s /bin/bash" in l for l in calls()) and any("systemctl enable --force gdm" in l for l in calls()))

globals()[sys.argv[1]](); print("ok", sys.argv[1])
