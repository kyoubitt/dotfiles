import QtQuick
import QtQuick.Effects
import qs.modules.music

// The cover of what is playing, very soft behind everything. It is blurred once per song at a tiny size and then
// stretched, so it costs almost nothing per frame. The new cover fades in over the old one.
Item {
    id: root
    property string current: Playback.player?.trackArtUrl ?? ""
    property string shownA: ""
    property string shownB: ""
    property bool onA
    onCurrentChanged: { if (onA) shownB = current; else shownA = current; onA = !onA }
    Component.onCompleted: { shownA = current; onA = false }

    component Layer: Item {
        id: lay
        property string src: ""
        property bool on: false
        anchors.fill: parent
        opacity: on ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 400 } }
        Item {
            id: small
            width: 96; height: 96
            scale: Math.max(lay.width, lay.height) / 96 * 1.15
            transformOrigin: Item.TopLeft
            x: (lay.width - 96 * scale) / 2; y: (lay.height - 96 * scale) / 2
            layer.enabled: true; layer.smooth: true
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.9; blurMax: 24; saturation: 0.7; brightness: -0.02 }
            Image { anchors.fill: parent; source: CoverCache.src(lay.src); sourceSize: Qt.size(96, 96); fillMode: Image.PreserveAspectCrop; smooth: true; cache: true; asynchronous: true }
        }
    }
    Layer { src: root.shownA; on: root.onA }
    Layer { src: root.shownB; on: !root.onA }
    // clear glass: only enough ink to keep text readable on a bright cover
    Rectangle { anchors.fill: parent; color: "#06060a"; opacity: Math.min(0.88, 0.50 + 0.42 * MusicStore.coverLum); Behavior on opacity { NumberAnimation { duration: 500 } } }
}
