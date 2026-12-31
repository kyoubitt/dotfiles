import QtQuick
import QtQuick.Shapes
// The eclipse: the covered part of the disc is the finished part, by area
Item {
    id: moon
    property real much: 0
    property bool ring: true
    readonly property real rad: width / 2
    property real shown: much
    Behavior on shown { NumberAnimation { duration: Look.ms } }
    readonly property real off: {
        const r = rad, lens = d => (2 * r * r * Math.acos(d / 2 / r) - d / 2 * Math.sqrt(4 * r * r - d * d)) / (Math.PI * r * r)
        let a = 0, b = 2 * r
        for (let i = 0; i < 30; i++) { const m = (a + b) / 2; if (lens(m) > shown) a = m; else b = m }
        return a
    }
    Rectangle { anchors.fill: parent; radius: moon.rad; color: "#08060a"; antialiasing: true }
    Shape {
        visible: moon.shown < 0.999; anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1; fillColor: Qt.tint("#f4f1f6", Qt.alpha(Look.accent, 0.3))
            PathSvg { path: {
                const R = moon.rad, t = -0.5, h = Math.acos(Math.min(1, moon.off / 2 / R)), p = a => `${R + R * Math.cos(a)},${R + R * Math.sin(a)}`
                if (moon.shown <= 0.001) return `M0,${R} A${R},${R} 0 1 0 ${2 * R},${R} A${R},${R} 0 1 0 0,${R} Z`
                return `M${p(t - h)} A${R},${R} 0 1 0 ${p(t + h)} A${R},${R} 0 0 1 ${p(t - h)} Z`
            } }
        }
    }
    Rectangle { visible: moon.ring; anchors.fill: parent; radius: moon.rad; color: "transparent"; border.width: Math.max(1.5, moon.width / 110); border.color: Look.accent; antialiasing: true }
}
