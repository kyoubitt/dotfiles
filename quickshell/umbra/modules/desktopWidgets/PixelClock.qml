import QtQuick
import qs.services
import qs.modules.common
import qs.modules.bars

// The time in very fat figures that overlap: the inner two and the colon lit, the outer two like shadows.
Item {
    id: root
    implicitWidth: 320; implicitHeight: 120
    readonly property int top_: 20
    readonly property string t: { const d = DateTime.clock.date; return String(d.getHours()).padStart(2, "0") + String(d.getMinutes()).padStart(2, "0") }
    component Fat: Text { property bool lit: false; y: root.top_ - 26; font { family: "Google Sans Flex"; pixelSize: 128; weight: 1000; variableAxes: ({ "wght": 1000 }) } renderType: Text.CurveRendering; color: lit ? BarStyle.accent : Qt.alpha(Appearance.low, 0.72); width: 80; horizontalAlignment: Text.AlignHCenter }
    Fat { x: 22; text: root.t[0] }
    Fat { x: 268; text: root.t[3] }
    Fat { x: 84; text: root.t[1]; lit: true; z: 1 }
    Fat { x: 212; text: root.t[2]; lit: true }
    Repeater { model: 2; Rectangle { required property int index; x: 173; y: root.top_ + 34 + index * 35; width: 30; height: 30; radius: 15; color: BarStyle.accent } }
}
