pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.services

// The shell's sounds, by name. Those in `borrowed` are ilyamiro's (serpantinum, AGPL-3.0), each with its loudness; the rest
// are Umbra's own, made by scripts/sounds/make.py. Which of them are heard and how loud is in Settings > Sounds (bars.sounds).
Singleton {
    id: root
    readonly property var options: Config.options?.bars?.sounds ?? null
    readonly property real volume: (options?.enable ?? true) ? Math.max(0, Math.min(1, options?.volume ?? 0.5)) : 0
    readonly property bool capture: volume > 0 && (options?.capture ?? true)
    readonly property var borrowed: ({ open: 1, close: 1, message: 0.9, press: 1, toggle: 1, step: 1, key: 1, preset: 0.75, level: 0.5, connect: 1, disconnect: 1, on: 1, off: 1, charge: 0.6, done: 1 })
    property bool recording: false          // BarTools says so: a click would be in the video

    // A fast run of clicks doesn't pile up: 35 ms between any two sounds, 120 between two of the same.
    property double last: 0
    property var lastOf: ({})
    function command(name: string): var {
        return ["pw-play", "-P", '{"application.id":"umbra-sfx","application.name":"umbra-sfx","media.role":"event"}', "--volume=" + (borrowed[name] ?? 0.9) * volume, Quickshell.shellPath("assets/sounds/" + (borrowed[name] ? "shell/" : "") + name + ".wav")]
    }
    function play(name: string): void {
        const now = Date.now()
        if (volume === 0 || now - last < 35 || now - (lastOf[name] ?? 0) < 120) return
        last = lastOf[name] = now
        Quickshell.execDetached(command(name))
    }

    // the three groups with a switch of their own
    function tap(name: string): void { if ((options?.taps ?? true) && !recording && !GameMode.active) play(name) }     // press, toggle, step, preset, connect, disconnect, on, off
    function power(name: string): void { if (options?.power ?? true) play(name) }                                       // lock, unlock, wrong, done
    function shot(name: string): void { if (capture) play(name) }                                      // shutter, tick, record-start, record-stop

    // for as long as a button is held
    function charge(): void { chargeEnd(); if (volume > 0 && (options?.power ?? true)) held.running = true }
    function chargeEnd(): void { held.running = false }
    Process { id: held; command: root.command("charge") }

    Connections { target: GlobalStates; function onScreenLockedChanged(): void { root.power(GlobalStates.screenLocked ? "lock" : "unlock") } }
    Connections { target: Notifications; function onNotify(): void { if (!Notifications.hushed) root.play("message") } }
    property real level: Audio.sink?.audio?.volume ?? -1
    property real levelWas: -1
    onLevelChanged: { if (levelWas >= 0 && level >= 0 && Math.abs(level - levelWas) > 0.004) play("level"); levelWas = level }
}
