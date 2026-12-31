pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.modules.common

// The speakers and the microphone in use. With the hearing protection (audio.protection) the volume has a ceiling, and a
// sudden leap, which is always a program's doing, is taken back; the shell itself walks up in steps small enough to pass.
Singleton {
    id: root

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource
    readonly property real value: sink?.audio?.volume ?? 0
    PwObjectTracker { objects: [root.sink, root.source] }
    // microphones to choose from, not the programs that record
    readonly property var inputDevices: Pipewire.nodes.values.filter(n => n.audio && !n.isSink && !n.isStream)

    readonly property var guard: Config.options?.audio?.protection ?? null
    readonly property bool guarded: guard?.enable ?? false
    readonly property real ceiling: guarded ? Math.min(2, guard.maxAllowed / 100) : 2
    readonly property real leap: (guard?.maxAllowedIncrease ?? 10) / 100

    function toggleMute(): void { if (sink?.audio) sink.audio.muted = !sink.audio.muted }
    function toggleMicMute(): void { if (source?.audio) source.audio.muted = !source.audio.muted }
    function setSinkVolume(to: real): void {
        if (!sink?.audio) return
        walk.goal = Math.max(0, Math.min(ceiling, to))
        walk.start(); walk.step()
    }
    Timer {
        id: walk
        property real goal: 0
        interval: 16; repeat: true
        onTriggered: step()
        function step(): void {
            const audio = root.sink?.audio
            if (!audio) return stop()
            const most = root.guarded ? Math.max(0.005, root.leap * 0.9) : 2
            const near = Math.abs(goal - audio.volume) <= most
            audio.volume = near ? goal : audio.volume + Math.sign(goal - audio.volume) * most
            if (near) stop()
        }
    }

    // ---- the guard
    property real was: -1                       // the last volume that was fine; -1 while there is none to compare with
    property var whose: null
    onCeilingChanged: hold()
    onValueChanged: hold()
    function hold(): void {
        if (!guarded || !sink?.audio) { was = -1; return }
        // another pair of speakers has its own volume, and PipeWire has none at all for a moment after the computer woke up
        if (isNaN(value) || whose !== sink) { whose = sink; was = -1 }
        if (isNaN(value)) return
        const fine = value > ceiling + 0.0005 ? ceiling : was > 0.005 && value - was > leap + 0.0005 ? was : value      // out of silence any rise is fine
        was = fine
        if (fine !== value) sink.audio.volume = fine
    }

    // ---- sounds of the desktop's own theme
    function playSystemSound(name: string): void {
        Quickshell.execDetached(["sh", "-c", 'for f in "$1".oga "$1".ogg; do [ -f "$f" ] && exec pw-play "$f"; done', "sh", `/usr/share/sounds/${Config.options?.sounds?.theme || "freedesktop"}/stereo/${name}`])
    }

    readonly property real nudge: value < 0.1 ? 0.01 : guarded ? Math.max(0.005, leap) : 0.02
    IpcHandler {
        target: "audio"
        function volumeUp(): void { root.setSinkVolume(root.value + root.nudge) }
        function volumeDown(): void { root.setSinkVolume(root.value - root.nudge) }
        function mute(): void { root.toggleMute() }
        function micMute(): void { root.toggleMicMute() }
    }
}
