import QtQuick
import qs.modules.bars

// What the power menu plays once a tile has fired and before its command goes out: the dark closes in from every side
// around the tile, pulls to the middle, and leaves Umbra's eclipse with one line under it. The shutdown screen (plymouth)
// starts with the same ring in the same place, so the light never leaves the screen.
// Everything is a function of one clock, `t` in milliseconds, so a frame is the same whether it is played or sought to.
// fire() is the moment the command should go out, finished() the moment the window can go; between them the last frame is
// held, in case the command is refused and the desktop has to come back. Lock never uses it.
Item {
    id: root

    property string kind: "off"                                      // logout, sleep, restart, off
    property color tone: BarStyle.accent
    property real faceX: 0
    property real faceY: 0
    property real faceW: 160
    property real faceH: 180
    readonly property string words: ({ logout: "See you soon", sleep: "Good night", restart: "Back in a second" })[kind] ?? "See you soon"
    readonly property real ring: 96                                  // radius of the ring; plymouth/umbra uses the same

    readonly property real closeMs: 620
    readonly property real fireAt: 900
    property real holdMs: kind === "sleep" ? 1900 : kind === "logout" ? 2600 : 4500
    readonly property real wakeMs: 320
    readonly property real totalMs: fireAt + holdMs + wakeMs

    property real t: -1                                              // -1 while idle
    readonly property bool running: t >= 0 && t < totalMs
    readonly property bool covered: t >= closeMs + 240 && wake === 0 // all black: what is under it can stop drawing
    property bool sent: false
    property bool done: false
    signal fire()
    signal finished()

    function c01(x: real): real { return Math.max(0, Math.min(1, x)) }
    function smooth(x: real): real { return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2 }
    readonly property real close: smooth(c01(t / closeMs))
    readonly property real moon: smooth(c01((t - closeMs + 120) / 340))          // the moon slides over what is left
    readonly property real say: c01((t - closeMs - 60) / 300)
    readonly property real wake: c01((t - fireAt - holdMs) / wakeMs)
    readonly property real reach: Math.sqrt(width * width + height * height)

    function begin(kind: string, tone: color, x: real, y: real, w: real, h: real): void {
        clock.stop()
        root.kind = kind; root.tone = tone
        root.faceX = x; root.faceY = y; root.faceW = w; root.faceH = h
        root.sent = false; root.done = false
        clock.from = 0; clock.to = root.totalMs; clock.duration = root.totalMs
        root.t = 0
        clock.start()
    }
    // Go straight to a moment and stop there (what the tests use).
    function seek(ms: real): void { clock.stop(); root.t = ms }
    // Skip the rest of the hold: the desktop comes back.
    function wakeNow(): void {
        const at = root.fireAt + root.holdMs
        if (!root.running || root.t >= at) return
        clock.stop()
        root.t = at
        clock.from = at; clock.to = root.totalMs; clock.duration = root.wakeMs
        clock.start()
    }
    function complete(): void { if (root.done) return; root.done = true; root.finished() }
    onTChanged: {
        if (!root.sent && root.t >= root.fireAt) { root.sent = true; root.fire() }
        if (root.t >= root.totalMs) root.complete()
    }

    visible: running
    clip: true
    opacity: 1 - wake
    NumberAnimation { id: clock; target: root; property: "t"; easing.type: Easing.Linear }
    // If frames stop coming (the output is off) the window still has to go.
    Timer { interval: root.totalMs + 600; running: root.t >= 0 && !root.done; onTriggered: root.complete() }
    // After a suspend the wall clock has jumped but the animation clock has not: that is the machine waking up.
    Timer {
        property real last: 0
        interval: 120; repeat: true
        running: root.kind === "sleep" && root.sent && root.running
        onRunningChanged: if (running) last = Date.now()
        onTriggered: { const now = Date.now(); if (now - last > 1500) root.wakeNow(); last = now }
    }

    // the dark with a round hole in it, from past the corners down to the ring
    Rectangle {
        id: dark
        readonly property real hole: root.reach + (root.ring - root.reach) * root.close
        readonly property real cx: root.faceX + root.faceW / 2 + (root.width / 2 - root.faceX - root.faceW / 2) * root.close
        readonly property real cy: root.faceY + root.faceH / 2 + (root.height / 2 - root.faceY - root.faceH / 2) * root.close
        width: 2 * (hole + root.reach); height: width; radius: width / 2
        x: cx - width / 2; y: cy - height / 2
        color: "transparent"; border.width: root.reach + 1; border.color: "#000000"; antialiasing: true
    }
    // light on its edge as it comes in
    Rectangle {
        visible: root.t >= 0 && root.moon < 1
        width: 2 * dark.hole; height: width; radius: width / 2
        x: dark.cx - dark.hole; y: dark.cy - dark.hole
        color: Qt.alpha(root.tone, 0.35 * root.close * (1 - root.moon)); border.width: 3; border.color: Qt.lighter(root.tone, 1.35)
        opacity: Math.min(1, root.close * 3) * (1 - root.moon); antialiasing: true
    }
    Item {
        x: Math.round(root.width / 2 - root.ring); y: Math.round(root.height / 2 - root.ring); width: 2 * root.ring; height: width
        visible: root.moon > 0
        Rectangle { width: parent.width; height: width; radius: width / 2; x: (1 - root.moon) * width * 0.9; y: (root.moon - 1) * width * 0.25; color: "#000000"; opacity: Math.min(1, root.moon * 2) }
        Eclipse { anchors.centerIn: parent; width: root.ring / 0.4; light: root.tone; opacity: root.moon; alive: root.running; dark: "#000000" }
    }
    BarText {
        x: Math.round((root.width - width) / 2); y: Math.round(root.height / 2 + root.ring + 64 + 8 * (1 - root.say))
        text: root.words; font.pixelSize: BarStyle.px(17); color: "#ffffff"; opacity: 0.85 * root.say
    }
}
