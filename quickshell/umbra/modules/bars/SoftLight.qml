import QtQuick
import QtQuick.Shapes

// The one soft light of the panels: it lies behind what is switched on and goes out with it.
Shape {
    id: root
    property bool on: false
    property color tone: BarStyle.accent
    property real strength: 0.34
    readonly property real r: width / 2
    visible: opacity > 0.01
    opacity: on ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: BarStyle.motionNormal } }
    ShapePath {
        strokeWidth: -1
        fillGradient: RadialGradient {
            centerX: root.r; centerY: root.r; centerRadius: root.r; focalX: centerX; focalY: centerY
            GradientStop { position: 0; color: Qt.alpha(root.tone, root.strength) }
            GradientStop { position: 0.55; color: Qt.alpha(root.tone, root.strength * 0.42) }
            GradientStop { position: 1; color: Qt.alpha(root.tone, 0) }
        }
        PathAngleArc { centerX: root.r; centerY: root.r; radiusX: root.r; radiusY: root.r; startAngle: 0; sweepAngle: 360 }
    }
}
