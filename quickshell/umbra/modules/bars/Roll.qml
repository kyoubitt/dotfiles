import QtQuick
import qs.services

// Scrolling a level: volume, brightness, one app's volume. It keeps its own place while you scroll, so nothing is lost
// to a service that answers a moment later. A mouse notch is `by`; a touchpad moves it as far as the fingers go, and
// fingers up is always louder. In a panel that is being scrolled it stays out of the way until that has stopped.
QtObject {
    id: root
    property real value: 0                 // what the service says
    property real from: 0
    property real to: 1
    property real by: 0.02
    property bool on: false
    property real target: 0
    readonly property real shown: on ? target : value
    signal moved(real v)

    property real sent: -1
    property Timer rest: Timer { interval: 450; onTriggered: root.on = false }

    function add(notches: real): void {
        if (!on) { target = value; sent = value; on = true }
        target = Math.max(from, Math.min(to, target + notches * by))
        rest.restart()
        const whole = Math.round(target * 100) / 100
        if (whole !== sent) { sent = whole; moved(whole) }
    }
    function wheel(w: var): void {
        const y = w.angleDelta.y
        if (y === 0 || Math.abs(w.angleDelta.x) > Math.abs(y)) return
        if (!on && Date.now() - BarState.scrolledAt < 350) { BarState.scrolledAt = Date.now(); w.accepted = false; return }
        // a notch is a whole 120 with no distance, or (virtual and remote mice) with one that does not fit it
        const notch = w.pixelDelta.y === 0 || (y % 120 === 0 && Math.abs(y) !== 12 * Math.abs(w.pixelDelta.y))
        add(y / 120 * (!notch && BarState.naturalScroll ? -1 : 1))
    }
}
