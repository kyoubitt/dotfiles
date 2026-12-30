import QtQuick
import qs.modules.common
import qs.modules.bars

// A small sign and a word, straight on the wallpaper.
Row {
    id: root
    property string icon: ""
    property string text: ""
    property bool alarm: false
    property real k: 1
    property real size: 19
    spacing: 8 * k
    BarIcon { anchors.verticalCenter: parent.verticalCenter; name: root.icon; size: Math.round((root.size + 5) * root.k); fill: 1; color: root.alarm ? ScreenColors.red : ScreenColors.mid }
    LockText { anchors.verticalCenter: parent.verticalCenter; text: root.text; font.pixelSize: Math.round(root.size * root.k) }
}
