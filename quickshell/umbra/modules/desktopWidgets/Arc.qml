import QtQuick
import QtQuick.Shapes

// A ring that fills clockwise from the top over a faint track of its own colour.
Item {
    id: root
    property real level: 0
    property real thick: 10
    property color color: "white"
    property real shown: Math.max(0, Math.min(1, level))
    Behavior on shown { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
    Shape {
        anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
        ShapePath { strokeWidth: root.thick; fillColor: "transparent"; strokeColor: Qt.alpha(root.color, 0.17); PathAngleArc { centerX: root.width / 2; centerY: root.height / 2; radiusX: (root.width - root.thick) / 2; radiusY: radiusX; startAngle: 0; sweepAngle: 360 } }
        ShapePath { strokeWidth: root.shown > 0 ? root.thick : -1; fillColor: "transparent"; strokeColor: root.color; capStyle: ShapePath.RoundCap; PathAngleArc { centerX: root.width / 2; centerY: root.height / 2; radiusX: (root.width - root.thick) / 2; radiusY: radiusX; startAngle: -90; sweepAngle: 360 * root.shown } }
    }
}
