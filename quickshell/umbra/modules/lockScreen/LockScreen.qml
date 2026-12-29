pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQml
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.bars

// Native ext-session-lock-v1 lock screen. This IS a real security surface
// (WlSessionLock + PamContext against the "login" PAM service) - not a
// decorative overlay. Per Quickshell's own docs: if this component is
// destroyed or the shell exits while `locked`
// is true, the compositor leaves the screen permanently blanked until a
// fresh client connects - so this must stay a plain, always-instantiated
// child of the shell root, never behind a LazyLoader/conditional that could
// tear it down mid-lock.
Scope {
    id: root

    property bool locked: false
    property int failCount: 0
    // Visual-only preview lock: skips PAM entirely, dismissed by any Enter
    // press or the closePseudoLock IPC call - never wired to real auth, so
    // it can't be used as a bypass for an actual lock.
    property bool pseudoLock: false


    // --- Cava equalizer, one shared process regardless of monitor count ---
    property list<real> visualizerPoints: []
    Process {
        id: cavaProc
        running: root.locked && NowPlaying.isPlaying
        onRunningChanged: { if (!running) root.visualizerPoints = [] }
        command: ["cava", "-p", `${FileUtils.trimFileProtocol(Directories.scriptPath)}/cava/lockscreen_config.txt`]
        stdout: SplitParser {
            onRead: data => {
                root.visualizerPoints = data.split(";").map(p => parseFloat(p.trim())).filter(p => !isNaN(p))
            }
        }
    }

    // --- PAM auth: uses the "login" service (owned by util-linux, not
    // gtklock) so this keeps working regardless of gtklock being installed. ---
    property bool authBusy: false
    // True from the moment a password is handed to PAM until it answers;
    // drives the progress bar. `failed` colours the field after a bad try.
    property bool verifying: false
    property bool failed: false
    // Set by LockSurface when it comes up. If a lock is requested and no
    // surface appears, the watchdog below releases the lock rather than leave
    // the screen blank with nothing to type a password into.
    property bool surfaceShown: false
    readonly property bool canType: pam.active || pam.responseRequired
    // A password typed while PAM was still busy (answering the last attempt
    // or restarting) is held here and sent as soon as PAM asks for it.
    property string pendingPassword: ""
    // True for the short fade-out after a correct password, before the lock drops.
    property bool unlocking: false
    property double _submitAt: 0

    PamContext {
        id: pam
        config: "login"

        onPamMessage: {
            console.log(`[LockScreen] pam message="${pam.message}" error=${pam.messageIsError} responseRequired=${pam.responseRequired} responseVisible=${pam.responseVisible}`)
        }

        onResponseRequiredChanged: {
            if (pam.responseRequired && root.pendingPassword.length > 0) {
                const queued = root.pendingPassword
                root.pendingPassword = ""
                root.verifying = true
                root._submitAt = Date.now()
                console.log("[LockScreen] sending queued password")
                pam.respond(queued)
            }
        }

        onCompleted: result => {
            root.authBusy = false
            console.log(`[LockScreen] pam completed in ${Date.now() - root._submitAt}ms: ${PamResult.toString(result)}`)
            if (result === PamResult.Success) {
                root.accept()
            } else {
                if (root.unlocking) return          // a finger was faster
                root.failCount += 1
                const queued = root.pendingPassword.length > 0
                root.verifying = queued
                root.failed = !queued
                if (!queued) shakeRequested()
                retryTimer.start()
            }
        }

        onError: error => {
            root.authBusy = false
            root.verifying = false
            console.log(`[LockScreen] pam error: ${PamError.toString(error)}`)
            retryTimer.start()
        }
    }

    // ---- how the desktop gives way. A picture of it is taken first, into the login session's own memory folder, and
    // deleted as soon as it is on the screen. The lock never waits longer than 0.2 s for it.
    readonly property var effects: BarStyle.motion === "off" ? [] : (Config.options?.bars?.lock?.effects ?? [])
    property string effect: "wave"
    property var pictures: ({})
    property bool asked: false
    readonly property string folder: Quickshell.env("XDG_RUNTIME_DIR") ?? ""
    function file(name: string): string { return root.folder + "/umbra-lock-" + name + ".ppm" }
    function ask(): void {
        if (root.locked || root.asked) return
        if (root.effects.length === 0 || root.folder === "") { root.now(); return }
        root.effect = root.effects[Math.floor(Math.random() * root.effects.length)]
        root.asked = true
        limit.restart()
        for (let i = 0; i < cameras.count; i++) cameras.objectAt(i).running = true
    }
    function now(): void {
        limit.stop()
        root.asked = false
        root.locked = true
    }
    function used(name: string): void { if (root.pictures[name]) Quickshell.execDetached(["rm", "-f", root.file(name)]) }
    function clear(): void {
        root.pictures = ({})
        Quickshell.execDetached(["rm", "-f"].concat(Quickshell.screens.map(s => root.file(s.name))))
    }
    Timer { id: limit; interval: 200; onTriggered: root.now() }
    Timer { id: sweep; interval: 3000; onTriggered: root.clear() }
    Component.onCompleted: root.clear()        // one left by a crash
    Instantiator {
        id: cameras
        model: Quickshell.screens
        delegate: Process {
            required property var modelData
            command: ["grim", "-t", "ppm", "-o", modelData.name, root.file(modelData.name)]
            onExited: code => {
                if (code !== 0 || !root.asked) { if (!root.pictures[modelData.name]) Quickshell.execDetached(["rm", "-f", root.file(modelData.name)]); return }
                const p = Object.assign({}, root.pictures); p[modelData.name] = "file://" + root.file(modelData.name); root.pictures = p
                if (Object.keys(p).length >= cameras.count) root.now()
            }
        }
    }

    property int leaving: 260          // ms from the right password to the desktop; a finger gets time for its sparks
    readonly property int misses: finger.misses
    readonly property int maxMisses: finger.maxMisses

    // The right password or the right finger: a short fade-out, then the lock drops.
    function accept(ms = 260): void {
        if (!root.locked || root.unlocking) return
        root.verifying = false
        root.pendingPassword = ""
        root.failCount = 0
        root.failed = false
        root.leaving = ms
        root.unlocking = true
        unlockTimer.start()
    }

    readonly property string fingerprint: finger.state
    FingerprintAuth {
        id: finger
        active: root.locked && !root.pseudoLock
        onAccepted: { console.log("[LockScreen] fingerprint accepted"); root.accept(420) }
    }

    // sleep, restart and shut down from the lock screen (held down first, see LockPower)
    function power(kind: string): void {
        if (!root.locked || root.unlocking) return
        const verb = ({ sleep: "suspend", restart: "reboot", off: "poweroff" })[kind]
        if (verb) Quickshell.execDetached(["systemctl", verb])
    }

    signal shakeRequested()

    Timer {
        interval: 2500
        running: root.locked && !root.surfaceShown
        onTriggered: {
            console.warn("[LockScreen] no lock surface appeared, releasing the lock")
            root.locked = false
            Quickshell.execDetached(["/usr/bin/notify-send", "-u", "critical", "Lock screen failed to load", "Unlocked for safety."])
        }
    }
    signal refocusRequested()

    // niri can drop keyboard focus from the lock surface after resume; poke
    // the password field back into focus while locked.
    Timer {
        interval: 2000
        repeat: true
        running: root.locked
        onTriggered: root.refocusRequested()
    }

    Timer {
        id: unlockTimer
        interval: root.leaving
        onTriggered: root.locked = false
    }

    Timer {
        id: retryTimer
        interval: 100
        onTriggered: {
            if (root.locked && !pam.active) {
                root.authBusy = true
                pam.start()
            }
        }
    }

    onLockedChanged: {
        GlobalStates.screenLocked = locked
        if (locked) {
            sweep.restart()
            failCount = 0
            failed = false
            verifying = false
            unlocking = false
            pendingPassword = ""
            if (!pseudoLock) {
                authBusy = true
                pam.start()
            }
        } else {
            surfaceShown = false
            unlocking = false
            pendingPassword = ""
            unlockTimer.stop()
            if (pam.active) pam.abort()
            pseudoLock = false
            root.clear()
        }
    }

    function submitPassword(text) {
        if (root.pseudoLock) {
            root.accept()
            return
        }
        if (text.length === 0) return
        if (pam.responseRequired) {
            root.verifying = true
            root._submitAt = Date.now()
            pam.respond(text)
        } else if (pam.active || retryTimer.running || root.verifying) {
            // PAM is busy: hold the password and send it when it asks.
            root.pendingPassword = text
            root.verifying = true
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: root.locked

        WlSessionLockSurface {
            id: surface
            color: "transparent"

            LockSurface {
                anchors.fill: parent
                lock: root
                screenName: surface.screen?.name ?? ""
            }
        }
    }

    // There is intentionally no unauthenticated `unlock` here: the only way
    // out of a real lock is the password box (or a TTY switch + qs kill as
    // a last resort). `closePseudoLock` only ever affects the fake preview
    // lock and is a no-op during a real one.
    IpcHandler {
        target: "lockScreen"
        function lock(): void { root.ask() }
        function lockNow(): void { if (!root.locked) root.now() }       // before sleep: no effect
        function pseudoLock(): void { if (root.locked || root.asked) return; root.pseudoLock = true; root.ask() }
        function closePseudoLock(): void { if (root.pseudoLock && root.locked) root.accept() }
        function status(): string { return root.locked ? (root.pseudoLock ? "pseudo-locked" : "locked") : "unlocked" }
    }
}
