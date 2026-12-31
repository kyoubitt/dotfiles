import QtQuick
import qs.modules.music

// The song itself: its cover, where it is from, and the next few.
Flickable {
    id: root
    readonly property var it: MusicStore.player?.item ?? null
    readonly property var p: Playback.player
    contentHeight: col.height + 24
    clip: true; boundsBehavior: Flickable.StopAtBounds
    Component.onCompleted: NextSongs.watchers++
    Component.onDestruction: NextSongs.watchers--
    Column {
        id: col
        width: parent.width
        Item { width: 1; height: 4 }
        Cover { x: 16; size: root.width - 32; radius: 6; url: root.p?.trackArtUrl ?? ""; Hit { anchors.fill: parent; tip: "Full screen"; onTapped: MusicStore.immersive = true } }
        Item { width: 1; height: 20 }
        Item {
            x: 16; width: parent.width - 32; height: 60
            Label { width: parent.width - 44; height: 32; size: 24; text: root.p?.trackTitle || "Nothing playing" }
            ArtistLinks { y: 33; width: parent.width - 48; height: 24; artists: root.it?.artists ?? []; fallback: root.p?.trackArtist ?? "" }
            IconButton { visible: MusicStore.itemId !== ""; anchors { right: parent.right; verticalCenter: parent.verticalCenter } icon: MusicStore.liked ? "check_circle" : "add_circle"; size: 24; on: MusicStore.liked; tip: MusicStore.liked ? "Add to a playlist" : "Save to Liked Songs"; onTapped: MusicStore.plus() }
        }
        Item { width: 1; height: 8 }
        Repeater {
            model: [
                { l: "Album", v: root.it?.album?.name ?? "", go: () => MusicStore.go("album", root.it.album) },
                { l: "From", v: MusicStore.fromName || (MusicStore.ctx?.name ?? ""), go: () => MusicStore.fromItem ? MusicStore.openFrom() : MusicStore.openContext() },
                { l: "Released", v: (root.it?.album?.release_date ?? "").slice(0, 4), go: null }
            ].filter(r => r.v !== "")
            delegate: Item {
                id: fact
                required property var modelData
                x: 16; width: col.width - 32; height: 36
                Label { width: 92; height: 36; text: fact.modelData.l; color: OrbitStyle.faint }
                Label { x: 100; width: Math.min(implicitWidth, parent.width - 100); height: 36; text: fact.modelData.v; font.underline: fh.hovered
                    Hit { id: fh; anchors.fill: parent; enabled: !!fact.modelData.go; onTapped: fact.modelData.go() } }
            }
        }
        Item { visible: NextSongs.songs.length > 0; width: parent.width; height: 44
            Label { x: 16; y: 12; height: 32; size: 14; text: "Next"; color: OrbitStyle.sub }
            Label { anchors { right: parent.right; rightMargin: 16 } y: 12; height: 32; size: 14; text: "Queue"; elide: Text.ElideNone; color: qh.hovered ? OrbitStyle.text : OrbitStyle.sub
                Hit { id: qh; anchors.fill: parent; onTapped: MusicStore.panel = "queue" } } }
        Repeater {
            model: NextSongs.songs.slice(0, 8)
            delegate: NextRow { required property var modelData; required property int index; width: col.width; track: modelData; at: index }
        }
    }
}
