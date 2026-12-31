import QtQuick

// A page that scrolls: Home, search and stats are built on it. `flick` is what the frame remembers the place of.
Flickable {
    id: root
    default property alias content: col.data
    property alias spacing: col.spacing
    readonly property Flickable flick: root
    contentHeight: col.y + col.height + 40
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    Column { id: col; x: 32; y: 8; width: root.width - 64; spacing: 36 }
}
