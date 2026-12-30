import QtQuick
import qs.services
import qs.modules.bars

// Behind the lock screen and the power menu, as on the login screen: the wallpaper as it is, under a veil as strong as white
// digits need on it, a little stronger once there is something to read (`open`).
Item {
    id: root
    property bool open: false
    property bool bare: false           // without the veil: the power menu lays its own over the glass
    Rectangle { anchors.fill: parent; color: "#08080a" }
    Image {
        anchors.fill: parent
        source: root.width > 0 ? Wallpapers.effectiveWallpaperUrl : ""
        sourceSize: Qt.size(root.width, root.height); fillMode: Image.PreserveAspectCrop; asynchronous: true
    }
    Rectangle {
        anchors.fill: parent; visible: !root.bare; color: "#000000"; opacity: (root.open ? 0.3 : 0.15) + 0.35 * BarStyle.glare
        Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    }
}
