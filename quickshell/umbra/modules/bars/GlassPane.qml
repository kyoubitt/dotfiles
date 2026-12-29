import QtQuick

// Umbra's one material: a pane of clear glass. It has no outline; a small round lens (`lined`) has a line of light. The bar's pills, popups, side panels, messages, the
// volume pill, the lock screen's cards and the power menu's lenses are all this.
//   backdrop unset  the compositor shows (and softens) what is behind; the window sets BackgroundEffect.blurRegion
//   backdrop set    a ShaderEffectSource of the picture behind, as large as the window: the rim bends it
Item {
    id: root

    property real radius: BarStyle.radiusPane
    property color color: BarStyle.glass
    property ShaderEffectSource backdrop: null
    property real bend: 26
    property real bevel: Math.min(22, Math.min(width, height) / 2)
    property real frost: 0
    property real rim: 1
    property bool lined: color.a === 0      // glass without any tint would not be seen at all
    // the pane's place on the backdrop, for when a parent moves rather than the pane itself
    property point origin: Qt.point(x, y)

    ShaderEffect {
        anchors.fill: parent
        visible: root.width >= 1 && root.height >= 1
        property color tint: root.color
        property vector2d size: Qt.vector2d(width, height)
        property vector2d origin: Qt.vector2d(root.origin.x, root.origin.y)
        property vector2d screen: root.backdrop ? Qt.vector2d(Math.max(1, root.backdrop.width), Math.max(1, root.backdrop.height)) : Qt.vector2d(1, 1)
        property real radius: root.radius
        property real bend: root.bend * BarStyle.bend
        property real bevel: root.bevel
        property real frost: root.frost
        property real rim: root.rim * BarStyle.rim
        property real lined: root.lined ? 1 : 0
        property real refracts: root.backdrop ? 1 : 0
        property var backdrop: root.backdrop ?? none
        fragmentShader: Qt.resolvedUrl("shaders/glass.frag.qsb")
    }
    ShaderEffectSource { id: none; width: 1; height: 1; visible: false; sourceItem: dot; Item { id: dot; width: 1; height: 1 } }
}
