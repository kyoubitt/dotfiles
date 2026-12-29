import QtQuick

// The presets as two rows of four, all in sight, after ilyamiro's equaliser (serpantinum, AGPL-3.0).
Grid {
    id: root
    signal picked(var bands)
    columns: 4; spacing: 8
    Repeater {
        model: Equaliser.presets
        delegate: Rectangle {
            id: tile
            required property var modelData
            readonly property bool on: Equaliser.on && Equaliser.preset === modelData.t
            width: (root.width - 24) / 4; height: 38; radius: BarStyle.radiusMedium
            color: on ? BarStyle.accent : hov.hovered ? BarStyle.cardHigh : BarStyle.card
            Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
            scale: tap.pressed ? 0.95 : 1
            Behavior on scale { NumberAnimation { duration: BarStyle.motionFast; easing.type: Easing.OutCubic } }
            BarText { anchors.centerIn: parent; text: tile.modelData.t; color: tile.on ? BarStyle.inkOnAccent : BarStyle.text; font.weight: Font.DemiBold }
            HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
            TapHandler { id: tap; onTapped: root.picked(tile.modelData.b) }
        }
    }
}
