import QtQuick
// Anything you can press: with the mouse, a finger, or Tab and Enter
Item {
    id: tap
    signal act()
    property real r: 14
    readonly property bool hot: hover.hovered && enabled
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.onPressAction: act()
    Keys.onPressed: e => { Look.keys = true; if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(e.key) && !e.isAutoRepeat) { e.accepted = true; tap.act() } }
    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    MouseArea { anchors.fill: parent; onPressed: Look.keys = false; onClicked: tap.act() }
    Rectangle { z: 9; visible: tap.activeFocus && Look.keys; anchors.fill: parent; anchors.margins: -5; radius: tap.r + 5; color: "transparent"; border.width: 2; border.color: Look.text }
}
