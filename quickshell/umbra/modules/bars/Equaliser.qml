pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.modules.common

// The equaliser: ten bands, balance, mono and channel swap, kept in the settings and heard while they are being moved.
// The sound itself is made by `umbra-eq`, which runs on its own, so the music does not stop when the shell restarts.
Singleton {
    id: root

    readonly property var freqs: [31, 63, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    readonly property int reach: 12                     // dB up and down
    readonly property var presets: [
        { t: "Flat", b: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0] }, { t: "Bass", b: [5, 7, 5, 2, 1, 0, 0, 0, 1, 2] },
        { t: "Treble", b: [-2, -1, 0, 1, 2, 3, 4, 5, 6, 6] }, { t: "Vocal", b: [-2, -1, 1, 3, 5, 5, 4, 2, 1, 0] },
        { t: "Pop", b: [2, 4, 2, 0, 1, 2, 4, 2, 1, 2] }, { t: "Rock", b: [5, 4, 2, -1, -2, -1, 2, 4, 5, 6] },
        { t: "Jazz", b: [3, 3, 1, 1, 1, 1, 2, 1, 2, 3] }, { t: "Classic", b: [0, 1, 2, 2, 2, 2, 1, 2, 3, 4] }
    ]
    readonly property var kept: Config.options?.bars?.eq
    readonly property bool on: kept?.on ?? false
    readonly property int balance: Math.max(-100, Math.min(100, kept?.balance ?? 0))
    readonly property bool mono: kept?.mono ?? false
    readonly property bool swap: kept?.swap ?? false
    property var held: null                             // the bands while a finger is on them
    readonly property var bands: held ?? freqs.map((_, i) => Math.max(-reach, Math.min(reach, Number(kept?.bands?.[i] ?? 0) || 0)))
    readonly property string preset: presets.find(p => p.b.every((v, i) => v === bands[i]))?.t ?? ""
    property bool failed: false

    function set(key: string, v: var): void { Config.setNestedValue("bars.eq." + key, v) }
    // touching a band while it is off switches it on: nobody drags a curve in order not to hear it
    function move(i: int, v: real): void {
        const b = [...bands]; b[i] = Math.round(Math.max(-reach, Math.min(reach, v)) * 2) / 2; held = b
        if (!on) set("on", true)
    }
    function keep(): void { if (held) { set("bands", held); held = null } }
    function use(b: var): void { held = null; set("bands", [...b]); if (!on) set("on", true) }

    // how much louder the loudest note gets, so everything can come down by that much and nothing crackles
    function peak(b: var): real {
        let top = 0
        for (let f = 25; f < 20000; f *= 1.12) {
            let db = 0
            for (let i = 0; i < 10; i++) if (b[i] !== 0) {
                const A = Math.pow(10, b[i] / 40), w = 2 * Math.PI * freqs[i] / 48000, al = Math.sin(w) / 2, c = Math.cos(w), z = 2 * Math.PI * f / 48000
                const size = (a) => { const re = (1 + a) - 2 * c * Math.cos(z) + (1 - a) * Math.cos(2 * z), im = 2 * c * Math.sin(z) - (1 - a) * Math.sin(2 * z); return re * re + im * im }
                db += 10 * Math.log10(size(al * A) / size(al / A))
            }
            top = Math.max(top, db)
        }
        return top
    }

    readonly property string wanted: !on ? "" : [Math.pow(10, -peak(bands) / 20).toFixed(4), ...bands.map(v => v.toFixed(1)),
        Math.min(1, 1 - balance / 100).toFixed(2), Math.min(1, 1 + balance / 100).toFixed(2), mono ? 1 : 0, swap ? 1 : 0].join(" ")
    readonly property string tool: Quickshell.shellPath("modules/bars/umbra-eq")
    property string told: "?"
    onWantedChanged: soon.start()
    Component.onCompleted: soon.start()
    // another output, or a sound server that came back: make sure the filter is still there
    readonly property string sink: Pipewire.defaultAudioSink?.name ?? ""
    onSinkChanged: if (on && sink !== "") { told = "?"; soon.start() }

    Timer { id: soon; interval: 30; onTriggered: root.tell() }
    function tell(): void {
        if (!Config.ready || engine.running || wanted === told) return
        const start = told === "?" || told === ""
        told = wanted
        engine.command = wanted === "" ? [tool, "stop"] : ["sh", "-c", (start ? '"$0" start && ' : "") + '"$0" set "$@"', tool, ...wanted.split(" ")]
        engine.running = true
    }
    Connections { target: Config; function onReadyChanged(): void { soon.start() } }
    Process {
        id: engine
        onExited: code => { root.failed = code !== 0; if (code !== 0) root.told = root.wanted; if (root.told !== root.wanted) soon.start() }
    }
}
