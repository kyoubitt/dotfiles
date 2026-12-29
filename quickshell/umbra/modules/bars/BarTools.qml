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
    property int recordPid: 0
    readonly property bool recording: recordPid > 0
    readonly property bool caffeine: inhibit.running
    readonly property bool nightLight: Hyprsunset.active
    property int recordSeconds: 0
    // recordings go where OBS saves its own (read from the OBS profile), so they all land in one folder
    property string recordDir: Quickshell.env("HOME") + "/Videos/Recordings"
    Process {
        running: true
        command: ["sh", "-c", "grep -h '^RecFilePath=' \"$HOME\"/.config/obs-studio/basic/profiles/*/basic.ini 2>/dev/null | head -1 | cut -d= -f2-"]
        stdout: StdioCollector { onStreamFinished: { const t = text.trim(); if (t.length > 0) root.recordDir = t } }
    }

    // mode: screen, area ("x,y WxH") or window (its id). scripts/record.py does the work on its own, so a video goes on
    // when the shell restarts; the file it leaves in the runtime folder says that it is running.
    readonly property string recordState: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/umbra-record.json"
    function record(mode: string, target: string): void {
        if (root.recording) return
        const file = root.recordDir + "/" + Qt.formatDateTime(new Date(), "yyyy-MM-dd HH-mm-ss") + ".mp4"
        root.recordSeconds = 0
        Quickshell.execDetached(["/usr/bin/python3", Quickshell.shellPath("scripts/record.py"), file, mode, target, Config.options?.bars?.shots?.sound ?? true ? "yes" : "no"])
        recordLook.quick = 12
    }
    function stopRecording(): void { if (root.recordPid > 0) Quickshell.execDetached(["kill", "-INT", String(root.recordPid)]); recordLook.quick = 12 }
    function toggleRecording(): void { if (root.recording) root.stopRecording(); else root.record("screen", NiriService.currentOutput || Quickshell.screens[0].name) }
    FileView {
        id: recordFileView
        path: root.recordState; printErrors: false; blockLoading: false
        onLoaded: { try { const s = JSON.parse(text()); root.recordPid = s.pid; root.recordSeconds = Math.max(0, Math.floor(Date.now() / 1000 - s.since)) } catch (e) {} }
        onLoadFailed: root.recordPid = 0
    }
    // a few quick looks after starting or stopping, then once a second while it runs
    Timer { id: recordLook; property int quick: 0; interval: quick > 0 ? 250 : 1000; repeat: true; running: quick > 0 || root.recording; onTriggered: { if (quick > 0) quick--; recordFileView.reload() } }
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
