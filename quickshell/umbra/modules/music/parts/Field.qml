import QtQuick
import qs.modules.music

// A text field: a soft fill, a little brighter while you type in it.
Rectangle {
    id: root
    property alias text: input.text
    property alias input: input
    property string hint: ""
    property string icon: ""
    property bool clearable: false
    property bool plain: false                 // no fill until you point at it or type
    signal done()                              // Enter, or leaving the field
    signal escaped()
    width: 320; height: 44; radius: OrbitStyle.radius
    color: input.activeFocus ? OrbitStyle.picked : hov.hovered ? (plain ? OrbitStyle.hover : OrbitStyle.press) : plain ? "transparent" : OrbitStyle.hover
    HoverHandler { id: hov; cursorShape: Qt.IBeamCursor }
    TapHandler { onTapped: input.forceActiveFocus() }
    OrbitIcon { visible: root.icon !== ""; x: 12; anchors.verticalCenter: parent.verticalCenter; name: root.icon; size: 20; color: OrbitStyle.sub }
    TextInput {
        id: input
        x: root.icon !== "" ? 44 : 14; width: parent.width - x - (root.clearable && text !== "" ? 44 : 14); anchors.verticalCenter: parent.verticalCenter
        color: OrbitStyle.text; selectionColor: OrbitStyle.button; selectedTextColor: OrbitStyle.ink
        font.family: "Inter"; font.pixelSize: 16; font.weight: 500; font.hintingPreference: Font.PreferNoHinting
        clip: true; selectByMouse: true; activeFocusOnTab: true
        onEditingFinished: root.done()
        Keys.onEscapePressed: { if (root.clearable && text !== "") text = ""; else { focus = false; root.escaped() } }
    }
    Label { x: input.x; width: input.width; height: parent.height; visible: input.text === ""; text: root.hint; color: OrbitStyle.faint }
    IconButton { visible: root.clearable && input.text !== ""; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } width: 36; height: 36; icon: "close"; size: 18; onTapped: { input.text = ""; input.forceActiveFocus() } }
}
