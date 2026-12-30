import QtQuick
import qs.modules.music.orbit
import qs.modules.music

// Every keyboard shortcut on one card. ? opens it, Esc or a click outside closes it.
Item {
    id: root
    anchors.fill: parent
    visible: opacity > 0.01
    opacity: MusicStore.helpOpen ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutQuad } }

    readonly property var groups: [
        { t: "Playback", k: [["Space", "Play / pause"], ["N", "Next song"], ["P", "Previous song (or start it again)"], ["Shift + ← / →", "Back / ahead 10 seconds"], ["↑ / ↓", "Volume up / down"], ["0", "Mute / unmute"], ["S / R", "Shuffle / repeat"], ["B", "Like the song (again: add to a playlist)"], ["Q", "Queue"], ["Alt + ← / →", "Back / forward between pages"]] },
        { t: "Views", k: [["F", "Full player with lyrics"], ["M", "Mini player"], ["/  or  Ctrl + K", "Search"], ["H / L", "Back / forward"], ["?", "This list"], ["Esc", "Close what's open"]] },
        { t: "Song lists", k: [["Middle-click", "Add a song to the queue"], ["Ctrl + click", "Select a song"], ["Shift + click", "Select a run of songs"], ["Drag", "Move a song in your playlist, or drop it on a playlist in the sidebar"], ["Right click", "Song menu"]] }
    ]

    Rectangle { anchors.fill: parent; color: "#73000000" }
    Hit { anchors.fill: parent; pointer: false; onTapped: MusicStore.helpOpen = false }

    Rectangle {
        anchors.centerIn: parent; anchors.verticalCenterOffset: MusicStore.helpOpen ? 0 : 12
        Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        // never taller than the window: the list scrolls inside instead of running off the edge
        width: Math.min(560, root.width - 32); height: Math.min(col.implicitHeight + 48, root.height - 48); radius: 12
        color: "#F7232327"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.10)
        Hit { anchors.fill: parent; pointer: false }
        Item { z: 2; anchors { right: parent.right; rightMargin: 14 } y: 16; width: 36; height: 36
            Rectangle { anchors.fill: parent; radius: 18; color: xh.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent" }
            OrbitIcon { anchors.centerIn: parent; name: "close"; size: 22; color: Qt.rgba(1, 1, 1, 0.8) }
            Hit { id: xh; anchors.fill: parent; onTapped: MusicStore.helpOpen = false } }
        Flickable {
            id: fl
            x: 0; y: 0; width: parent.width; height: parent.height; clip: true
            contentWidth: width; contentHeight: col.implicitHeight + 48
            boundsBehavior: Flickable.StopAtBounds
        Column {
            id: col
            x: 28; y: 24; width: parent.width - 56; spacing: 18
            EText { height: 30; text: "Keyboard shortcuts"; font.pixelSize: 22; font.weight: Font.Bold }
            Repeater {
                model: root.groups
                delegate: Column {
                    id: g
                    required property var modelData
                    width: col.width; spacing: 6
                    EText { height: 18; text: g.modelData.t.toUpperCase(); font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 1.2; color: Qt.rgba(1, 1, 1, 0.5) }
                    Repeater {
                        model: g.modelData.k
                        delegate: Item {
                            id: kr
                            required property var modelData
                            width: col.width; height: Math.max(28, desc.implicitHeight + 6)
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: keyText.implicitWidth + 18; height: 26; radius: 6
                                color: Qt.rgba(1, 1, 1, 0.08); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
                                EText { id: keyText; anchors.centerIn: parent; text: kr.modelData[0]; font.pixelSize: 12; font.weight: Font.DemiBold; elide: Text.ElideNone }
                            }
                            EText { id: desc; x: 170; width: parent.width - 170; anchors.verticalCenter: parent.verticalCenter; text: kr.modelData[1]; font.pixelSize: 14; wrapMode: Text.Wrap; elide: Text.ElideNone; color: Qt.rgba(1, 1, 1, 0.85) }
                        }
                    }
                }
            }
        }
        }
    }
}
