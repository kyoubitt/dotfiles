import QtQuick
import QtQuick.Effects
import Quickshell
import qs.modules.music

// The ground of the full-screen lyrics: the song's cover over the whole screen, a bit blurred and dark enough for white
// text wherever it is bright. It wanders very slowly while music plays, and the next song's cover fades in over it.
Item {
    id: root
    property string file: ""                    // the cover, on this computer
    property bool drifts: false
    readonly property bool ready: front >= 0
    property int front: -1
    clip: true
    function show(): void { if (file !== "") { const l = layers.itemAt(front === 0 ? 1 : 0); if (l) { l.file = file; l.come() } } }
    onFileChanged: show()
    Component.onCompleted: show()
    property real turn: 0
    NumberAnimation on turn { from: 0; to: 2 * Math.PI; duration: 120000; loops: Animation.Infinite; running: root.visible && OrbitStyle.slow > 0; paused: running && !root.drifts }

    Repeater {
        id: layers
        model: 2
        Item {
            id: layer
            required property int index
            property string file: ""
            readonly property bool here: root.front === index
            anchors.fill: parent; z: here ? 1 : 0; visible: root.front >= 0 && file !== ""
            function come(): void { if (pic.status === Image.Ready && layer.file === root.file && !here) { fade.stop(); opacity = root.front < 0 ? 1 : 0; root.front = index; fade.start() } }
            NumberAnimation { id: fade; target: layer; property: "opacity"; to: 1; duration: OrbitStyle.slow * 3 }
            // small on purpose: it is blurred anyway, and costs next to nothing this way
            Image { id: pic; visible: false; width: 480; height: Math.round(480 * root.height / Math.max(1, root.width)); source: layer.file; sourceSize.width: 480; fillMode: Image.PreserveAspectCrop; asynchronous: true
                onStatusChanged: { piece.scheduleUpdate(); layer.come() } onHeightChanged: piece.scheduleUpdate() }
            ShaderEffectSource { id: piece; visible: false; sourceItem: pic; width: pic.width; height: pic.height; live: false }
            MultiEffect {
                readonly property real extra: 0.12
                width: pic.width; height: pic.height; transformOrigin: Item.TopLeft; scale: root.width / Math.max(1, width) * (1 + extra)
                x: -root.width * extra / 2 * (1 + Math.sin(root.turn)); y: -root.height * extra / 2 * (1 + Math.cos(root.turn * 2) * 0.9)
                source: piece; autoPaddingEnabled: false; blurEnabled: true; blurMax: 24; blur: 0.7; saturation: 0.1
            }
            // as dark as its brightest part needs
            ColorQuantizer { id: seen; source: layer.file; depth: 3; rescaleSize: 48 }
            readonly property real spot: seen.colors.reduce((a, c) => Math.max(a, OrbitStyle.luma(c)), 0.3)
            Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, Math.max(0.35, 1 - 0.30 / layer.spot)) }
        }
    }
}
