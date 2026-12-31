import QtQuick
import QtQuick.Effects

// The wallpaper out of focus, as large as the screen, as a `backdrop` for a GlassPane. niri can soften what is behind a pane too,
// but it cuts its blur out in whole pixels, so a round corner over a window gets steps. A pane that brings its own has smooth ones.
ShaderEffectSource {
    id: root
    required property size screen
    property bool on: true
    width: screen.width; height: screen.height; visible: false
    readonly property bool ready: on && paper.status === Image.Ready
    sourceItem: soft; textureSize: Qt.size(soft.width, soft.height); smooth: true
    // small on purpose: it is blurred anyway
    Image {
        id: paper
        visible: false; width: 480; height: Math.round(480 * root.height / Math.max(1, root.width))
        source: root.on && WallpaperState.still !== "" ? "file://" + WallpaperState.still : ""
        sourceSize.width: 480; fillMode: Image.PreserveAspectCrop; asynchronous: true; retainWhileLoading: true
    }
    MultiEffect { id: soft; visible: false; width: paper.width; height: paper.height; source: paper; autoPaddingEnabled: false; blurEnabled: true; blurMax: 32; blur: 0.8; saturation: 0.3 }
}
