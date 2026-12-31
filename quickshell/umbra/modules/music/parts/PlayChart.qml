import QtQuick
import qs.modules.music

// How many songs you played per day, week or month. Point at a bar to read it.
Item {
    id: root
    property var bars: []                      // [["2026-12-31", 12], ...]
    property string unit: "day"
    property int at: -1
    readonly property int most: bars.reduce((a, b) => Math.max(a, b[1]), 1)
    readonly property real step: width / Math.max(1, bars.length)
    height: 196
    function say(iso: string): string { const p = iso.split("-"), d = new Date(p[0], p[1] - 1, p[2]); return Qt.formatDate(d, unit === "month" ? "MMMM yyyy" : "d MMMM") }
    Label { height: 28; size: 20; text: "Songs per " + root.unit }
    Label { anchors.right: parent.right; height: 28; color: OrbitStyle.sub; elide: Text.ElideNone
        text: { const b = root.bars[root.at]; return b ? (root.unit === "week" ? "Week of " : "") + root.say(b[0]) + ": " + PlayLog.count(b[1]) + (b[1] === 1 ? " song" : " songs") : "" } }
    Repeater {
        model: root.bars
        delegate: Item {
            required property var modelData
            required property int index
            x: Math.round(index * root.step); width: Math.round((index + 1) * root.step) - x; y: 40; height: 124
            Rectangle {
                readonly property real gap: Math.min(8, root.step * 0.25)
                x: 0; width: Math.min(64, parent.width - gap); height: parent.modelData[1] > 0 ? Math.max(4, Math.round(parent.height * parent.modelData[1] / root.most)) : 2; y: parent.height - height
                radius: Math.min(4, height / 2, width / 2)
                color: parent.modelData[1] === 0 ? OrbitStyle.track : root.at < 0 || root.at === parent.index ? OrbitStyle.accent : OrbitStyle.mix(OrbitStyle.accent, OrbitStyle.surface, 0.45)
                Behavior on color { ColorAnimation { duration: OrbitStyle.fast } }
            }
        }
    }
    MouseArea { y: 32; width: parent.width; height: 140; hoverEnabled: true; acceptedButtons: Qt.NoButton; onPositionChanged: m => root.at = Math.max(0, Math.min(root.bars.length - 1, Math.floor(m.x / root.step))); onExited: root.at = -1 }
    Label { y: 172; height: 24; size: 14; color: OrbitStyle.sub; text: root.bars.length > 0 ? root.say(root.bars[0][0]) : "" }
    Label { y: 172; anchors.right: parent.right; height: 24; size: 14; color: OrbitStyle.sub; text: root.unit === "day" ? "Today" : "This " + root.unit }
}
