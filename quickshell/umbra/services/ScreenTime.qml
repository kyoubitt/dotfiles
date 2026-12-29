pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.modules.common
import qs.services

// Screen time: how long each app was in front, for Settings > You > Screen time. It stands still while the screen is
// locked, after five minutes without a key or the pointer (a film that keeps the screen on goes on counting), while the
// computer sleeps and on an empty desktop. Kept are the names of the apps and seconds a day, no window titles, for 30 days
// in ~/.local/state/umbra/screen-time.json, readable by nobody else.
Singleton {
    id: root

    readonly property bool on: Config.ready && (Config.options?.screenTime?.on ?? true)
    property var days: ({})                 // { "2026-12-29": { "firefox": 1234 } }
    property bool known: false              // the file has been read
    readonly property string app: String(NiriService.activeWindow?.app_id ?? "")
    readonly property bool counting: on && known && app !== "" && !GlobalStates.screenLocked && !away.isIdle
    property string front: ""               // what `since` belongs to
    property double since: 0
    property bool changed: false

    function key(at: double): string { return Qt.formatDate(new Date(at), "yyyy-MM-dd") }
    function add(at: double, app: string, seconds: real): void {
        if (seconds <= 0) return
        const k = key(at), d = Object.assign({}, days[k] ?? {})
        d[app] = (d[app] ?? 0) + seconds
        days = Object.assign({}, days, { [k]: d }); changed = true
    }
    // what has gone by since the last look goes to the app that was in front
    function settle(): void {
        const now = Date.now()
        if (front !== "" && since > 0) {
            const gone = now - since
            // a look is due every minute: a longer gap was sleep, and a clock set back is nothing
            if (gone > 0 && gone < 90000) {
                const night = new Date(now); night.setHours(0, 0, 0, 0)
                if (since < night.getTime()) { add(since, front, (night.getTime() - since) / 1000); add(now, front, (now - night.getTime()) / 1000) }
                else add(now, front, gone / 1000)
            }
        }
        front = counting ? app : ""; since = now
        if (changed && !soon.running) soon.start()
    }
    Timer { id: soon; interval: 3000; onTriggered: root.save() }       // the shell can be stopped at any moment
    onAppChanged: settle()
    onCountingChanged: settle()
    IdleMonitor { id: away; timeout: 300; respectInhibitors: true; enabled: root.on }
    Timer { interval: 60000; repeat: true; running: root.counting; onTriggered: root.settle() }

    function save(): void {
        if (!known || !changed) return
        const keep = {}, first = key(Date.now() - 29 * 86400000)
        for (const k of Object.keys(days).sort()) if (k >= first) { keep[k] = {}; for (const a in days[k]) keep[k][a] = Math.round(days[k][a]) }
        changed = false
        file.setText(JSON.stringify({ days: keep }))
        Quickshell.execDetached(["chmod", "600", file.path])
    }
    function forget(): void { days = ({}); front = counting ? app : ""; since = Date.now(); changed = true; save() }

    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.local/state/umbra/screen-time.json"; printErrors: false; blockWrites: true
        onLoaded: {
            if (root.known) return
            // anything that isn't a day with apps and seconds is left out
            const good = {}
            try {
                const d = JSON.parse(text())?.days ?? {}
                for (const k in d) if (/^\d{4}-\d\d-\d\d$/.test(k) && typeof d[k] === "object" && d[k]) { good[k] = {}; for (const a in d[k]) if (typeof d[k][a] === "number" && d[k][a] > 0 && d[k][a] <= 90000) good[k][a] = d[k][a] }
            } catch (e) {}
            root.days = good; root.known = true
        }
        onLoadFailed: root.known = true
    }
    Component.onCompleted: Quickshell.execDetached(["mkdir", "-p", "-m", "700", Quickshell.env("HOME") + "/.local/state/umbra"])

    // ---- for the page
    function total(k: string): real { let n = 0; for (const a in days[k] ?? {}) n += days[k][a]; return n }
    function apps(k: string): var { const d = days[k] ?? {}; return Object.keys(d).map(a => ({ app: a, s: d[a] })).filter(x => x.s >= 1).sort((a, b) => b.s - a.s) }
    function said(s: real): string {
        const m = Math.round(s / 60)
        return s < 60 ? (s < 1 ? "0 min" : "under 1 min") : m < 60 ? m + " min" : Math.floor(m / 60) + " h" + (m % 60 ? " " + m % 60 + " min" : "")
    }

    IpcHandler {
        target: "screentime"
        function today(): string { root.settle(); return JSON.stringify(root.apps(root.key(Date.now()))) }
        function status(): string { return !root.on ? "off" : root.counting ? "counting " + root.front : "paused" }
    }
}
