import QtQuick
import qs.modules.music

// A few numbers next to each other, large, with what they are under them. model: [{ n, l }]
Flow {
    id: root
    property var model: []
    readonly property int across: width >= 860 ? 4 : 2
    spacing: 0
    Repeater {
        model: root.model
        delegate: Item {
            required property var modelData
            width: Math.floor(root.width / root.across); height: 88
            Label { width: parent.width - 16; height: 48; size: 36; text: parent.modelData.n }
            Label { y: 48; width: parent.width - 16; height: 24; color: OrbitStyle.sub; text: parent.modelData.l }
        }
    }
}
