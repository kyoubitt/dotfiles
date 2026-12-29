import QtQuick
import "ilya" as Ilya
import qs.services
import qs.modules.common

// The equaliser: ten upright sliders and the lightning that runs through them when a preset is picked, after ilyamiro's
// (serpantinum, src/quickshell/media/MusicEqView.qml, AGPL-3.0). The whole column takes the finger. The wheel and the
// touchpad move the slider they started on until they rest, however far the pointer drifts; arrow keys work, and a double
// press puts a slider back to zero.
Item {
    id: root
    property int sel: -1
    implicitHeight: 212
    activeFocusOnTab: true
    readonly property real step: width / 10
    readonly property real topGap: 28
    readonly property real lowGap: 34
    readonly property real run: height - topGap - lowGap
    function up(v: real): real { return (v + Equaliser.reach) / (2 * Equaliser.reach) }
    function yOf(v: real): real { return topGap + (1 - up(v)) * run }

    // every whole dB is heard, higher the further up; zero has a sound of its own
    function set(i: int, v: real): void {
        const was = Math.round(Equaliser.bands[i] ?? 0); Equaliser.move(i, v)
        const now = Math.round(Equaliser.bands[i] ?? 0)
        if (now !== was) Ilya.Sounds.tap(now === 0 ? "zero" : "eq-" + Math.max(0, Math.min(12, Math.round(up(now) * 12))))
    }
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
    function strike(): void { Ilya.Sounds.tap("preset"); if ((Config.options?.bars?.eq?.lightning ?? true) && BarStyle.motion !== "off") storm.restart() }
    SequentialAnimation {
        id: storm
        ScriptAction { script: { root.bolt = 0; root.gone = 0; root.clock = 0 } }
        NumberAnimation { target: root; property: "bolt"; to: 9; duration: 520; easing.type: Easing.InOutSine }
        PauseAnimation { duration: 90 }
        NumberAnimation { target: root; property: "gone"; to: 1; duration: 340; easing.type: Easing.OutCubic }
    }
    NumberAnimation on clock { running: storm.running; from: 0; to: 12; duration: 1000 }

    // the slider the pointer, the finger, the wheel or the keys are on
    readonly property int near: area.pressed || rest.running || (activeFocus && !area.containsMouse) ? sel : area.containsMouse ? nearest(area.mouseX) : -1

    // they rise one after the other when the page opens
    property real enter: 1
    onVisibleChanged: if (visible) rise.restart()
    Component.onCompleted: if (visible) rise.restart()
    NumberAnimation { id: rise; target: root; property: "enter"; from: 0; to: 1; duration: BarStyle.ms(360); easing.type: Easing.OutCubic }

    Repeater {
        model: 10
        delegate: Item {
            id: band
            required property int index
            readonly property bool active: root.near === index
            readonly property bool held: active && area.pressed
            readonly property real v: Equaliser.bands[index] ?? 0
            readonly property real drawn: root.shown[index] ?? 0
            readonly property bool hit: root.gone < 1 && root.bolt >= index       // the lightning arrives
            property real glow: 0
            onHitChanged: if (hit) flash.restart()
            SequentialAnimation { id: flash; NumberAnimation { target: band; property: "glow"; to: 1; duration: 60 } NumberAnimation { target: band; property: "glow"; to: 0; duration: 520; easing.type: Easing.OutCubic } }
            readonly property real come: Math.max(0, Math.min(1, root.enter * 1.9 - index * 0.1))
            x: index * root.step; width: root.step; height: root.height
            opacity: come; transform: Translate { y: (1 - band.come) * 22 }

            Rectangle {
                id: track
                x: (parent.width - width) / 2; y: root.topGap - 8; width: 12; height: root.run + 16; radius: 6
                color: band.active ? BarStyle.cardHigh : BarStyle.card
                Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
                Rectangle { width: 4; height: 2; radius: 1; x: 4; y: 8 + root.run / 2 - 1; color: BarStyle.faint }    // zero
                Rectangle {
                    anchors.bottom: parent.bottom; width: 12; radius: 6; height: track.height - (root.yOf(band.drawn) - track.y) + 6
                    color: Qt.tint(fillTone.c, Qt.rgba(1, 1, 1, band.glow * 0.5))
                    QtObject { id: fillTone; readonly property color c: Qt.tint(BarStyle.faint, Qt.alpha(BarStyle.accent, root.on)) }
                }
            }
            Rectangle {
                id: knob
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.yOf(band.drawn) - height / 2; width: 18; height: 18; radius: 9
                scale: (band.held ? 1.3 : band.active ? 1.14 : 1) + band.glow * 0.3
                Behavior on scale { NumberAnimation { duration: BarStyle.motionFast; easing.type: Easing.OutBack } }
                color: Qt.tint(BarStyle.subtext, Qt.alpha("#ffffff", root.on))
            }
            BarText {
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.max(0, knob.y - height - 5)
                text: (band.v > 0 ? "+" : "") + band.v.toFixed(band.v % 1 ? 1 : 0)
                font.pixelSize: BarStyle.px(13); font.weight: Font.Bold; font.features: { "tnum": 1 }
                opacity: band.active ? 1 : 0; visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: BarStyle.motionFast } }
            }
            BarText {
                anchors.horizontalCenter: parent.horizontalCenter; y: root.height - 17
                text: Equaliser.freqs[band.index] >= 1000 ? Equaliser.freqs[band.index] / 1000 + "k" : Equaliser.freqs[band.index]
                font.pixelSize: BarStyle.px(12); font.weight: band.active ? Font.Bold : Font.Normal; color: band.active ? BarStyle.text : BarStyle.subtext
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
        function put(y: real): void { root.set(root.sel, (1 - (y - root.topGap) / root.run) * 2 * Equaliser.reach - Equaliser.reach) }
        onPressed: m => { undone = false; root.sel = root.nearest(m.x); root.forceActiveFocus(); put(m.y) }
        onPositionChanged: m => { if (pressed && !undone) put(m.y) }
        onReleased: Equaliser.keep()
        onCanceled: Equaliser.keep()
        onDoubleClicked: { undone = true; root.set(root.sel, 0) }
        // one notch of a wheel is 1 dB, on a touchpad it goes with the fingers; sideways drift changes nothing
        property real pull: 0
        onWheel: w => {
            const d = w.pixelDelta.y !== 0 ? w.pixelDelta.y / 14 : w.angleDelta.y / 120
            if (d === 0) return
            if (!rest.running) { root.sel = root.nearest(w.x); pull = Equaliser.bands[root.sel] }
            pull = Math.max(-Equaliser.reach, Math.min(Equaliser.reach, pull + d))
            rest.restart()
            if (Math.round(pull * 2) / 2 !== Equaliser.bands[root.sel]) root.set(root.sel, pull)
        }
    }
    Timer { id: rest; interval: 400; onTriggered: Equaliser.keep() }
    Keys.onPressed: e => {
        const at = Math.max(0, sel)
        if (e.key === Qt.Key_Left) sel = Math.max(0, at - 1)
        else if (e.key === Qt.Key_Right) sel = sel < 0 ? 0 : Math.min(9, at + 1)
        else if (e.key === Qt.Key_Up || e.key === Qt.Key_Down) { sel = at; root.set(at, Equaliser.bands[at] + (e.key === Qt.Key_Up ? 1 : -1)); rest.restart() }
        else return
        e.accepted = true
    }
}
