import QtQuick
import qs.services.deferred

// What is playing, as sixteen notes for the shaders: quick to rise, slow to fall, and one step per frame of sound, so
// nothing is drawn while it is quiet. Listens to the shared cava process while `live`, or to `feed` if there is one.
QtObject {
    id: root
    property bool live: false
    property var feed: null                 // the lock screen has its own
    property real ceiling: 100
    property int parts: 16                  // fewer for something small: broad, calm shapes
    property var notes: new Array(16).fill(0)
    property real time: 0
    property real loud: 0
    readonly property vector4d a: Qt.vector4d(notes[0], notes[1], notes[2], notes[3])
    readonly property vector4d b: Qt.vector4d(notes[4], notes[5], notes[6], notes[7])
    readonly property vector4d c: Qt.vector4d(notes[8], notes[9], notes[10], notes[11])
    readonly property vector4d d: Qt.vector4d(notes[12], notes[13], notes[14], notes[15])

    property int request: -1
    onLiveChanged: follow()
    Component.onCompleted: follow()
    Component.onDestruction: if (request >= 0) CavaService.unsubscribe(request)
    function follow(): void {
        if (live && feed === null && request < 0) request = CavaService.subscribe(32)
        else if (!live && request >= 0) { CavaService.unsubscribe(request); request = -1 }
    }
    readonly property var points: !live ? [] : feed ?? CavaService.points
    onPointsChanged: if (live && points.length > 0) step(points)
    function step(from: var): void {
        const n = from.length, now = notes, next = new Array(16)
        let sum = 0
        const heard = i => {
            const lo = Math.floor(i * n / parts), hi = Math.max(lo + 1, Math.floor((i + 1) * n / parts))
            let v = 0
            for (let k = lo; k < hi && k < n; k++) v += from[k]
            return n > 0 ? Math.max(0, Math.min(1, v / (hi - lo) / ceiling)) : 0
        }
        for (let i = 0; i < 16; i++) {
            const u = i * (parts - 1) / 15, lo = Math.floor(u)
            let v = u === lo ? heard(lo) : heard(lo) * (lo + 1 - u) + heard(lo + 1) * (u - lo)
            const was = now[i]
            v = was + (v - was) * (v > was ? 0.55 : 0.24)
            next[i] = v < 0.002 ? 0 : v
            sum += next[i]
        }
        notes = next; loud = sum / 16
        const t = Date.now(); time += Math.min(0.1, (t - last) / 1000); last = t
    }
    property real last: 0
    readonly property Timer settle: Timer { interval: 33; repeat: true; running: root.loud > 0 && (!root.live || root.points.length === 0); onTriggered: root.step([]) }
}
