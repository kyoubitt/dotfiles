import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam

// Fingerprint unlock, beside the password and independent of it: its own PAM context, one read at a time. It only runs
// when a finger is enrolled (umbra fingerprint). Whatever goes wrong here, the password still works.
Scope {
    id: root

    required property bool active          // locked, for real
    property string listCommand: Quickshell.env("UMBRA_FPRINT_LIST") || "fprintd-list"      // replaced in tests
    property string pamDirectory: Quickshell.env("UMBRA_FPRINT_PAM") || Quickshell.shellPath("modules/lockScreen/pam")
    readonly property int maxMisses: 5     // then only the password, until the next lock

    property bool enrolled: false
    property int misses: 0
    property int faults: 0
    property double startedAt: 0
    // "" (not in use), ready, miss, ok, off (too many misses)
    property string state: ""
    signal accepted()

    onActiveChanged: {
        retry.stop(); missTimer.stop()
        misses = 0; faults = 0; state = ""; enrolled = false
        if (active) { find.running = false; find.running = true }
        else { find.running = false; if (pam.active) pam.abort() }
    }

    Process {
        id: find
        command: [root.listCommand, Quickshell.env("USER") || ""]
        stdout: StdioCollector {
            onStreamFinished: {
                root.enrolled = /^\s*- #\d+:/m.test(text)
                if (root.active && root.enrolled) root.listen()
            }
        }
    }

    function listen(): void {
        if (!root.active || !root.enrolled || pam.active || root.state === "ok" || root.state === "off") return
        root.startedAt = Date.now()
        if (root.state !== "miss") root.state = "ready"
        pam.start()
    }

    PamContext {
        id: pam
        configDirectory: root.pamDirectory
        config: "fingerprint"
        onCompleted: result => {
            if (!root.active) return
            if (result === PamResult.Success) { root.state = "ok"; root.accepted(); return }
            // MaxTries and a refusal after a real read are misses. Everything else is the reader: gone, busy, or asleep.
            if (result === PamResult.MaxTries || (result === PamResult.Failed && Date.now() - root.startedAt > 400)) {
                root.faults = 0
                root.misses += 1
                root.state = root.misses >= root.maxMisses ? "off" : "miss"
                if (root.state === "off") return
                missTimer.restart()
                retry.interval = 300
            } else {
                root.fault()
            }
            retry.restart()
        }
        onError: error => { if (root.active) { root.fault(); retry.restart() } }
    }
    // an absent or failing reader is asked less and less often, and its icon goes away
    function fault(): void {
        root.faults += 1
        root.state = ""
        retry.interval = Math.min(30000, 1000 * Math.pow(2, root.faults - 1))
    }
    Timer { id: retry; onTriggered: root.listen() }
    Timer { id: missTimer; interval: 1600; onTriggered: if (root.state === "miss") root.state = "ready" }

    // The reader forgets what it was doing when the laptop sleeps: a jump in the clock means it just woke up.
    property double lastTick: 0
    Timer {
        interval: 2000; repeat: true; running: root.active; triggeredOnStart: true
        onTriggered: {
            const now = Date.now(), slept = root.lastTick > 0 && now - root.lastTick > 8000
            root.lastTick = now
            if (!slept || !root.enrolled || root.state === "off" || root.state === "ok") return
            root.faults = 0
            if (pam.active) pam.abort()
            retry.interval = 800
            retry.restart()
        }
        onRunningChanged: root.lastTick = 0
    }
}
