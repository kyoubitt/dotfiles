import QtQuick
import qs.modules.common
import qs.services.deferred

// The equaliser: ten thick upright sliders, the song moving behind them. Picking a preset sends lightning from the first
// slider to the last and each one lights up as it is hit (the look and the shader are ilyamiro's, serpantinum, AGPL-3.0).
// Press or drag anywhere on a slider; double-press puts it back in the middle; the wheel and the arrow keys work too.
Item {
    id: root
    property bool live: visible
    property int sel: -1
    implicitHeight: 226
    activeFocusOnTab: true
    readonly property bool on: Equaliser.on
    readonly property real step: width / 10
    readonly property real thick: Math.min(34, step - 8)
    readonly property real topGap: thick / 2 + 3
    readonly property real lowGap: thick / 2 + 25
    readonly property real run: height - topGap - lowGap
    function yOf(v: real): real { return topGap + (1 - (v + Equaliser.reach) / (2 * Equaliser.reach)) * run }

    // what is drawn glides to what is set, except under a finger
    property var from: Equaliser.bands
    property var to: Equaliser.bands
    property real t: 1
    readonly property var shown: to.map((v, i) => (from[i] ?? 0) + (v - (from[i] ?? 0)) * t)
    readonly property var goal: Equaliser.bands
    onGoalChanged: { if (JSON.stringify(goal) === JSON.stringify(to)) return; const now = shown; glide.stop(); if (area.pressed) { from = goal; to = goal; t = 1 } else { from = now; to = goal; t = 0; glide.start() } }
    NumberAnimation { id: glide; target: root; property: "t"; to: 1; duration: BarStyle.ms(320); easing.type: BarStyle.settle; easing.overshoot: BarStyle.give }

    property int request: -1
    onLiveChanged: follow()
    Component.onCompleted: follow()
    Component.onDestruction: { if (request >= 0) CavaService.unsubscribe(request); Equaliser.keep() }
    function follow(): void {
        if (live && request < 0) request = CavaService.subscribe(40)
        else if (!live && request >= 0) { CavaService.unsubscribe(request); request = -1 }
    }
    Repeater {
        model: 40
        delegate: Rectangle {
            required property int index
            width: root.width / 40 - 3; radius: width / 2; x: index * root.width / 40 + 1.5
            height: Math.max(0, (root.height - 30) * Math.min(1, (CavaService.points[Math.floor(index * CavaService.points.length / 40)] ?? 0) / 100)); y: root.height - 24 - height
            color: Qt.alpha(BarStyle.text, 0.08)
            Behavior on height { NumberAnimation { duration: 70 } }
        }
    }

    // ---- lightning: `bolt` runs from slider to slider (0 to 9), then it fades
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

    Repeater {
        model: 10
        delegate: Item {
            id: bar
            required property int index
            readonly property bool active: root.sel === index && (area.pressed || root.activeFocus) || (!area.pressed && area.containsMouse && root.nearest(area.mouseX) === index)
            readonly property real v: Equaliser.bands[index] ?? 0
            readonly property real at: root.yOf(root.shown[index] ?? 0)
            // a flash when the lightning arrives
            readonly property bool hit: root.gone < 1 && root.bolt >= index
            property real glow: 0
            onHitChanged: if (hit) flash.restart()
            SequentialAnimation { id: flash; NumberAnimation { target: bar; property: "glow"; to: 1; duration: 60 } NumberAnimation { target: bar; property: "glow"; to: 0; duration: 520; easing.type: Easing.OutCubic } }
            x: index * root.step; width: root.step; height: root.height
            opacity: root.on ? 1 : 0.5
            Behavior on opacity { NumberAnimation { duration: BarStyle.motionNormal } }
            Rectangle {
                id: groove
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.topGap - width / 2 - 2; width: root.thick; height: root.run + width + 4; radius: width / 2
                color: BarStyle.cardHigh; border.width: 1; border.color: BarStyle.edge
                Rectangle { visible: bar.v !== 0; anchors.horizontalCenter: parent.horizontalCenter; y: root.yOf(0) - parent.y; width: parent.width * 0.4; height: 2; radius: 1; color: Qt.alpha(BarStyle.text, 0.25) }
                Rectangle {
                    x: 2; width: parent.width - 4; radius: width / 2
                    y: bar.at - parent.y - width / 2; height: parent.height - y - 2
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.tint(root.on ? BarStyle.accent : BarStyle.subtext, Qt.rgba(1, 1, 1, bar.glow * 0.7)) }
                        GradientStop { position: 1; color: Qt.alpha(root.on ? BarStyle.accent : BarStyle.subtext, 0.35 + bar.glow * 0.5) }
                    }
                }
            }
            Rectangle {
                id: knob
                x: (parent.width - width) / 2; y: bar.at - height / 2
                width: root.thick - 10 + (bar.active ? 8 : 0) + bar.glow * 6; height: width; radius: width / 2; color: "#ffffff"
                Behavior on width { NumberAnimation { duration: BarStyle.motionFast; easing.type: Easing.OutCubic } }
            }
            BarText {
                anchors.horizontalCenter: parent.horizontalCenter; y: root.height - 18
                text: bar.active ? (bar.v > 0 ? "+" : "") + bar.v.toFixed(bar.v % 1 ? 1 : 0) : Equaliser.freqs[bar.index] >= 1000 ? Equaliser.freqs[bar.index] / 1000 + "k" : Equaliser.freqs[bar.index]
                font.pixelSize: BarStyle.px(12); font.weight: bar.active ? Font.Bold : Font.Normal; font.features: { "tnum": 1 }; color: bar.active ? BarStyle.accent : BarStyle.subtext
            }
        }
    }
    ShaderEffect {
        anchors.fill: parent; visible: root.gone < 1
        property vector2d itemSize: Qt.vector2d(width, height)
        property real time: root.clock
        property real progress: root.bolt
        property real fade: root.gone
        property real scale: 0.8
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
        onPressed: m => { root.forceActiveFocus(); undone = false; root.sel = root.nearest(m.x); put(m.y) }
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
