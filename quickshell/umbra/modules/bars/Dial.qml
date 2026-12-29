import QtQuick
import QtQuick.Shapes

// A round level: turn it by dragging along the ring, scroll, or press the middle. The volume panel's main picture; as a
// read-only ring it also shows a load.
Item {
    id: root
    property real value: 0
    property bool off: false
    property bool fixed: false                 // only shows
    property color tone: BarStyle.accent
    property real thick: width * 0.085
    readonly property real gap: 70             // degrees left open at the bottom
    readonly property real sweep: 360 - gap
    readonly property alias shown: roll.shown
    signal moved(real v)
    signal pressed()
    default property alias content: middle.data

    width: 176; height: width
    property real drawn: Math.min(1, roll.shown)
    Behavior on drawn { NumberAnimation { duration: turn.pressed && turn.turning ? 0 : BarStyle.ms(root.fixed ? 500 : 110); easing.type: Easing.OutCubic } }
    Roll { id: roll; value: root.value; onMoved: v => root.moved(v) }

    Shape {
        id: ring
        anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
        readonly property real r: root.width / 2 - root.thick / 2 - 1
        component Arc: ShapePath {
            property real to: 1
            fillColor: "transparent"; strokeWidth: root.thick; capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: root.width / 2; centerY: root.width / 2; radiusX: ring.r; radiusY: ring.r; startAngle: 90 + root.gap / 2; sweepAngle: root.sweep * Math.max(0.0001, to) }
        }
        Arc { strokeColor: BarStyle.cardHigh }
        Arc { to: root.drawn; strokeColor: root.drawn < 0.004 ? "transparent" : root.off ? BarStyle.faint : root.tone }
    }
    // the drop you hold
    Rectangle {
        visible: !root.fixed
        readonly property real a: (90 + root.gap / 2 + root.sweep * root.drawn) * Math.PI / 180
        width: root.thick * 0.56; height: width; radius: width / 2; color: root.off ? BarStyle.text : BarStyle.inkOnAccent
        x: root.width / 2 + Math.cos(a) * ring.r - width / 2; y: root.width / 2 + Math.sin(a) * ring.r - height / 2
    }
    Item { id: middle; anchors.fill: parent }
    MouseArea {
        id: turn
        anchors.fill: parent; enabled: !root.fixed; cursorShape: Qt.PointingHandCursor; preventStealing: true
        property bool turning: false
        function far(m: var): real { return Math.hypot(m.x - width / 2, m.y - height / 2) }
        function at(m: var, free: bool): void {
            let d = Math.atan2(m.y - height / 2, m.x - width / 2) * 180 / Math.PI - 90 - root.gap / 2
            d = ((d % 360) + 360) % 360
            let v = d > root.sweep ? (d > root.sweep + root.gap / 2 ? 0 : 1) : d / root.sweep
            // across the open end it stays at the end it was at: never from quiet to full
            if (!free && Math.abs(v - root.shown) > 0.5) v = root.shown > 0.5 ? 1 : 0
            root.moved(Math.round(v * 100) / 100)
        }
        onPressed: m => { turning = far(m) > width / 2 - root.thick * 2.4 && far(m) < width / 2 + 6; if (turning) at(m, true) }
        onPositionChanged: m => { if (turning) at(m, false) }
        onReleased: m => { if (!turning && far(m) < width / 2 - root.thick * 2) root.pressed(); turning = false }
        onWheel: w => roll.wheel(w)
    }
}
