import QtQuick
import qs.services
import qs.modules.sounds

// A switch with its name and a second line: the round sign takes the accent while it is on. Tap: on or off; the arrow: more.
Rectangle {
    id: wide
    property string icon
    property string title
    property string sub
    property bool on: false
    property bool arrow: true
    signal tapped()
    signal more()
    width: parent?.width ?? 300; height: 56; radius: BarStyle.radiusMedium
    color: "transparent"
    BarHoverFill { anchors.fill: parent; radius: parent.radius; hovered: wh.hovered; pressed: wm.pressed }
    HoverHandler { id: wh; cursorShape: Qt.PointingHandCursor }
    MouseArea { id: wm; anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: m => { if (m.button === Qt.RightButton) wide.more(); else { Sounds.tap("toggle"); wide.tapped() } } }
    Rectangle {
        x: 6; anchors.verticalCenter: parent.verticalCenter; width: 44; height: 44; radius: 22
        color: wide.on ? BarStyle.accent : BarStyle.card
        Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
        BarIcon { anchors.centerIn: parent; name: wide.icon; size: 23; fill: 1; color: wide.on ? BarStyle.inkOnAccent : BarStyle.subtext }
    }
    Column {
        x: 62; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x - (wide.arrow ? 48 : 66)
        BarText { width: parent.width; elide: Text.ElideRight; text: wide.title; font.pixelSize: BarStyle.px(16); font.weight: Font.Bold }
        BarText { width: parent.width; elide: Text.ElideRight; text: wide.sub; font.pixelSize: BarStyle.px(13); color: BarStyle.subtext }
    }
    PanelButton { visible: wide.arrow; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } tone: "plain"; radius: 18; icon: "chevron_right"; tip: "More"; onTapped: wide.more() }
}
