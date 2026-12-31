import QtQuick
import qs.modules.bars

// A number with a range: Orbit's thin line, a thumb while the pointer is on it, and the value beside it. Drag, click, or roll the wheel over it.
Item {
    id: root
    property real value: 0
    property real min: 0
    property real max: 100
    property real by: 5
    property string unit: ""
    signal moved(real v)
    width: 260; height: 32
    readonly property real at: Math.max(0, Math.min(1, (value - min) / Math.max(0.001, max - min)))
    function snap(v: real): real { return Math.max(min, Math.min(max, min + Math.round((v - min) / by) * by)) }
    function put(x: real): void { const v = snap(min + (max - min) * Math.max(0, Math.min(1, (x - 10) / (track.width - 20)))); if (v !== value) moved(v) }

    Rectangle {
        id: track
        width: parent.width - Math.max(58, said.implicitWidth + 14); height: 5; radius: 2.5; anchors.verticalCenter: parent.verticalCenter
        color: BarStyle.track
        Rectangle { width: thumb.x + thumb.width / 2; height: 5; radius: 2.5; color: thumb.visible ? BarStyle.accent : BarStyle.text }
        Rectangle {
            id: thumb
            property real size: area.pressed ? 18 : 14
            visible: area.containsMouse || area.pressed
            width: size; height: size; radius: size / 2; anchors.verticalCenter: parent.verticalCenter
            x: 10 + (track.width - 20) * root.at - width / 2
            color: BarStyle.text
            Behavior on x { enabled: !area.pressed; NumberAnimation { duration: BarStyle.motionFast; easing.type: Easing.OutCubic } }
            Behavior on size { NumberAnimation { duration: BarStyle.motionFast; easing.type: BarStyle.settle } }
        }
    }
    BarText { id: said; anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: root.value + root.unit; font.weight: Font.DemiBold }
    MouseArea {
        id: area
        hoverEnabled: true
        width: track.width; height: parent.height; cursorShape: Qt.PointingHandCursor; preventStealing: true
        onPressed: m => root.put(m.x)
        onPositionChanged: m => { if (pressed) root.put(m.x) }
        property real roll: 0
        onWheel: w => { roll += w.angleDelta.y; const n = Math.trunc(roll / 120); if (n !== 0) { roll -= n * 120; root.moved(root.snap(root.value + n * root.by)) } }
    }
}
