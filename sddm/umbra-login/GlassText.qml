import QtQuick
import QtQuick.Effects

// Big text cut from clear glass (the lock screen's and power menu's clock). `backdrop` is the picture behind it.
Item {
    id: root

    property alias text: label.text
    property alias font: label.font
    required property ShaderEffectSource backdrop
    property point origin: Qt.point(x, y)
    property real milk: 0.34
    readonly property int pad: 24               // room for the shadow

    implicitWidth: label.implicitWidth
    implicitHeight: label.implicitHeight

    Item {
        id: sheet
        x: -root.pad; y: -root.pad
        width: root.width + 2 * root.pad; height: root.height + 2 * root.pad
        visible: false
        Text { id: label; x: root.pad; y: root.pad; width: root.width; horizontalAlignment: Text.AlignHCenter; color: "white"; renderType: Text.CurveRendering }
    }
    ShaderEffectSource { id: cut; sourceItem: sheet; visible: false; smooth: true; width: sheet.width; height: sheet.height }

    // a soft shadow, so the glass lifts off a bright picture
    MultiEffect {
        x: sheet.x; y: sheet.y; width: sheet.width; height: sheet.height
        source: cut
        colorization: 1; colorizationColor: "black"; brightness: -1
        blurEnabled: true; blur: 1; blurMax: 24
        opacity: 0.38
        transform: Translate { y: 5 }
    }
    ShaderEffect {
        x: sheet.x; y: sheet.y; width: sheet.width; height: sheet.height
        property vector2d size: Qt.vector2d(width, height)
        property vector2d origin: Qt.vector2d(root.origin.x - root.pad, root.origin.y - root.pad)
        property vector2d screen: Qt.vector2d(Math.max(1, root.backdrop.width), Math.max(1, root.backdrop.height))
        property real bend: 46
        property real depth: Math.max(4, label.font.pixelSize * 0.05)
        property real milk: root.milk
        property var backdrop: root.backdrop
        property var mask: cut
        fragmentShader: Qt.resolvedUrl("shaders/glasstext.frag.qsb")
    }
}
