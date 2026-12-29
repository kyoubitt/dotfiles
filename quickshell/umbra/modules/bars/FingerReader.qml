import QtQuick
import QtQuick.Shapes

// The fingerprint reader, on the lock screen and in Settings. Three looks: a liquid ring, a light in orbit, a scanner.
// In the middle a print made of fine lines: a light wanders over it while it waits, a band sweeps it when a finger is read,
// it fills on the right one and tears on a wrong one. The tries that are gone are marks under the ring.
Item {
    id: root
    property string look: "liquid"          // liquid, orbit, scan
    property string mood: "ready"           // ready, touch, miss, ok, off
    property real level: 0                  // 0..1, how much of the ring is closed and of the print saved
    property int misses: 0                  // marks under it, once there is one
    property int allowed: 5
    property bool moving: visible && BarStyle.motion !== "off"
    property color ink: BarStyle.text
    readonly property bool lively: mood === "ready" || mood === "touch"
    property color tone: mood === "miss" || mood === "off" ? BarStyle.danger : mood === "ok" ? BarStyle.success : BarStyle.accent
    Behavior on tone { ColorAnimation { duration: BarStyle.ms(220) } }
    property real fill: mood === "ok" ? 1 : level
    Behavior on fill { NumberAnimation { duration: BarStyle.ms(300); easing.type: Easing.OutCubic } }
    property real lively01: lively ? 1 : 0
    Behavior on lively01 { NumberAnimation { duration: BarStyle.ms(250) } }

    width: 120; height: width
    property real clock: 0
    NumberAnimation on clock { running: root.moving; loops: Animation.Infinite; from: 0; to: 3600; duration: 3600000 }
    property real sweep: 0                  // the band on its way down
    property real held: 0                   // what it lit, fading
    property real pull: 0                   // the ring drawing in
    property real good: 0
    property real torn: 0
    property real lit: mood === "off" ? 0.35 : 1
    Behavior on lit { NumberAnimation { duration: BarStyle.ms(400) } }
    property real tally: misses > 0 && mood !== "ok" ? 1 : 0
    Behavior on tally { NumberAnimation { duration: BarStyle.ms(250) } }

    function shake(): void { scan(); shaking.restart(); wobble.restart(); tear.restart() }
    // a finger was read. On the lock screen the answer is there at the same moment, so this only accompanies it.
    function scan(): void { if (BarStyle.motion !== "off") reading.restart() }
    onMoodChanged: { filling.stop(); good = 0; if (mood === "miss") shake(); else if (mood === "ok") { scan(); filling.start(); sparks.restart(); pop.restart() } }
    onLevelChanged: if (level > 0 && mood === "touch") scan()
    ParallelAnimation {
        id: reading
        SequentialAnimation {
            PropertyAction { target: root; property: "held"; value: 0 }
            NumberAnimation { target: root; property: "sweep"; from: 0; to: 1; duration: root.mood === "ok" ? BarStyle.ms(200) : BarStyle.ms(340); easing.type: Easing.InOutSine }
            PropertyAction { target: root; property: "held"; value: 0.85 }
            NumberAnimation { target: root; property: "held"; to: 0; duration: BarStyle.ms(700); easing.type: Easing.OutCubic }
        }
        SequentialAnimation {
            NumberAnimation { target: root; property: "pull"; to: 1; duration: BarStyle.ms(130); easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "pull"; to: 0; duration: BarStyle.ms(420); easing.type: Easing.OutBack; easing.overshoot: 2 }
        }
    }
    NumberAnimation { id: filling; target: root; property: "good"; from: 0; to: 1; duration: BarStyle.ms(260); easing.type: Easing.OutCubic; onStopped: if (root.mood === "ok") root.good = 1 }
    SequentialAnimation {
        id: tear
        NumberAnimation { target: root; property: "torn"; to: 1; duration: BarStyle.ms(90); easing.type: Easing.OutCubic }
        PauseAnimation { duration: BarStyle.ms(120) }
        NumberAnimation { target: root; property: "torn"; to: 0; duration: BarStyle.ms(420); easing.type: Easing.InOutCubic }
    }

    property real nudge: 0
    SequentialAnimation {
        id: shaking
        NumberAnimation { target: root; property: "nudge"; to: -0.07; duration: BarStyle.ms(55); easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "nudge"; to: 0.06; duration: BarStyle.ms(90); easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "nudge"; to: -0.04; duration: BarStyle.ms(80); easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "nudge"; to: 0.02; duration: BarStyle.ms(70); easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "nudge"; to: 0; duration: BarStyle.ms(60); easing.type: Easing.InQuad }
    }
    property real burst: 0
    NumberAnimation { id: wobble; target: root; property: "burst"; from: 0; to: 1; duration: BarStyle.ms(760); easing.type: Easing.OutCubic }
    SequentialAnimation {
        id: pop
        NumberAnimation { target: core; property: "scale"; to: 1.14; duration: BarStyle.ms(150); easing.type: Easing.OutCubic }
        NumberAnimation { target: core; property: "scale"; to: 1; duration: BarStyle.ms(250); easing.type: Easing.OutBack; easing.overshoot: 1.6 }
    }

    Item {
        id: core
        width: parent.width; height: width; x: root.nudge * width

        ShaderEffect {
            anchors.fill: parent
            visible: root.look !== "scan"
            scale: 1 - 0.09 * root.pull
            property vector2d itemSize: Qt.vector2d(width, height)
            property color accentColor: root.tone
            property vector4d params: Qt.vector4d(root.clock, root.fill, root.burst, root.look === "liquid" ? 1 : 0)
            property vector4d cfg: Qt.vector4d(root.lively01, root.look === "liquid" ? 1 : 2.4, 0, 0)
            fragmentShader: Qt.resolvedUrl("../lockScreen/shaders/reader.frag.qsb")
        }

        Item {
            id: frame
            visible: root.look === "scan"
            anchors.centerIn: parent; width: parent.width * 0.78; height: width
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                readonly property real a: width * 0.24
                readonly property real r: width * 0.13
                component Corner: ShapePath { fillColor: "transparent"; strokeColor: root.tone; strokeWidth: Math.max(2, frame.width * 0.04); capStyle: ShapePath.RoundCap }
                id: marks
                Corner { startX: 0; startY: marks.a; PathLine { x: 0; y: marks.r } PathArc { x: marks.r; y: 0; radiusX: marks.r; radiusY: marks.r } PathLine { x: marks.a; y: 0 } }
                Corner { startX: marks.width - marks.a; startY: 0; PathLine { x: marks.width - marks.r; y: 0 } PathArc { x: marks.width; y: marks.r; radiusX: marks.r; radiusY: marks.r } PathLine { x: marks.width; y: marks.a } }
                Corner { startX: marks.width; startY: marks.height - marks.a; PathLine { x: marks.width; y: marks.height - marks.r } PathArc { x: marks.width - marks.r; y: marks.height; radiusX: marks.r; radiusY: marks.r } PathLine { x: marks.width - marks.a; y: marks.height } }
                Corner { startX: marks.a; startY: marks.height; PathLine { x: marks.r; y: marks.height } PathArc { x: 0; y: marks.height - marks.r; radiusX: marks.r; radiusY: marks.r } PathLine { x: 0; y: marks.height - marks.a } }
            }
            Rectangle {
                property real at: 0.5
                SequentialAnimation on at {
                    running: root.moving && root.look === "scan" && root.lively; loops: Animation.Infinite
                    NumberAnimation { to: 1; duration: 1500; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 0; duration: 1500; easing.type: Easing.InOutSine }
                }
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width * 0.8; height: Math.max(2, parent.width * 0.03); radius: height / 2
                y: parent.height * 0.1 + at * (parent.height * 0.8 - height)
                color: root.tone; opacity: root.lively01 * 0.9
            }
        }
    }

    // the print and, once there was a wrong one, the tries: outside the core, so a shake tears it without moving the marks
    ShaderEffect {
        anchors.fill: parent
        property vector2d itemSize: Qt.vector2d(width, height)
        property color ink: root.ink
        property color tone: root.tone
        property color bad: BarStyle.danger
        property vector4d a: Qt.vector4d(root.clock, root.sweep, root.good, root.torn)
        property vector4d b: Qt.vector4d(root.mood === "ok" ? 0 : root.level, root.lit, root.look === "scan" ? 0.30 : 0.235, root.lively01)
        property vector4d c: Qt.vector4d(root.misses, root.allowed, root.tally, root.held)
        fragmentShader: Qt.resolvedUrl("shaders/print.frag.qsb")
    }

    ShaderEffect {
        anchors.centerIn: parent; width: root.width * 2; height: width
        visible: t > 0 && t < 1
        property real t: 0
        property vector2d itemSize: Qt.vector2d(width, height)
        property color accentColor: root.tone
        property vector4d params: Qt.vector4d(t, 2, 0, 0)
        fragmentShader: Qt.resolvedUrl("shaders/burst.frag.qsb")
        NumberAnimation on t { id: sparks; running: false; from: 0; to: 1; duration: BarStyle.ms(520) }
    }
}
