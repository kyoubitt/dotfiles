import QtQuick
import qs.services
import qs.modules.common

// The equaliser: one glowing line through ten points, the song moving under it. Press or drag anywhere and the nearest
// point comes along; the wheel and the arrow keys work too, and a double press puts a point back to zero. Picking a preset
// sends lightning along the line (that shader is ilyamiro's, serpantinum, AGPL-3.0; the line itself is ours).
Item {
    id: root
    property bool live: visible
    property int sel: -1
    implicitHeight: 230
    activeFocusOnTab: true
    readonly property real step: width / 10
    readonly property real topGap: 30
    readonly property real lowGap: 34
    readonly property real run: height - topGap - lowGap
    function up(v: real): real { return (v + Equaliser.reach) / (2 * Equaliser.reach) }
    function yOf(v: real): real { return topGap + (1 - up(v)) * run }

    property real on: Equaliser.on ? 1 : 0
    Behavior on on { NumberAnimation { duration: BarStyle.motionSlow; easing.type: Easing.OutCubic } }

    // what is drawn glides to what is set, except under a finger
    property var from: Equaliser.bands
    property var to: Equaliser.bands
    property real t: 1
    readonly property var shown: to.map((v, i) => (from[i] ?? 0) + (v - (from[i] ?? 0)) * t)
    readonly property var goal: Equaliser.bands
    onGoalChanged: { if (JSON.stringify(goal) === JSON.stringify(to)) return; const now = shown; glide.stop(); if (area.pressed) { from = goal; to = goal; t = 1 } else { from = now; to = goal; t = 0; glide.start() } }
    NumberAnimation { id: glide; target: root; property: "t"; to: 1; duration: BarStyle.ms(380); easing.type: BarStyle.settle; easing.overshoot: BarStyle.give }
    Component.onDestruction: Equaliser.keep()

    // ---- lightning: `bolt` runs from point to point (0 to 9), then it fades
    property real bolt: 0
    property real gone: 1
    property real clock: 0
    function strike(): void { if ((Config.options?.bars?.eq?.lightning ?? true) && BarStyle.motion !== "off") storm.restart() }
    SequentialAnimation {
        id: storm
        ScriptAction { script: { root.bolt = 0; root.gone = 0; root.clock = 0 } }
        NumberAnimation { target: root; property: "bolt"; to: 9; duration: 520; easing.type: Easing.InOutSine }
        PauseAnimation { duration: 90 }
        NumberAnimation { target: root; property: "gone"; to: 1; duration: 340; easing.type: Easing.OutCubic }
    }
    NumberAnimation on clock { running: storm.running; from: 0; to: 12; duration: 1000 }

    // the point the pointer, the finger or the keys are on
    readonly property int near: area.pressed || (activeFocus && !area.containsMouse) ? sel : area.containsMouse ? nearest(area.mouseX) : -1
    property real nearX: 0
    onNearChanged: if (near >= 0) nearX = (near + 0.5) * step
    Behavior on nearX { enabled: root.lift > 0.1; NumberAnimation { duration: BarStyle.motionFast; easing.type: Easing.OutCubic } }
    property real lift: near >= 0 ? 1 : 0
    Behavior on lift { NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutCubic } }

    SoundLevels { id: ear; live: root.live && Equaliser.on }
    ShaderEffect {
        anchors.fill: parent
        property vector2d itemSize: Qt.vector2d(width, height)
        property color toneA: WallustTheme.tones[0]
        property color toneB: BarStyle.accent
        property color toneC: WallustTheme.tones[1]
        property vector4d bands0: Qt.vector4d(root.up(root.shown[0]), root.up(root.shown[1]), root.up(root.shown[2]), root.up(root.shown[3]))
        property vector4d bands1: Qt.vector4d(root.up(root.shown[4]), root.up(root.shown[5]), root.up(root.shown[6]), root.up(root.shown[7]))
        property vector4d bands2: Qt.vector4d(root.up(root.shown[8]), root.up(root.shown[9]), root.topGap, root.run)
        property vector4d song0: ear.a
        property vector4d song1: ear.b
        property vector4d song2: ear.c
        property vector4d song3: ear.d
        property vector4d state: Qt.vector4d(root.on, 5, root.nearX, root.lift)
        fragmentShader: Qt.resolvedUrl("shaders/eq_wave.frag.qsb")
    }
    Repeater {
        model: 10
        delegate: Item {
            id: point
            required property int index
            readonly property bool active: root.near === index
            readonly property real v: Equaliser.bands[index] ?? 0
            readonly property bool hit: root.gone < 1 && root.bolt >= index       // the lightning arrives
            property real glow: 0
            onHitChanged: if (hit) flash.restart()
            SequentialAnimation { id: flash; NumberAnimation { target: point; property: "glow"; to: 1; duration: 60 } NumberAnimation { target: point; property: "glow"; to: 0; duration: 520; easing.type: Easing.OutCubic } }
            x: index * root.step; width: root.step; height: root.height
            Rectangle {
                id: knob
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.yOf(root.shown[point.index] ?? 0) - height / 2
                property real size: point.active ? (area.pressed ? 24 : 20) : 9
                Behavior on size { NumberAnimation { duration: BarStyle.motionNormal; easing.type: BarStyle.settle; easing.overshoot: 1.5 } }
                width: size + point.glow * 7; height: width; radius: width / 2; color: Qt.tint(BarStyle.subtext, Qt.alpha("#ffffff", root.on))
            }
            BarText {
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.max(0, knob.y - height - 5)
                text: (point.v > 0 ? "+" : "") + point.v.toFixed(point.v % 1 ? 1 : 0)
                font.pixelSize: BarStyle.px(13); font.weight: Font.Bold; font.features: { "tnum": 1 }
                opacity: point.active ? 1 : 0; visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: BarStyle.motionFast } }
            }
            BarText {
                anchors.horizontalCenter: parent.horizontalCenter; y: root.height - 18
                text: Equaliser.freqs[point.index] >= 1000 ? Equaliser.freqs[point.index] / 1000 + "k" : Equaliser.freqs[point.index]
                font.pixelSize: BarStyle.px(12); font.weight: point.active ? Font.Bold : Font.Normal; color: point.active ? BarStyle.text : BarStyle.subtext
            }
        }
    }
    ShaderEffect {
        anchors.fill: parent; visible: root.gone < 1
        property vector2d itemSize: Qt.vector2d(width, height)
        property real time: root.clock
        property real progress: root.bolt
        property real fade: root.gone
        property real scale: 0.6
        property color accentColor: BarStyle.accent
        property vector4d bands0: Qt.vector4d(root.shown[0], root.shown[1], root.shown[2], root.shown[3])
        property vector4d bands1: Qt.vector4d(root.shown[4], root.shown[5], root.shown[6], root.shown[7])
        property vector4d bands2: Qt.vector4d(root.shown[8], root.shown[9], root.topGap, root.lowGap)
        fragmentShader: Qt.resolvedUrl("shaders/eq_lightning.frag.qsb")
    }

    function nearest(x: real): int { return Math.max(0, Math.min(9, Math.floor(x / step))) }
    MouseArea {
        id: area
        anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor
        property bool undone: false
        function put(y: real): void { Equaliser.move(root.sel, (1 - (y - root.topGap) / root.run) * 2 * Equaliser.reach - Equaliser.reach) }
        onPressed: m => { undone = false; root.sel = root.nearest(m.x); root.forceActiveFocus(); put(m.y) }
        onPositionChanged: m => { if (pressed && !undone) put(m.y) }
        onReleased: Equaliser.keep()
        onCanceled: Equaliser.keep()
        onDoubleClicked: { undone = true; Equaliser.move(root.sel, 0) }
        property real turned: 0
        onWheel: w => {
            turned += w.angleDelta.y / 120
            const n = Math.trunc(turned)
            if (n !== 0) { turned -= n; const i = root.nearest(w.x); root.sel = i; Equaliser.move(i, Equaliser.bands[i] + n); rest.restart() }
        }
    }
    Timer { id: rest; interval: 400; onTriggered: Equaliser.keep() }
    Keys.onPressed: e => {
        const at = Math.max(0, sel)
        if (e.key === Qt.Key_Left) sel = Math.max(0, at - 1)
        else if (e.key === Qt.Key_Right) sel = sel < 0 ? 0 : Math.min(9, at + 1)
        else if (e.key === Qt.Key_Up || e.key === Qt.Key_Down) { sel = at; Equaliser.move(at, Equaliser.bands[at] + (e.key === Qt.Key_Up ? 1 : -1)); rest.restart() }
        else return
        e.accepted = true
    }
}
