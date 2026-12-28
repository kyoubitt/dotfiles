import QtQuick
import QtQuick.Shapes

// Umbra's one shape: a dark sheet that belongs to a screen edge. Its corners flare out into the edge like a drop
// leaving a surface, and its far corners are round. The item's size is the sheet's body; the flares are drawn outside it.
// Tabs, popups, side panels, the volume popup and banners are all this shape at different sizes.
Item {
    id: root

    property string edge: "top"            // top, bottom, left or right
    property color color: BarStyle.surface
    property real radius: BarStyle.radiusSheet
    property real flare: BarStyle.flare
    // the sheet starts (left, or top on a side edge) or ends in a screen corner: the flare then runs down that side
    property bool cornerStart: false
    property bool cornerEnd: false
    // another sheet carries on from here: no round far corners, no flare past them
    property bool open: false
    // this sheet carries on from another one: no flare where it starts
    property bool seam: false

    readonly property bool sideways: edge === "left" || edge === "right"
    readonly property real along: sideways ? height : width
    readonly property real deep: sideways ? width : height

    readonly property string outline: {
        const L = along, D = deep, W = width, H = height, e = edge
        if (L < 1 || D < 0.5) return "M 0 0"
        const r = open ? 0 : Math.min(radius, D / 2, L / 2)
        const f = Math.min(flare, Math.max(0, D - r))
        const pt = (a, d) => { const x = e === "left" ? d : e === "right" ? W - d : a; const y = e === "top" ? d : e === "bottom" ? H - d : a; return x.toFixed(2) + " " + y.toFixed(2) }
        // two of the four edges are mirror images of the top one, which turns the arcs round
        const m = e === "bottom" || e === "left"
        const arc = (q, sweep, a, d) => q < 0.05 ? " L " + pt(a, d) : " A " + q.toFixed(2) + " " + q.toFixed(2) + " 0 0 " + ((sweep !== m) ? 1 : 0) + " " + pt(a, d)
        let p = ""
        if (cornerStart) p = "M " + pt(0, 0) + (open ? " L " + pt(0, D) : " L " + pt(0, D + f) + arc(f, true, f, D))
        else p = (seam ? "M " + pt(0, 0) : "M " + pt(-f, 0) + arc(f, true, 0, f)) + " L " + pt(0, D - r) + arc(r, false, r, D)
        if (cornerEnd) p += (open ? " L " + pt(L, D) : " L " + pt(L - f, D) + arc(f, true, L, D + f)) + " L " + pt(L, 0)
        else p += " L " + pt(L - r, D) + arc(r, false, L, D - r) + (seam ? " L " + pt(L, 0) : " L " + pt(L, f) + arc(f, true, L + f, 0))
        return p + " Z"
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath { fillColor: root.color; strokeWidth: -1; PathSvg { path: root.outline } }
    }
}
