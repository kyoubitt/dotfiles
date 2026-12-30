import QtQuick
import qs
import qs.modules.bars

// What the power menu plays once a button has fired and before its command goes out. Every button has its own way to go
// (shaders/exit.frag): light closing to a line for logging out, eyes falling shut and a moon for sleep, a hand of light sweeping round
// for a restart, an old screen going off for shutting down. All but sleep end with Umbra's ring, because the shutdown
// screen (plymouth) and the login screen start with the same one in the same place, so the light never leaves the screen.
// Everything is a function of one clock, `t` in milliseconds, so a frame is the same whether it is played or sought to.
// fire() is the moment the command should go out, finished() the moment the window can go; between them the last frame is
// held, in case the command is refused and the desktop has to come back. Lock never uses it. Before sleep everything goes out
// first: the last picture is what the screen shows again on waking, so it has to be black.
Item {
    id: root

    property string kind: "off"                                      // logout, sleep, restart, off
    property color tone: BarStyle.accent
    readonly property string words: woke ? "Welcome back" : ({ sleep: "Bye for now", restart: "Be right back" })[kind] ?? "Bye"
    readonly property real ring: 96                                  // radius of the ring; plymouth/umbra uses the same

    readonly property real closeMs: ({ logout: 560, sleep: 720, restart: 640 })[kind] ?? 360
    readonly property real afterMs: ({ logout: 260, sleep: 520, restart: 260 })[kind] ?? 340
    readonly property real fireAt: kind === "sleep" ? 1950 : 900
    property bool woke: false
    property real holdMs: kind === "sleep" ? 2200 : kind === "logout" ? 2600 : 4500
    readonly property real wakeMs: woke ? 1500 : 320
    readonly property real totalMs: fireAt + holdMs + wakeMs

    property real t: -1                                              // -1 while idle
    readonly property bool running: t >= 0 && t < totalMs
    readonly property bool covered: t >= closeMs + 60 && wake === 0 // all black: what is under it can stop drawing
    property bool sent: false
    property bool done: false
    signal fire()
    signal finished()

    function c01(x: real): real { return Math.max(0, Math.min(1, x)) }
    function smooth(x: real): real { return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2 }
    function inOut(x: real): real { return x < 0.5 ? 2 * x * x : 1 - Math.pow(-2 * x + 2, 2) / 2 }
    function eyes(x: real): real {                                   // they fall half shut, open a little, and then for good
        return x < 0.35 ? 0.62 * inOut(x / 0.35) : x < 0.55 ? 0.62 - 0.2 * inOut((x - 0.35) / 0.2) : 0.42 + 0.58 * inOut((x - 0.55) / 0.45)
    }
    readonly property real close: { const x = c01(t / closeMs); return kind === "sleep" ? eyes(x) : kind === "off" ? x * x * x : kind === "logout" ? smooth(x) : inOut(x) }
    readonly property real after: { const x = c01((t - closeMs) / afterMs); return kind === "sleep" ? 1 - Math.pow(1 - x, 3) : inOut(x) }
    readonly property real moon: kind === "restart" ? after : kind !== "sleep" ? smooth(c01((t - closeMs - afterMs + 60) / 420)) : 0      // Umbra's ring
    readonly property real say: c01((t - closeMs - afterMs + 80) / 300)
    readonly property real wake: c01((t - fireAt - holdMs) / wakeMs)
    readonly property real out: kind === "sleep" ? c01((t - 1560) / 300) : 0      // moon, stars and words, gone before the command

    function begin(kind: string, tone: color): void {
        clock.stop()
        root.kind = kind; root.tone = tone
        root.sent = false; root.done = false; root.woke = false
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
        root.woke = true
        root.t = at
        clock.from = at; clock.to = root.totalMs; clock.duration = root.wakeMs
        clock.start()
    }
    function complete(): void { if (root.done) return; root.done = true; if (!GlobalStates.screenLocked) GlobalStates.sleeping = false; root.finished() }
    onTChanged: {
        if (!root.sent && root.t >= root.fireAt) { root.sent = true; if (root.kind === "sleep") GlobalStates.sleeping = true; root.fire() }
        if (root.t >= root.totalMs) root.complete()
    }

    visible: running
    clip: true
    // awake again: the eyes open on the desktop
    opacity: woke ? 1 : 1 - wake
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

    ShaderEffect {
        anchors.fill: parent; visible: root.running; blending: true
        readonly property real kind: Math.max(0, ["logout", "sleep", "restart", "off"].indexOf(root.kind))
        readonly property real a: root.woke ? 1 - root.smooth(root.c01(root.wake * 1.7 - 0.7)) : root.close
        readonly property real b: root.woke ? 0 : root.after * (1 - root.out)
        readonly property real time: root.t / 1000
        readonly property size size: Qt.size(width, height)
        readonly property color tone: root.tone
        fragmentShader: Qt.resolvedUrl("shaders/exit.frag.qsb")
    }
    Eclipse {
        anchors.centerIn: parent; width: root.ring / 0.4; light: root.tone; alive: root.running; dark: "#000000"
        visible: root.moon > 0; opacity: root.moon; scale: root.kind === "off" ? 0.2 + 0.8 * root.moon : 1
        // after the doors it opens out of the line of light that was left between them
        transform: Scale { origin.x: root.ring * 1.25; xScale: root.kind === "logout" ? Math.max(0.02, root.moon) : 1 }
    }
    BarText {
        x: Math.round((root.width - width) / 2); y: Math.round(root.height / 2 + root.ring + 64 + 8 * (1 - root.say))
        text: root.words; font.pixelSize: BarStyle.px(22); font.weight: Font.DemiBold; color: "#ffffff"; opacity: root.woke ? Math.min(1, root.wake * 5) * (1 - root.c01(root.wake * 4 - 3)) : 0.9 * root.say * (1 - root.out)
    }
}
