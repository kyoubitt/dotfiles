pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs

// The fingerprint reader, for the Settings page: which fingers are saved, saving a new one, testing and removing. It drives
// fprintd's own commands, so the system asks for your password when it wants it. The lock screen reads the finger by itself
// (modules/lockScreen/FingerprintAuth.qml).
Singleton {
    id: root

    readonly property string user: Quickshell.env("USER") || ""
    // "" (not looked yet), none (no reader), missing (fprintd not installed), ready
    property string reader: ""
    property string readerName: ""
    property var fingers: []
    property int stages: 9

    // idle, touch (saving), test, done, failed
    property string phase: "idle"
    property string finger: ""
    property int passed: 0
    property string message: ""
    property bool warn: false             // the last touch was not good
    property bool stopping: false
    readonly property bool busy: phase === "touch" || phase === "test"

    // in the order they are offered: the ones people use first
    readonly property var all: ["right-index-finger", "right-thumb", "right-middle-finger", "right-ring-finger", "right-little-finger",
                                "left-index-finger", "left-thumb", "left-middle-finger", "left-ring-finger", "left-little-finger"]
    function label(f: string): string { const t = f.replace(/-/g, " "); return t.charAt(0).toUpperCase() + t.slice(1) }

    function refresh(): void { if (!lister.running) lister.running = true }

    function enroll(f: string): void {
        if (root.busy || root.reader !== "ready") return
        root.finger = f; root.passed = 0; root.warn = false; root.stopping = false
        root.message = "Touch the reader with your " + f.replace(/-/g, " ")
        root.phase = "touch"
        enroller.command = ["fprintd-enroll", "-f", f, root.user]
        enroller.running = true
    }
    function test(f: string): void {
        if (root.busy) return
        root.finger = f; root.warn = false; root.stopping = false; root.answered = false
        root.message = "One more touch, to test it"
        root.phase = "test"
        verifier.command = ["fprintd-verify", "-f", f, root.user]
        verifier.running = true
    }
    function remove(f: string): void {
        if (root.busy || remover.running) return
        root.cancel()   // what the page said about it is over
        remover.command = ["fprintd-delete", root.user, "-f", f]
        remover.running = true
    }
    // the reader is let go as soon as the command ends
    function cancel(): void {
        root.stopping = true
        enroller.running = false; verifier.running = false
        root.phase = "idle"; root.message = ""; root.warn = false; root.passed = 0
    }
    function fail(text: string): void { root.phase = "failed"; root.message = text; root.warn = true }

    // the lock screen needs the reader for itself
    Connections { target: GlobalStates; function onScreenLockedChanged() { if (GlobalStates.screenLocked && root.busy) root.cancel() } }

    Process {
        id: lister
        command: ["sh", "-c", "command -v fprintd-list >/dev/null || { echo MISSING; exit; }; LC_ALL=C fprintd-list \"$1\" 2>&1; d=$(busctl --system call net.reactivated.Fprint /net/reactivated/Fprint/Manager net.reactivated.Fprint.Manager GetDefaultDevice 2>/dev/null | cut -d'\"' -f2); [ -n \"$d\" ] && echo \"STAGES $(busctl --system get-property net.reactivated.Fprint \"$d\" net.reactivated.Fprint.Device num-enroll-stages 2>/dev/null)\"", "sh", root.user]
        stdout: StdioCollector {
            onStreamFinished: {
                if (/^MISSING/m.test(text)) { root.reader = "missing"; root.fingers = []; return }
                root.fingers = text.split("\n").map(l => /^\s*- #\d+: (\S+)/.exec(l)?.[1]).filter(f => f)
                root.readerName = (/ (?:on|for) (.+?)(?: \(\w+\))?[.:]?\s*$/m.exec(text.split("\n").filter(l => /^(Fingerprints|User)/.test(l)).join("\n")) ?? [])[1] ?? ""
                const st = /^STAGES i (\d+)/m.exec(text)
                if (st && Number(st[1]) > 0) root.stages = Number(st[1])
                root.reader = /found [1-9]\d* devices/.test(text) ? "ready" : "none"
            }
        }
    }

    Process {
        id: enroller
        property string trouble: ""
        onStarted: trouble = ""
        stdout: SplitParser { onRead: line => root.enrollLine(line) }
        stderr: SplitParser { onRead: line => { enroller.trouble += line + "\n" } }
        onExited: code => {
            if (root.stopping || root.phase !== "touch") return
            const t = enroller.trouble
            if (/PermissionDenied|not authorized/i.test(t)) root.fail("That needs your password. Try again and type it when asked.")
            else if (/AlreadyInUse|already claimed/i.test(t)) root.fail("Something else is using the reader. Try again in a moment.")
            else root.fail("The reader stopped. Try again.")
        }
    }
    function enrollLine(line: string): void {
        const r = /Enroll result: (\S+)/.exec(line)?.[1]
        if (!r || root.phase !== "touch") return
        root.warn = r !== "enroll-stage-passed" && r !== "enroll-completed"
        if (r === "enroll-stage-passed") { root.passed = Math.min(root.stages - 1, root.passed + 1); root.message = root.passed > root.stages / 2 ? "Now the edges of the finger" : "Lift, and touch again" }
        else if (r === "enroll-completed") { root.passed = root.stages; root.phase = "saved"; root.refresh(); Qt.callLater(testSoon.restart) }
        else if (r === "enroll-swipe-too-short") root.message = "Too short. Rest your finger a little longer"
        else if (r === "enroll-finger-not-centered") root.message = "Move your finger to the middle of the reader"
        else if (r === "enroll-remove-and-retry") root.message = "Lift your finger, then touch again"
        else if (r === "enroll-retry-scan") root.message = "That one was not clear. Touch again"
        else if (r === "enroll-duplicate") root.fail("This finger is already saved.")
        else if (r === "enroll-data-full") root.fail("The reader is full. Remove a finger first.")
        else if (r === "enroll-disconnected") root.fail("The reader was disconnected.")
        else root.fail("The reader could not save this finger. Try again.")
    }
    Timer { id: testSoon; interval: 700; onTriggered: if (root.phase === "saved") root.test(root.finger) }

    property bool answered: false
    Process {
        id: verifier
        stdout: SplitParser {
            onRead: line => {
                const r = /Verify result: (\S+)/.exec(line)?.[1]
                if (!r || root.phase !== "test") return
                if (r === "verify-match") { root.answered = true; root.phase = "done"; root.warn = false; root.message = "It works. Your finger unlocks the lock screen from now on" }
                else if (r === "verify-no-match") { root.answered = true; root.fail("Saved, but that touch did not match. Test it again.") }
                else { root.warn = true; root.message = "That one was not clear. Touch again" }
            }
        }
        onExited: if (!root.stopping && !root.answered && root.phase === "test") root.fail("Saved, but the test did not finish. Test it again.")
    }
    Process { id: remover; onExited: root.refresh() }
}
