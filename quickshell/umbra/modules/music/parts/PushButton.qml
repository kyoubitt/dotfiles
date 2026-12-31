import QtQuick
import qs.modules.music

// A button with words. `main` is the one that matters on a page (Play, Save), in the accent colour.
Rectangle {
    id: root
    property string text: ""
    property string icon: ""
    property bool main: false
    property bool busy: false
    readonly property color ink: main ? OrbitStyle.ink : OrbitStyle.text
    signal tapped()
    height: 40; width: line.implicitWidth + (height >= 48 ? 44 : 32); radius: 8
    opacity: busy ? 0.6 : 1
    activeFocusOnTab: true
    color: main ? (hit.pressed ? Qt.darker(OrbitStyle.button, 1.12) : hit.hovered || activeFocus ? Qt.lighter(OrbitStyle.button, 1.08) : OrbitStyle.button)
                : (hit.pressed || activeFocus ? OrbitStyle.track : hit.hovered ? OrbitStyle.picked : OrbitStyle.press)
    Keys.onPressed: e => { if (e.key === Qt.Key_Escape) { focus = false; e.accepted = true } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Space || e.key === Qt.Key_Enter) { root.tapped(); e.accepted = true } }
    Row {
        id: line
        anchors.centerIn: parent; spacing: 8
        OrbitIcon { visible: root.icon !== ""; anchors.verticalCenter: parent.verticalCenter; name: root.icon; fill: 1; size: root.height >= 48 ? 22 : 18; color: root.ink }
        Label { visible: root.text !== ""; anchors.verticalCenter: parent.verticalCenter; text: root.text; color: root.ink; font.weight: root.main ? 650 : 500; elide: Text.ElideNone }
    }
    Hit { id: hit; anchors.fill: parent; onTapped: if (!root.busy) root.tapped() }
}
