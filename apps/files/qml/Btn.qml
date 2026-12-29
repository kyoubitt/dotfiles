import QtQuick

// A button with an icon, a word or both. `on` lights it, `main` fills it with the accent.
Item {
    id: root
    property string icon
    property string label
    property string tip
    property bool on: false
    property bool main: false
    property bool bad: false
    property real size: 36
    property real iconSize: 20
    readonly property color ink: main ? Look.onAccent : on ? Look.accent : bad ? Look.danger : Look.text
    signal tapped()
    implicitWidth: label === "" ? size : row.width + 28; implicitHeight: size
    opacity: enabled ? 1 : 0.35
    Accessible.role: Accessible.Button; Accessible.name: label || tip; Accessible.onPressAction: tapped()
    Rectangle {
        anchors.fill: parent; radius: Math.min(Look.medium, height / 2)
        color: root.main ? Look.accent : root.label !== "" ? Look.card : "transparent"
        scale: ma.pressed ? 0.96 : 1
        Behavior on scale { NumberAnimation { duration: Look.ms(90) } }
        Rectangle { anchors.fill: parent; radius: parent.radius; color: root.ink; opacity: ma.pressed ? 0.14 : ma.containsMouse ? 0.09 : 0; Behavior on opacity { NumberAnimation { duration: Look.ms(100) } } }
    }
    Row {
        id: row
        anchors.centerIn: parent; spacing: 7
        Icon { visible: root.icon !== ""; anchors.verticalCenter: parent.verticalCenter; name: root.icon; size: root.iconSize; fill: root.on ? 1 : 0; color: root.ink }
        Txt { visible: root.label !== ""; anchors.verticalCenter: parent.verticalCenter; text: root.label; font.weight: Font.DemiBold; color: root.ink }
    }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.tapped() }
    Rectangle {
        visible: opacity > 0; z: 50
        opacity: ma.containsMouse && root.tip !== "" ? 1 : 0
        Behavior on opacity { SequentialAnimation { PauseAnimation { duration: ma.containsMouse ? 450 : 0 } NumberAnimation { duration: Look.ms(110) } } }
        anchors { top: parent.bottom; topMargin: 6; horizontalCenter: parent.horizontalCenter }
        width: tt.width + 18; height: 26; radius: Look.small; color: Look.solid; border.width: 1; border.color: Look.cardHigh
        Txt { id: tt; anchors.centerIn: parent; text: root.tip; font.pixelSize: Look.px(12) }
    }
}
