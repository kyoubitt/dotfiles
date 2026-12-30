import QtQuick
import qs.modules.common

// Your picture in a circle, 200 wide; the first of these files that loads. A figure when there is none.
ImageBox {
    id: root
    readonly property var files: [Config.options?.account?.avatar ?? "", ...Directories.userAvatarPaths].filter(p => p)
    property int at: 0
    onFilesChanged: at = 0
    size: 200; width: 200; height: 200; cornerRadius: 100; imageRadius: 100
    source: probe.status === Image.Ready ? String(probe.source) : ""
    backgroundColor: source === "" ? LockTheme.surface1 : "transparent"
    Image { id: probe; visible: false; asynchronous: true; sourceSize: Qt.size(200, 200); source: root.at < root.files.length ? "file://" + root.files[root.at] : ""; onStatusChanged: if (status === Image.Error) root.at++ }
    Text { anchors.centerIn: parent; visible: root.source === ""; text: "󰀉"; font.family: LockTheme.iconFont; font.pixelSize: 100; color: LockTheme.text }
}
