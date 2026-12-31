import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.modules.common
import qs.modules.bars

// The three looks as three pieces of the desktop, each with a panel made that way.
Row {
    id: root
    spacing: 10
    // where the picture has most going on: over a plain sky the three would look the same
    property point busy: Qt.point(0.5, 0.5)
    readonly property string file: WallpaperState.thumbUrl(WallpaperState.current) || "file://" + WallpaperState.still
    readonly property int faceW: Math.floor((width - 20) / 3)
    Canvas {
        id: look
        parent: root.parent; width: 48; height: 30; opacity: 0
        property string file: root.file
        onFileChanged: if (isImageLoaded(file)) requestPaint(); else loadImage(file)
        onAvailableChanged: if (available) loadImage(file)
        onImageLoaded: requestPaint()
        onPaint: {
            if (!isImageLoaded(file)) return
            const c = getContext("2d"); c.drawImage(file, 0, 0, 48, 30)
            const d = c.getImageData(0, 0, 48, 30).data, at = (x, y) => { const i = (y * 48 + x) * 4; return 0.3 * d[i] + 0.59 * d[i + 1] + 0.11 * d[i + 2] }
            let best = -1, spot = Qt.point(0.5, 0.5)
            for (let y = 0; y <= 16; y += 2) for (let x = 0; x <= 30; x += 2) {
                let sum = 0
                for (let j = 0; j < 13; j++) for (let i = 0; i < 17; i++) sum += Math.abs(at(x + i, y + j) - at(x + i + 1, y + j)) + Math.abs(at(x + i, y + j) - at(x + i, y + j + 1))
                if (sum > best) { best = sum; spot = Qt.point((x + 9) / 48, (y + 7) / 30) }
            }
            root.busy = spot
        }
    }
    Repeater {
        model: BarStyle.looks
        delegate: Item {
            id: tile
            required property var modelData
            readonly property string v: modelData.v
            readonly property bool on: BarStyle.glassStyle === v
            width: root.faceW; height: 138
            ClippingRectangle {
                id: face
                width: parent.width; height: 104; radius: BarStyle.radiusMedium; color: "#000000"
                Image {
                    id: pic
                    width: Math.round(face.width * 1.6); height: Math.round(face.height * 1.6)
                    x: Math.round(Math.max(face.width - width, Math.min(0, pane.x + pane.width / 2 - root.busy.x * width))); y: Math.round(Math.max(face.height - height, Math.min(0, pane.height / 2 - root.busy.y * height)))
                    source: root.file; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 480 }
                Item {
                    id: pane
                    x: Math.round(parent.width * 0.2); width: Math.round(parent.width * 0.6); height: 74
                    ShaderEffectSource { id: piece; visible: false; sourceItem: pic; sourceRect: Qt.rect(pane.x - pic.x, -pic.y, pane.width, pane.height); width: pane.width; height: pane.height }
                    MultiEffect { anchors.fill: parent; visible: tile.v === "frosted"; source: piece; blurEnabled: true; blur: 1; blurMax: 28; autoPaddingEnabled: false }
                    GlassSheet { anchors.fill: parent; radius: 14; flare: 10; color: Qt.alpha(tile.v === "dark" ? BarStyle.surface : BarStyle.deepShade, BarStyle.thick(BarStyle.deepShade, 0.73, tile.v, true)) }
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
