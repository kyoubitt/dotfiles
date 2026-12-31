import QtQuick
import qs.services
import qs.modules.bars

// How much of the day is gone, on a line from midnight to midnight with the sun's coming and going over it.
CardFrame {
    id: root
    implicitWidth: 176; implicitHeight: 176
    readonly property date now: DateTime.clock.date
    readonly property real gone: (now.getHours() * 60 + now.getMinutes()) / 1440
    readonly property int rest: Math.round((1 - gone) * 1440)
    // "07:21 AM" or "19:04" as a part of the day, -1 when it is not known
    function part(s: string): real {
        const m = String(s).match(/(\d+):(\d+)\s*([ap]m)?/i)
        if (!m) return -1
        const h = m[3] ? Number(m[1]) % 12 + (/p/i.test(m[3]) ? 12 : 0) : Number(m[1])
        return (h * 60 + Number(m[2])) / 1440
    }
    CardHead { icon: Weather.isNightNow() ? "dark_mode" : "sunny"; text: Qt.locale().toString(root.now, "dddd d") }
    CardFigure { id: much; y: 24; text: Math.floor(root.gone * 100); unit: "%"; size: 44 }
    CardLabel { anchors { left: much.right; leftMargin: 10; right: parent.right; verticalCenter: much.verticalCenter } wrapMode: Text.WordWrap; text: root.rest >= 60 ? Math.floor(root.rest / 60) + " h left" : root.rest + " min left"; width: 46 }
    Rectangle {
        id: line
        y: 116; width: parent.width; height: 8; radius: 4; color: BarStyle.track
        Rectangle { width: Math.max(8, parent.width * root.gone); height: 8; radius: 4; color: BarStyle.accent }
        Rectangle { x: Math.min(parent.width - 4, parent.width * root.gone - 2); y: -5; width: 4; height: 18; radius: 2; color: BarStyle.text }
        Repeater {
            model: [root.part(Weather.data.sunrise), root.part(Weather.data.sunset)]
            BarIcon { required property real modelData; visible: modelData >= 0; name: "wb_twilight"; fill: 1; size: 14; color: BarStyle.accent; x: line.width * modelData - 7; y: -22 }
        }
    }
    Repeater {
        model: 5
        CardLabel { required property int index; anchors.bottom: parent?.bottom; x: Math.max(0, Math.min(line.width - width, line.width * index / 4 - width / 2)); text: index * 6; font.pixelSize: BarStyle.px(11) }
    }
}
