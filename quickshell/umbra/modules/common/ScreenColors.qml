pragma Singleton
import QtQuick
import qs.services

// The menu, lock screen and panels share one colour source with the bar and the dock: the live wallust palette
// (services/WallustTheme), so everything changes together the moment the wallpaper does. An accent picked in
// Settings wins there too.
QtObject {
    readonly property color bg: Qt.rgba(WallustTheme.bgBase.r, WallustTheme.bgBase.g, WallustTheme.bgBase.b, 1)
    readonly property color fg: WallustTheme.textPrimary
    readonly property color accent: WallustTheme.accent

    // The shades of the login screen (sddm/umbra-login/Main.qml): the accent's hue, with as much colour as it has
    readonly property real strong: accent.hslHue < 0 ? 0 : Math.min(1, accent.hslSaturation * (1 - Math.abs(2 * accent.hslLightness - 1)) * 2.4)
    function shade(sat: real, light: real, alpha: real): color { return Qt.hsla(Math.max(0, accent.hslHue), sat * strong, light, alpha) }
    readonly property color text: shade(0.87, 0.94, 1)
    readonly property color soft: shade(0.4, 0.72, 1)
    readonly property color bright: shade(0.84, 0.81, 1)
    readonly property color mid: shade(0.63, 0.74, 1)
    readonly property color tile: shade(0.42, 0.14, 0.92)
    readonly property color tileHigh: shade(0.41, 0.22, 1)
    readonly property color onAccent: shade(0.48, 0.135, 1)
    readonly property color red: "#ff6b7a"
}
