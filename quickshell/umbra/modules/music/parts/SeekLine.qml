import QtQuick
import qs.modules.music

// A thin line you can drag: the place in the song, and the volume. `live` reports while you drag, not only at the end.
Item {
    id: root
    property real progress: 0                  // 0 to 1
    property bool live: false
    property var say: null                     // (fraction) => text, shown above the pointer
    property real shown: progress
    property bool dragging: false
    signal seek(real fraction)
    signal wheeled(int steps)
    implicitHeight: 24
    Binding { target: root; property: "shown"; value: root.progress; when: !root.dragging }
    readonly property real at: Math.max(0, Math.min(1, root.shown))
    readonly property bool held: ma.containsMouse || root.dragging
    Rectangle {
        width: parent.width; height: root.held ? 6 : 4; radius: height / 2; anchors.verticalCenter: parent.verticalCenter; color: OrbitStyle.track
        Behavior on height { NumberAnimation { duration: OrbitStyle.fast } }
        Rectangle { width: Math.round(parent.width * root.at); height: parent.height; radius: height / 2; color: root.held ? OrbitStyle.accent : OrbitStyle.text }
    }
    Popup {
        visible: root.held && root.say !== null
        width: told.implicitWidth + 16; height: 28; y: -30; x: Math.round(Math.max(0, Math.min(root.width, ma.mouseX)) - width / 2)
        Label { id: told; anchors.centerIn: parent; height: 28; size: 14; elide: Text.ElideNone; text: root.say ? root.say(ma.frac(ma.mouseX)) : "" }
    }
    Rectangle { visible: ma.containsMouse || root.dragging; width: 14; height: 14; radius: 7; color: OrbitStyle.text; x: Math.round(root.width * root.at) - 7; anchors.verticalCenter: parent.verticalCenter }
    MouseArea {
        id: ma
        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        function frac(x: real): real { return Math.max(0, Math.min(1, x / root.width)) }
        onPressed: m => { root.dragging = true; root.shown = frac(m.x); if (root.live) root.seek(root.shown) }
        onPositionChanged: m => { if (root.dragging) { root.shown = frac(m.x); if (root.live) root.seek(root.shown) } }
        onReleased: m => { root.seek(frac(m.x)); root.dragging = false }
        onCanceled: root.dragging = false
        onWheel: w => root.wheeled(w.angleDelta.y > 0 ? 1 : -1)
    }
}
