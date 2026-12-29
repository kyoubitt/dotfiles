pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// niri's keyboard shortcuts as the config has them, and a safe way to change one (scripts/niri-binds.py backs the
// file up, asks niri to validate it and rolls back if niri refuses).
Singleton {
    id: root

    property var list: []
    property string message: ""
    readonly property string script: Quickshell.shellPath("scripts/niri-binds.py")

    function reload(): void { if (!listProc.running) listProc.running = true }
    function rebind(oldKey: string, newKey: string): void {
        if (rebindProc.running || newKey.trim().length === 0) return
        rebindProc.command = ["python3", "-I", root.script, "rebind", oldKey, newKey.trim()]
        rebindProc.running = true
    }
    readonly property var plain: ({ volume_mute: "Sound off and on", mic_mute: "Microphone off and on", next_track: "Next song", prev_track: "Previous song", play_pause: "Play and pause", volume_up: "Volume up", volume_down: "Volume down", brightness_up: "Brighter screen", brightness_down: "Darker screen" })
    // The keys as they are written on a keyboard.
    function keysOf(key: string): var { return key.split("+").map(k => k === "Mod" ? "Super" : k.replace(/^XF86(Audio|Mon)?/, "").replace(/([a-z])([A-Z])/g, "$1 $2").replace(/_/g, " ")) }
    // A readable name for a shortcut: its own title, else what the command does.
    function nameOf(b: var): string {
        if (b.title) return b.title
        const a = b.action
        const m = a.match(/^spawn(?:-sh)?\s+"(.*)"$/)
        if (m) {
            // a script goes by what it is asked to do ("media-control.sh volume_up"), or by its own name
            const s = m[1].replace(/^qs -c umbra ipc call\s+/, "").replace(/.*\//, "").trim(), c = plain[s.split(/\s+/).pop()] ?? s.replace(/^\S+\.sh\s+/, "").replace(/\.sh$/, "").replace(/[_-]/g, " ")
            return c.charAt(0).toUpperCase() + c.slice(1)
        }
        const t = a.replace(/-/g, " ")
        return t.charAt(0).toUpperCase() + t.slice(1)
    }

    Process {
        id: listProc
        command: ["python3", "-I", root.script, "list"]
        stdout: StdioCollector { onStreamFinished: { try { root.list = JSON.parse(text) } catch (e) {} } }
    }
    Process {
        id: rebindProc
        stdout: StdioCollector { onStreamFinished: { root.message = text.trim() === "ok" ? "Changed" : text.trim(); root.reload() } }
    }
}
