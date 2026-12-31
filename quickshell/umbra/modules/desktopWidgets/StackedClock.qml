import QtQuick
import qs.services
import qs.modules.bars

// The day, the date and the time under one another, straight on the wallpaper.
Column {
    readonly property date now: DateTime.clock.date
    id: root
    readonly property color dim: Qt.tint(WallustTheme.rawBackground, Qt.alpha(WallustTheme.textPrimary, 0.52))
    BarText { text: Qt.locale().toString(root.now, "dddd").toUpperCase(); font.pixelSize: BarStyle.px(17); font.weight: Font.Normal; color: root.dim }
    BarText { text: Qt.locale().toString(root.now, "d MMM"); font.pixelSize: BarStyle.px(47); font.weight: Font.Normal; lineHeight: 52; color: root.dim }
    BarText { text: DateTime.time.replace(/\s*[ap]m$/i, ""); font.pixelSize: BarStyle.px(70); font.weight: Font.Medium; lineHeight: 74; color: WallustTheme.textPrimary }
}
