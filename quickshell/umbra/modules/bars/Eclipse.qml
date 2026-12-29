import QtQuick
import QtQuick.Shapes

// Umbra's sign, small: a dark moon with a ring of light round it, brightest at one side. Shown where there is nothing.
Item {
    id: root
    property color light: BarStyle.accent
    property bool alive: true
    property real moon: 1                 // how dark the moon is; less over a picture
    property color dark: BarStyle.shade
    width: 84; height: width
    property real breath: 1
    SequentialAnimation on breath {
        running: root.alive && root.visible && BarStyle.motion !== "off"; loops: Animation.Infinite
        NumberAnimation { to: 0.6; duration: 2600; easing.type: Easing.InOutSine }
        NumberAnimation { to: 1; duration: 2600; easing.type: Easing.InOutSine }
    }
    Shape {
        anchors.centerIn: parent; width: parent.width * 1.5; height: width
        opacity: root.breath
        ShapePath {
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: root.width * 0.75; centerY: root.width * 0.75; focalX: centerX; focalY: centerY; centerRadius: root.width * 0.75
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.52; color: "transparent" }
                GradientStop { position: 0.55; color: Qt.alpha(root.light, 0.5) }
                GradientStop { position: 0.7; color: Qt.alpha(root.light, 0.13) }
                GradientStop { position: 1; color: "transparent" }
            }
            PathAngleArc { centerX: root.width * 0.75; centerY: root.width * 0.75; radiusX: root.width * 0.75; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
        }
    }
    Shape {
        id: rim
        anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
        readonly property real c: root.width / 2
        readonly property real r: root.width * 0.4
        ShapePath { fillColor: Qt.alpha(root.dark, root.moon); strokeWidth: root.width * 0.014; strokeColor: Qt.alpha(root.light, 0.55); PathAngleArc { centerX: rim.c; centerY: rim.c; radiusX: rim.r; radiusY: rim.r; startAngle: 0; sweepAngle: 360 } }
        ShapePath { fillColor: "transparent"; strokeWidth: root.width * 0.036; capStyle: ShapePath.RoundCap; strokeColor: Qt.tint(root.light, Qt.rgba(1, 1, 1, 0.45)); PathAngleArc { centerX: rim.c; centerY: rim.c; radiusX: rim.r; radiusY: rim.r; startAngle: -78; sweepAngle: 66 } }
    }
}
