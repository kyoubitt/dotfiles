import QtQuick
import QtQuick.Shapes

// The fingerprint reader as a round glass lens (Settings > Fingerprint and the lock screen). Liquid rises in it with every
// good touch, the ring around it counts them, a bad touch shakes it red and a success bursts.
Item {
    id: root

    property string mood: "ready"           // ready, touch, miss, ok, off
    property real level: 0                  // 0..1, how full
    property int stages: 0                  // marks on the ring; 0 is no ring
    property int passed: 0
    property ShaderEffectSource backdrop: null
    property point origin: Qt.point(x, y)
    property color accent: BarStyle.accent
    readonly property color tone: mood === "miss" ? BarStyle.danger : accent
    readonly property int ring: stages > 0 ? Math.round(width * 0.075) : 0

    width: 176; height: width
    function shake(): void { shaking.restart() }
    function burst(): void { bursting.restart() }
    onMoodChanged: { if (mood === "miss") shake(); else if (mood === "ok") burst() }

    property real nudge: 0
    transform: Translate { x: root.nudge }
    SequentialAnimation {
        id: shaking
        NumberAnimation { target: root; property: "nudge"; to: -root.width * 0.05; duration: BarStyle.ms(45) }
        NumberAnimation { target: root; property: "nudge"; to: root.width * 0.05; duration: BarStyle.ms(80) }
        NumberAnimation { target: root; property: "nudge"; to: -root.width * 0.025; duration: BarStyle.ms(70) }
        NumberAnimation { target: root; property: "nudge"; to: 0; duration: BarStyle.ms(60) }
    }

    // one mark for every touch the reader wants
    Repeater {
        model: root.stages
        delegate: Shape {
            id: mark
            required property int index
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            readonly property real share: 360 / root.stages
            ShapePath {
                strokeWidth: Math.max(3, root.width * 0.024); capStyle: ShapePath.RoundCap; fillColor: "transparent"
                strokeColor: mark.index < root.passed ? root.accent : BarStyle.cardHighSolid
                Behavior on strokeColor { ColorAnimation { duration: BarStyle.motionNormal } }
                PathAngleArc {
                    centerX: root.width / 2; centerY: root.width / 2
                    radiusX: root.width / 2 - 3; radiusY: radiusX
                    startAngle: -90 + mark.index * mark.share + 4; sweepAngle: mark.share - 8
                }
            }
        }
    }

    Item {
        id: lens
        anchors { fill: parent; margins: root.ring }
        GlassPane {
            anchors.fill: parent; radius: width / 2
            backdrop: root.backdrop; origin: Qt.point(root.origin.x + root.ring, root.origin.y + root.ring)
            bevel: width * 0.34; bend: width * 0.4; frost: 1.5
            color: root.backdrop ? BarStyle.glassClear : BarStyle.card
        }
        property real shown: root.level
        Behavior on shown { NumberAnimation { duration: BarStyle.ms(620); easing.type: BarStyle.settle; easing.overshoot: 0.8 } }
        ShaderEffect {
            anchors.fill: parent
            visible: lens.shown > 0.005
            property real radius: width / 2
            property real fillLevel: Math.min(1, lens.shown)
            property real waveAmp: fillLevel < 0.99 ? Math.min(width * 0.05, height * fillLevel, height * (1 - fillLevel)) : 0
            property vector2d itemSize: Qt.vector2d(width, height)
            property real phase: 0
            property real vertical: 1
            property color color1: Qt.darker(root.tone, 1.1)
            property color color2: root.tone
            property vector4d params: Qt.vector4d(1, 0, 0, 0)
            fragmentShader: Qt.resolvedUrl("../sessionScreen/fluid_wave.frag.qsb")
            // the surface only moves while someone is saving a finger
            NumberAnimation on phase { running: root.mood === "touch" && lens.shown > 0 && lens.shown < 1 && BarStyle.motion !== "off"; loops: Animation.Infinite; from: 0; to: Math.PI * 2; duration: 1700 }
        }
        GlassPane { anchors.fill: parent; radius: width / 2; bevel: width * 0.34; color: "transparent"; visible: lens.shown > 0.005 }
        BarIcon {
            id: glyph
            anchors.centerIn: parent; size: Math.round(lens.width * 0.56)
            name: root.mood === "off" ? "fingerprint_off" : "fingerprint"
            color: root.mood === "miss" ? BarStyle.danger : root.mood === "ok" ? root.accent : root.backdrop ? "#ffffff" : BarStyle.text
            opacity: root.mood === "off" ? 0.5 : 0.9
            Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
        }
        // the same print in the dark colour, where the liquid is
        Item {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: Math.round(parent.height * Math.min(1, lens.shown)); clip: true; visible: lens.shown > 0.005
            BarIcon { x: glyph.x; y: glyph.y - (lens.height - parent.height); size: glyph.size; name: glyph.name; color: BarStyle.onAccent }
        }
    }

    ShaderEffect {
        id: spray
        anchors.centerIn: parent; width: root.width * 2.74; height: width
        visible: t > 0 && t < 1
        property real t: 0
        property vector2d itemSize: Qt.vector2d(width, height)
        property color accentColor: root.accent
        property vector4d params: Qt.vector4d(t, 1.7, 0, 0)
        fragmentShader: Qt.resolvedUrl("shaders/burst.frag.qsb")
        NumberAnimation on t { id: bursting; running: false; from: 0; to: 1; duration: BarStyle.ms(900) }
    }
}
