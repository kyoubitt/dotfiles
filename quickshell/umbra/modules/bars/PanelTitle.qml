import QtQuick

// The top line of every panel: its name, one quiet line under it when there is something to say, buttons on the right.
Item {
    id: root
    property string title: ""
    property string sub: ""
    default property alias buttons: row.data
    width: parent?.width ?? 300; height: sub !== "" ? 42 : 34
    Column {
        x: 4; anchors.verticalCenter: parent.verticalCenter
        width: root.width - row.width - 16
        BarText { width: parent.width; elide: Text.ElideRight; text: root.title; font.pixelSize: BarStyle.px(17); font.weight: Font.DemiBold }
        BarText { visible: root.sub !== ""; width: parent.width; elide: Text.ElideRight; text: root.sub; font.pixelSize: BarStyle.px(12); color: BarStyle.subtext }
    }
    Row { id: row; anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 6 }
}
