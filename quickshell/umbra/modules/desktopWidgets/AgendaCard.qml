import QtQuick
import qs.services
import qs.modules.bars

// Today on the left, the next two things in the calendar on the right, two weeks ahead.
CardFrame {
    id: root
    implicitWidth: 380; implicitHeight: 176
    readonly property date now: DateTime.clock.date
    readonly property var next: { Events.list; const t = now; return Events.getUpcomingEvents(14).filter(e => e.allDay || new Date(e.dateTime) >= t).slice(0, 2) }
    CardLabel { lit: true; text: Qt.locale().toString(root.now, "dddd") }
    CardFigure { y: 17; text: root.now.getDate(); size: 38 }
    Column {
        id: list
        x: 112; width: parent.width - x; height: parent.height; spacing: 8
        Repeater { model: root.next; CardEvent { required property var modelData; event: modelData; width: list.width; height: 64 } }
    }
    CardLabel { x: 112; anchors.verticalCenter: parent.verticalCenter; visible: root.next.length === 0; text: "Nothing in the next two weeks" }
}
