pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.bars
import qs.modules.common
import "PhoneLogic.js" as Logic

// Settings > Extras > Phone: your phone through KDE Connect. busctl asks its daemon and listens to its signals; nothing is
// asked on a timer. The daemon itself shows the phone's messages, through the same service as every other message. Off: no
// process at all, and the daemon is told to stop too. `ipc call phone status|ring|clipboard|send <path>`.
Singleton {
    id: root

    readonly property var options: Config.options?.bars?.extras?.phone ?? ({})
    readonly property bool on: Config.ready && (options.on ?? false)
    property string setup: "looking"       // looking, missing (not installed), silent (does not answer), ready
    property var devices: []
    readonly property var paired: devices.filter(d => d.paired)
    readonly property var asking: devices.filter(d => d.asks && !d.paired)
    readonly property var nearby: devices.filter(d => !d.paired && !d.asks && d.reachable)
    readonly property var device: paired.find(d => d.id === options.device) ?? paired.find(d => d.reachable) ?? paired[0] ?? null
    readonly property string phase: !on ? "off" : setup !== "ready" ? setup : !device ? "none" : device.reachable ? "connected" : "away"
    readonly property string summary: asking.length > 0 ? asking[0].name + " wants to pair" : ({ off: "Off", looking: "Looking…", missing: "Not set up yet", silent: "KDE Connect does not answer", none: "No phone paired" })[phase]
        ?? device.name + (phase === "away" ? ", away" : device.charge >= 0 ? ", " + device.charge + "%" : ", connected")
    property string note: ""               // what the last button did, for a moment
    property bool noteBad: false
    property string net: ""                // this network, for the firewall command
    readonly property string firewall: Logic.firewall(net)

    onOnChanged: if (on) begin(); else end()
    Component.onCompleted: if (on) begin()
    function begin(): void { setup = "looking"; finder.running = true }
    function end(): void {
        ear.wanted = false; again.stop(); settle.stop(); noteOff.stop()
        for (const p of [asker, finder, route, files]) p.running = false
        asker.job = null; jobs = []; reading = false; devices = []; note = ""
        if (setup === "ready") Quickshell.execDetached(["busctl", "--user", "--auto-start=no", "--timeout=5", "call", Logic.service, "/MainApplication", "org.qtproject.Qt.QCoreApplication", "quit"])
        setup = "looking"
    }
    // the section was opened: look again at what does not announce itself
    function refresh(): void {
        if (!on) return
        if (setup === "missing") begin()
        else if (phase === "none" && !route.running) route.running = true
    }
    function retry(): void { if (on) { ear.wait = 2000; begin() } }

    Process {
        id: finder
        command: ["sh", "-c", "command -v kdeconnect-cli >/dev/null && command -v busctl >/dev/null"]
        onExited: code => {
            if (!root.on) return
            route.running = true
            if (code !== 0) { ear.wanted = false; root.setup = "missing"; return }
            ear.wanted = true
            root.read(true)
        }
    }
    Process {
        id: route
        command: ["ip", "-j", "-4", "route"]
        stdout: StdioCollector { onStreamFinished: root.net = Logic.network(text) }
    }

    // ---- questions, one after another
    property var jobs: []
    function ask(args: var, then: var, wake: bool): void { jobs.push({ args: args, then: then, wake: wake }); Qt.callLater(next) }      // never from inside the last answer
    function next(): void {
        if (asker.job || asker.running) return
        while (jobs.length > 0 && !jobs[0].args) jobs.shift().then()          // a step without a question
        if (jobs.length === 0) return
        asker.job = jobs.shift(); asker.left = 2; asker.code = 1; asker.out = ""
        // only a first look may start the daemon: one that crashes is not started over and over
        asker.command = ["busctl", "--user", "--json=short", "--timeout=8", "--auto-start=" + (asker.job.wake ? "yes" : "no"), "--", "call", Logic.service].concat(asker.job.args)
        asker.running = true
    }
    Process {
        id: asker
        property var job: null
        property int left: 0
        property int code: 1
        property string out: ""
        function part(): void {
            if (--left > 0) return
            const j = job, ok = code === 0
            job = null
            if (root.on && j) j.then(ok ? Logic.body(out) : null, ok)
        }
        onRunningChanged: if (!running) Qt.callLater(root.next)
        stdout: StdioCollector { onStreamFinished: { asker.out = text; asker.part() } }
        stderr: StdioCollector {}
        onExited: c => { asker.code = c; asker.part() }
    }

    property bool reading: false
    function read(wake: bool): void {
        if (reading) { settle.restart(); return }
        reading = true
        ask([Logic.root, Logic.service + ".daemon", "devices", "bb", "false", "false"], ids => {
            if (!Array.isArray(ids)) { reading = false; devices = []; setup = "silent"; return }
            const found = []
            const all = (d, plugin, then) => ask([Logic.path(d, plugin), "org.freedesktop.DBus.Properties", "GetAll", "s", Logic.service + ".device" + (plugin ? "." + plugin : "")], then, false)
            for (const id of ids.filter(Logic.goodId).slice(0, 24)) all(id, "", m => { const d = Logic.device(id, m); if (d) found.push(d) })
            ask(null, () => {
                for (const d of found.filter(d => d.paired && d.reachable)) all(d.id, "battery", m => Object.assign(d, Logic.battery(m)))
                ask(null, () => { reading = false; devices = found; setup = "ready" }, false)
            }, false)
        }, wake ?? false)
    }

    // ---- what changes, as it changes
    Timer { id: settle; interval: 300; onTriggered: root.read(false) }
    Process {
        id: ear
        property bool wanted: false
        property double since: 0
        property int wait: 2000
        onWantedChanged: { if (wanted) since = Date.now(); running = wanted }
        command: ["busctl", "--user", "--json=short", "--match=type='signal',sender='" + Logic.service + "'",
            "--match=type='signal',sender='org.freedesktop.DBus',member='NameOwnerChanged',arg0='" + Logic.service + "'", "monitor"]
        stdout: SplitParser { onRead: line => {
            const h = Logic.heard(line)
            if (!h || !root.on) return
            if (h.what === "battery") root.devices = root.devices.map(d => d.id === h.id ? Object.assign({}, d, { charge: h.charge, charging: h.charging }) : d)
            else if (h.what === "down") { settle.stop(); root.devices = []; root.setup = "silent" }
            else settle.restart()
        } }
        stderr: StdioCollector {}
        // it should not end; if it does, it comes back after 2 seconds, then 4, 8... up to five minutes
        onExited: { if (!wanted) return; if (Date.now() - since > 60000) wait = 2000; again.interval = wait; wait = Math.min(300000, wait * 2); again.restart() }
    }
    Timer { id: again; onTriggered: if (ear.wanted && !ear.running) { ear.since = Date.now(); ear.running = true; settle.restart() } }

    // ---- buttons
    function say(text: string, bad: bool): void { note = text; noteBad = bad; noteOff.restart() }
    Timer { id: noteOff; interval: 4000; onTriggered: root.note = "" }
    function act(id: string, plugin: string, args: var, done: string): void {
        if (!on || !Logic.goodId(id)) return
        ask([Logic.path(id, plugin), Logic.service + ".device" + (plugin ? "." + plugin : "")].concat(args), (v, ok) => { if (!ok) say("That did not work. Try again", true); else if (done !== "") say(done, false) }, false)
    }
    function ring(): void { if (phase === "connected") act(device.id, "findmyphone", ["ring"], "Your phone is ringing") }
    function sendClipboard(): void { if (phase === "connected") act(device.id, "clipboard", ["sendClipboard"], "Clipboard sent") }
    function pair(id: string): void { act(id, "", ["requestPairing"], "") }
    function accept(id: string): void { act(id, "", ["acceptPairing"], "") }
    function reject(id: string): void { act(id, "", ["cancelPairing"], "") }
    function choose(id: string): void { Config.options.bars.extras.phone.device = id }      // not setNestedValue: an id can look like a number
    function send(paths: var): bool {
        const list = paths.filter(p => p.startsWith("/")).slice(0, 500)
        if (phase !== "connected" || list.length === 0) return false
        act(device.id, "share", ["shareUrls", "as", String(list.length)].concat(list.map(Logic.url)), list.length === 1 ? "Sending 1 file" : "Sending " + list.length + " files")
        return true
    }
    // the panel would lie over the file window, so it goes first and a message says how it went
    function chooseFiles(): void { if (phase !== "connected" || files.running) return; BarState.closeAll(); files.running = true }
    Process {
        id: files
        command: ["zenity", "--file-selection", "--multiple", "--separator=\u001f", "--title=Send to your phone"]
        stdout: StdioCollector { onStreamFinished: {
            const list = text.replace(/\n$/, "").split("\u001f").filter(p => p !== "")
            if (list.length === 0) return
            const ok = root.send(list)
            Quickshell.execDetached(["notify-send", "-a", "Phone", ok ? "Sending to your phone" : "Not sent", ok ? (list.length === 1 ? "1 file" : list.length + " files") : "Your phone is away"])
        } }
        stderr: StdioCollector {}
    }

    IpcHandler {
        target: "phone"
        function status(): string { return root.phase }
        function ring(): void { root.ring() }
        function clipboard(): void { root.sendClipboard() }
        function send(path: string): string { return root.send(path.split("\n")) ? "sending" : "not connected" }
        function retry(): void { root.retry() }
    }
}
