import QtQuick
import qs.services
import qs.modules.bars

// The day, the time and the date, one under the other.
CardFrame {
    id: root
    implicitWidth: 176; implicitHeight: 176
    readonly property var parts: DateTime.time.replace(/\s*[ap]m$/i, "").split(":")
    Column {
        anchors { verticalCenter: parent.verticalCenter; left: parent.left; leftMargin: -3 }
        spacing: 4
        CardLabel { text: Qt.locale().toString(DateTime.clock.date, "dddd"); lit: true; font.pixelSize: BarStyle.px(12) }
        Row {
            BarText { text: root.parts[0]; font.pixelSize: BarStyle.px(47); font.weight: Font.Normal }
            BarText { text: ":"; color: BarStyle.accent; font.pixelSize: BarStyle.px(47); font.weight: Font.Normal }
            BarText { text: root.parts[1] ?? ""; font.pixelSize: BarStyle.px(47); font.weight: Font.Normal }
        }
        CardLabel { text: Qt.locale().toString(DateTime.clock.date, "d MMMM") }
    }
}
