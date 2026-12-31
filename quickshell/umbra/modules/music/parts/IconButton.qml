import QtQuick
import qs.modules.music

// An icon you can click. `on` turns it into the accent colour.
Item {
    id: root
    property string icon
    property int size: 22
    property real fill: 0
    property bool on: false
    property bool enabledish: true
    property string tip: ""
    property color color: OrbitStyle.sub
    readonly property alias hovered: hit.hovered
    signal tapped()
    width: 40; height: 40
    opacity: enabledish ? 1 : 0.4
    Rectangle { anchors.fill: parent; radius: OrbitStyle.radius; color: !root.enabledish ? "transparent" : hit.pressed ? OrbitStyle.press : hit.hovered ? OrbitStyle.hover : "transparent" }
    OrbitIcon { anchors.centerIn: parent; name: root.icon; size: root.size; fill: root.fill; color: root.on ? OrbitStyle.accent : hit.hovered && root.enabledish ? OrbitStyle.text : root.color }
    Hit { id: hit; anchors.fill: parent; tip: root.tip; pointer: root.enabledish; onTapped: if (root.enabledish) root.tapped() }
}
