import QtQuick
import Quickshell.Io
import qs.services
import qs.modules.bars

// How long the computer has been on, and since when.
CardFrame {
    id: root
    implicitWidth: 176; implicitHeight: 176
    property real up: 0
    FileView { id: file; path: "/proc/uptime"; onLoaded: root.up = parseFloat(text()) || 0 }
    Connections { target: DateTime.clock; enabled: root.visible; function onDateChanged(): void { file.reload() } }
    readonly property int days: Math.floor(up / 86400)
    readonly property int hours: Math.floor(up % 86400 / 3600)
    readonly property int minutes: Math.floor(up % 3600 / 60)
    readonly property date since: new Date(DateTime.clock.date.getTime() - up * 1000)
    CardHead { icon: "timelapse"; text: "Uptime" }
    Row {
        anchors { bottom: from.top; bottomMargin: -2 } spacing: 6
        CardFigure { visible: root.days > 0; text: root.days; unit: "d"; size: 36 }
        CardFigure { visible: root.days + root.hours > 0; text: root.hours; unit: "h"; size: 36 }
        CardFigure { visible: root.days === 0; text: root.minutes; unit: "min"; size: 36 }
    }
    CardLabel { id: from; anchors.bottom: parent.bottom; text: "Since " + Qt.locale().toString(root.since, root.days > 0 ? "d MMM" : "HH:mm") }
}
