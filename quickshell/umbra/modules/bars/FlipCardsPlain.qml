pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.modules.common.widgets

// The cards of Alt+Tab's circle without the plugin: the same picture, made of ordinary items and screenshots.
Item {
    id: root
    property var owner: null
    property real tall: 460
    readonly property int n: owner?.entries?.length ?? 0
    readonly property real k: tall / 460
    readonly property real drop: n > 1 ? 60 * k : 0
    // with many windows the ones near the front keep more room than those at the back
    readonly property real first: 2 / Math.max(2, n)
    readonly property real spread: Math.max(0, (26 / 180 - first) / (first * (1 - 26 / 180)))
    readonly property bool revealed: owner?.revealed ?? false
    signal chosen(index: int)
    signal closed(index: int)
    signal rolled(by: int)

    property real at: owner?.turn ?? 0
    Behavior on at { enabled: root.revealed; NumberAnimation { duration: BarStyle.ms(240); easing.type: Easing.OutCubic } }
    property real rise: revealed ? 1 : 0
    Behavior on rise { NumberAnimation { duration: BarStyle.ms(220); easing.type: Easing.OutCubic } }

    MouseArea { anchors.fill: parent; onClicked: root.chosen(-1); onWheel: w => root.rolled(w.angleDelta.y > 0 ? -1 : 1) }
    Repeater {
        model: ScriptModel { values: root.owner?.entries ?? []; objectProp: "id" }
        delegate: Item {
            id: leaf
            required property var modelData
            required property int index
            // steps from the front: to the right, or below 0 to the left
            readonly property real d: root.n > 1 ? index - root.at - root.n * Math.floor((index - root.at) / root.n + 0.5) : 0
            readonly property real u: Math.abs(d) / Math.max(1, root.n / 2)
            readonly property real angle: Math.sign(d) * Math.PI * root.rise * u * (1 + root.spread) / (1 + root.spread * u)
            readonly property real side: Math.sin(angle)
            readonly property real deep: (1 - Math.cos(angle)) / 2      // 0: in front, 1: right at the back
            readonly property real near: Math.min(1, Math.abs(d)) * root.rise
            height: root.tall; width: Math.round(height * Math.max(0.62, Math.min(1.78, (modelData.layout?.window_size?.[0] ?? 16) / Math.max(1, modelData.layout?.window_size?.[1] ?? 9))))
            x: Math.round((root.width - width) / 2); y: Math.round((root.height - height) / 2 + root.drop)
            z: 100 - 100 * deep
            opacity: Math.min(1, root.rise * 2); visible: opacity > 0.01
            transform: [
                Rotation { origin.x: leaf.width / 2; origin.y: leaf.height / 2; axis { x: 0; y: 1; z: 0 } angle: -42 * leaf.side },
                Scale { origin.x: leaf.width / 2; origin.y: leaf.height / 2; xScale: 1 / (1 + leaf.deep); yScale: xScale },
                Translate { x: root.k * 660 * leaf.side; y: -root.k * 350 * leaf.deep }
            ]
            // drawn flat first, with a clear edge around it: a turned card keeps smooth sides
            layer.enabled: near > 0.001
            layer.smooth: true
            layer.sourceRect: Qt.rect(-3, -3, width + 6, height + 6)
            ClippingRectangle {
                anchors.fill: parent; radius: BarStyle.radiusPane; color: BarStyle.surface
                SmartAppIcon { anchors.centerIn: parent; visible: !shot.ready; icon: root.owner.iconFor(leaf.modelData); iconSize: 128 }
                WindowShot { id: shot; anchors.fill: parent; win: leaf.modelData.id }
                Rectangle { anchors.fill: parent; color: "black"; opacity: Math.max(0, 0.5 * Math.pow(leaf.deep, 0.7) - (hover.containsMouse ? 0.12 * leaf.near : 0)) }
                Rectangle {
                    anchors.fill: parent; opacity: Math.abs(leaf.side); rotation: leaf.side < 0 ? 180 : 0
                    gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.1) } GradientStop { position: 0.35; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.35) } }
                }
                SmartAppIcon { visible: shot.ready && opacity > 0; opacity: leaf.near; x: 22 + (parent.width - width - 44) * (0.5 + 0.5 * Math.max(-1, Math.min(1, leaf.side * 4))); anchors { bottom: parent.bottom; bottomMargin: 22 } icon: root.owner.iconFor(leaf.modelData); iconSize: 56 }
            }
            // an area, not a handler: only the card on top gets the click
            MouseArea { id: hover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                onClicked: m => { if (m.button === Qt.LeftButton) root.chosen(leaf.index); else root.closed(leaf.index) } }
        }
    }
}
