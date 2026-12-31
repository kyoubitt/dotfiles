pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// What install.sh says, and what you chose. The install itself is install.sh, on its own: installer/run starts it, this
// only reads its events (one JSON object on a line) and leaves small files for it. See installer/README.md.
Singleton {
    id: root
    readonly property string repo: Quickshell.env("UMBRA_REPO")
    readonly property string home: Quickshell.env("HOME")
    readonly property string dir: home + "/.local/state/umbra/install"

    // welcome, check, choose, review, eclipse, settings, wallpaper, ending, restore
    property string page: "welcome"
    property string sheet: ""               // on top: password, close, details, packages
    property bool update: false             // update or repair, instead of installing
    property bool carryOn: false            // an install was cut off before

    // ---- before
    property var about: ({})
    property var packages: []
    property var moves: []
    property var sizes: null
    property var checks: []
    readonly property bool checking: checker.running
    readonly property bool planning: planner.running || planner.anew
    readonly property bool fine: !checking && checks.length > 0 && !checks.some(c => c.state === "bad")
    property string note: ""                // why you are back on a page

    // ---- your choices
    property bool orbit: true
    property bool eclipse: true
    property string themes: "yes"           // no, yes, all
    property var off: ({})                  // optional packages turned off
    property bool fish: true
    property bool login: true
    property bool decided: false            // settings and wallpaper are handed over
    readonly property var extras: packages.filter(p => !p.required && p.name !== "rust")
    readonly property int extrasOn: extras.filter(p => !off[p.name]).length
    readonly property var skipped: extras.filter(p => off[p.name] && p.missing).map(p => p.name).concat(eclipse ? [] : ["eclipse", "rust"])
    readonly property var coming: packages.filter(p => p.missing && !skipped.includes(p.name))
    function toggle(names: var, on: bool): void { const o = Object.assign({}, off); for (const n of names) if (on) delete o[n]; else o[n] = true; off = o }

    // ---- while it runs
    property bool running: false
    property bool waiting: false            // it needs your settings now
    property bool stopping: false
    property bool finished: false
    property var steps: []
    property string step: ""
    property string says: ""                // what it is doing
    property string count: ""               // "Installing 12 of 60", when that is known
    property var recent: []                 // packages that went in: { name, for }
    property int installed: 0
    property var warnings: []               // { step, text, again }
    property var error: null
    property var result: ({})
    property string log: home + "/.cache/umbra-install.log"
    property var password: ({})
    readonly property real done: {
        let all = 0, now = 0
        for (const s of steps) { all += s.weight; now += s.weight * s.part }
        return finished ? 1 : all > 0 ? now / all : 0
    }
    readonly property bool appsDone: steps.length > 0 && !steps.some(s => s.phase === "apps" && s.part < 1)
    function title(id: string): string { return steps.find(s => s.id === id)?.title ?? "" }
    function optional(id: string): bool { return steps.find(s => s.id === id)?.optional ?? false }

    function hear(line: string): void {
        let e; try { e = JSON.parse(line) } catch (x) { return }
        switch (e.t) {
        case "steps": steps = e.list.map(s => Object.assign({ part: 0 }, s)); log = e.log; warnings = []; error = null; finished = false; running = true; installed = 0; recent = []; count = ""; says = ""; break
        case "step":
            if (e.state === "start") { step = e.id; count = ""; warnings = warnings.filter(w => w.step !== e.id) }
            else { count = ""; const s = steps.slice(), at = s.findIndex(x => x.id === e.id); if (at >= 0) { s[at] = Object.assign({}, s[at], { part: 1 }); steps = s } }
            break
        case "progress": {
            count = e.text; const s = steps.slice(), at = s.findIndex(x => x.id === e.step)
            if (at >= 0) { s[at] = Object.assign({}, s[at], { part: Math.max(s[at].part, e.part) }); steps = s }
            break }
        case "item": says = e.text; break
        case "package": installed++; recent = recent.concat([{ name: e.name, use: e.for }]).slice(-3); break
        case "warning": warnings = warnings.concat([{ step: e.step, text: e.text, again: false }]); break
        case "waiting": waiting = true; if (page === "eclipse") page = "settings"; break
        case "chosen": waiting = false; decided = true; break
        case "password":
            password = e
            if (e.state === "ask") sheet = "password"; else if (sheet === "password") sheet = ""
            break
        case "error":
            if (sheet === "password") sheet = ""
            if (e.cancelled && e.step === "password") { stop.put(""); running = false; note = "Nothing was changed."; page = "review" }
            else error = e
            break
        case "stopped": running = false; stopping = false; if (leaving) App.quit(); else if (page !== "review") { page = "welcome"; look() } break
        case "done": result = e; finished = true; running = false; waiting = false; error = null; if (sheet === "close") sheet = ""; end.restart(); break
        }
    }
    Timer { id: end; interval: 900; onTriggered: { root.sheet = ""; root.page = "ending" } }     // fully covered, for a moment

    // ---- what you do
    property bool leaving: false
    // a beat later: Quickshell clears everything away at once, also the click that asked for it, and Qt ends in a crash then
    function quit(): void { Qt.callLater(Qt.quit) }
    function check(): void { checks = []; checker.running = true }
    function plan(): void { answers.put(answered()); sizes = null; if (planner.running) planner.anew = true; else planner.running = true }
    function answered(): string {
        const unlock = checks.some(c => c.state === "unlock") ? "unlock=yes\n" : ""
        return (update ? "update=yes\n" : `themes=${themes}\norbit=${orbit ? "yes" : "no"}\nskip=${skipped.join(" ")}\n`) + unlock
    }
    // fresh: nothing of an earlier try counts. Otherwise it carries on with the answers from then.
    function install(fresh: bool): void {
        if (fresh) { answers.put(answered()); decided = update }
        note = ""; error = null; stopping = false; steps = []; page = "eclipse"; running = true
        starter.command = ["sh", "-c", (fresh ? 'rm -f "$1/look" "$1/done"; ' : "") + 'exec "$2/installer/run" "$1"', "_", dir, repo]
        starter.running = true
    }
    function decide(): void {
        lookFile.put(`glass=${["clear", "frosted", "dark"][Look.glass]}\nfish=${fish ? "yes" : "no"}\nlogin=${login ? "yes" : "no"}\nwallpaper=${Look.walls[Look.wall].file}\n`)
        decided = true; waiting = false; page = "eclipse"
    }
    function retry(): void { error = null; says = "Trying again"; retryFile.put("") }
    // an optional step that didn't work: at the end of this install, or on its own when that is over
    function again(id: string): void {
        if (finished) { update = true; answers.put("update=yes\n" + (themes === "no" ? "" : `themes=${themes}\n`)); finished = false; decided = true; install2(); return }
        againFile.put(warnings.filter(w => w.again || w.step === id).map(w => w.step).filter((s, i, all) => all.indexOf(s) === i).join("\n") + "\n")
        warnings = warnings.map(w => w.step === id ? Object.assign({}, w, { again: true }) : w)
    }
    function install2(): void { steps = []; page = "eclipse"; running = true; starter.command = [repo + "/installer/run", dir]; starter.running = true }
    function skip(id: string): void { warnings = warnings.filter(w => w.step !== id) }
    function stopIt(): void { stopping = true; sheet = ""; stop.put("") }
    function cancelPassword(): void { sheet = ""; cancelled.put("") }
    // Through the standard input of dd into the pipe that installer/askpass waits at: never in a file or a command line
    function send(secret: string): void { sheet = ""; pipe.secret = secret + "\n"; pipe.stdinEnabled = true; pipe.running = true }
    function look(): void { status.running = true }
    function reboot(): void { Quickshell.execDetached(["systemctl", "reboot"]) }

    Component.onCompleted: { look(); planner.running = true }

    component Lines: Process { id: lines; signal line(string text); stdout: SplitParser { onRead: t => lines.line(t) } }
    // the time makes every one new: FileView leaves out a write that changes nothing, also when the file is gone by now
    component Out: FileView { blockWrites: true; preload: false; printErrors: false; function put(t: string): void { setText(t + Date.now() + "\n") } }
    Out { id: answers; path: root.dir + "/answers" }
    Out { id: lookFile; path: root.dir + "/look" }
    Out { id: retryFile; path: root.dir + "/retry" }
    Out { id: againFile; path: root.dir + "/again" }
    Out { id: stop; path: root.dir + "/stop" }
    Out { id: cancelled; path: root.dir + "/cancelled" }

    Lines { id: checker; command: ["bash", root.repo + "/install.sh", "--check"]; onLine: t => { const e = JSON.parse(t); if (e.t === "check") root.checks = root.checks.concat([e]) } }
    Lines {
        id: planner; property var found: []; property var moved: []
        property bool anew: false           // asked for again before it was done: what it is counting is out of date
        onExited: if (anew) { anew = false; root.sizes = null; Qt.callLater(() => { planner.running = true }) }
        command: ["bash", root.repo + "/install.sh", "--plan", root.dir + "/answers"]
        onRunningChanged: if (running) { found = []; moved = [] }
        onLine: t => {
            const e = JSON.parse(t)
            if (e.t === "about") { root.about = e; Look.still = !e.motion; if (e.shell === "fish") root.fish = true }
            else if (e.t === "package") found.push(e)
            else if (e.t === "move") moved.push(e.from)
            else if (e.t === "sizes") { root.packages = found; root.sizes = e }
            else if (e.t === "end") root.moves = moved
        }
    }
    // is one running, from a window that was closed or crashed, or was one cut off?
    Lines {
        id: status
        command: ["sh", "-c", 'mkdir -p "$1"; chmod 700 "$1"; p=$(cat "$1/pid" 2>/dev/null); if [ -n "$p" ] && grep -qsa installer/run "/proc/$p/cmdline"; then [ -e "$1/look" ] && echo decided; echo running; elif [ -s "$1/done" ] && [ -s "$1/answers" ]; then echo halfway; fi', "_", root.dir]
        onStarted: root.carryOn = false
        onLine: t => {
            if (t === "decided") root.decided = true
            else if (t === "running") { root.running = true; root.page = "eclipse"; events.running = true }
            else if (t === "halfway") root.carryOn = true
        }
    }
    Process { id: starter; onRunningChanged: if (running) events.running = false; onExited: code => { if (code === 0) events.running = true; else { root.running = false; root.note = "The installer could not start. In a terminal: ./install.sh"; root.page = "review" } } }
    Lines { id: events; command: ["tail", "-n", "+1", "-F", root.dir + "/events"]; onLine: t => root.hear(t) }
    Process {
        id: pipe; property string secret: ""
        command: ["sh", "-c", 'p="$XDG_RUNTIME_DIR/umbra-password"; [ -p "$p" ] && exec dd of="$p" conv=nocreat status=none']
        onStarted: { write(secret); secret = ""; stdinEnabled = false }
    }

    // ---- the log, only read while you look at it
    property ListModel lines: ListModel {}
    Lines {
        running: root.sheet === "details"; command: ["tail", "-n", "400", "-F", root.log]
        onRunningChanged: if (running) root.lines.clear()
        onLine: t => { root.lines.append({ line: t.replace(/\x1b\[[0-9;]*m/g, "") }); if (root.lines.count > 1500) root.lines.remove(0, 200) }
    }

    // ---- your old configs
    property var backups: []
    property string backup: ""
    property var backs: []
    property var system: []
    property string restored: ""
    property var trouble: []
    readonly property bool restoring: restorer.running
    function listBackups(): void { backups = []; backup = ""; restored = ""; trouble = []; lister.command = ["bash", repo + "/install.sh", "--restore", "--json"]; lister.running = true }
    function showBackup(folder: string): void { backup = folder; backs = []; system = []; restored = ""; trouble = []; lister.command = ["bash", repo + "/install.sh", "--restore", folder, "--json", "--list"]; lister.running = true }
    function restore(withSystem: bool): void {
        trouble = []; restorer.command = ["sh", "-c", ': > "$1/events"; rm -f "$1/stop" "$1/cancelled"; export UMBRA_INSTALL="$1"; exec bash "$2/install.sh" --restore "$3" --json --yes $4', "_", dir, repo, backup, withSystem ? "--system" : ""]
        restorer.running = true; events.running = true
    }
    Lines {
        id: lister
        onLine: t => {
            const e = JSON.parse(t)
            if (e.t === "backup") root.backups = root.backups.concat([e])
            else if (e.t === "back") root.backs = root.backs.concat([e])
            else if (e.t === "system") root.system = root.system.concat([e])
        }
    }
    Lines { id: restorer; onLine: t => { const e = JSON.parse(t); if (e.t === "restored") root.restored = e.text; else if (e.t === "warning" || e.t === "error") root.trouble = root.trouble.concat([e.text]) }
        onExited: { events.running = false; root.sheet = "" } }
}
