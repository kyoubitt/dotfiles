pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Caps Lock, as its light says: there is no event for it, so the light is read four times a second. Keyboards that come
// and go are looked for now and then. Result: BarState.capsOn.
Singleton {
    id: root
    property var lights: []
    property var lit: ({})
    property bool was: false
    signal turned(bool on)
    function look(): void {}                         // naming it is enough to start it

    Process {
        id: find
        running: true
        command: ["sh", "-c", "ls -d /sys/class/leds/*::capslock/brightness 2>/dev/null; true"]
        stdout: StdioCollector { onStreamFinished: { const l = text.trim().split("\n").filter(x => x); if (l.join() !== root.lights.join()) { root.lit = {}; root.lights = l } } }
    }
    Timer { interval: 20000; running: true; repeat: true; onTriggered: find.running = true }
    function put(path: string, on: bool): void {
        const first = Object.keys(lit).length === 0
        lit[path] = on
        const now = Object.values(lit).includes(true)
        if (now === was) return
        was = now
        BarState.capsOn = now
        if (!first) turned(now)
    }
    Instantiator {
        model: root.lights
        delegate: FileView {
            id: light
            required property string modelData
            path: modelData
            printErrors: false
            onLoaded: root.put(modelData, parseInt(text()) > 0)
            property Timer tick: Timer { interval: 250; running: true; repeat: true; onTriggered: light.reload() }
        }
    }
}
