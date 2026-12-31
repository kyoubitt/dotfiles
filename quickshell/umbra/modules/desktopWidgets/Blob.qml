import QtQuick
import QtQuick.Shapes

// A round shape with soft bumps along its edge: r = R (1 - depth + depth cos(bumps * angle)).
Shape {
    id: root
    property int bumps: 12
    property real depth: 0.05
    property color color: "white"
    property bool petals: false            // deep round petals instead of bumps
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        strokeWidth: -1; fillColor: root.color
        PathPolyline {
            path: {
                const c = root.width / 2, out = [], steps = Math.max(180, root.bumps * 24)
                for (let i = 0; i <= steps; i++) {
                    const a = i / steps * 2 * Math.PI, r = c * (root.petals ? 1 - root.depth + root.depth * Math.pow(Math.abs(Math.cos(root.bumps * a / 2)), 0.75) : 1 - root.depth + root.depth * Math.cos(root.bumps * a))
                    out.push(Qt.point(c + r * Math.sin(a), c - r * Math.cos(a)))
                }
                return out
            }
        }
    }
}
