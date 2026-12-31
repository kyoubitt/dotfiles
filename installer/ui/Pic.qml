import QtQuick
import QtQuick.Effects
// a picture with round corners
Item {
    id: pic
    property url source
    property bool chosen: false
    property real r: 14
    Image { id: image; anchors.fill: parent; source: pic.source; asynchronous: true; fillMode: Image.PreserveAspectCrop; visible: false; mipmap: true; layer.enabled: true; layer.textureSize: Qt.size(width * 2, height * 2) }
    Rectangle { id: shape; anchors.fill: parent; radius: pic.r; visible: false; layer.enabled: true; layer.textureSize: Qt.size(width * 2, height * 2) }
    MultiEffect { source: image; anchors.fill: parent; maskEnabled: true; maskSource: shape; maskThresholdMin: 0.4; maskSpreadAtMin: 0.6 }
    Rectangle { visible: pic.chosen; anchors.fill: parent; anchors.margins: -4; radius: pic.r + 4; color: "transparent"; border.width: 2.5; border.color: Look.accent }
}
