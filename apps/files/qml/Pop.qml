import QtQuick

// The menu under the pointer. Each line: { i: icon, t: text, k: key, f: what it does, bad, off, sub: lines } or null for a gap.
Item {
    id: root
    property var lines: []
    property point at
    property bool shown: false
    property int pick: -1
    signal closed()
    anchors.fill: parent; z: 100; visible: pane.opacity > 0
    function show(l: var, p: point): void { lines = l; at = p; pick = -1; shown = true; keys.forceActiveFocus() }
    function close(): void { if (shown) { shown = false; closed() } }
    function run(i: int): void { const l = lines[i]; if (!l || l.off) return; if (l.sub) { lines = l.sub(); pick = -1; return } close(); l.f() }
    MouseArea { anchors.fill: parent; enabled: root.shown; acceptedButtons: Qt.AllButtons; onPressed: root.close(); onWheel: w => w.accepted = true }
    Item {
        id: keys
        Keys.onPressed: e => {
            const n = root.lines.length
            const step = d => { let i = root.pick; for (let k = 0; k < n; k++) { i = (i + d + n) % n; if (root.lines[i] && !root.lines[i].off) break } root.pick = i }
            if (e.key === Qt.Key_Escape) root.close(); else if (e.key === Qt.Key_Down) step(1); else if (e.key === Qt.Key_Up) step(root.pick < 0 ? 0 : -1); else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) root.run(root.pick)
            e.accepted = true
        }
    }
    Rectangle {
        id: pane
        width: Math.max(210, col.widest + 24); height: col.height + 12; radius: Look.medium
        x: Math.max(8, Math.min(root.width - width - 8, root.at.x)); y: Math.max(8, Math.min(root.height - height - 8, root.at.y))
        color: Look.solid; border.width: 1; border.color: Look.cardHigh
        opacity: root.shown ? 1 : 0; scale: root.shown ? 1 : 0.96; transformOrigin: Item.TopLeft
        Behavior on opacity { NumberAnimation { duration: Look.ms(100) } }
        Behavior on scale { NumberAnimation { duration: Look.ms(130); easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent }
        Column {
            id: col
            property real widest: 0
            x: 6; y: 6; width: pane.width - 12
            onChildrenChanged: widest = 0
            Repeater {
                model: root.lines
                delegate: Item {
                    id: ln
                    required property var modelData
                    required property int index
                    readonly property bool gap: !modelData
                    readonly property color ink: modelData?.bad ? Look.danger : Look.text
                    width: col.width; height: gap ? 9 : 34; opacity: modelData?.off ? 0.35 : 1
                    Component.onCompleted: if (!gap) col.widest = Math.max(col.widest, 42 + word.implicitWidth + (kt.text === "" ? 0 : kt.implicitWidth + 34) + 12)
                    Rectangle { visible: ln.gap; x: 8; y: 4; width: parent.width - 16; height: 1; color: Look.cardHigh }
                    Rectangle { visible: !ln.gap; anchors.fill: parent; radius: Look.small; color: ln.ink; opacity: lma.containsMouse && !ln.modelData?.off || root.pick === ln.index ? 0.1 : 0 }
                    Icon { visible: !ln.gap; x: 10; anchors.verticalCenter: parent.verticalCenter; name: ln.modelData?.i ?? ""; size: 18; color: ln.modelData?.bad ? Look.danger : Look.subtext }
                    Txt { id: word; x: 38; height: parent.height; text: ln.modelData?.t ?? ""; color: ln.ink }
                    Txt { id: kt; anchors { right: parent.right; rightMargin: 10 } height: parent.height; text: ln.modelData?.sub ? "›" : ln.modelData?.k ?? ""; font.pixelSize: Look.px(11.5); color: Look.faint }
                    MouseArea { id: lma; anchors.fill: parent; enabled: !ln.gap; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.run(ln.index) }
                }
            }
        }
    }
}
