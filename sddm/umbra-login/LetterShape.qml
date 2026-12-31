import QtQuick
import QtQuick.Shapes

// One letter of a password as a shape: clover, arrow, pill, burst, diamond, hexagon or pentagon, in turn. Each is worked out
// from its corners, as an outline, so it is sharp at any size. The lock screen and the login screen (sddm/umbra-login) each
// have this file, because the login runs without the shell.
Shape {
    id: root
    property int number: 0
    property color color: "white"

    // n corners round the middle; with `inner` every second one sits that far out instead
    function ring(n: int, r: real, turn: real, inner = 0): var {
        const all = []
        for (let i = 0; i < n; i++) { const a = (turn + 360 * i / n) * Math.PI / 180, d = inner && i % 2 ? inner : r; all.push([9 + d * Math.cos(a), 9 + d * Math.sin(a)]) }
        return all
    }
    // Rounds the corners: a circle of the given size touches both sides of each. A corner may bring its own size as a third number.
    function soft(corners: var, size: real): string {
        let d = ""
        corners.forEach((c, i) => {
            const before = corners[(i || corners.length) - 1], after = corners[(i + 1) % corners.length]
            const a = Qt.vector2d(before[0] - c[0], before[1] - c[1]).normalized(), b = Qt.vector2d(after[0] - c[0], after[1] - c[1]).normalized()
            const r = c[2] ?? size, back = r / Math.tan(Math.acos(a.dotProduct(b)) / 2)
            d += `${i ? "L" : "M"}${c[0] + a.x * back} ${c[1] + a.y * back}A${r} ${r} 0 0 ${a.x * b.y - a.y * b.x < 0 ? 1 : 0} ${c[0] + b.x * back} ${c[1] + b.y * back}`
        })
        return d + "Z"
    }
    readonly property var paths: [
        "M9 1.75A5.15 5.15 0 0 1 16.25 9A5.15 5.15 0 0 1 9 16.25A5.15 5.15 0 0 1 1.75 9A5.15 5.15 0 0 1 9 1.75Z",
        soft([[9.37, -2.2, 2.9], [20.2, 17.7, 2.9], [9.37, 15.2, 9], [-1.45, 17.7, 2.9]], 0),
        "M5.98 1.62A7.3 7.3 0 0 1 15.82 12.42L12.02 16.38A7.3 7.3 0 0 1 2.18 5.58Z",
        soft(ring(20, 9.75, -90, 7.5), 1),
        soft([[9, -1.5], [17.9, 9.07], [9, 19.6], [0.1, 9.07]], 3.1),
        soft(ring(6, 9.6, 0), 3),
        soft(ring(5, 9.9, -90), 3)
    ]
    width: 18; height: 18
    preferredRendererType: Shape.CurveRenderer
    ShapePath { strokeWidth: -1; fillColor: root.color; PathSvg { path: root.paths[Math.max(0, root.number) % root.paths.length] } }
}
