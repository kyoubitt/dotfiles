import QtQuick

// A question in the middle of the window. Buttons: [{ t, f, main, bad }]; `all` shows "the same for all".
Rectangle {
    id: root
    property bool shown: false
    property string title
    property string text
    property string icon: "help"
    property var buttons: []
    property bool all: false
    property bool forAll: false
    property var esc: null
    property var pair: null                       // two files to compare: { a, b }
    signal closed()
    anchors.fill: parent; z: 90; color: "#a0000000"; opacity: shown ? 1 : 0; visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Look.ms(120) } }
    function show(o: var): void { title = o.title; text = o.text ?? ""; icon = o.icon ?? "help"; buttons = o.buttons; all = o.all ?? false; forAll = false; esc = o.esc ?? null; pair = o.pair ?? null; shown = true; keys.forceActiveFocus() }
    function end(f: var): void { if (!shown) return; shown = false; closed(); if (f) f(forAll) }
    MouseArea { anchors.fill: parent; onWheel: w => w.accepted = true }
    Item { id: keys; Keys.onPressed: e => { if (e.key === Qt.Key_Escape) root.end(root.esc); else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { const m = root.buttons.find(b => b.main); if (m) root.end(m.f) } e.accepted = true } }
    Rectangle {
        anchors.centerIn: parent; width: Math.min(root.width - 40, 460); height: col.height + 40; radius: Look.large; color: Look.solid
        scale: root.shown ? 1 : 0.95
        Behavior on scale { NumberAnimation { duration: Look.ms(180); easing.type: Easing.OutCubic } }
        Column {
            id: col
            x: 22; y: 20; width: parent.width - 44; spacing: 12
            Row { spacing: 12; width: parent.width; Icon { name: root.icon; size: 26; color: Look.accent } Txt { width: parent.width - 38; height: 26; elide: Text.ElideMiddle; text: root.title; font.pixelSize: Look.px(16); font.weight: Font.DemiBold } }
            Txt { visible: root.text !== ""; width: parent.width; wrapMode: Text.Wrap; text: root.text; color: Look.subtext }
            Row {
                visible: !!root.pair; width: parent.width; spacing: 12
                Repeater {
                    model: root.pair ? [{ h: "The new one", f: root.pair.a }, { h: "Already there", f: root.pair.b }] : []
                    delegate: Rectangle {
                        required property var modelData
                        width: (col.width - 12) / 2; height: 142; radius: Look.medium; color: Look.card
                        Txt { x: 12; y: 8; text: modelData.h; font.pixelSize: Look.px(12); font.weight: Font.DemiBold }
                        Thing { x: 12; y: 30; width: parent.width - 24; height: 68; path: modelData.f.path; kind: modelData.f.kind; time: modelData.f.time }
                        Txt { x: 12; y: 102; width: parent.width - 24; horizontalAlignment: Text.AlignHCenter; text: Desk.when(modelData.f.time); font.pixelSize: Look.px(12); color: Look.subtext }
                        Txt { x: 12; y: 119; width: parent.width - 24; horizontalAlignment: Text.AlignHCenter; text: modelData.f.isDir ? "Folder" : Desk.bytes(modelData.f.size); font.pixelSize: Look.px(12); color: Look.subtext }
                    }
                }
            }
            Item {
                visible: root.all; width: parent.width; height: 26
                Rectangle { width: 22; height: 22; y: 2; radius: 7; color: root.forAll ? Look.accent : Look.cardHigh; Icon { visible: root.forAll; anchors.centerIn: parent; name: "check"; size: 17; color: Look.onAccent } }
                Txt { x: 32; height: 26; text: "The same for all the others" }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.forAll = !root.forAll }
            }
            Row { anchors.right: parent.right; spacing: 8; topPadding: 4; Repeater { model: root.buttons; delegate: Btn { required property var modelData; label: modelData.t; main: !!modelData.main; bad: !!modelData.bad; onTapped: root.end(modelData.f) } } }
        }
    }
}
