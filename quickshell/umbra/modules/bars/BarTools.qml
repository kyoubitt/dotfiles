pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.services

// Screen recording, caffeine and night light, shared by the tools capsule and the quick panel.
// Night light goes through the shell's own Hyprsunset service: it already owns the single
// wlsunset instance, and a second one cannot take the gamma control.
Singleton {
    id: root

    // where screenshots go: Pictures/Screenshots, or the folder from Settings > Feedback (it ends up in shell commands, so
    // the characters a shell would act on are left out)
    readonly property string shotsDir: {
        const home = Quickshell.env("HOME"), f = String(Config.options?.bars?.shots?.folder ?? "").replace(/["'`$\\\n]/g, "").trim().replace(/\/+$/, "")
        return f === "" ? home + "/Pictures/Screenshots" : f.startsWith("/") ? f : home + "/" + f.replace(/^~\/?/, "")
    }
    // idle, counting (3 2 1), on, paused, saving
    property string recordPhase: "idle"
    readonly property bool recording: ["on", "paused", "saving"].includes(recordPhase)
    property int recordPid: 0
    property int recordSeconds: 0
    property var recordWant: ({})               // what is being recorded: mode, target, box (on its screen), output, computer, mic
    readonly property var shots: Config.options?.bars?.shots ?? ({})
    readonly property bool caffeine: inhibit.running
    readonly property bool nightLight: Hyprsunset.active
    // recordings go where OBS saves its own (read from the OBS profile), so they all land in one folder,
    // unless Settings > Screen capture names another
    property string obsDir: ""
    readonly property string recordDir: {
        const home = Quickshell.env("HOME"), f = String(root.shots.videoFolder ?? "").replace(/["'`$\\\n]/g, "").trim().replace(/\/+$/, "")
        return f === "" ? root.obsDir || home + "/Videos/Recordings" : f.startsWith("/") ? f : home + "/" + f.replace(/^~\/?/, "")
    }
    Process {
        running: true
        command: ["sh", "-c", "grep -h '^RecFilePath=' \"$HOME\"/.config/obs-studio/basic/profiles/*/basic.ini 2>/dev/null | head -1 | cut -d= -f2-"]
        stdout: StdioCollector { onStreamFinished: { const t = text.trim(); if (t.length > 0) root.obsDir = t } }
    }

    // mode: screen, area ("x,y WxH") or window (its id); box is the area on its own screen. scripts/record.py does the work
    // by itself, so a video goes on when the shell restarts; the file it leaves in the runtime folder says how it is doing.
    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string recordState: runDir + "/umbra-record.json"
    signal recorded(string file, bool ok, string why)
    function record(mode: string, target: string, output: string, box: var): void {
        if (root.recordPhase !== "idle") return
        const o = Quickshell.screens.find(s => s.name === output) ?? Quickshell.screens[0]
        root.recordWant = { mode: mode, target: target, output: o.name, ox: o.x, oy: o.y, scale: o.devicePixelRatio || 1, box: box ?? null,
            computer: root.shots.sound ?? true, mic: root.shots.mic ?? false, pointer: root.shots.pointer ?? true, fps: root.shots.fps ?? 30, quality: root.shots.quality ?? "good" }
        root.recordPhase = "counting"                    // RecordOverlay counts down and calls recordNow
        if (!(root.shots.countdown ?? true)) root.recordNow()
    }
    function recordNow(): void {
        if (root.recordPhase !== "counting") return
        root.recordPhase = "starting"
        const file = root.recordDir + "/" + Qt.formatDateTime(new Date(), "yyyy-MM-dd HH-mm-ss") + ".mp4"
        root.recordSeconds = 0
        Quickshell.execDetached(["/usr/bin/python3", Quickshell.shellPath("scripts/record.py"), file, JSON.stringify(root.recordWant)])
        recordLook.quick = 24
    }
    function recordCancel(): void { if (root.recordPhase === "counting") root.recordPhase = "idle" }
    function tellRecorder(what: string): void { if (root.recordPid > 0) Quickshell.execDetached(["kill", what, String(root.recordPid)]); recordLook.quick = 12 }
    function pauseRecording(): void { if (root.recordPhase === "on" || root.recordPhase === "paused") root.tellRecorder("-USR1") }
    function stopRecording(): void { if (root.recordPhase === "counting") root.recordCancel(); else if (root.recordPhase !== "saving") root.tellRecorder("-INT") }
    function toggleRecording(): void { if (root.recordPhase !== "idle") root.stopRecording(); else { const o = NiriService.currentOutput || Quickshell.screens[0].name; root.record("screen", o, o, null) } }
    FileView {
        id: recordFileView
        path: root.recordState; printErrors: false; blockLoading: false
        onLoaded: { try {
            const s = JSON.parse(text())
            root.recordPid = s.pid
            root.recordSeconds = Math.max(0, Math.floor((s.before ?? 0) + (s.since > 0 ? Date.now() / 1000 - s.since : 0)))
            if (!root.recording && root.recordPhase !== "starting") root.recordWant = { mode: s.mode, target: s.target, computer: s.computer, mic: s.mic, box: null }      // the shell was restarted meanwhile
            root.recordPhase = s.state ?? "on"
        } catch (e) {} }
        onLoadFailed: {
            root.recordPid = 0
            if (root.recording || (root.recordPhase === "starting" && recordLook.quick === 0)) { root.recordPhase = "idle"; lastView.reload() }
        }
    }
    // how the last one ended, for the card; one that ended while the shell was away still counts for a moment
    property double lastSeen: Date.now() / 1000 - 20
    FileView {
        id: lastView
        path: root.runDir + "/umbra-record-last.json"; printErrors: false
        onLoaded: { try { const s = JSON.parse(text()); if (s.at > root.lastSeen) { root.lastSeen = s.at; root.recorded(s.file, s.ok, s.why) } } catch (e) {} }
    }
    // a few quick looks after starting or stopping, then twice a second while it runs
    Timer { id: recordLook; property int quick: 2; interval: quick > 0 ? 200 : 500; repeat: true; running: quick > 0 || root.recording; onTriggered: { if (quick > 0) quick--; recordFileView.reload() } }
    // Do not disturb while a focus lap runs; undone after, but only if this turned it on.
    property bool focusSilenced: false
    readonly property bool focusing: TimerService.pomodoroRunning && !TimerService.pomodoroPaused && !TimerService.pomodoroBreak
    onFocusingChanged: {
        if (focusing && (Config.options?.bars?.sidebars?.focusDnd ?? true) && !Notifications.silent) {
            focusSilenced = true
            Notifications.toggleSilent()
        } else if (!focusing && focusSilenced) {
            focusSilenced = false
            if (Notifications.silent) Notifications.toggleSilent()
        }
    }
    // Focus mode: do not disturb, caffeine and night light on in one tap. Leaving it puts back
    // exactly what was on before, so a night light you already had stays.
    property bool focusMode: false
    property var focusBefore: ({ silent: false, caffeine: false, night: false })
    function setFocusMode(on: bool): void {
        if (on === root.focusMode) return
        if (on) {
            root.focusBefore = { silent: Notifications.silent, caffeine: root.caffeine, night: root.nightLight }
            if (!Notifications.silent) Notifications.toggleSilent()
            if (!root.caffeine) root.toggleCaffeine()
            if (!root.nightLight) root.toggleNightLight()
        } else {
            if (Notifications.silent !== root.focusBefore.silent) Notifications.toggleSilent()
            if (root.caffeine !== root.focusBefore.caffeine) root.toggleCaffeine()
            if (root.nightLight !== root.focusBefore.night) root.toggleNightLight()
        }
        root.focusMode = on
        GlobalStates.focusMode = on
        BarState.closeAll()
        Quickshell.execDetached(["notify-send", "-a", "Focus", on ? "Focus mode on" : "Focus mode off", on ? "Do not disturb, caffeine and night light are on" : "Everything is back as it was"])
    }
    function toggleFocusMode(): void { root.setFocusMode(!root.focusMode) }
    function toggleCaffeine(): void { inhibit.running = !inhibit.running }
    function toggleNightLight(): void { Hyprsunset.toggle() }
    function clock(sec: int): string { return Math.floor(sec / 60) + ":" + (sec % 60 < 10 ? "0" : "") + (sec % 60) }

    Process { id: inhibit; command: ["systemd-inhibit", "--what=idle:sleep", "--who=umbra", "--why=caffeine", "sleep", "infinity"] }
}
