import QtQuick
import QtQuick.Effects
import Quickshell
import qs.services
import qs.modules.bars

// Behind the lock screen and the power menu, as on the login screen: the wallpaper as it is, under a veil as strong as white
// digits need on it, a little stronger once there is something to read (`open`).
Item {
    id: root
    property bool open: false
    property string cover: ""           // the picture of a song: its colours lie over the wallpaper while it plays
    property bool soft: false           // the wallpaper out of focus
    property bool bare: false           // without the veil: the power menu lays its own over the glass
    Rectangle { anchors.fill: parent; color: "#08080a" }
    Image {
        id: paper
        anchors.fill: parent; visible: !root.soft
        source: root.width > 0 ? Wallpapers.effectiveWallpaperUrl : ""
        sourceSize: Qt.size(root.width, root.height); fillMode: Image.PreserveAspectCrop; asynchronous: true
    }
    // blurred small and stretched: soft all the way, and cheap
    Item {
        anchors.fill: parent; visible: root.soft; clip: true
        MultiEffect { anchors.fill: parent; anchors.margins: -64; source: paper; autoPaddingEnabled: false; blurEnabled: true; blur: 1; blurMax: 64; blurMultiplier: 1 }
    }
    ColorQuantizer { id: seen; depth: 2; rescaleSize: 32; source: root.cover }
    // deep enough for white words, whatever the picture is like
    function deep(c: color): color { return Qt.hsva(Math.max(0, c.hsvHue), Math.min(0.8, c.hsvSaturation * 1.15), Math.min(0.34, Math.max(0.12, c.hsvValue * 0.55)), 1) }
    readonly property var tones: [...seen.colors].sort((a, b) => b.hsvSaturation * b.hsvValue - a.hsvSaturation * a.hsvValue)
    readonly property bool tinted: cover !== "" && tones.length > 0
    property color high: "black"
    property color low: "black"
    onTonesChanged: if (tones.length > 0) { high = deep(tones[0]); low = deep(tones[Math.min(1, tones.length - 1)]) }
    Behavior on high { ColorAnimation { duration: 240 } }
    Behavior on low { ColorAnimation { duration: 240 } }
    Rectangle {
        anchors.fill: parent; opacity: root.tinted ? 0.62 : 0; visible: opacity > 0
        gradient: Gradient { GradientStop { position: 0; color: root.high } GradientStop { position: 1; color: root.low } }
        Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    }
    Rectangle {
        anchors.fill: parent; visible: !root.bare; color: "#000000"; opacity: (root.open ? 0.3 : 0.15) + 0.35 * BarStyle.glare
        Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    }
}
