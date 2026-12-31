import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
// A sheet of Umbra's glass. The wallpaper behind it is lined up by atX and atY: where this sheet is on the whole window.
Item {
    id: glass
    required property Item stage
    property string path
    property real atX: x
    property real atY: y
    property bool solid: false              // for text over other text
    Item {
        id: inside; anchors.fill: parent; visible: false; clip: true; layer.enabled: true; layer.textureSize: Qt.size(width * 1.5, height * 1.5)
        Image { visible: Look.glass !== 2 && !glass.solid; source: Look.walls[Look.wall]?.[Look.glass === 0 ? "picture" : "soft"] ?? ""; width: glass.stage.width; height: glass.stage.height; fillMode: Image.PreserveAspectCrop; x: -glass.atX; y: -glass.atY }
        Rectangle { anchors.fill: parent; color: Qt.alpha(Look.shade, glass.solid ? 1 : [0.74, 0.76, 1][Look.glass]) }
    }
    Item {
        id: shape; anchors.fill: parent; visible: false; layer.enabled: true; layer.textureSize: Qt.size(width * 2, height * 2)
        Shape { anchors.fill: parent; preferredRendererType: Shape.CurveRenderer; ShapePath { strokeWidth: -1; fillColor: "white"; PathSvg { path: glass.path } } }
    }
    MultiEffect { source: inside; anchors.fill: parent; maskEnabled: true; maskSource: shape; maskThresholdMin: 0.4; maskSpreadAtMin: 0.6 }
    Shape { anchors.fill: parent; preferredRendererType: Shape.CurveRenderer; ShapePath { strokeWidth: 1; strokeColor: Qt.alpha(Look.text, 0.2); fillColor: "transparent"; PathSvg { path: glass.path } } }
    MouseArea { anchors.fill: parent; z: -1; hoverEnabled: true }

    // the shapes: a window, a piece of the bar that hangs from the top, a panel that grows out of the left edge
    function sheet(w: real, h: real, r: real): string { return `M${r},0 H${w - r} Q${w},0 ${w},${r} V${h - r} Q${w},${h} ${w - r},${h} H${r} Q0,${h} 0,${h - r} V${r} Q0,0 ${r},0 Z` }
    function hang(w: real, h: real, r: real, k: real): string { return `M0,0 Q${k},0 ${k},${k} V${h - r} Q${k},${h} ${k + r},${h} H${w - k - r} Q${w - k},${h} ${w - k},${h - r} V${k} Q${w - k},0 ${w},0 Z` }
    function side(w: real, h: real, r: real, k: real): string { return `M0,0 Q0,${k} ${k},${k} H${w - r} Q${w},${k} ${w},${k + r} V${h - k - r} Q${w},${h - k} ${w - r},${h - k} H${k} Q0,${h - k} 0,${h} Z` }
}
