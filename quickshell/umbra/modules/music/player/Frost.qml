import QtQuick
import QtQuick.Effects
import qs.modules.bars
import qs.modules.music

// Frosted glass for the whole screen: the wallpaper, softened, with a tint over it. A full-screen window has nothing
// behind it that niri could blur, so it brings its own. The tint is as thick as the text on it needs.
Item {
    id: root
    property color cover: "transparent"          // the colour of the song's cover, a hint of it goes into the tint
    readonly property color tint: {
        const m = cover.a > 0.5 && MusicStore.coverColours ? OrbitStyle.mix(OrbitStyle.deep, cover, OrbitStyle.light ? 0.18 : 0.22) : OrbitStyle.deep, l = OrbitStyle.luma(m)
        return OrbitStyle.light ? (l < 0.86 ? OrbitStyle.mix(m, "#ffffff", (0.86 - l) / (1 - l)) : m) : l > 0.11 ? OrbitStyle.scale(m, 0.11 / l) : m
    }
    // softened this much, the picture's hardest spot lies about halfway between its average and its brightest (or darkest) one
    readonly property real spot: (OrbitStyle.luma(BarStyle.average) + OrbitStyle.worst) / 2
    readonly property real goal: OrbitStyle.light ? 0.72 : 0.30
    readonly property real thickness: solid ? 1 : Math.max(OrbitStyle.glass === "clear" ? 0.45 : 0.55, Math.min(0.94, (spot - goal) / (spot - OrbitStyle.luma(tint) || 1)))
    readonly property bool solid: OrbitStyle.glass === "solid"
    // the picture behind the glass wanders very slowly while music plays (one round takes two minutes)
    property bool drifts: false
    property real turn: 0
    NumberAnimation on turn { from: 0; to: 2 * Math.PI; duration: 120000; loops: Animation.Infinite; running: root.visible && !root.solid && OrbitStyle.slow > 0; paused: running && !root.drifts }
    clip: true
    Rectangle { anchors.fill: parent; color: OrbitStyle.deep }
    Image {
        id: paper
        // small on purpose: it is blurred anyway, and costs next to nothing this way
        visible: false; width: 480; height: Math.round(480 * root.height / Math.max(1, root.width))
        source: root.solid || WallpaperState.still === "" ? "" : "file://" + WallpaperState.still
        sourceSize.width: 480; fillMode: Image.PreserveAspectCrop; asynchronous: true
    }
    ShaderEffectSource { id: piece; visible: false; sourceItem: paper; width: paper.width; height: paper.height; live: false; Connections { target: paper; function onStatusChanged() { piece.scheduleUpdate() } function onHeightChanged() { piece.scheduleUpdate() } } }
    MultiEffect {
        visible: !root.solid && paper.status === Image.Ready
        width: paper.width; height: paper.height; transformOrigin: Item.TopLeft
        readonly property real extra: OrbitStyle.slow > 0 ? 0.12 : 0
        scale: root.width / Math.max(1, width) * (1 + extra)
        x: -root.width * extra / 2 * (1 + Math.sin(root.turn)); y: -root.height * extra / 2 * (1 + Math.cos(root.turn * 2) * 0.9)
        source: piece; autoPaddingEnabled: false; blurEnabled: true; blurMax: 32; blur: OrbitStyle.glass === "clear" ? 0.35 : 0.9; saturation: 0.15
    }
    Rectangle { anchors.fill: parent; color: Qt.alpha(root.tint, root.thickness); Behavior on color { ColorAnimation { duration: OrbitStyle.slow } } }
}
