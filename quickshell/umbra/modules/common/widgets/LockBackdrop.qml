import QtQuick
import QtQuick.Effects
import qs.services
import qs.modules.bars

// What is behind the lock screen, the values of serpantinum's LockBackdrop (ilyamiro): the wallpaper soft and a little
// richer in colour, dark while only the clock shows, lighter but softer once the panel is `open`. The power menu takes the
// wallpaper as it is (`sharp`). A wallpaper changed while locked shows up at once.
Item {
    id: root
    property bool sharp: false
    property bool open: false
    property bool still: false          // no movement: while it opens or goes

    Rectangle { anchors.fill: parent; color: "#08080a" }

    Image {
        anchors.fill: parent; visible: root.sharp
        source: root.sharp && root.width > 0 ? Wallpapers.effectiveWallpaperUrl : ""
        sourceSize: Qt.size(root.width, root.height); fillMode: Image.PreserveAspectCrop; asynchronous: true
    }

    // Blurred at half the size and drawn twice as large: nobody can tell, and it is a quarter of the work.
    // The picture itself is read at a quarter: the blur hides that too.
    Item {
        id: half
        width: Math.ceil(root.width / 2); height: Math.ceil(root.height / 2); visible: false
        Image {
            anchors.fill: parent
            source: !root.sharp && root.width > 0 ? Wallpapers.effectiveWallpaperUrl : ""
            sourceSize: Qt.size(Math.round(root.width / 4), Math.round(root.height / 4)); fillMode: Image.PreserveAspectCrop; asynchronous: true; mipmap: true
        }
    }
    MultiEffect {
        width: half.width; height: half.height; transformOrigin: Item.TopLeft; scale: 2
        visible: !root.sharp; source: half; autoPaddingEnabled: false
        blurEnabled: true; blurMax: 32; saturation: 0.25; contrast: 0.06; brightness: 0.02
        blur: root.open ? 1 : 0.72
        Behavior on blur { enabled: !root.still; NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
    }
    Rectangle {
        anchors.fill: parent; visible: !root.sharp; color: "#08080a"; opacity: root.open ? 0.14 + 0.46 * BarStyle.glare : 0.38 + 0.22 * BarStyle.glare      // white digits need more of it over a pale picture
        Behavior on opacity { enabled: !root.still; NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
    }
}
