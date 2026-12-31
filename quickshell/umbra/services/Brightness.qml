pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// The light of every screen: a laptop's own through brightnessctl, others over their cable (DDC/CI) through ddcutil.
Singleton {
    id: root

    property var wired: []                  // what ddcutil finds: { model, bus }
    readonly property var monitors: lights.instances
    signal brightnessChanged()              // on any of them; not when it is only read
    function getMonitorForScreen(screen: ShellScreen): var { return monitors.find(m => m.screen === screen) ?? null }

    Process {
        id: find
        running: true
        command: ["ddcutil", "detect", "--brief"]
        stdout: StdioCollector {
            onStreamFinished: root.wired = text.split(/\n\s*\n/).filter(b => b.startsWith("Display ")).map(b => ({ model: b.match(/Monitor:\s*[^:]*:([^:\n]*)/)?.[1] ?? "", bus: b.match(/i2c-(\d+)/)?.[1] ?? "" })).filter(d => d.model && d.bus)
        }
    }
    Connections { target: Quickshell; function onScreensChanged(): void { find.running = true } }

    // One write at a time and always the newest: started side by side, an older value could land last.
    Process {
        id: writer
        property var next: null
        function put(cmd: var): void { if (running) next = cmd; else { next = null; command = cmd; running = true } }
        onExited: if (next) Qt.callLater(() => { if (next) put(next) })
    }

    Variants {
        id: lights
        model: Quickshell.screens
        QtObject {
            id: light
            required property ShellScreen modelData
            readonly property ShellScreen screen: modelData
            readonly property string bus: root.wired.find(d => screen.model.includes(d.model))?.bus ?? ""
            property bool ready: false
            property real brightness: 0             // what is asked for
            property bool gliding: false            // LevelKeys moves it frame by frame, no fading on top of that
            property int most: 100

            onBrightnessChanged: if (ready) root.brightnessChanged()

            // Never the panel's own maximum: this one goes dark when it is sent.
            function setBrightness(to: real): void { brightness = Math.max(0, Math.min(0.99, to)) }

            // what the screen gets: it fades there, except over the cable, which is too slow for that
            property real shown: brightness
            Behavior on shown { enabled: light.ready && !light.gliding && light.bus === ""; NumberAnimation { duration: 200; easing.type: Easing.OutQuad } }
            onShownChanged: if (ready) { if (bus) slow.restart(); else send() }
            function send(): void {
                const raw = Math.max(1, Math.floor(shown * most))
                writer.put(bus ? ["ddcutil", "-b", bus, "setvcp", "10", String(raw)] : ["brightnessctl", "--class", "backlight", "--quiet", "set", String(Math.min(raw, Math.floor(most * 0.99)))])
            }
            readonly property Timer slow: Timer { interval: 300; onTriggered: light.send() }

            readonly property Process ask: Process {
                command: light.bus ? ["ddcutil", "-b", light.bus, "getvcp", "10", "--brief"] : ["sh", "-c", "echo VCP 10 C $(brightnessctl --class backlight get) $(brightnessctl --class backlight max)"]
                stdout: StdioCollector {
                    onStreamFinished: {
                        const [now, max] = text.trim().split(/\s+/).slice(3).map(Number)
                        if (!(max > 0)) return
                        light.most = max; light.brightness = now / max; light.ready = true
                    }
                }
            }
            onBusChanged: { ready = false; ask.running = false; ask.running = true }
            Component.onCompleted: ask.running = true
        }
    }

    IpcHandler {
        target: "brightness"
        function step(way: int): void { const m = root.monitors.find(m => m.screen.name === NiriService.currentOutput); m?.setBrightness(m.brightness + way * 0.05) }
        function increment(): void { step(1) }
        function decrement(): void { step(-1) }
    }
}
