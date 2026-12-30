import QtQuick

// The time in one line, 08:41, of the lock screen, the power menu and the login screen (sddm/umbra-login has this file too,
// because the login runs without the shell). The digits stand with the same gap between them whatever their width, and the
// colon in the middle of their height, where fonts do not put it.
Item {
    id: root
    property string time: "08:41"
    property string family: "Google Sans Flex"
    property real size: 140                 // height of a digit
    property color first: "white"           // the hours
    property color second: "white"          // the colon and the minutes
    readonly property var axes: ({ "wght": 700, "ROND": 30, "wdth": 100 })       // heavier or rounder, the 4 grows lumps
    readonly property var ink: { const by = {}; for (const c of "0123456789:") by[c] = ref.tightBoundingRect(c); return by }
    readonly property real sf: size / Math.max(1, ink["8"].height)
    readonly property real gap: size * 0.1
    readonly property int split: time.indexOf(":")
    readonly property var places: { const out = []; let x = 0; for (const c of time) { out.push(x); x += (ink[c]?.width ?? 0) * sf + gap } out.push(x - gap); return out }
    width: places[places.length - 1]; height: size

    FontMetrics { id: ref; font.family: root.family; font.pixelSize: 100; font.variableAxes: root.axes }
    Repeater {
        model: root.time.length
        delegate: Text {
            required property int index
            readonly property string c: root.time.charAt(index)
            readonly property var box: root.ink[c] ?? Qt.rect(0, 0, 0, 0)
            x: (root.places[index] ?? 0) - box.x * root.sf
            y: (c === ":" ? root.size / 2 - (box.y + box.height / 2) * root.sf : root.size) - baselineOffset
            text: c; color: index < root.split ? root.first : root.second
            font.family: root.family; font.pixelSize: 100 * root.sf; font.variableAxes: root.axes
            renderType: Text.CurveRendering
        }
    }
}
