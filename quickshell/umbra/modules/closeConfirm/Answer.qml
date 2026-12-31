import QtQuick
import qs.modules.bars

// One of the two answers.
Rectangle {
    id: answer
    property alias text: word.text
    property bool yes: false
    signal given()
    y: 90; width: 161; height: 44; radius: 22
    color: press.pressed ? BarStyle.border : yes ? BarStyle.accent : press.containsMouse ? BarStyle.cardHigh : BarStyle.card
    scale: press.pressed ? 0.97 : 1
    Behavior on color { ColorAnimation { duration: 100 } }
    Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
    BarText { id: word; anchors.centerIn: parent; font.weight: Font.DemiBold; color: answer.yes ? BarStyle.inkOnAccent : BarStyle.text }
    MouseArea { id: press; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: answer.given() }
}
