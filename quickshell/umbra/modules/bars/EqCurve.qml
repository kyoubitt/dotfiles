import QtQuick
import QtQuick.Shapes
import qs.services.deferred

// The equaliser as one line: ten points on a smooth curve, the song moving behind it. Press anywhere above a point to
// bring it there; double-press puts it back in the middle. Arrow keys: left and right choose, up and down move.
Item {
    id: root
    property bool live: visible
    property int sel: -1
    implicitHeight: 190
    activeFocusOnTab: true
    readonly property bool on: Equaliser.on
    readonly property real plot: height - 22
    readonly property real step: width / 10
    function px(i: int): real { return (i + 0.5) * step }
    function py(v: real): real { return plot / 2 - v / Equaliser.reach * (plot / 2 - 10) }

    // what is drawn glides to what is set, except under a finger
    property var from: Equaliser.bands
    property var to: Equaliser.bands
    property real t: 1
    readonly property var shown: to.map((v, i) => (from[i] ?? 0) + (v - (from[i] ?? 0)) * t)
    readonly property var goal: Equaliser.bands
    onGoalChanged: { if (JSON.stringify(goal) === JSON.stringify(to)) return; const now = shown; glide.stop(); if (area.pressed) { from = goal; to = goal; t = 1 } else { from = now; to = goal; t = 0; glide.start() } }
    NumberAnimation { id: glide; target: root; property: "t"; to: 1; duration: BarStyle.ms(260); easing.type: Easing.OutCubic }

    // a curve through all points that never swings past them
    readonly property var line: {
        const p = shown.map((v, i) => Qt.point(px(i), py(v))), n = p.length, out = [Qt.point(0, p[0].y)]
        const d = p.slice(1).map((q, i) => (q.y - p[i].y) / step)
        const m = p.map((_, i) => i === 0 || i === n - 1 ? 0 : d[i - 1] * d[i] <= 0 ? 0 : 2 * d[i - 1] * d[i] / (d[i - 1] + d[i]))
        for (let i = 0; i < n - 1; i++) for (let k = 0; k < 10; k++) {
            const u = k / 10, u2 = u * u, u3 = u2 * u
            out.push(Qt.point(p[i].x + u * step, (2 * u3 - 3 * u2 + 1) * p[i].y + (u3 - 2 * u2 + u) * step * m[i] + (3 * u2 - 2 * u3) * p[i + 1].y + (u3 - u2) * step * m[i + 1]))
        }
        out.push(p[n - 1], Qt.point(width, p[n - 1].y)); return out
    }

    property int request: -1
    onLiveChanged: follow()
    Component.onCompleted: follow()
    Component.onDestruction: { if (request >= 0) CavaService.unsubscribe(request); Equaliser.keep() }
    function follow(): void {
        if (live && request < 0) request = CavaService.subscribe(40)
        else if (!live && request >= 0) { CavaService.unsubscribe(request); request = -1 }
    }
    Repeater {
        model: 40
        delegate: Rectangle {
            required property int index
            width: root.width / 40 - 3; radius: width / 2; x: index * root.width / 40 + 1.5
            height: Math.max(0, (root.plot - 8) * Math.min(1, (CavaService.points[Math.floor(index * CavaService.points.length / 40)] ?? 0) / 100)); y: root.plot - height
            color: Qt.alpha(BarStyle.text, 0.09)
            Behavior on height { NumberAnimation { duration: 70 } }
        }
    }
    Rectangle { y: Math.round(root.plot / 2); width: parent.width; height: 1; color: Qt.alpha(BarStyle.text, 0.12) }

    Shape {
        width: root.width; height: root.plot; preferredRendererType: Shape.CurveRenderer
        opacity: root.on ? 1 : 0.4
        Behavior on opacity { NumberAnimation { duration: BarStyle.motionNormal } }
        ShapePath {
            strokeWidth: -1
            fillGradient: LinearGradient { y1: 0; y2: root.plot; GradientStop { position: 0; color: Qt.alpha(BarStyle.accent, 0.34) } GradientStop { position: 1; color: Qt.alpha(BarStyle.accent, 0) } }
            PathPolyline { path: [...root.line, Qt.point(root.width, root.plot), Qt.point(0, root.plot), root.line[0]] }
        }
        ShapePath { strokeWidth: 2.5; strokeColor: root.on ? BarStyle.accent : BarStyle.subtext; fillColor: "transparent"; joinStyle: ShapePath.RoundJoin; capStyle: ShapePath.RoundCap; PathPolyline { path: root.line } }
    }
    Repeater {
        model: 10
        delegate: Item {
            id: pt
            required property int index
            readonly property bool active: root.sel === index && (area.pressed || root.activeFocus) || (area.containsMouse && root.nearest(area.mouseX) === index)
            readonly property real v: Equaliser.bands[index] ?? 0
            x: root.px(index); y: root.py(root.shown[index] ?? 0)
            Rectangle {
                anchors.centerIn: parent; width: pt.active ? 18 : 12; height: width; radius: width / 2
                color: root.on ? BarStyle.accent : BarStyle.subtext; border.width: 3; border.color: BarStyle.cardSolid
                Behavior on width { NumberAnimation { duration: BarStyle.motionFast; easing.type: Easing.OutCubic } }
            }
            BarText {
                visible: pt.active; anchors.horizontalCenter: parent.horizontalCenter; y: pt.y < 34 ? 13 : -31
                text: (pt.v > 0 ? "+" : "") + pt.v.toFixed(pt.v % 1 ? 1 : 0); font.weight: Font.DemiBold
            }
            BarText {
                anchors.horizontalCenter: parent.horizontalCenter; y: root.plot - pt.y + 5
                text: Equaliser.freqs[pt.index] >= 1000 ? Equaliser.freqs[pt.index] / 1000 + "k" : Equaliser.freqs[pt.index]
                font.pixelSize: BarStyle.px(11); color: pt.active ? BarStyle.text : BarStyle.subtext
            }
        }
    }

    function nearest(x: real): int { return Math.max(0, Math.min(9, Math.floor(x / step))) }
    MouseArea {
        id: area
        anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor
        property bool undone: false
        function put(y: real): void { Equaliser.move(root.sel, (root.plot / 2 - y) / (root.plot / 2 - 10) * Equaliser.reach) }
        onPressed: m => { root.forceActiveFocus(); undone = false; root.sel = root.nearest(m.x); put(m.y) }
        onPositionChanged: m => { if (pressed && !undone) put(m.y) }
        onReleased: Equaliser.keep()
        onCanceled: Equaliser.keep()
        onDoubleClicked: { undone = true; Equaliser.move(root.sel, 0) }
    }
    Timer { id: rest; interval: 400; onTriggered: Equaliser.keep() }
    Keys.onPressed: e => {
        const at = Math.max(0, sel)
        if (e.key === Qt.Key_Left) sel = Math.max(0, at - 1)
        else if (e.key === Qt.Key_Right) sel = sel < 0 ? 0 : Math.min(9, at + 1)
        else if (e.key === Qt.Key_Up || e.key === Qt.Key_Down) { sel = at; Equaliser.move(at, Equaliser.bands[at] + (e.key === Qt.Key_Up ? 1 : -1)); rest.restart() }
        else return
        e.accepted = true
    }
}
