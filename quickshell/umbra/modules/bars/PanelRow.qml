import QtQuick
import Quickshell.Widgets
import "ilya" as Ilya

// A line in a panel: icon, name, a quiet second line, and whatever belongs on the right. The one that is in use has its
// icon and name in the accent. No box: the row lights up under the pointer.
Item {
    id: root
    property string icon: ""
    property string image: ""                 // a real icon instead of a symbol
    property string title: ""
    property string sub: ""
    property bool on: false
    property bool danger: false
    property bool clickable: true
    default property alias trailing: tail.data
    readonly property alias hovered: hov.hovered
    signal tapped()
    signal secondary()
    width: parent?.width ?? 300; height: sub !== "" ? 54 : 46

    BarHoverFill { anchors.fill: parent; radius: BarStyle.radiusMedium; hovered: root.clickable && hov.hovered; pressed: root.clickable && ma.pressed }
    HoverHandler { id: hov; cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor }
    MouseArea {
        id: ma
        anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; enabled: root.clickable
        onClicked: m => { if (m.button === Qt.RightButton) root.secondary(); else { Ilya.Sounds.playSfx("reusables/clickbutton/click.wav", 0.6); root.tapped() } }
    }
    BarIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; visible: root.image === ""; name: root.icon; size: 22; fill: root.on ? 1 : 0; color: root.danger ? BarStyle.danger : root.on ? BarStyle.accent : BarStyle.subtext }
    IconImage { x: 11; anchors.verticalCenter: parent.verticalCenter; visible: root.image !== ""; implicitSize: 22; source: root.image; asynchronous: true }
    Column {
        x: 46; anchors.verticalCenter: parent.verticalCenter
        width: root.width - x - tail.width - (tail.width > 0 ? 20 : 12)
        BarText { width: parent.width; elide: Text.ElideRight; text: root.title; font.pixelSize: BarStyle.px(14); font.weight: root.on ? Font.Bold : Font.Medium; color: root.danger ? BarStyle.danger : root.on ? BarStyle.accent : BarStyle.text }
        BarText { visible: root.sub !== ""; width: parent.width; elide: Text.ElideRight; text: root.sub; font.pixelSize: BarStyle.px(12); color: BarStyle.subtext }
    }
    Row { id: tail; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } spacing: 8 }
}
