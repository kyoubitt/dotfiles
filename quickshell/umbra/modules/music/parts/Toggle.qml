import QtQuick
import qs.modules.music

// An on/off switch.
Rectangle {
    id: root
    property bool on: false
    signal tapped()
    width: 48; height: 28; radius: 14
    activeFocusOnTab: true
    color: on ? OrbitStyle.button : activeFocus ? Qt.alpha(OrbitStyle.text, 0.4) : Qt.alpha(OrbitStyle.text, 0.28)
    Keys.onPressed: e => { if (e.key === Qt.Key_Escape) { focus = false; e.accepted = true } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Space) { root.tapped(); e.accepted = true } }
    Rectangle { x: root.on ? 23 : 3; y: 3; width: 22; height: 22; radius: 11; color: root.on ? OrbitStyle.ink : OrbitStyle.light ? "#ffffff" : OrbitStyle.text
        Behavior on x { NumberAnimation { duration: OrbitStyle.fast; easing.type: Easing.OutCubic } } }
    Hit { anchors.fill: parent; onTapped: root.tapped() }
}
