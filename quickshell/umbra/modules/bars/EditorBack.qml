import QtQuick
import QtQuick.Effects
import qs.services
import qs.modules.common

// What both editors stand on: the wallpaper, sharp, with no windows in the way, and softened behind everything in `shapes`
// (white copies of the sheets, so the glass in an editor looks as it does on the desktop). The strip above `from` stays open.
Item {
    id: root
    anchors.fill: parent
    default property alias shapes: mask.data
    property real from: 0
    readonly property Item picture: pic

    Item {
        id: view
        y: root.from; width: parent.width; height: parent.height - root.from; clip: true
        Rectangle { anchors.fill: parent; color: "#26262a" }
        Image { id: pic; y: -root.from; width: root.width; height: root.height; source: Wallpapers.effectiveWallpaperUrl; fillMode: Image.PreserveAspectCrop; sourceSize.width: root.width; asynchronous: true }
    }
    ShaderEffectSource { id: small; visible: false; anchors.fill: parent; sourceItem: pic; textureSize: Qt.size(root.width / 4, root.height / 4); smooth: true }
    Item { id: mask; anchors.fill: parent; visible: false; layer.enabled: true }
    MultiEffect { anchors.fill: parent; visible: BarStyle.blur; source: small; blurEnabled: true; blur: 1; blurMax: 48; autoPaddingEnabled: false; maskEnabled: true; maskSource: mask }
}
