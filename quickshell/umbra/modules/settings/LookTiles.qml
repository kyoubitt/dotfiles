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
            width: Math.floor((root.width - 20) / 3); height: 138
            ClippingRectangle {
                id: face
                width: parent.width; height: 104; radius: BarStyle.radiusMedium; color: "#000000"
                Image { id: pic; anchors.fill: parent; source: WallpaperState.thumbUrl(WallpaperState.current) || "file://" + WallpaperState.still; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 480 }
                Item {
                    id: pane
                    x: Math.round(parent.width * 0.2); width: Math.round(parent.width * 0.6); height: 74
                    ShaderEffectSource { id: piece; visible: false; sourceItem: pic; sourceRect: Qt.rect(pane.x, 0, pane.width, pane.height); width: pane.width; height: pane.height }
                    MultiEffect { anchors.fill: parent; visible: tile.v === "frosted"; source: piece; blurEnabled: true; blur: 1; blurMax: 28; autoPaddingEnabled: false }
                    GlassSheet { anchors.fill: parent; radius: 14; flare: 10; color: Qt.alpha(tile.v === "dark" ? BarStyle.surface : BarStyle.deepShade, BarStyle.thick(BarStyle.deepShade, 0.73, tile.v)) }
                    BarText { x: 14; y: 8; text: "Aa"; font.pixelSize: BarStyle.px(24); font.weight: Font.Bold }
                    Rectangle { x: 14; y: 50; width: pane.width - 28; height: 6; radius: 3; color: BarStyle.track; Rectangle { width: parent.width * 0.6; height: 6; radius: 3; color: BarStyle.text } }
                }
            }
            Rectangle { width: parent.width; height: 104; radius: BarStyle.radiusMedium; color: "white"; opacity: hov.hovered && !tile.on ? 0.08 : 0 }
            Rectangle {
                y: 110; anchors.horizontalCenter: parent.horizontalCenter; width: name.implicitWidth + 24; height: 26; radius: BarStyle.radiusSmall; color: tile.on ? BarStyle.accent : "transparent"
                BarText { id: name; anchors.centerIn: parent; text: tile.modelData.l; font.weight: tile.on ? Font.Bold : Font.Medium; color: tile.on ? BarStyle.inkOnAccent : BarStyle.text }
            }
            HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: Config.setNestedValue("bars.glass.style", tile.v) }
        }
    }
}
