import QtQuick
import QtQuick.Effects
import qs.services
import qs.modules.bars

// Behind it all: the wallpaper, nearly as it is, a little softer behind the open panel. On the way out it is the desktop.
Item {
    id: root
    property bool open: false
    property bool leaving: false
    property real reveal: 1                 // to 0 on the way out: the desktop comes back into focus
    property Item desk: null                // the picture of the desktop, an Image
    readonly property bool pictured: desk?.status === Image.Ready
    property real amount: open ? 0.32 : 0.1
    Behavior on amount { enabled: !root.leaving; NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }

    Rectangle { anchors.fill: parent; color: LockTheme.crust }
    Image {
        id: paper
        anchors.fill: parent; source: root.width > 0 ? Wallpapers.effectiveWallpaperUrl : ""
        sourceSize: Qt.size(root.width, root.height); fillMode: Image.PreserveAspectCrop; asynchronous: true
    }
    ShaderEffectSource { id: still; anchors.fill: parent; visible: root.leaving && root.pictured; sourceItem: root.pictured ? root.desk : null }
    MultiEffect {
        anchors.fill: parent; source: paper; autoPaddingEnabled: false
        blurEnabled: true; blurMax: 48; blur: root.amount; saturation: 0.1
        opacity: root.reveal; visible: opacity > 0.01
    }
    Rectangle {
        anchors.fill: parent; color: LockTheme.crust; opacity: (root.open ? 0.2 : 0.14 + 0.3 * BarStyle.glare) * root.reveal
        Behavior on opacity { enabled: !root.leaving; NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
    }
}
