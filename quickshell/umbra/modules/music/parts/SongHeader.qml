import QtQuick
import qs.modules.music

// The names of the columns. Click one to sort by it, again to turn it round, a third time for the list's own order.
Item {
    id: root
    required property SongColumns cols
    property bool sorts: false
    property string sortKey: ""
    property int dir: 1
    signal sort(string key)
    height: 32
    component Col: Item {
        id: col
        property string label
        property string key
        property bool atEnd: false
        height: 32
        readonly property bool on: root.sortKey === key
        Row {
            anchors { verticalCenter: parent.verticalCenter; right: col.atEnd ? parent.right : undefined } spacing: 4
            Label { size: 14; text: col.label; color: col.on || (hit.hovered && root.sorts) ? OrbitStyle.text : OrbitStyle.faint; elide: Text.ElideNone }
            OrbitIcon { visible: col.on; anchors.verticalCenter: parent.verticalCenter; name: root.dir > 0 ? "expand_less" : "expand_more"; size: 14 }
        }
        Hit { id: hit; anchors.fill: parent; enabled: root.sorts; pointer: root.sorts; onTapped: root.sort(col.key) }
    }
    Label { visible: root.cols.numbers; x: 20; width: 40; height: 32; horizontalAlignment: Text.AlignRight; size: 14; text: "#"; color: OrbitStyle.faint }
    Col { x: root.cols.titleX; width: 56; label: "Title"; key: "title" }
    Col { x: root.cols.withArtist ? root.cols.artistX : root.cols.titleX + 60; width: 70; label: "Artist"; key: "artist" }
    Col { visible: root.cols.withAlbum; x: root.cols.albumX; width: Math.min(root.cols.albumW, 160); label: "Album"; key: "album" }
    Col { visible: root.cols.withDate; x: root.cols.dateX; width: 90; label: "Added"; key: "date" }
    Col { visible: root.cols.withPlays; x: root.cols.dateX; width: 90; label: "Plays"; key: "plays" }
    Col { x: parent.width - 32 - 70; width: 70; label: "Time"; key: "dur"; atEnd: true }
}
