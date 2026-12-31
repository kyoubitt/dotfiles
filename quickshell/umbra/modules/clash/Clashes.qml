import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.services

// At every start, a look for programs that do the shell's own work.
Scope {
    id: root
    property var clashes: []            // { programs, why, key }: running, and nobody has said yet what to do about them

    readonly property var known: [
        { programs: ["kded6"], why: "It takes the tray's icons away from the bar", key: "autoKillTrays" },
        { programs: ["mako", "dunst"], why: "They show the messages in the shell's place", key: "autoKillNotificationDaemons" }
    ]
    function end(programs: var): void { Quickshell.execDetached(["killall", "-q", ...programs]) }
    Process {
        id: look
        command: ["ps", "-u", Quickshell.env("USER") ?? "", "-o", "comm="]
        stdout: StdioCollector {
            onStreamFinished: {
                const names = text.split("\n").map(s => s.trim()), found = root.known.filter(k => k.programs.some(p => names.includes(p)))
                const settled = k => Config.options?.conflictKiller?.[k.key] ?? false
                found.filter(settled).forEach(k => root.end(k.programs))
                root.clashes = found.filter(k => !settled(k))
            }
        }
    }
    LazyLoader {
        active: root.clashes.length > 0
        Clash {
            clashes: root.clashes
            onAnswered: (clash, end, always) => {
                if (end) root.end(clash.programs)
                if (always) Config.setNestedValue("conflictKiller." + clash.key, true)
                root.clashes = root.clashes.filter(c => c !== clash)
            }
            onLeft: root.clashes = []
        }
    }
    Component.onCompleted: look.running = true
}
