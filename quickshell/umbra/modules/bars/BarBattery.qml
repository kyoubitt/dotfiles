import QtQuick
import QtQuick.Shapes

// The battery as a ring: it fills round from the top, and a bolt sits in the middle while it charges.
Item {
    id: root
    property real level: 1
    property bool charging: false
    property color tone: BarStyle.text
    implicitWidth: 18; implicitHeight: 18
    property real sweep: 360 * Math.max(0.02, Math.min(1, level))
    Behavior on sweep { NumberAnimation { duration: BarStyle.motionSlow; easing.type: Easing.OutCubic } }
    component Arc: ShapePath {
        id: arc
        property real sweep: 360
        fillColor: "transparent"; strokeWidth: 2.5; capStyle: ShapePath.RoundCap
        PathAngleArc { centerX: 9; centerY: 9; radiusX: 7.25; radiusY: 7.25; startAngle: -90; sweepAngle: arc.sweep }
    }
    Shape {
        anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
        Arc { strokeColor: Qt.alpha(root.tone, 0.25) }
        Arc { strokeColor: root.tone; sweep: root.sweep }
    }
    BarIcon { visible: root.charging; anchors.centerIn: parent; name: "bolt"; size: 11; fill: 1; color: root.tone }
}
