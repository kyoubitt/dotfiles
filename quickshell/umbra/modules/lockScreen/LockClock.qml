import QtQuick
import qs.services
import qs.modules.common
import qs.modules.bars

// The date over a big glass clock: the lock screen's and the power menu's.
Item {
    id: root
    required property ShaderEffectSource backdrop
    implicitWidth: Math.max(date.implicitWidth, time.implicitWidth)
    implicitHeight: time.y + time.implicitHeight

    LockText {
        id: date
        x: Math.round((root.width - width) / 2)
        text: Qt.locale().toString(DateTime.clock.date, "dddd d MMMM")
        color: "#ffffff"
        font.pixelSize: 20
        font.weight: Font.DemiBold
    }
    readonly property bool plain: (Config.options?.bars?.lock?.clock ?? "glass") === "plain"
    LockText {
        visible: root.plain
        x: Math.round((root.width - width) / 2); y: time.y
        text: time.text; font: time.font; color: "#ffffff"
    }
    GlassText {
        id: time
        opacity: root.plain ? 0 : 1
        x: Math.round((root.width - width) / 2)
        y: 8
        text: Qt.locale().toString(DateTime.clock.date, "hh:mm")
        font.family: BarStyle.displayFont
        font.pixelSize: 210
        font.weight: Font.DemiBold
        font.letterSpacing: -10
        backdrop: root.backdrop
        origin: Qt.point(root.x + x, root.y + y)
    }
}
