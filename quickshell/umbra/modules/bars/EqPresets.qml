import QtQuick
import QtQuick.Shapes
import Quickshell

// The presets in one row that slides sideways, each with a small picture of its line.
ListView {
    id: root
    signal picked(var bands)
    readonly property bool own: Equaliser.preset === ""
    height: 74; orientation: ListView.Horizontal; spacing: 8; clip: true; boundsBehavior: Flickable.StopAtBounds
    model: Equaliser.presets
    readonly property int at: Equaliser.presets.findIndex(p => p.t === Equaliser.preset)
    onAtChanged: if (at >= 0) positionViewAtIndex(at, ListView.Contain)
    WheelHandler { acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; onWheel: e => { const d = Math.abs(e.angleDelta.x) > Math.abs(e.angleDelta.y) ? e.angleDelta.x : e.angleDelta.y; slide.stop(); slide.to = Math.max(0, Math.min(root.contentWidth - root.width, (slide.running ? slide.to : root.contentX) - d)); slide.start() } }
    NumberAnimation { id: slide; target: root; property: "contentX"; duration: BarStyle.motionNormal; easing.type: Easing.OutCubic }
    delegate: Rectangle {
        id: tile
        required property var modelData
        readonly property bool on: Equaliser.on && Equaliser.preset === modelData.t
        width: 78; height: root.height; radius: BarStyle.radiusMedium
        color: on ? BarStyle.accent : hov.hovered ? BarStyle.cardHigh : BarStyle.card
        Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
        scale: tap.pressed ? 0.95 : 1
        Behavior on scale { NumberAnimation { duration: BarStyle.motionFast; easing.type: Easing.OutCubic } }
        Shape {
            x: 12; y: 12; width: parent.width - 24; height: 26; preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: tile.on ? BarStyle.onAccent : BarStyle.accent; strokeWidth: 2.5; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                PathPolyline { path: tile.modelData.b.map((v, i) => Qt.point(i * 54 / 9, 13 - v / 7 * 11)) }
            }
        }
        BarText { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 9 } text: tile.modelData.t; font.pixelSize: BarStyle.px(12); color: tile.on ? BarStyle.onAccent : BarStyle.text; font.weight: tile.on ? Font.DemiBold : Font.Normal }
        HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: tap; onTapped: root.picked(tile.modelData.b) }
    }
}
