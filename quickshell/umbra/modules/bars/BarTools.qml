pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.services
import qs.modules.bars.ilya as Ilya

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

    // Wi-Fi and Bluetooth, switched or connected while a panel is open: what happens by itself stays silent
    function heard(what: string): void { if (BarState.sidebar !== "" || GlobalStates.barPopup) Ilya.Sounds.tap(what) }
    readonly property bool wifiOn: NetLink.iwd ? NetLink.wifiEnabled : Network.wifiEnabled
    readonly property string wifiName: NetLink.iwd ? (NetLink.connected ? NetLink.ssid : "") : Network.networkName
    readonly property bool blueOn: BluetoothStatus.enabled
    readonly property int blueCount: BluetoothStatus.activeDeviceCount
    property int blueWas: 0
    onWifiOnChanged: root.heard(wifiOn ? "powerOn" : "powerOff")
    onWifiNameChanged: if (wifiOn) root.heard(wifiName !== "" ? "connect" : "disconnect")
    onBlueOnChanged: root.heard(blueOn ? "powerOn" : "powerOff")
    onBlueCountChanged: { if (blueOn) root.heard(blueCount > blueWas ? "connect" : "disconnect"); blueWas = blueCount }

    // mode: screen, area ("x,y WxH") or window (its id); box is the area on its own screen. scripts/record.py does the work
    // by itself, so a video goes on when the shell restarts; the file it leaves in the runtime folder says how it is doing.
    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string recordState: runDir + "/umbra-record.json"
    signal recorded(string file, bool ok, string why)
    signal shotTool(string word, string file)       // asks ScreenshotTool for something, as its IPC does
    function record(mode: string, target: string, output: string, box: var): void {
        if (root.recordPhase !== "idle") return
        const o = Quickshell.screens.find(s => s.name === output) ?? Quickshell.screens[0]
        root.recordWant = { mode: mode, target: target, output: o.name, ox: o.x, oy: o.y, scale: o.devicePixelRatio || 1, box: box ?? null,
            computer: root.shots.sound ?? true, mic: root.shots.mic ?? false, micName: root.shots.micName ?? "", levels: { computer: root.shots.soundLevel ?? 1, mic: root.shots.micLevel ?? 1 },
            pointer: root.shots.pointer ?? true, fps: root.shots.fps ?? 30, quality: root.shots.quality ?? "good" }
        root.recordMuted = ({})
        root.recordPhase = "counting"                    // RecordOverlay counts down and calls recordNow
        if (!(root.shots.countdown ?? true)) root.recordNow()
    }
    function recordNow(): void {
        if (root.recordPhase !== "counting") return
        root.recordPhase = "starting"
        // it has ended before the recorder listens (`quiet`)
        Ilya.Sounds.shot("record-start")
        const file = root.recordDir + "/" + Qt.formatDateTime(new Date(), "yyyy-MM-dd HH-mm-ss") + ".mp4"
        root.recordSeconds = 0
        Quickshell.execDetached(["/usr/bin/python3", Quickshell.shellPath("scripts/record.py"), file, JSON.stringify(Object.assign({ quiet: Ilya.Sounds.capture ? 0.5 : 0 }, root.recordWant))])
        recordLook.quick = 24
    }
    function recordCancel(): void { if (root.recordPhase === "counting") root.recordPhase = "idle" }
    function tellRecorder(what: string): void { if (root.recordPid > 0) Quickshell.execDetached(["kill", what, String(root.recordPid)]); recordLook.quick = 12 }
    function pauseRecording(): void { if (root.recordPhase === "on" || root.recordPhase === "paused") root.tellRecorder("-USR1") }
    function stopRecording(): void { if (root.recordPhase === "counting") root.recordCancel(); else if (root.recordPhase !== "saving") root.tellRecorder("-INT") }
    function toggleRecording(): void { if (root.recordPhase !== "idle") root.stopRecording(); else { const o = NiriService.currentOutput || Quickshell.screens[0].name; root.record("screen", o, o, null) } }
    // how loud the computer and the microphone are in the video, also while it records
    property var recordMuted: ({})
    function recordLevel(key: string): real { return Number(root.shots[key === "mic" ? "micLevel" : "soundLevel"] ?? 1) }
    function muteRecording(key: string): void { root.recordMuted = Object.assign({}, root.recordMuted, { [key]: !root.recordMuted[key] }); sayLevels.restart() }
    function turnRecording(key: string, by: real): void {
        Config.setNestedValue(key === "mic" ? "bars.shots.micLevel" : "bars.shots.soundLevel", Math.max(0, Math.min(1, Math.round((root.recordLevel(key) + by) * 20) / 20)))
        if (root.recordMuted[key]) root.recordMuted = Object.assign({}, root.recordMuted, { [key]: false })
    }
    readonly property string levels: root.recordLevel("computer") + " " + root.recordLevel("mic")
    onRecordingChanged: { Ilya.Sounds.recording = recording; if (!recording) { root.recordMuted = ({}); sayLevels.restart() } }
    onLevelsChanged: sayLevels.restart()
    Timer {
        id: sayLevels; interval: 60
        onTriggered: if (root.recording || keeper.running) Quickshell.execDetached(["/usr/bin/python3", Quickshell.shellPath("scripts/record.py"), "--sound",
            JSON.stringify({ computer: root.recordMuted.computer ? 0 : root.recordLevel("computer"), mic: root.recordMuted.mic ? 0 : root.recordLevel("mic") })])
    }
    // what was muted before the shell was restarted
    FileView { id: levelsView; path: root.runDir + "/umbra-record-levels.json"; preload: false; printErrors: false
        onLoaded: { try { const l = JSON.parse(text()); root.recordMuted = { computer: l.computer === 0, mic: l.mic === 0 } } catch (e) {} } }
    // Instant Replay: the last moments of the screen, in memory only. It stops, and forgets them, while the screen is locked and
    // when the shell goes. scripts/record.py says how much it has.
    readonly property bool replay: root.shots.replay ?? false
    readonly property int replayLength: root.shots.replayLength ?? 120
    property int replayHeld: 0
    property bool replaySaving: false
    property string replayWhy: ""
    readonly property bool replayGoes: root.replay && Config.ready && !GlobalStates.screenLocked
    readonly property string replayKey: [replayGoes, root.shots.sound ?? true, root.shots.mic ?? false, root.shots.micName ?? "", root.shots.fps ?? 30, root.shots.quality ?? "good", root.recordDir].join("|")
    onReplayKeyChanged: { if (!replayGoes) keeper.running = false; replaySoon.restart() }
    onReplayLengthChanged: if (keeper.running) keeper.write("length " + replayLength + "\n")
    function toggleReplay(): void { root.replayWhy = ""; Config.setNestedValue("bars.shots.replay", !root.replay) }
    function saveReplay(): void {
        if (keeper.running && root.replayHeld > 0) keeper.write("save\n")
        else Quickshell.execDetached(["notify-send", "-a", "Capture", "--", root.replay ? "Nothing to save yet" : "Instant Replay is off", root.replay ? "It has only just started" : "Alt+Z switches it on"])
    }
    Timer {
        id: replaySoon; interval: 400
        onTriggered: {
            if (keeper.running) { keeper.again = true; keeper.running = false; return }
            if (!root.replayGoes) return
            const o = Quickshell.screens.find(s => s.name === NiriService.currentOutput) ?? Quickshell.screens[0]
            if (!o) return
            keeper.last = ""; root.replayWhy = ""
            keeper.command = ["/usr/bin/python3", Quickshell.shellPath("scripts/record.py"), "--replay", root.recordDir, JSON.stringify({ mode: "screen", target: o.name, output: o.name, length: root.replayLength,
                computer: root.shots.sound ?? true, mic: root.shots.mic ?? false, micName: root.shots.micName ?? "", levels: { computer: root.recordLevel("computer"), mic: root.recordLevel("mic") },
                fps: root.shots.fps ?? 30, quality: root.shots.quality ?? "good" })]
            keeper.running = true
        }
    }
    Process {
        id: keeper
        property bool again: false
        property string last: ""
        stdinEnabled: true
        stdout: SplitParser { onRead: line => { try {
            const s = JSON.parse(line)
            if (s.held !== undefined) root.replayHeld = s.held
            if (s.saving) root.replaySaving = true
            if (s.saved) { root.replaySaving = false; root.recorded(s.saved, s.ok, s.why); Ilya.Sounds.shot("record-stop") }
        } catch (e) {} } }
        stderr: SplitParser { onRead: line => { if (line.trim() !== "") keeper.last = line.trim() } }
        onExited: code => {
            root.replayHeld = 0; root.replaySaving = false
            if (again) { again = false; replaySoon.restart() }
            else if (code !== 0 && root.replayGoes) { root.replayWhy = keeper.last || "It stopped by itself"; Config.setNestedValue("bars.shots.replay", false) }
        }
    }
    // the fastest screen, for the choice of pictures a second
    property int fastest: 60
    Process {
        running: true; command: ["niri", "msg", "-j", "outputs"]
        stdout: StdioCollector { onStreamFinished: { try { root.fastest = Math.round(Math.max(...Object.values(JSON.parse(text)).map(o => o.modes[o.current_mode ?? 0]?.refresh_rate ?? 60000)) / 1000) } catch (e) {} } }
    }
    FileView {
        id: recordFileView
        path: root.recordState; printErrors: false; blockLoading: false
        onLoaded: { try {
            const s = JSON.parse(text())
            root.recordPid = s.pid
            root.recordSeconds = Math.max(0, Math.floor((s.before ?? 0) + (s.since > 0 ? Date.now() / 1000 - s.since : 0)))
            if (!root.recording && root.recordPhase !== "starting") {      // the shell was restarted meanwhile
                root.recordWant = { mode: s.mode, target: s.target, output: s.output, box: s.box ?? null, computer: s.computer, mic: s.mic }
                levelsView.reload()
            } else if (root.recordWant.computer !== s.computer || root.recordWant.mic !== s.mic) root.recordWant = Object.assign({}, root.recordWant, { computer: s.computer, mic: s.mic })     // there is no microphone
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
        onLoaded: { try { const s = JSON.parse(text()); if (s.at > root.lastSeen) { root.lastSeen = s.at; root.recorded(s.file, s.ok, s.why); Ilya.Sounds.shot("record-stop") } } catch (e) {} }
    }
    // a few quick looks after starting or stopping, then twice a second while it runs
    Timer { id: recordLook; property int quick: 2; interval: quick > 0 ? 200 : 500; repeat: true; running: quick > 0 || root.recording; onTriggered: { if (quick > 0) quick--; recordFileView.reload() } }
    function toggleCaffeine(): void { inhibit.running = !inhibit.running }
    function toggleNightLight(): void { Hyprsunset.toggle() }
    function clock(sec: int): string { return Math.floor(sec / 60) + ":" + (sec % 60 < 10 ? "0" : "") + (sec % 60) }

    Process { id: inhibit; command: ["systemd-inhibit", "--what=idle:sleep", "--who=umbra", "--why=caffeine", "sleep", "infinity"] }
}
