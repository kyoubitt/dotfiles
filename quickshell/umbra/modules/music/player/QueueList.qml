import QtQuick
import qs.modules.music

// The song playing now, then everything after it.
ListView {
    id: root
    clip: true; boundsBehavior: Flickable.StopAtBounds; bottomMargin: 16
    Component.onCompleted: NextSongs.watchers++
    Component.onDestruction: NextSongs.watchers--
    model: NextSongs.songs
    component Head: Item {
        property string text
        property bool clear: false
        width: root.width; height: 40
        Label { x: 16; width: parent.width - 90; height: 40; size: 14; text: parent.text; color: OrbitStyle.sub }
        Label { visible: parent.clear; anchors { right: parent.right; rightMargin: 16 } height: 40; size: 14; text: "Clear"; elide: Text.ElideNone; color: ch.hovered ? OrbitStyle.text : OrbitStyle.sub
            Hit { id: ch; anchors.fill: parent; onTapped: { SoloistPlayer.clearQueue(); MusicStore.tell("Queue cleared") } } }
    }
    header: Column {
        width: root.width
        Head { text: "Now" }
        Item {
            width: parent.width; height: 72
            Cover { x: 16; y: 4; size: 60; url: Playback.player?.trackArtUrl ?? "" }
            Label { x: 90; y: 10; width: parent.width - 106; height: 24; text: Playback.player?.trackTitle || "Nothing playing"; color: OrbitStyle.accent }
            Label { x: 90; y: 34; width: parent.width - 106; height: 22; size: 14; text: MusicStore.artistsOf(MusicStore.player?.item) || (Playback.player?.trackArtist ?? ""); color: OrbitStyle.sub }
        }
        Head { visible: NextSongs.mine === 0; text: NextSongs.songs.length === 0 ? "" : MusicStore.fromName !== "" ? "Next from " + MusicStore.fromName : MusicStore.ctx?.name ? "Next from " + MusicStore.ctx.name : "Next" }
    }
    delegate: Item {
        id: row
        required property var modelData
        required property int index
        readonly property string head: NextSongs.mine === 0 ? "" : index === 0 ? "Your queue" : index === NextSongs.mine ? (MusicStore.fromName !== "" ? "Next from " + MusicStore.fromName : "Next") : ""
        width: root.width; height: OrbitStyle.row + (head !== "" ? 40 : 0)
        Head { visible: row.head !== ""; text: row.head; clear: row.index === 0 }
        NextRow { anchors.bottom: parent.bottom; width: parent.width; track: row.modelData; at: row.index }
    }
    Label { visible: root.count === 0; x: 16; y: 128; width: parent.width - 32; height: 48; wrapMode: Text.Wrap; size: 14; color: OrbitStyle.faint; text: "Nothing comes after this song. Right-click a song to add it." }
}
