import QtQuick
import qs.services
import qs.modules.bars

// Something from the calendar: a line of accent, its name, and when.
Item {
    id: root
    required property var event
    property bool days: true               // say which day
    readonly property string when: {
        const d = new Date(event.dateTime), n = DateTime.clock.date
        const off = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - new Date(n.getFullYear(), n.getMonth(), n.getDate())) / 86400000)
        const day = !days || off === 0 ? "" : off === 1 ? "Tomorrow" : off < 7 ? Qt.locale().toString(d, "dddd") : Qt.locale().toString(d, "d MMM")
        return [day, event.allDay ? (day ? "" : "All day") : d.toLocaleTimeString(Qt.locale(), Locale.ShortFormat)].filter(s => s).join(" · ")
    }
    Rectangle { width: 3; height: parent.height; radius: 1.5; color: BarStyle.accent }
    Column {
        anchors { left: parent.left; leftMargin: 11; right: parent.right; verticalCenter: parent.verticalCenter }
        BarText { width: parent.width; elide: Text.ElideRight; text: root.event.title }
        CardLabel { width: parent.width; elide: Text.ElideRight; text: root.when }
    }
}
