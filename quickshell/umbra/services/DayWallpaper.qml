pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.bars
import qs.modules.common
import qs.services
import "DayLogic.js" as Logic

// Settings > Extras > Time of day: another wallpaper for morning, day, evening and night, by the sunrise and sunset of the
// weather report. It goes through WallpaperState.apply like a click in the picker, so the colours and the login picture
// follow. One timer, set for the next border; the bar's clock, which ticks every minute anyway, notices when that timer is
// late because the computer slept or the clock was set. Off: no timer, no process.
Singleton {
    id: root

    readonly property var options: Config.options?.bars?.extras?.day ?? ({})
    readonly property bool on: Config.ready && (options.on ?? false)
    readonly property var want: ({ morning: options.morning ?? "", day: options.day ?? "", evening: options.evening ?? "", night: options.night ?? "" })
    readonly property var sun: Weather.enabled ? [Weather.data.sunrise, Weather.data.sunset] : ["", ""]
    readonly property var borders: Logic.borders(sun[0], sun[1])
    readonly property bool blocked: GlobalStates.screenLocked || BarTools.recordPhase !== "idle" || GameMode.active
    property string slot: ""               // the part of the day it is
    property bool waiting: false           // a change is due, but not while `blocked`
    property string missing: ""            // the slot whose picture or folder is gone or empty
    property bool ready: false
    property bool known: false             // the state file is read
    property double nextAt: 0
    property double armedAt: 0
    property var state: ({})               // { done, from, path, seen: { slot: [paths] } }

    // UMBRA_DAY_CLOCK names a file with the time to pretend it is ("2026-12-29T16:20:00"); it goes on from there. For tests.
    readonly property string clockFile: Quickshell.env("UMBRA_DAY_CLOCK") ?? ""
    property double skew: 0
    function now(): double { return Date.now() + root.skew }
    FileView {
        path: root.clockFile; watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { const t = new Date(text().trim()).getTime(); if (!isNaN(t)) root.skew = t - Date.now() }
    }

    function timeOf(s: string): string { return Qt.locale().toString(new Date(2000, 0, 1, 0, root.borders[s]), (Config.options?.time?.format ?? "hh:mm").replace(":ss", "")) }
    // the pictures in a folder (two folders deep), or the picture itself
    function finder(path: string): var { return ["find", "-L", path, "-maxdepth", "3", "-type", "f", "-size", "+0"] }
    function pictures(text: string, path: string): var { return text.split("\n").filter(f => f.startsWith(path) && /\.(png|jpe?g|webp)$/i.test(f)).slice(0, 5000).sort() }
    function save(more: var): void { root.state = Object.assign({}, root.state, more); file.setText(JSON.stringify(root.state)) }

    function look(): void {
        if (!root.on || !root.ready || !root.known || !WallpaperState.ready) return
        const t = root.now(), d = Logic.decide(t, root.borders, root.want, root.state, root.blocked)
        root.slot = d.slot
        root.armedAt = t; root.nextAt = d.next
        border.interval = Math.max(1000, Math.min(2147483647, d.next - t + 500)); border.restart()
        root.waiting = d.act === "wait"
        if (d.act === "skip") { root.missing = ""; root.save({ done: d.n, from: "" }) }
        else if (d.act === "go") {
            if (search.running || Wallpapers.applying) { soon.restart(); return }        // one at a time
            search.job = d; search.command = root.finder(d.from); search.running = true
        }
    }
    function found(d: var, text: string): void {
        // it may have been locked or switched off while the folder was read
        if (!root.on || root.blocked || Wallpapers.applying) { root.look(); return }
        const seen = root.state.seen ?? {}, got = Logic.pick(root.pictures(text, d.from), seen[d.slot] ?? [], WallpaperState.current, Math.random())
        root.missing = got.path === "" ? d.slot : ""
        // written down first: a shell that restarts right now must not change it twice
        root.save({ done: d.n, from: d.from, path: got.path || root.state.path, seen: Object.assign({}, seen, { [d.slot]: got.seen }) })
        if (got.path !== "" && got.path !== WallpaperState.current) { console.info("[DayWallpaper]", d.slot); WallpaperState.apply(got.path, "fade", 0.5, 0.5) }
    }

    onOnChanged: if (on) begin(); else { ready = false; border.stop(); soon.stop(); search.running = false; waiting = false; missing = ""; slot = ""; state = ({}); file.setText("{}") }    // switched on again it starts afresh
    Component.onCompleted: if (on) begin()
    function begin(): void { start.restart() }
    onKnownChanged: look()
    onBlockedChanged: if (ready && !blocked) soon.restart()
    onBordersChanged: if (ready) soon.restart()
    onWantChanged: if (ready) soon.restart()

    // the saved weather, the state file and the list of favourites are read first
    Timer { id: start; interval: 2500; onTriggered: { root.ready = true; root.look() } }
    Timer { id: soon; interval: 1200; onTriggered: root.look() }
    Timer { id: border; onTriggered: root.look() }
    Connections {
        target: root.on ? DateTime.clock : null
        function onMinutesChanged(): void { const t = root.now(); if (root.ready && (t >= root.nextAt || t < root.armedAt - 1000)) root.look() }
    }
    // picked by hand (the picker, a set-up, Files): that one stays until the next border
    Connections {
        target: root.on && root.ready ? WallpaperState : null
        function onCurrentChanged(): void {
            if (WallpaperState.current === "" || WallpaperState.current === root.state.path) return
            const p = Logic.part(root.now(), root.borders)
            root.waiting = false
            root.save({ done: p.n, from: root.want[p.slot], path: WallpaperState.current })
        }
        function onReadyChanged(): void { root.look() }
    }
    Process {
        id: search
        property var job: null
        stdout: StdioCollector { onStreamFinished: { const j = search.job; search.job = null; if (j) root.found(j, text) } }
    }
    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.local/state/umbra-day.json"; printErrors: false
        onLoaded: { if (!root.known) { try { root.state = JSON.parse(text()) ?? {} } catch (e) {} } root.known = true }
        onLoadFailed: root.known = true
    }
}
