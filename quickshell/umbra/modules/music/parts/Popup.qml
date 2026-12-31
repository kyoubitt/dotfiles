import QtQuick
import qs.modules.music

// The ground of everything that floats: menus, the Ctrl+K box, sheets, short messages. Nearly solid, with a soft
// shadow instead of an outline. Clicks on it never reach what is behind.
Rectangle {
    id: root
    radius: OrbitStyle.radiusBig
    color: OrbitStyle.popup
    Repeater {
        model: 4
        Rectangle { required property int index
            z: -1; x: -(index + 1) * 3; y: x + 6; width: root.width - 2 * x; height: root.height - 2 * x; radius: root.radius - x
            color: Qt.alpha(OrbitStyle.shadow, OrbitStyle.shadow.a / 3) }
    }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: w => w.accepted = true }
}
