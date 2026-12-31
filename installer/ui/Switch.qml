import QtQuick
Tap {
    id: sw
    property bool on
    property string icon: ""
    property string label
    property string about: ""
    implicitHeight: Math.max(52, words.height + 12); r: 10
    Accessible.role: Accessible.CheckBox; Accessible.name: label; Accessible.checked: on
    I { id: sign; visible: sw.icon !== ""; name: sw.icon; anchors.verticalCenter: parent.verticalCenter; color: Look.sub }
    Column {
        id: words; x: sw.icon !== "" ? 36 : 0; width: sw.width - x - 64; anchors.verticalCenter: parent.verticalCenter; spacing: 2
        T { width: parent.width; elide: Text.ElideRight; text: sw.label; font.weight: 500; font.pixelSize: 15 }
        T { visible: text !== ""; width: parent.width; wrapMode: Text.WordWrap; text: sw.about; font.pixelSize: 13; color: Look.sub }
    }
    Rectangle {
        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: 46; height: 28; radius: 14; color: sw.on ? Look.accent : Qt.alpha(Look.text, 0.2)
        Rectangle { width: 20; height: 20; radius: 10; y: 4; x: sw.on ? 22 : 4; color: sw.on ? Look.ink : Look.text; Behavior on x { NumberAnimation { duration: Look.quick; easing.type: Easing.OutCubic } } }
    }
}
