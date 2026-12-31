import QtQuick
import Quickshell
import qs.modules.bars

// One of them. A click sends it away, the pointer on it makes it stay, and what went wrong can be copied.
Item {
    id: root
    required property var modelData
    property SoftWallpaper wall: null
    property point place
    signal gone()

    width: Math.min(460, row.width + 32); height: row.height + 20
    property real there: 0
    opacity: there; scale: 0.9 + 0.1 * there
    Behavior on there { NumberAnimation { duration: BarStyle.ms(180); easing.type: Easing.OutCubic } }
    Component.onCompleted: there = 1
    function leave(): void { there = 0; bye.start() }
    Timer { id: bye; interval: BarStyle.ms(180); onTriggered: root.gone() }
    Timer { interval: root.modelData.stay; running: !over.hovered && !bye.running; onTriggered: root.leave() }

    GlassPane { anchors.fill: parent; radius: BarStyle.radiusMedium; bend: 0; backdrop: root.wall?.ready ? root.wall : null; origin: root.place }
    HoverHandler { id: over }
    TapHandler { onTapped: root.leave() }
    Row {
        id: row
        anchors.centerIn: parent; spacing: 10
        BarIcon { anchors.verticalCenter: parent.verticalCenter; name: root.modelData.icon; size: 20; color: root.modelData.bad ? BarStyle.danger : BarStyle.accent }
        Column {
            anchors.verticalCenter: parent.verticalCenter; spacing: 2
            BarText { text: root.modelData.title }
            BarText {
                visible: text !== ""; width: Math.min(350, implicitWidth); wrapMode: Text.Wrap; maximumLineCount: 4; elide: Text.ElideRight
                textFormat: Text.PlainText; text: root.modelData.detail; color: BarStyle.subtext; font.pixelSize: BarStyle.px(11)
            }
        }
        PanelButton {
            id: copy
            property bool done: false
            visible: root.modelData.bad && root.modelData.detail !== ""; anchors.verticalCenter: parent.verticalCenter
            tone: "plain"; size: 26; iconSize: 16; radius: 13; icon: done ? "check" : "content_copy"; tip: done ? "Copied" : "Copy"
            onTapped: { Quickshell.execDetached(["wl-copy", "--", root.modelData.detail]); done = true }
        }
    }
}
