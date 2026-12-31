import QtQuick
Tap {
    id: btn
    property string label
    property string icon: ""
    property bool main: false
    implicitWidth: row.width + 40; implicitHeight: 46
    opacity: enabled ? 1 : 0.4
    Accessible.name: label
    Rectangle { z: -1; anchors.fill: parent; radius: 14; color: btn.main ? (btn.hot ? Qt.lighter(Look.accent, 1.08) : Look.accent) : Qt.alpha(Look.text, btn.hot ? 0.17 : 0.1); Behavior on color { ColorAnimation { duration: Look.quick } } }
    Row {
        id: row; anchors.centerIn: parent; spacing: 8
        I { visible: btn.icon !== ""; name: btn.icon; color: btn.main ? Look.ink : Look.text; anchors.verticalCenter: parent.verticalCenter }
        T { text: btn.label; color: btn.main ? Look.ink : Look.text; font.weight: 600; anchors.verticalCenter: parent.verticalCenter }
    }
}
