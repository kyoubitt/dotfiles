import QtQuick
import QtQuick.Shapes

// A small battery with its real level in it; a bolt cuts through while it charges.
Item {
    id: root
    property real level: 1
    property bool charging: false
    property color color: BarStyle.text
    property color tone: color
    implicitWidth: 27; implicitHeight: 13
    Rectangle {
        width: 24; height: 13; radius: 4; color: "transparent"; border.width: 1.5; border.color: Qt.alpha(root.color, 0.5)
        Rectangle {
            x: 3; y: 3; height: 7; radius: 2; color: root.tone
            width: Math.max(2, 18 * Math.max(0, Math.min(1, root.level)))
            Behavior on width { NumberAnimation { duration: BarStyle.motionSlow; easing.type: Easing.OutCubic } }
        }
    }
    Rectangle { x: 25; y: 4; width: 2; height: 5; radius: 1; color: Qt.alpha(root.color, 0.5) }
    Shape {
        visible: root.charging; x: 6; y: -2; width: 12; height: 17
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: root.color; strokeColor: BarStyle.surface; strokeWidth: 1.5; joinStyle: ShapePath.RoundJoin
            PathSvg { path: "M7.6 0.8 L1.8 9.4 L5.6 9.4 L4.4 16.2 L10.2 7.6 L6.4 7.6 Z" }
        }
    }
}
