import QtQuick

// Colour, size and fill for an AnnotationLayer.
Row {
    id: root

    required property var ann
    spacing: 12

    Repeater {
        model: [BarStyle.accent, "#ff5d5d", "#ffd166", "#06d6a0", "#4cc9f0", "#ffffff", "#000000"]
        delegate: Rectangle {
            required property var modelData
            readonly property bool picked: String(root.ann.ink) === String(Qt.color(modelData))
            width: 20; height: 20; radius: 10
            anchors.verticalCenter: parent.verticalCenter
            color: modelData
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.2)
            scale: swArea.pressed ? 0.88 : picked || swArea.containsMouse ? 1.1 : 1
            Behavior on scale { NumberAnimation { duration: BarStyle.ms(80); easing.type: Easing.OutCubic } }
            Rectangle { visible: parent.picked; anchors { fill: parent; margins: -4 } radius: width / 2; color: "transparent"; border.width: 2; border.color: BarStyle.text }
            MouseArea { id: swArea; anchors { fill: parent; margins: -6 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.ann.ink = parent.modelData }
        }
    }
    Item { width: 9; height: 36; Rectangle { anchors.centerIn: parent; width: 1; height: 24; color: BarStyle.border } }
    // how thick: dots of that size, the wheel for anything between
    Item {
        id: sizes
        anchors.verticalCenter: parent.verticalCenter
        width: 4 * 32; height: 36
        readonly property var steps: [3, 6, 12, 20]
        readonly property int near: steps.reduce((b, v, i) => Math.abs(v - root.ann.inkSize) < Math.abs(steps[b] - root.ann.inkSize) ? i : b, 0)
        Repeater {
            model: sizes.steps
            delegate: Item {
                id: step
                x: index * 32
                required property int modelData
                required property int index
                width: 32; height: 36
                Rectangle { anchors.centerIn: parent; width: 32; height: 32; radius: 16; color: Qt.rgba(1, 1, 1, sizes.near === step.index ? 0.16 : szArea.containsMouse ? 0.08 : 0) }
                Rectangle { anchors.centerIn: parent; width: sizes.near === step.index ? Math.max(3, Math.min(24, root.ann.inkSize)) : step.modelData; height: width; radius: width / 2; color: sizes.near === step.index ? root.ann.ink : BarStyle.subtext; border.width: sizes.near === step.index ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.3) }
                MouseArea {
                    id: szArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onPressed: root.ann.inkSize = step.modelData
                    onWheel: w => root.ann.inkSize = Math.max(1, Math.min(40, root.ann.inkSize + (w.angleDelta.y > 0 ? 1 : -1)))
                }
            }
        }
        HoverHandler { id: over }
        BarTip { text: "Thickness " + root.ann.inkSize + ", scroll for more"; external: over.hovered }
    }
    ShotButton { icon: "format_color_fill"; tip: "Fill shapes"; on: root.ann.fill; onTapped: root.ann.fill = !root.ann.fill }
}
