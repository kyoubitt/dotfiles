import QtQuick
import qs.services
import Quickshell.Widgets
import qs.modules.bars

// Settings > Look: the themes, each as a small desktop: one of its wallpapers with the bar and an open panel in its colours.
Flow {
    id: root
    spacing: 12
    readonly property int across: width > 500 ? 4 : 3
    Repeater {
        model: [{ id: "wallpaper", name: "From wallpaper", picture: WallpaperState.current, back: String(WallustTheme.rawBackground), ink: String(WallustTheme.textPrimary), accent: String(WallustTheme.wallAccent) }].concat(Themes.list)
        delegate: Item {
            id: tile
            required property var modelData
            readonly property bool on: Themes.current === modelData.id
            // while another theme is on, "From wallpaper" has no colours of its own to show
            readonly property bool plain: modelData.id === "wallpaper" && !on
            readonly property color back: modelData.back
            readonly property color ink: modelData.ink
            width: Math.floor((root.width - (root.across - 1) * 12) / root.across); height: desk.height + 32
            ClippingRectangle {
                id: desk
                width: parent.width; height: Math.round(width * 0.6); radius: BarStyle.radiusMedium; color: tile.back
                scale: tap.pressed ? 0.97 : 1; Behavior on scale { NumberAnimation { duration: BarStyle.ms(90) } }
                Image { anchors.fill: parent; source: { const p = tile.modelData.picture ?? ""; return p === "" ? "" : WallpaperState.thumbUrl(p) || "file://" + p } fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 360 }
                // the bar, grown into a panel
                Rectangle { visible: !tile.plain; width: parent.width; height: 11; color: Qt.alpha(tile.back, 0.92)
                    Row { x: 7; spacing: 4; anchors.verticalCenter: parent.verticalCenter; Repeater { model: 3; Rectangle { required property int index; width: index ? 3 : 9; height: 3; radius: 1.5; color: index ? tile.ink : tile.modelData.accent } } } }
                Rectangle {
                    visible: !tile.plain
                    anchors { right: parent.right; top: parent.top; topMargin: 5; rightMargin: 8 } width: Math.round(parent.width * 0.44); height: Math.round(parent.height * 0.68); radius: 7; color: Qt.alpha(tile.back, 0.92)
                    BarText { x: 8; y: 7; text: "Aa"; font.pixelSize: Math.round(parent.height * 0.34); font.hintingPreference: Font.PreferDefaultHinting; font.weight: Font.Bold; color: tile.ink }
                    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 8 } height: 5; radius: 2.5; color: Qt.alpha(tile.ink, 0.22); Rectangle { width: parent.width * 0.62; height: 5; radius: 2.5; color: tile.modelData.accent } }
                }
                Rectangle { anchors.fill: parent; color: "white"; opacity: hov.hovered && !tile.on ? 0.08 : 0 }
            }
            Rectangle {
                y: desk.height + 5; anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width, name.implicitWidth + 20); height: 24; radius: BarStyle.radiusSmall; color: tile.on ? BarStyle.accent : "transparent"
                BarText { id: name; anchors.centerIn: parent; width: Math.min(implicitWidth, tile.width - 4); elide: Text.ElideRight; text: tile.modelData.name; font.pixelSize: BarStyle.px(12); color: tile.on ? BarStyle.inkOnAccent : BarStyle.subtext; font.weight: tile.on ? Font.Bold : Font.Medium }
            }
            HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
            TapHandler { id: tap; onTapped: Themes.pick(tile.modelData.id) }
        }
    }
}
