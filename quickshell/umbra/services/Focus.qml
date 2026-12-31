pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.bars
import qs.modules.common
import qs.services

// Focus: some quiet minutes. Messages wait (urgent ones don't), the clock in the bar gets a ring that empties and the
// wallpaper dims. Afterwards everything it switched on goes off again and a message says who wrote. What it switched on is
// in the state file, so a shell that restarts in the middle carries on or tidies up. `ipc call focus start 25|stop|status`.
Singleton {
    id: root

    readonly property var options: Config.options?.bars?.extras?.focus ?? ({})
    readonly property bool offered: options.show ?? true
    readonly property int usual: Math.max(1, Math.min(180, options.minutes ?? 25))
    property bool on: false
    property bool paused: false
    property int left: usual * 60          // seconds
    property int total: usual * 60
    readonly property real level: on ? Math.max(0, Math.min(1, left / Math.max(1, total))) : 1
    readonly property bool dim: on && !paused && (options.dim ?? true)
    property var state: ({})               // { on, until, left, total, paused, since, mine: { silent, awake, night } }

    onUsualChanged: if (!on) { left = usual * 60; total = left }
    function save(more: var): void { state = Object.assign({}, state, more); file.setText(JSON.stringify(state)) }

    function start(minutes: int): void {
        if (minutes < 1) minutes = usual
        minutes = Math.min(180, minutes)
        const now = Date.now()
        total = minutes * 60; left = total
        if (on) { save({ until: now + total * 1000, total: total, left: total, paused: false }); paused = false; return }
        const mine = {}
        if ((options.quiet ?? true) && !Notifications.silent) { Notifications.toggleSilent(); mine.silent = true }
        if ((options.awake ?? true) && !BarTools.caffeine) { BarTools.toggleCaffeine(); mine.awake = true }
        if ((options.night ?? false) && !BarTools.nightLight) { BarTools.toggleNightLight(); mine.night = true }
        // the end is written down before the clock below starts to look at it
        save({ on: true, until: now + total * 1000, total: total, left: total, paused: false, since: now, mine: mine })
        on = true
    }
    function pause(): void {
        if (!on) return
        save(paused ? { paused: false, until: Date.now() + left * 1000 } : { paused: true, left: left })
        paused = !paused
    }
    function more(minutes: int): void {
        if (!on) return
        left += minutes * 60; total = Math.max(total, left)
        save({ left: left, total: total, until: Date.now() + left * 1000 })
    }
    function toggle(): void { if (on) finish(false); else start(usual) }
    function stop(): void { if (on) finish(false) }

    // who wrote since then, for the message afterwards (also after a game)
    function waited(since: double): var {
        const wrote = {}
        for (const n of Notifications.list) if (n && n.time >= since && n.urgency !== "Critical" && !["Focus", "Game mode"].includes(n.appName)) wrote[n.appName || "Someone"] = (wrote[n.appName || "Someone"] ?? 0) + 1
        const apps = Object.keys(wrote).sort((a, b) => wrote[b] - wrote[a])
        return { count: apps.reduce((n, a) => n + wrote[a], 0),
            names: apps.slice(0, 4).map(a => a.replace(/&/g, "&amp;").replace(/</g, "&lt;") + (wrote[a] > 1 ? " " + wrote[a] : "")).join(", ") + (apps.length > 4 ? " and " + (apps.length - 4) + " more" : "") }
    }
    function finish(done: bool): void {
        const mine = state.mine ?? {}, since = state.since ?? Date.now()
        const w = mine.silent ? waited(since) : { count: 0, names: "" }, count = w.count
        // only what it switched on itself, and only if that is still on
        if (mine.silent && Notifications.silent) Notifications.toggleSilent()
        if (mine.awake && BarTools.caffeine) BarTools.toggleCaffeine()
        if (mine.night && BarTools.nightLight) BarTools.toggleNightLight()
        const spent = Math.max(0, Math.round((total - (done ? 0 : left)) / 60))
        on = false; paused = false
        save({ on: false, mine: {} })
        left = usual * 60; total = left

        if (done && (Config.options?.sounds?.timer ?? false)) Audio.playSystemSound("alarm-clock-elapsed")
        if (!done && count === 0) return                       // stopped by hand and nobody wrote: nothing to say
        card.running = false
        card.command = ["notify-send", "-a", "Focus"].concat(count > 0 ? ["-A", "show=Show them"] : [], ["--", done ? spent + (spent === 1 ? " minute" : " minutes") + " done" : "Focus stopped",
            count > 0 ? (count === 1 ? "1 message waited: " : count + " messages waited: ") + w.names : "Nobody wrote"])
        card.running = true
    }

    SystemClock {
        precision: SystemClock.Seconds
        enabled: root.on && !root.paused
        onDateChanged: Qt.callLater(root.tick)
    }
    function tick(): void {
        if (!on || paused) return
        left = Math.max(0, Math.ceil((state.until - Date.now()) / 1000))
        if (left <= 0) finish(true)
    }
    Process {
        id: card
        stdout: StdioCollector { onStreamFinished: if (text.trim() === "show") Quickshell.execDetached(["qs", "ipc", "--pid", String(Quickshell.processId), "call", "barpopup", "open", "notifications"]) }
        stderr: StdioCollector {}
    }

    // left over from before a restart: once the settings and the old messages are read
    property bool known: false
    readonly property bool ready: Config.ready && known
    onReadyChanged: if (ready && state.on) back.restart()
    Timer {
        id: back
        interval: 1500
        onTriggered: {
            if (root.on) return
            const s = root.state
            root.total = s.total ?? root.usual * 60; root.paused = s.paused ?? false
            root.left = root.paused ? (s.left ?? 0) : Math.max(0, Math.ceil(((s.until ?? 0) - Date.now()) / 1000))
            root.on = true
            if (root.left <= 0) { root.finish(true); return }
            // staying awake is a process of the shell's, so it went with it
            if (s.mine?.awake && !BarTools.caffeine) BarTools.toggleCaffeine()
        }
    }
    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.local/state/umbra-focus.json"; printErrors: false
        onLoaded: { if (!root.known) { try { root.state = JSON.parse(text()) ?? {} } catch (e) {} } root.known = true }
        onLoadFailed: root.known = true
    }

    IpcHandler {
        target: "focus"
        function start(minutes: int): void { root.start(minutes) }
        function stop(): void { root.stop() }
        function toggle(): void { root.toggle() }
        function pause(): void { root.pause() }
        function status(): string { return !root.on ? "off" : (root.paused ? "paused " : "on ") + root.left }
    }
}
