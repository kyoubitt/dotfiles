pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// What happens when nobody is there: the screen goes dark, the lock comes, the computer sleeps. swayidle keeps the time.
Singleton {
    id: root

    readonly property var options: Config.options?.idle ?? null
    readonly property bool inhibit: Persistent.states.idle.inhibit
    function toggleInhibit(on = null): void { Persistent.states.idle.inhibit = on ?? !inhibit }

    readonly property var command: {
        const { screenOffTimeout: dark, lockTimeout: lock, suspendTimeout: sleep, lockBeforeSleep: first } = options ?? {}
        const locks = "qs ipc --pid " + Quickshell.processId + " call lockScreen lock", list = []
        if (dark > 0) list.push("timeout", dark, "niri msg action power-off-monitors", "resume", "niri msg action power-on-monitors")
        // locked before it sleeps, whatever the lock's own time says
        const at = sleep > 0 && first ? Math.min(lock > 0 ? lock : Infinity, Math.max(1, sleep - 5)) : lock
        if (at > 0) list.push("timeout", at, locks)
        if (sleep > 0) list.push("timeout", sleep, "systemctl suspend -i")
        if (first) list.push("before-sleep", locks + "Now")
        // Our own child, so that only this one is ever stopped: another session has its own. It goes when the shell goes,
        // also when that crashes.
        return ["setpriv", "--pdeathsig", "TERM", "swayidle", "-w", ...list.map(String)]
    }
    readonly property bool wanted: Config.ready && Persistent.ready && !inhibit
    onCommandChanged: again.restart()
    onWantedChanged: again.restart()
    // several settings may change at once
    Timer { id: again; interval: 200; onTriggered: { watcher.running = false; watcher.command = root.command; watcher.running = root.wanted } }
    Process { id: watcher }
}
