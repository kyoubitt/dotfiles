import QtQuick
import qs.modules.music

// A label, a title and a row of covers that scrolls sideways.
Item {
    id: root
    property string label: ""
    property string title: ""
    property var model: []
    property string kind: "playlist"          // or "mixed": each entry says its own kind
    property int artSize: 184
    width: parent ? parent.width : 600
    visible: (model?.length ?? 0) > 0
    height: visible ? 64 + artSize + 52 : 0
    OText { y: 0; height: 16; text: root.label.toUpperCase(); font.pixelSize: 11; font.letterSpacing: 1.2; color: Qt.rgba(1, 1, 1, 0.5) }
    OText { y: 20; height: 28; text: root.title; font.pixelSize: 20; font.weight: Font.DemiBold }
    ListView {
        y: 64; width: parent.width; height: root.artSize + 52
        orientation: ListView.Horizontal; spacing: 20; clip: true; boundsBehavior: Flickable.StopAtBounds
        model: root.model
        delegate: Card2 {
            required property var modelData
            item: root.kind === "mixed" ? modelData.item : modelData
            kind: root.kind === "mixed" ? modelData.kind : root.kind
            artSize: root.artSize
        }
    }
}
