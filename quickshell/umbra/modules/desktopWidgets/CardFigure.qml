import QtQuick
import qs.modules.bars

// The big number on a desktop card, with its unit small beside it.
Row {
    id: root
    property string text: ""
    property string unit: ""
    property real size: 44
    property color color: BarStyle.text
    spacing: 2
    BarText { id: n; text: root.text; color: root.color; font.pixelSize: BarStyle.px(root.size); font.weight: Font.Normal; font.features: { "tnum": 1 } }
    BarText { visible: root.unit !== ""; y: n.y + n.baselineOffset - baselineOffset + n.drop - drop; text: root.unit; color: root.color; opacity: 0.7; font.pixelSize: BarStyle.px(root.size * 0.42) }
}
