import QtQuick
import "ilya" as Ilya

// A few choices in one capsule, a soft light sliding to the picked one. items: [{ v, t, i }], i is an optional icon.
Rectangle {
    id: root
    property var items: []
    property var value: null
    signal picked(var v)
    readonly property int at: Math.max(0, items.findIndex(k => k.v === value))
    readonly property real cell: (width - 6) / Math.max(1, items.length)
    width: parent?.width ?? 300; height: 40; radius: height / 2
    color: "transparent"
    Rectangle {
        x: 3 + root.at * root.cell; y: 3; width: root.cell; height: root.height - 6; radius: height / 2
        color: BarStyle.accentContainer
        Behavior on x { NumberAnimation { duration: BarStyle.motionNormal; easing.type: BarStyle.settle; easing.overshoot: BarStyle.give } }
    }
    Repeater {
        model: root.items
        delegate: Item {
            id: seg
            required property var modelData
            required property int index
            readonly property bool on: root.at === index
            x: 3 + index * root.cell; width: root.cell; height: root.height
            Row {
                anchors.centerIn: parent; spacing: 7
                BarIcon { visible: !!seg.modelData.i; anchors.verticalCenter: parent.verticalCenter; name: seg.modelData.i ?? ""; size: 19; fill: seg.on ? 1 : 0; color: seg.on ? BarStyle.accent : BarStyle.subtext }
                BarText { anchors.verticalCenter: parent.verticalCenter; text: seg.modelData.t; font.pixelSize: BarStyle.px(14); font.weight: seg.on ? Font.Bold : Font.Medium; color: seg.on ? BarStyle.text : BarStyle.subtext }
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            MouseArea { anchors.fill: parent; onPressed: { if (seg.on) return; Ilya.Sounds.playSfx("reusables/switch/sfx.wav", 0.7); root.picked(seg.modelData.v) } }
        }
    }
}
