import QtQuick
import qs.services
import qs.modules.bars

// Today and what it holds on the left, the month on the right. The wheel turns the month, a click on its name comes back.
CardFrame {
    id: root
    implicitWidth: 360; implicitHeight: 232
    property int off: 0
    readonly property date now: DateTime.clock.date
    readonly property date first: new Date(now.getFullYear(), now.getMonth() + off, 1)
    readonly property int lead: (first.getDay() - Qt.locale().firstDayOfWeek + 7) % 7
    readonly property int days: new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate()
    readonly property int rows: Math.ceil((lead + days) / 7)
    readonly property var today: { Events.list; return Events.getEventsForDate(now).slice(0, 2) }
    WheelHandler { acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; property real sum: 0; onWheel: e => { sum += e.angleDelta.y; if (Math.abs(sum) >= 120) { root.off -= Math.sign(sum); sum = 0 } } }
    Item {
        id: side
        width: 122; height: parent.height
        CardLabel { lit: true; text: Qt.locale().toString(root.now, "dddd") }
        CardFigure { y: 17; text: root.now.getDate(); size: 44 }
        Column {
            y: 80; width: parent.width; height: parent.height - y; spacing: 6
            Repeater { model: root.today; CardEvent { required property var modelData; event: modelData; days: false; width: side.width; height: (parent.height - (root.today.length - 1) * 6) / root.today.length } }
        }
        CardLabel { y: 84; visible: root.today.length === 0; text: "Nothing today" }
    }
    CardLabel { id: title; x: grid.x + 4; lit: true; text: Qt.locale().toString(root.first, root.off === 0 ? "MMMM" : "MMMM yyyy"); TapHandler { onTapped: root.off = 0 } }
    Grid {
        id: grid
        x: 132; width: parent.width - x; y: 18; columns: 7
        readonly property real cw: width / 7
        Repeater {
            model: 7
            Item { required property int index; width: grid.cw; height: 14; CardLabel { anchors.centerIn: parent; text: Qt.locale().dayName((Qt.locale().firstDayOfWeek + parent.index) % 7, Locale.ShortFormat).charAt(0); font.pixelSize: BarStyle.px(9) } }
        }
        Repeater {
            model: root.rows * 7
            Item {
                id: cell
                required property int index
                readonly property int day: index - root.lead + 1
                readonly property bool real: day >= 1 && day <= root.days
                readonly property bool today: real && root.off === 0 && day === root.now.getDate()
                width: grid.cw; height: Math.min(28.3, (root.height - 2 * root.pad - 32) / root.rows)
                Rectangle { anchors.centerIn: parent; visible: cell.today; width: 25; height: 25; radius: 12.5; color: BarStyle.accent }
                BarText { anchors.centerIn: parent; visible: cell.real; text: cell.day; font.pixelSize: BarStyle.px(10); color: cell.today ? BarStyle.inkOnAccent : BarStyle.text }
            }
        }
    }
}
