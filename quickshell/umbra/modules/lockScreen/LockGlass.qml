import QtQuick
import qs.modules.common
import qs.modules.bars

// The clear glass of the lock screen and the power menu: the wallpaper shows through and bends at the edge.
GlassPane {
    property bool bright: false             // the pointer rests on it
    property real k: 1
    radius: 16 * k; bevel: 20 * k; bend: 30 * k; frost: 4 * k
    color: bright ? Qt.alpha(ScreenColors.bright, 0.26) : Qt.alpha(ScreenColors.bright, 0.13)
    Behavior on color { ColorAnimation { duration: 120 } }
}
