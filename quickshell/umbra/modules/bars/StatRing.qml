import QtQuick
import QtQuick.Shapes

// One reading as an open ring: what it is in the middle, the number under it. The lock screen's and the side panel's.
Item {
    id: root
    property string icon
    property string label
    property string value: Math.round(level * 100) + "%"
    property real level: 0
    property real warnAt: 0.9
    property real size: 64
    property real stroke: 6
    property bool big: false            // the number in the ring, what it is in the gap at the foot
    readonly property color tone: level >= warnAt ? BarStyle.danger : BarStyle.accent
    implicitWidth: size; implicitHeight: size + 24
    property real shown: Math.max(0, Math.min(1, level))
    Behavior on shown { NumberAnimation { duration: BarStyle.ms(600); easing.type: Easing.OutCubic } }

    Shape {
        id: ring
        width: root.size; height: root.size; anchors.horizontalCenter: parent.horizontalCenter
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: root.stroke; strokeColor: BarStyle.cardHigh; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: root.size / 2; centerY: root.size / 2; radiusX: (root.size - root.stroke) / 2; radiusY: radiusX; startAngle: 135; sweepAngle: 270 }
        }
        ShapePath {
            strokeWidth: root.stroke; strokeColor: root.tone; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: root.size / 2; centerY: root.size / 2; radiusX: (root.size - root.stroke) / 2; radiusY: radiusX; startAngle: 135; sweepAngle: 270 * Math.max(0.004, root.shown) }
        }
    }
    Column {
        visible: root.big; anchors.centerIn: ring; anchors.verticalCenterOffset: -2
        BarText { anchors.horizontalCenter: parent.horizontalCenter; text: root.value; font.pixelSize: Math.round(root.size * 0.25); font.weight: Font.Bold; font.features: { "tnum": 1 } }
        BarText { anchors.horizontalCenter: parent.horizontalCenter; text: root.label; font.pixelSize: BarStyle.px(12); color: BarStyle.subtext }
    }
    BarIcon { visible: root.big; anchors { horizontalCenter: ring.horizontalCenter; bottom: ring.bottom; bottomMargin: -1 } name: root.icon; size: Math.round(root.size * 0.17); fill: 1; color: root.tone }
    BarIcon { visible: !root.big; anchors.centerIn: ring; name: root.icon; size: Math.round(root.size * 0.34); fill: 1; color: BarStyle.text }
    BarText { visible: !root.big; anchors { horizontalCenter: parent.horizontalCenter; top: ring.bottom; topMargin: 2 } text: root.value; font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
}
