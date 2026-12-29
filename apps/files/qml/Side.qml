import QtQuick

// Your folders and the drives. Everything here can be dropped on.
Rectangle {
    id: root
    property string here
    signal go(string path, bool tab)
    signal menu(var spec, point at)
    signal dropped(var drop, string path)
    color: Look.card; radius: Look.large
    clip: true

    component Place: Item {
        id: pl
        property string icon
        property string name
        property string path
        property var drive: null
        readonly property bool on: path !== "" && root.here === path
        readonly property bool hot: ma.containsMouse || dropper.containsDrag
        width: parent.width; height: drive ? 52 : 38
        Rectangle { anchors.fill: parent; radius: Look.medium; color: pl.on ? Look.cardHigh : Look.text; opacity: pl.on ? 1 : pl.hot ? 0.07 : 0; Behavior on opacity { NumberAnimation { duration: Look.ms(110) } } }
        Rectangle { visible: dropper.containsDrag; anchors.fill: parent; radius: Look.medium; color: "transparent"; border.width: 2; border.color: Look.accent }
        Icon { id: pi; x: 12; y: (pl.drive ? 26 : parent.height / 2) - height / 2; name: pl.icon; size: 20; fill: pl.on ? 1 : 0; color: pl.on ? Look.accent : Look.subtext }
        Txt { x: 42; y: pl.drive ? 7 : 0; height: pl.drive ? 20 : parent.height; width: parent.width - x - (ej.visible ? 40 : 10); elide: Text.ElideRight; text: pl.name; font.weight: pl.on ? Font.DemiBold : Font.Normal }
        MouseArea {
            id: ma
            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            onClicked: m => {
                if (m.button === Qt.RightButton) {
                    if (pl.path === "") return
                    const l = [{ i: "tab", t: "Open in a new tab", f: () => root.go(pl.path, true) }]
                    if (pl.drive?.canEject && pl.drive.mounted) l.push({ i: "eject", t: "Eject", f: () => Places.eject(pl.drive.id) })
                    root.menu(l, ma.mapToItem(null, m.x, m.y))
                } else if (pl.drive && !pl.drive.mounted) Places.mount(pl.drive.id)
                else root.go(pl.path, m.button === Qt.MiddleButton)
            }
        }
        Loader {
            active: !!pl.drive && pl.drive.mounted; x: 42; y: 28
            sourceComponent: Column {
                spacing: 4
                readonly property real used: pl.drive.total > 0 ? 1 - pl.drive.free / pl.drive.total : 0
                Rectangle { width: pl.width - 42 - (ej.visible ? 44 : 14); height: 4; radius: 2; color: Look.cardHigh; Rectangle { width: Math.max(4, parent.width * parent.parent.used); height: 4; radius: 2; color: parent.parent.used > 0.92 ? Look.danger : parent.parent.used > 0.8 ? Look.warning : Look.accent } }
                Txt { text: Desk.bytes(pl.drive.free) + " free"; font.pixelSize: Look.px(11); color: Look.subtext }
            }
        }
        Txt { visible: !!pl.drive && !pl.drive.mounted; x: 42; y: 27; text: pl.drive ? Desk.bytes(pl.drive.total) + ", click to open" : ""; font.pixelSize: Look.px(11); color: Look.subtext }
        Btn { id: ej; visible: !!pl.drive && pl.drive.canEject && pl.drive.mounted; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } size: 32; iconSize: 18; icon: "eject"; onTapped: Places.eject(pl.drive.id) }
        DropArea { id: dropper; anchors.fill: parent; keys: ["text/uri-list"]; enabled: pl.path !== ""; onDropped: d => root.dropped(d, pl.path) }
    }

    Flickable {
        anchors { fill: parent; margins: 10 }
        contentHeight: col.height; boundsBehavior: Flickable.StopAtBounds
        Column {
            id: col
            width: parent.width; spacing: 2
            Repeater { model: Places.folders; delegate: Place { required property var modelData; icon: modelData.icon; name: modelData.name; path: modelData.path } }
            Item { width: 1; height: 10 }
            Txt { x: 12; height: 26; text: "Drives"; font.pixelSize: Look.px(12); font.weight: Font.DemiBold; color: Look.subtext }
            Repeater { model: Places.drives; delegate: Place { required property var modelData; icon: modelData.icon; name: modelData.name; path: modelData.path; drive: modelData } }
        }
    }
}
