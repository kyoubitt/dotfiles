import QtQuick
import QtQuick.Shapes

// The fingerprint reader, on the lock screen and in Settings. Three looks: a liquid ring, a light in orbit, a scanner.
// It moves slowly while it waits, turns red and shakes on a wrong finger, fills and throws sparks on the right one.
Item {
    id: root
    property string look: "liquid"          // liquid, orbit, scan
    property string mood: "ready"           // ready, touch, miss, ok, off
    property real level: 0                  // 0..1, how much of the ring is closed
    property int misses: 0                  // dots under it, once there is one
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
    function shake(): void { shaking.restart(); wobble.restart() }
    onMoodChanged: { if (mood === "miss") shake(); else if (mood === "ok") { sparks.restart(); pop.restart() } }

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
            property real time: 0
            NumberAnimation on time { running: root.moving && root.look !== "scan"; loops: Animation.Infinite; from: 0; to: 3600; duration: 3600000 }
            property vector2d itemSize: Qt.vector2d(width, height)
            property color accentColor: root.tone
            property vector4d params: Qt.vector4d(time, root.fill, root.burst, root.look === "liquid" ? 1 : 0)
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

        // the print; where the scanner's or a saved finger's level reaches, in the accent
        BarIcon {
            id: whorl
            anchors.centerIn: parent; size: Math.round(root.width * 0.34); name: root.mood === "off" ? "fingerprint_off" : "fingerprint"
            color: root.mood === "ready" ? root.ink : root.tone; opacity: root.mood === "off" ? 0.6 : 0.95
        }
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

    Row {
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: 2 } spacing: 6
        opacity: root.misses > 0 && root.mood !== "ok" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: BarStyle.ms(250) } }
        Repeater {
            model: root.allowed
            Rectangle {
                required property int index
                readonly property bool used: index < root.misses
                width: 6; height: 6; radius: 3; color: used ? BarStyle.danger : root.ink; opacity: used ? 1 : 0.35; scale: used ? 1.15 : 0.85
                Behavior on scale { NumberAnimation { duration: BarStyle.ms(250); easing.type: Easing.OutBack } }
            }
        }
    }
}
