import QtQuick
import qs.modules.music

// Grey lines where songs will be, while they load.
Column {
    id: root
    property int rows: 10
    property real lead: 80
    Repeater {
        model: root.rows
        delegate: Item {
            required property int index
            width: root.width; height: OrbitStyle.row; opacity: 1 - index * 0.08
            Rectangle { visible: root.lead > 40; x: root.lead - 36; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 8; radius: 4; color: OrbitStyle.press }
            Rectangle { x: root.lead; anchors.verticalCenter: parent.verticalCenter; width: 120 + (index * 53) % 140; height: 12; radius: 6; color: OrbitStyle.press }
            Rectangle { x: root.lead + (root.width - root.lead) * 0.52; anchors.verticalCenter: parent.verticalCenter; width: 70 + (index * 31) % 80; height: 12; radius: 6; color: OrbitStyle.hover }
        }
    }
}
