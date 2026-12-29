import QtQuick

// A line to type in.
Rectangle {
    id: root
    property alias text: input.text
    property alias input: input
    property string icon
    property string ghost
    signal done()
    signal gaveUp()
    implicitHeight: 36; radius: Math.min(Look.medium, height / 2); color: Look.card
    border.width: input.activeFocus ? 1.5 : 0; border.color: Look.accent
    Icon { id: ic; visible: root.icon !== ""; x: 10; anchors.verticalCenter: parent.verticalCenter; name: root.icon; size: 18; color: Look.faint }
    TextInput {
        id: input
        anchors { fill: parent; leftMargin: root.icon === "" ? 12 : 36; rightMargin: 12 }
        verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true
        color: Look.text; selectionColor: Look.accent; selectedTextColor: Look.onAccent
        font.family: Look.font; font.pixelSize: Look.px(13)
        Keys.onReturnPressed: root.done(); Keys.onEnterPressed: root.done(); Keys.onEscapePressed: root.gaveUp()
    }
    Txt { visible: input.text === "" ; x: input.x; anchors.verticalCenter: parent.verticalCenter; text: root.ghost; color: Look.faint }
    HoverHandler { cursorShape: Qt.IBeamCursor }
}
