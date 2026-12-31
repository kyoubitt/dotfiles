import QtQuick
Column {
    property string title
    property string about
    spacing: 8
    T { text: parent.title; font.pixelSize: 34; font.weight: 700 }
    T { visible: text !== ""; text: parent.about; font.pixelSize: 16; color: Look.sub }
}
