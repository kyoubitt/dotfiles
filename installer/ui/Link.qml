import QtQuick
Tap {
    id: link
    property string label
    r: 8; implicitWidth: t.width + 16; implicitHeight: 40
    Accessible.name: label
    T { id: t; anchors.centerIn: parent; text: link.label; color: link.hot ? Look.text : Look.sub; font.weight: 500; font.underline: link.hot }
}
