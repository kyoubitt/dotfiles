import QtQuick
import qs.services
import qs.modules.bars

// Other places as round clocks: white faces where it is day, dark ones where it is night.
CardFrame {
    id: root
    implicitWidth: 380; implicitHeight: 176
    readonly property int many: Math.max(1, WorldClock.entries.length)
    readonly property int face: Math.min(104, (width - 2 * pad - (many - 1) * 12) / many)
    function away(e: var, i: int): string {
        const c = WorldClock.cityDisplayDate(i), n = DateTime.clock.date
        const d = Math.round((new Date(c.getFullYear(), c.getMonth(), c.getDate()) - new Date(n.getFullYear(), n.getMonth(), n.getDate())) / 86400000)
        const h = Math.round((c - n) / 1800000) / 2
        return (d === 0 ? "Today" : d > 0 ? "Tomorrow" : "Yesterday") + (h === 0 ? "" : ", " + (h > 0 ? "+" : "−") + Math.abs(h) + " h")
    }
    Row {
        width: parent.width; spacing: (width - root.many * root.face) / Math.max(1, root.many - 1)
        Repeater {
            model: WorldClock.entries
            Item {
                id: city
                required property var modelData
                required property int index
                readonly property date at: { DateTime.clock.date; return WorldClock.cityDisplayDate(index) }
                readonly property color ink: modelData.isDay ? "#1b1b1f" : BarStyle.text
                width: root.face; height: 144
                Rectangle {
                    id: dial
                    width: root.face; height: width; radius: width / 2; color: city.modelData.isDay ? Qt.tint("#ffffff", Qt.alpha(BarStyle.accent, 0.12)) : BarStyle.cardHighSolid
                    Repeater {
                        model: 60
                        Item { required property int index; anchors.fill: parent; rotation: index * 6; Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 2; width: 1; height: parent.index % 5 ? 4 : 7; color: city.ink; opacity: parent.index % 5 ? 0.4 : 0.75; antialiasing: true } }
                    }
                    component Hand: Rectangle { property real turn: 0; x: dial.width / 2 - width / 2; y: dial.height / 2 - height + 2; radius: width / 2; color: city.ink; antialiasing: true; transform: Rotation { origin.x: width / 2; origin.y: height - 2; angle: turn } }
                    Hand { width: 4; height: dial.width * 0.28; turn: (city.at.getHours() % 12 + city.at.getMinutes() / 60) * 30 }
                    Hand { width: 3; height: dial.width * 0.4; turn: city.at.getMinutes() * 6 }
                    Rectangle { anchors.centerIn: parent; width: 6; height: 6; radius: 3; color: city.ink; Rectangle { anchors.centerIn: parent; width: 2; height: 2; radius: 1; color: dial.color } }
                }
                BarText { anchors { horizontalCenter: parent.horizontalCenter; top: dial.bottom; topMargin: 4 } text: city.modelData.name; font.pixelSize: BarStyle.px(12) }
                CardLabel { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } text: root.away(city.modelData, city.index); font.pixelSize: BarStyle.px(11) }
            }
        }
    }
}
