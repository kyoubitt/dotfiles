import QtQuick
import qs.modules.music.orbit
import qs.modules.music

// A thin straight progress line with a small dot. Clear glass: white on a faint track, no wave, no repaint loop.
Item {
    id: root
    property real progress: 0            // 0 to 1
    property bool playing: false          // kept so it can replace WavySeek as it was
    property color tint: "#F2F2F2"
    property color rest: Qt.rgba(1, 1, 1, 0.20)
    signal seek(real fraction)
    implicitHeight: 24

    readonly property real pad: 6
    readonly property real span: Math.max(1, width - 2 * pad)
    property real shown: progress
    property bool dragging: false
    Binding { target: root; property: "shown"; value: root.progress; when: !root.dragging }

    Rectangle { id: track; x: root.pad; width: root.span; height: hov.hovered || root.dragging ? 4 : 2; radius: height / 2
        anchors.verticalCenter: parent.verticalCenter; color: root.rest
        Rectangle { width: parent.width * Math.max(0, Math.min(1, root.shown)); height: parent.height; radius: parent.radius; color: root.tint } }
    Rectangle { visible: hov.hovered || root.dragging; width: 10; height: 10; radius: 5; color: root.tint
        x: root.pad + root.span * Math.max(0, Math.min(1, root.shown)) - 5; anchors.verticalCenter: parent.verticalCenter }
    HoverHandler { id: hov }
    MouseArea {
        anchors.fill: parent
        function frac(mx) { return Math.max(0, Math.min(1, (mx - root.pad) / root.span)) }
        onPressed: m => { root.dragging = true; root.shown = frac(m.x) }
        onPositionChanged: m => { if (root.dragging) root.shown = frac(m.x) }
        onReleased: m => { root.seek(frac(m.x)); root.dragging = false }
    }
}
