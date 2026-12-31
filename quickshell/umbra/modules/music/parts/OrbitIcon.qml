import QtQuick
import qs.modules.music
import "OrbitIcons.js" as OI

// Material Symbols glyph at a whole-pixel size.
// Measured: light hinting (default) snaps horizontal strokes to the pixel grid (peak coverage 1.0, no-hinting gave 0.6-0.9),
// and full hinting ignores the weight axis. The weight is picked per size so the stroke is about 2 px:
// 16 px 700, 18 px 650, 20 px 550, 24 px 400 (optical size follows the size, 20 to 48).
Item {
    id: root

    property string name: ""
    property real size: 18
    property real fill: 0
    property color color: OrbitStyle.text

    implicitWidth: Math.round(size)
    implicitHeight: Math.round(size)

    // Orbit's own icons (Lucide, crisp at any size and scale); the font below only for names not in the set
    readonly property bool drawn: OI.has(root.name)
    Image {
        visible: root.drawn
        anchors.centerIn: parent
        width: Math.round(root.size); height: width
        readonly property real dpr: root.Window.window ? root.Window.window.devicePixelRatio : 1
        readonly property real over: root.size >= 40 ? 2 : 1       // big ones sit in covers that grow and shrink: drawn sharper
        sourceSize: Qt.size(Math.ceil(width * dpr * over), Math.ceil(width * dpr * over))
        // colour without its alpha goes in the drawing; the alpha is the item's opacity (fewer images to make)
        source: root.drawn ? OI.url(root.name, "rgb(" + Math.round(root.color.r * 255) + "," + Math.round(root.color.g * 255) + "," + Math.round(root.color.b * 255) + ")",
                                    root.fill, (1.5 + root.size * 0.02) * 24 / root.size, Math.ceil(width * dpr * over)) : ""   // the line about the same weight at every size (1.9 px at 20)
        opacity: root.color.a
        smooth: true
        cache: true
    }

    // filled pause: the font's fill axis came out as hollow outlines here, so draw two solid rounded bars
    Row {
        visible: !root.drawn && root.name === "pause" && root.fill > 0
        anchors.centerIn: parent
        spacing: Math.round(root.size * 0.18)
        Rectangle { width: Math.round(root.size * 0.22); height: Math.round(root.size * 0.7); radius: width * 0.4; color: root.color }
        Rectangle { width: Math.round(root.size * 0.22); height: Math.round(root.size * 0.7); radius: width * 0.4; color: root.color }
    }

    Text {
        visible: !root.drawn && !(root.name === "pause" && root.fill > 0)
        anchors.fill: parent
        text: root.name
        color: root.color
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        renderType: root.size < 20 ? Text.NativeRendering : Text.CurveRendering   // ClearType is on again: native is crisp for small icons
        font.family: OrbitStyle.symbols
        font.pixelSize: Math.round(root.size)
        font.hintingPreference: Font.PreferDefaultHinting
        font.variableAxes: ({
            "FILL": root.fill,
            "wght": root.size <= 16 ? 700 : root.size <= 18 ? 650 : root.size <= 20 ? 550 : root.size <= 24 ? 400 : 400,
            "opsz": root.size <= 20 ? 20 : Math.min(48, Math.round(root.size))
        })
    }
}
