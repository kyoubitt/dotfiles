import QtQuick
import qs.services
import Quickshell.Widgets
import qs.modules.bars

// Settings > Look: the themes, each a small pane in its own colours.
Flow {
    id: root
    spacing: 10
    Repeater {
        model: [{ id: "wallpaper", name: "From wallpaper", back: "#101014", ink: "#e9e9ee", accent: String(WallustTheme.wallAccent) }].concat(Themes.list)
        delegate: Item {
            id: tile
            required property var modelData
            readonly property bool on: Themes.current === modelData.id
            width: Math.floor((root.width - 30) / 4); height: 98
            ClippingRectangle {
                width: parent.width; height: 70; radius: BarStyle.radiusMedium
                color: tile.modelData.back
                Image { anchors.fill: parent; visible: tile.modelData.id === "wallpaper"; source: visible ? WallpaperState.thumbUrl(WallpaperState.current) || "file://" + WallpaperState.current : ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 320 }
                Rectangle { x: 12; y: 12; width: parent.width * 0.5; height: 7; radius: 3.5; color: tile.modelData.ink; opacity: 0.9 }
                Rectangle { x: 12; y: 25; width: parent.width * 0.32; height: 7; radius: 3.5; color: tile.modelData.ink; opacity: 0.45 }
                Rectangle { x: 12; y: 46; width: 40; height: 12; radius: 6; color: tile.modelData.accent }
            }
            Rectangle { width: parent.width; height: 70; radius: BarStyle.radiusMedium; color: "transparent"; border.width: tile.on ? 2 : hov.hovered ? 1 : 0; border.color: tile.on ? BarStyle.accent : BarStyle.faint }
            BarText { y: 75; width: parent.width; elide: Text.ElideRight; horizontalAlignment: Text.AlignHCenter; text: tile.modelData.name; font.pixelSize: BarStyle.px(12); color: tile.on ? BarStyle.accent : BarStyle.subtext; font.weight: tile.on ? Font.DemiBold : Font.Medium }
            HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: Themes.pick(tile.modelData.id) }
        }
    }
}
