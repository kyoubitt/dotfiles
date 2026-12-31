import QtQuick
import Quickshell.Widgets
import qs.modules.music

// A picture: sharp at its size, a plain tile with an icon while there is none.
ClippingRectangle {
    id: root
    property string url: ""
    property real size: 40
    property bool round: false
    property string icon: "music_note"
    property bool fresh: false                 // a file that may change under the same name: don't keep it
    readonly property bool shown: pic.status === Image.Ready
    width: size; height: size
    radius: round ? size / 2 : size >= 300 ? 8 : size >= 100 ? 6 : size >= 40 ? 4 : 3
    color: OrbitStyle.hover
    OrbitIcon { visible: !root.shown; anchors.centerIn: parent; name: root.icon; size: Math.max(12, Math.round(root.size * 0.42)); color: OrbitStyle.faint }
    Image {
        id: pic
        anchors.fill: parent
        source: root.fresh ? root.url : CoverCache.src(root.url)
        sourceSize: Qt.size(Math.ceil(root.size * Screen.devicePixelRatio), Math.ceil(root.size * Screen.devicePixelRatio))
        fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: true; cache: !root.fresh
    }
}
