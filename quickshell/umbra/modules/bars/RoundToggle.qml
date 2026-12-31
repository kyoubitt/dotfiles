import QtQuick

// A round button with its name under it, four to a row.
Item {
    id: rd
    property string icon
    property string title
    property bool on: false
    property bool alarm: false          // red instead of the accent
    signal tapped()
    signal more()
    width: 86; height: 80
    BarButton {
        id: b
        anchors.horizontalCenter: parent.horizontalCenter
        width: 56; height: 56; radius: 28; tone: rd.on ? "filled" : "plain"
        accentColor: rd.alarm ? BarStyle.danger : BarStyle.accent
        inkOnAccentColor: rd.alarm ? BarStyle.surface : BarStyle.inkOnAccent
        onTapped: rd.tapped()
        onSecondary: rd.more()
        BarIcon { anchors.centerIn: parent; name: rd.icon; size: 26; fill: rd.on ? 1 : 0; color: b.ink }
    }
    BarText { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } text: rd.title; font.pixelSize: BarStyle.px(12); font.weight: rd.on ? Font.DemiBold : Font.Medium; color: rd.on ? BarStyle.text : BarStyle.subtext }
}
