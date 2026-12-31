pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// The volume and brightness keys. A press moves the level by 5 %. While a key is held its repeats only push the goal along
// in small steps, and the level glides after it frame by frame, so the sound, the light and the pill all move as one.
// scripts/media-control.sh calls it; without the shell that script does the work itself.
Singleton {
    id: root

    property string kind: ""                // what is moving: volume, brightness or nothing
    property real value: 0                  // where it is right now
    property real goal: 0
    property int way: 0
    property real pressed: 0                // when the last press came
    signal moved()

    readonly property var sink: Audio.sink?.audio ?? null
    readonly property var light: Brightness.monitors.find(m => m.screen.name === NiriService.currentOutput) ?? Brightness.monitors[0] ?? null
    readonly property real loudest: (Config.options?.audio?.protection?.enable ?? false) ? Math.min(1, (Config.options?.audio?.protection?.maxAllowed ?? 100) / 100) : 1

    function press(what: string, dir: int): bool {
        if (what === "volume" ? !root.sink : !root.light?.ready) return false
        const now = Date.now(), held = root.kind === what && root.way === dir && now - root.pressed < 130
        root.pressed = now
        if (root.kind !== what) {
            root.finish()
            root.value = root.goal = what === "volume" ? root.sink.volume : root.light.brightness
            root.kind = what
        }
        root.way = dir
        if (what === "volume" && dir > 0 && root.sink.muted) root.sink.muted = false
        root.goal = Math.max(what === "volume" ? 0 : 0.01, Math.min(what === "volume" ? root.loudest : 0.99, root.goal + dir * (held ? 0.016 : 0.05)))
        rest.stop(); glide.running = true
        root.moved()
        return true
    }
    function write(): void {
        if (root.kind === "volume" && root.sink) root.sink.volume = root.value
        else if (root.kind === "brightness" && root.light) { root.light.gliding = true; root.light.setBrightness(root.value) }
    }
    function finish(): void {
        glide.running = false; rest.stop()
        if (root.kind === "") return
        root.value = root.goal; root.write()
        if (root.light) root.light.gliding = false
        root.kind = ""
    }

    FrameAnimation {
        id: glide
        running: false
        onTriggered: {
            root.value += (root.goal - root.value) * (1 - Math.exp(-Math.min(0.05, frameTime) / 0.07))
            if (Math.abs(root.goal - root.value) < 0.001) { root.value = root.goal; running = false; rest.restart() }
            root.write(); root.moved()
        }
    }
    // the sound server answers a little later; until then its older answers are not worth showing
    Timer { id: rest; interval: 200; onTriggered: root.finish() }

    IpcHandler {
        target: "keys"
        function volume(dir: int): string { return root.press("volume", dir < 0 ? -1 : 1) ? "ok" : "no" }
        function brightness(dir: int): string { return root.press("brightness", dir < 0 ? -1 : 1) ? "ok" : "no" }
    }
}
