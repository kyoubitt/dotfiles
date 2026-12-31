import QtQuick
import Quickshell

// What the compositor softens behind a GlassSheet: its body and the two flares. `at` is the sheet's place in the window.
Region {
    id: root
    required property var sheet
    property bool on: sheet.visible
    property point at: Qt.point(sheet.x, sheet.y)
    readonly property bool live: BarStyle.blur && on && !sheet.brings && sheet.width >= 1 && sheet.height >= 1
    readonly property string e: sheet.edge
    readonly property int r: sheet.after > 0 || sheet.r < 1 ? 0 : Math.round(sheet.r) + 2        // a little inside the drawn corner, whose edge is smooth and this one is not
    readonly property int f: sheet.before > 0 ? 0 : Math.round(sheet.f)
    x: Math.round(at.x); y: Math.round(at.y)
    width: live ? Math.round(sheet.width) : 0; height: live ? Math.round(sheet.height) + (sheet.still === 1 || sheet.still === 3 ? 1 : 0) : 0        // said again once it rests, see GlassSheet
    topLeftRadius: (e === "bottom" && !sheet.cornerStart) || (e === "right" && !sheet.cornerStart) ? r : 0
    topRightRadius: (e === "bottom" && !sheet.cornerEnd) || (e === "left" && !sheet.cornerStart) ? r : 0
    bottomLeftRadius: (e === "top" && !sheet.cornerStart) || (e === "right" && !sheet.cornerEnd) ? r : 0
    bottomRightRadius: (e === "top" && !sheet.cornerEnd) || (e === "left" && !sheet.cornerEnd) ? r : 0

    // a flare: a square with a circle taken out of it, in the corner between the sheet and what it grows from
    component Flare: Region {
        id: fl
        required property real cx          // the corner itself
        required property real cy
        required property int dx           // which way the square lies from it
        required property int dy
        required property int size
        x: Math.round(dx > 0 ? cx : cx - size); y: Math.round(dy > 0 ? cy : cy - size); width: size; height: size
        Region { intersection: Intersection.Subtract; shape: RegionShape.Ellipse; x: Math.round(fl.dx > 0 ? fl.cx : fl.cx - 2 * fl.size); y: Math.round(fl.dy > 0 ? fl.cy : fl.cy - 2 * fl.size); width: 2 * fl.size; height: 2 * fl.size }
    }
    readonly property real x0: at.x
    readonly property real x1: at.x + sheet.width
    readonly property real y0: at.y
    readonly property real y1: at.y + sheet.height
    Flare { // where it starts
        size: root.live && (!root.sheet.cornerStart ? root.f > 0 : root.sheet.after === 0) ? (root.sheet.cornerStart ? Math.round(root.sheet.f) : root.f) : 0
        cx: root.e === "right" ? root.x1 : root.x0
        cy: root.sheet.cornerStart ? root.y1 : root.e === "bottom" ? root.y1 : root.y0
        dx: root.sheet.cornerStart ? 1 : root.e === "top" || root.e === "bottom" ? -1 : root.e === "left" ? 1 : -1
        dy: root.sheet.cornerStart ? 1 : root.e === "top" ? 1 : -1
    }
    Flare { // where it ends
        size: root.live && (!root.sheet.cornerEnd ? root.f > 0 : root.sheet.after === 0) ? (root.sheet.cornerEnd ? Math.round(root.sheet.f) : root.f) : 0
        cx: root.e === "left" ? root.x0 : root.x1
        cy: root.sheet.cornerEnd ? root.y1 : root.e === "top" ? root.y0 : root.y1
        dx: root.sheet.cornerEnd ? -1 : root.e === "right" ? -1 : 1
        dy: root.sheet.cornerEnd || root.e === "top" || root.sheet.sideways ? 1 : -1
    }
}
