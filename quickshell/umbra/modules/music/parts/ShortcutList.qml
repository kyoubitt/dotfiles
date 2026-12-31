import QtQuick
import qs.modules.music

// Every key Orbit knows, in the settings and behind the ? key. Two columns when they fit.
Row {
    id: root
    readonly property bool beside: width >= 760
    spacing: 72
    readonly property var groups: [
        { t: "Find your way", k: [["Ctrl K  or  /", "Search, or do anything"], ["H  or  Alt ←", "Back"], ["L  or  Alt →", "Forward"], ["1  2  3", "Home, Liked Songs, Stats"], ["Ctrl ,", "Settings"], ["?", "This list"], ["Esc", "Close what is open"]] },
        { t: "Songs in a list", k: [["J  K", "Down and up"], ["Shift J  K", "Pick more songs"], ["Ctrl A", "Pick all songs"], ["Enter", "Play"], ["E", "Add to queue"], ["A", "Add to a playlist"], [".", "Menu of the song"], ["Delete", "Take out of your playlist"], ["Ctrl F", "Find in this list"]] },
        { t: "Player", k: [["Space", "Play or pause"], ["N  P", "Next song, previous song"], ["Shift ←  →", "10 seconds back or ahead"], ["↑  ↓", "Volume"], ["0", "Sound off or on"], ["S  R", "Shuffle, repeat"], ["B", "Like the song playing, again to add it to a playlist"], ["W  or  F", "Lyrics in full screen"], ["Q  I", "Queue, about the song"], ["M", "Mini player"]] },
        { t: "Mouse", k: [["Double click", "Play"], ["Middle click", "Add to queue"], ["Ctrl wheel", "Lyrics earlier or later, over the words"], ["Ctrl click", "Pick more songs"], ["Shift click", "Pick a run of songs"], ["Drag", "Move a song in your playlist, or onto one in the sidebar"], ["Right click", "Menu"]] }]
    Repeater {
        model: root.beside ? [root.groups.slice(0, 2), root.groups.slice(2)] : [root.groups]
        delegate: Column {
            id: side
            required property var modelData
            width: root.beside ? Math.floor((root.width - 72) / 2) : root.width
            Repeater {
                model: side.modelData
                delegate: Column {
                    id: g
                    required property var modelData
                    width: side.width; bottomPadding: 12
                    Label { height: 52; topPadding: 12; size: 20; text: g.modelData.t }
                    Repeater { model: g.modelData.k
                        delegate: Item { id: k; required property var modelData; width: g.width; height: 38
                            Label { width: parent.width - keys.width - 16; height: 38; text: k.modelData[1]; color: OrbitStyle.sub }
                            Label { id: keys; anchors.right: parent.right; height: 38; text: k.modelData[0]; elide: Text.ElideNone } } }
                }
            }
        }
    }
}
