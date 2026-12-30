pragma Singleton
import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.bars
import qs.services

// The names serpantinum's files ask their colours by, filled from the wallpaper. The surfaces are light on the glass of the
// panel, so the wallpaper shows through all of them.
Singleton {
    readonly property string fontFamily: "Google Sans Flex"
    readonly property string iconFont: "Symbols Nerd Font"
    readonly property int borderRadius: 16
    readonly property int clampedBorderRadius: 16
    readonly property real elementOpacity: 0.07

    readonly property color base: Qt.alpha(BarStyle.surface, 1)
    readonly property color mantle: Qt.darker(base, 1.2)
    readonly property color crust: Qt.darker(base, 1.4)
    readonly property color text: BarStyle.text
    readonly property color subtext0: Qt.alpha(BarStyle.subtext, 1)
    readonly property color subtext1: over(subtext0, 0.3)
    readonly property color surface0: Qt.alpha(text, 0.07)
    readonly property color surface1: Qt.alpha(text, 0.12)
    readonly property color surface2: Qt.alpha(text, 0.2)
    readonly property color glass: Qt.alpha(base, Math.max(0.42, Math.min(0.62, BarStyle.glassTint - 0.12)))      // the panel
    readonly property color overlay0: over(base, 0.35)
    readonly property color overlay2: over(base, 0.52)
    readonly property color mauve: BarStyle.accent
    readonly property color blue: BarStyle.accent
    readonly property color primary: BarStyle.accent
    readonly property color red: Appearance.colors.colError
    readonly property color peach: BarStyle.warning
    readonly property color green: WallustColors.green
    function over(c: color, a: real): color { return Qt.tint(c, Qt.rgba(text.r, text.g, text.b, a)) }
}
