import QtQuick
import qs.modules.music.orbit
import qs.modules.music

// The menu of a playlist, album or artist, at the mouse (right-click in Your Library, on a card or a page's ⋯):
// play, shuffle play, add to queue, pin, edit details (your own playlists), copy link.
Item {
    id: root
    anchors.fill: parent
    readonly property var m: MusicStore.menuList
    readonly property var it: m?.item ?? null
    readonly property string kind: m?.kind ?? ""
    readonly property bool mine: kind === "playlist" && MusicStore.canEdit(it)
    visible: m !== null
    function close(): void { MusicStore.menuList = null }
    // in groups, a thin line between them (like Spotify's)
    readonly property var actions: !it ? [] : [
        { i: "play_arrow", t: "Play", a: "play" },
        { i: "shuffle", t: "Shuffle play", a: "shuffle" },
        { i: "queue_music", t: "Add to queue", a: "queue", line: true },
        { i: "push_pin", t: MusicStore.isPinned(it.id) ? "Unpin" : "Pin to Your Library", a: "pin" },
        ...(root.mine ? [{ i: "edit", t: "Edit details", a: "edit" }] : []),
        { i: "arrow_forward", t: "Go to " + (root.kind === "artist" ? "artist" : root.kind), a: "open", line: true },
        { i: "link", t: "Copy link", a: "link" }
    ]
    // where it was asked for, in this layer's own coordinates
    readonly property point at: m ? root.mapFromItem(null, m.x, m.y) : Qt.point(0, 0)
    function run(a: string): void {
        const item = root.it, kind = root.kind
        root.close()
        if (!item) return
        if (a === "play") MusicStore.playCard(item)
        else if (a === "shuffle") MusicStore.shufflePlay(item)
        else if (a === "queue") MusicStore.queueAll(item)
        else if (a === "pin") MusicStore.togglePin(item.id)
        else if (a === "edit") { MusicStore.go("playlist", item); MusicStore.editList = item }
        else if (a === "link") MusicStore.share(kind, item.id)
        else if (a === "open") MusicStore.go(kind, item)
    }
    // a click anywhere else closes it
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: root.close(); onWheel: root.close() }
    Keys.onEscapePressed: root.close()
    onVisibleChanged: if (visible) forceActiveFocus()

    // a soft shadow under the card
    Repeater {
        model: 3
        Rectangle { required property int index
            x: card.x - (index + 1) * 2; y: card.y - (index + 1) * 2 + 4; width: card.width + (index + 1) * 4; height: card.height + (index + 1) * 4
            radius: card.radius + (index + 1) * 2; color: Qt.rgba(0, 0, 0, 0.12); opacity: card.opacity }
    }
    Rectangle {
        id: card
        width: 232; height: col.implicitHeight + 8; radius: 8
        color: "#282828"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.06)
        // opens down-right of the pointer, flipping up / left near the window's edges
        x: root.at.x + width + 8 > root.width ? Math.max(8, root.at.x - width) : root.at.x
        y: root.at.y + height + 8 > root.height ? Math.max(8, root.at.y - height) : root.at.y
        opacity: root.visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 90 } }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }       // clicks inside don't close it
        Column {
            id: col
            x: 4; y: 4; width: parent.width - 8
            Repeater {
                model: root.actions
                delegate: Item {
                    id: row
                    required property var modelData
                    width: col.width; height: row.modelData.line ? 49 : 40
                    Rectangle { width: parent.width; height: 40; radius: 4; color: rh.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent" }
                    OrbitIcon { x: 12; y: 10; name: row.modelData.i; size: 20; fill: row.modelData.a === "play" ? 1 : 0; color: rh.hovered ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.75) }
                    OText { x: 44; width: parent.width - 52; height: 40; text: row.modelData.t; font.pixelSize: 14; font.weight: Font.Medium; color: rh.hovered ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.92) }
                    Rectangle { visible: row.modelData.line === true; x: 8; y: 44; width: parent.width - 16; height: 1; color: Qt.rgba(1, 1, 1, 0.10) }
                    Hit { id: rh; width: parent.width; height: 40; onTapped: root.run(row.modelData.a) }
                }
            }
        }
    }
}
