import QtQuick
import QtQuick.Shapes
// The end: the ring of the eclipse opens, and the same line writes "welcome". One stroke, from the ring to the last letter.
Item {
    id: hello
    property real at: 0                     // 0 the ring, 1 the word
    property real rad: 130                  // of the ring, its middle is the middle of this
    property real middle: 194               // how far below the top that is
    readonly property real size: 0.98
    // on the line, x-height 100, y up
    readonly property var word: [[0,66],[12,90],[25,86],[25,50],[33,12],[54,0],[77,20],[88,58],[91,94],[90,55],[98,13],[119,0],[143,20],[154,60],[153,96],[160,80],[178,66],[200,60],[226,68],[240,86],[230,101],[210,94],[197,64],[200,24],[222,1],[254,10],[286,62],[310,140],[314,196],[300,212],[286,186],[280,110],[284,34],[302,2],[326,12],[348,52],[366,84],[388,98],[408,93],[416,80],[408,93],[388,98],[366,84],[349,50],[359,9],[388,0],[416,20],[436,58],[462,92],[484,99],[458,88],[441,50],[452,10],[480,0],[506,20],[512,60],[496,92],[480,99],[488,84],[514,78],[540,88],[552,95],[562,84],[562,44],[560,2],[566,46],[586,88],[606,97],[618,78],[617,40],[615,2],[621,46],[641,88],[661,97],[673,78],[672,36],[682,4],[704,6],[732,42],[764,64],[780,84],[770,101],[750,94],[737,64],[740,24],[762,1],[796,8],[834,40],[868,66]]
    // a smooth line through points (centripetal Catmull-Rom)
    function smooth(p: var, n: int): var {
        const e = p.length - 1, q = [[2 * p[0][0] - p[1][0], 2 * p[0][1] - p[1][1]], ...p, [2 * p[e][0] - p[e - 1][0], 2 * p[e][1] - p[e - 1][1]]], out = []
        for (let i = 1; i < q.length - 2; i++) {
            const c = q.slice(i - 1, i + 3), t = [0]
            for (let j = 0; j < 3; j++) t.push(t[j] + Math.sqrt(Math.max(1e-6, Math.hypot(c[j + 1][0] - c[j][0], c[j + 1][1] - c[j][1]))))
            for (let k = 0; k < n; k++) {
                const u = t[1] + (t[2] - t[1]) * k / n, mix = (a, b, x, y) => [((y - u) * a[0] + (u - x) * b[0]) / (y - x), ((y - u) * a[1] + (u - x) * b[1]) / (y - x)]
                const a = [0, 1, 2].map(j => mix(c[j], c[j + 1], t[j], t[j + 1])), b = [0, 1].map(j => mix(a[j], a[j + 1], t[j], t[j + 2]))
                out.push(mix(b[0], b[1], t[1], t[2]))
            }
        }
        out.push(p[e]); return out
    }
    readonly property var line: {
        const cx = width / 2, left = cx - 455 * size, base = height / 2 + 74
        const w = smooth(word, 12).map(p => Qt.point(left + (p[0] + 0.22 * p[1]) * size, base - p[1] * size))
        // from the bottom of the ring once around, then over to the first letter
        const ring = [], n = 240
        for (let i = 0; i <= n; i++) { const a = Math.PI / 2 + i / n * 2 * Math.PI; ring.push([cx + rad * Math.cos(a), middle + rad * Math.sin(a)]) }
        const last = ring[n], to = w[0], way = []
        // it leaves the ring to the left, as it was going, and turns up into the letter
        const c = [last, [to.x - 60, last[1] - 40], [to.x - 150, to.y + 90], [to.x, to.y]]
        for (let i = 1; i < 60; i++) { const t = i / 60, s = 1 - t; way.push([s * s * s * c[0][0] + 3 * s * s * t * c[1][0] + 3 * s * t * t * c[2][0] + t * t * t * c[3][0], s * s * s * c[0][1] + 3 * s * s * t * c[1][1] + 3 * s * t * t * c[2][1] + t * t * t * c[3][1]]) }
        const all = ring.map(p => Qt.point(p[0], p[1])).concat(way.map(p => Qt.point(p[0], p[1])), w), far = [0]
        for (let i = 1; i < all.length; i++) far.push(far[i - 1] + Math.hypot(all[i].x - all[i - 1].x, all[i].y - all[i - 1].y))
        return { all: all, far: far, ring: far[n], word: far[n + 59 + 1], end: far[far.length - 1] }
    }
    // the piece from a to b along the line
    function piece(a: real, b: real): var {
        const p = line.all, f = line.far, out = [], between = d => { let lo = 0, hi = f.length - 1; while (hi - lo > 1) { const m = (lo + hi) >> 1; if (f[m] <= d) lo = m; else hi = m } const k = (d - f[lo]) / Math.max(1e-6, f[hi] - f[lo]); return Qt.point(p[lo].x + (p[hi].x - p[lo].x) * k, p[lo].y + (p[hi].y - p[lo].y) * k) }
        out.push(between(a)); for (let i = 0; i < p.length; i++) if (f[i] > a && f[i] < b) out.push(p[i]); out.push(between(b)); return out
    }
    Shape {
        anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 2.4 + 6.6 * Math.min(1, hello.at * 2.2); strokeColor: Look.still ? "#f4f1f6" : Qt.tint(Look.accent, Qt.alpha("#f6f3f8", Math.min(1, hello.at * 2.2))); fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
            // the front runs ahead, the end lets go of the ring a little later and stops at the first letter
            PathPolyline { path: hello.piece(hello.line.word * Math.min(1, hello.at / 0.42) ** 1.3, hello.line.ring + (hello.line.end - hello.line.ring) * hello.at) }
        }
    }
}
