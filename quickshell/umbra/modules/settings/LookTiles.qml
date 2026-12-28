import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.modules.common
import qs.modules.bars

// The three looks as three pieces of the desktop, each with a panel made that way.
Row {
    id: root
    spacing: 10
    Repeater {
        model: BarStyle.looks
        delegate: Item {
            id: tile
            required property var modelData
            readonly property string v: modelData.v
            readonly property bool on: BarStyle.glassStyle === v
            width: Math.floor((root.width - 20) / 3); height: 132
            ClippingRectangle {
                id: face
                width: parent.width; height: 104; radius: BarStyle.radiusMedium; color: "#000000"
                Image { id: pic; anchors.fill: parent; source: WallpaperState.thumbUrl(WallpaperState.current) || "file://" + WallpaperState.current; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 480 }
                Item {
                    id: pane
                    x: Math.round(parent.width * 0.2); width: Math.round(parent.width * 0.6); height: 74
                    ShaderEffectSource { id: piece; visible: false; sourceItem: pic; sourceRect: Qt.rect(pane.x, 0, pane.width, pane.height); width: pane.width; height: pane.height }
                    MultiEffect { anchors.fill: parent; visible: tile.v === "frosted"; source: piece; blurEnabled: true; blur: 1; blurMax: 28; autoPaddingEnabled: false }
                    GlassSheet { anchors.fill: parent; radius: 14; flare: 10; color: Qt.alpha(BarStyle.surface, tile.v === "dark" ? 1 : tile.v === "clear" ? 0.38 : 0.6) }
                    Column {
                        x: 16; y: 14; spacing: 7
                        Rectangle { width: pane.width * 0.5; height: 8; radius: 4; color: BarStyle.text }
                        Rectangle { width: pane.width * 0.34; height: 6; radius: 3; color: BarStyle.subtext; opacity: 0.7 }
                        Rectangle { width: 34; height: 14; radius: 7; color: BarStyle.accent }
                    }
                }
            }
            Rectangle { width: parent.width; height: 104; radius: BarStyle.radiusMedium; color: "transparent"; border.width: tile.on ? 2.5 : hov.hovered ? 1 : 0; border.color: tile.on ? BarStyle.accent : BarStyle.faint }
            BarText { y: 109; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: tile.modelData.l; font.weight: tile.on ? Font.DemiBold : Font.Medium; color: tile.on ? BarStyle.accent : BarStyle.text }
            HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: Config.setNestedValue("bars.glass.style", tile.v) }
        }
    }
}
