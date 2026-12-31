import QtQuick
import qs.services
import qs.modules.bars

// Today, and how far into the year it is.
CardFrame {
    id: root
    implicitWidth: 176; implicitHeight: 176
    readonly property date now: DateTime.clock.date
    readonly property int nth: Math.round((new Date(now.getFullYear(), now.getMonth(), now.getDate()) - new Date(now.getFullYear(), 0, 0)) / 86400000)
    readonly property int year: Math.round((new Date(now.getFullYear() + 1, 0, 0) - new Date(now.getFullYear(), 0, 0)) / 86400000)
    CardLabel { lit: true; text: Qt.locale().toString(root.now, "dddd"); font.pixelSize: BarStyle.px(15) }
    CardFigure { y: 18; text: root.now.getDate(); size: 62 }
    CardLabel { y: 94; text: Qt.locale().toString(root.now, "MMMM yyyy"); font.pixelSize: BarStyle.px(13) }
    Rectangle {
        anchors { left: parent.left; right: nth_.left; rightMargin: 8; verticalCenter: nth_.verticalCenter } height: 4; radius: 2; color: BarStyle.track
        Rectangle { width: parent.width * root.nth / root.year; height: 4; radius: 2; color: BarStyle.accent }
    }
    CardLabel { id: nth_; anchors { right: parent.right; bottom: parent.bottom } text: "Day " + root.nth }
}
