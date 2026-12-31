import QtQuick
import qs.modules.music

// You: your picture and name, the last four weeks in numbers, your playlists and the artists you follow.
Page {
    id: root
    readonly property var month: PlayLog.month
    readonly property var mine: MusicStore.lists.filter(l => l && !MusicStore.isHidden(l.id))
    Component.onCompleted: { PlayLog.ask(28); PlayLog.pull() }
    function some(n: int, one: string, many: string): string { return n > 0 ? n + " " + (n === 1 ? one : many) : "" }

    Item { width: parent.width; height: 184
        Cover { id: me; size: 176; round: true; icon: ""; url: (MusicStore.me?.images ?? [])[0]?.url ?? ""
            Label { visible: me.url === ""; anchors.fill: parent; horizontalAlignment: Text.AlignHCenter; size: 56; text: (MusicStore.name || "?").charAt(0).toUpperCase(); elide: Text.ElideNone } }
        Column { x: 208; width: parent.width - x; anchors.verticalCenter: me.verticalCenter
            Label { width: parent.width; height: 60; size: 48; text: MusicStore.name || "Loading your profile" }
            Label { width: parent.width; height: 28; color: OrbitStyle.sub
                text: [root.some(MusicStore.lists.length, "playlist", "playlists"), root.some(MusicStore.followedArtists.length, "artist followed", "artists followed"), root.some(MusicStore.savedAlbums.length, "saved album", "saved albums")].filter(x => x).join(", ") }
            Item { width: 1; height: 12 }
            Row { spacing: 8
                PushButton { text: "Your stats"; onTapped: MusicStore.go("stats", null) }
                PushButton { text: "Change name or picture"; onTapped: Qt.openUrlExternally("https://www.spotify.com/account/profile/") } }
        }
    }
    Column { visible: (root.month?.plays ?? 0) > 0; width: parent.width; spacing: 8
        Label { height: 28; size: 20; text: "The last 4 weeks" }
        Numbers { width: parent.width; model: root.month ? [{ n: PlayLog.count(root.month.plays), l: "songs played" }, { n: PlayLog.long(root.month.ms), l: "of music" }, { n: PlayLog.count(root.month.songs), l: "different songs" }, { n: PlayLog.count(root.month.artists), l: "different artists" }] : [] }
    }
    TileGrid { width: parent.width; title: "Artists you play most"; model: MusicStore.topArtistsList; kind: "artist"; line: true }
    TileGrid { width: parent.width; title: "Your playlists"; model: root.mine; kind: "playlist"; big: true }
    TileGrid { width: parent.width; title: "Artists you follow"; model: MusicStore.followedArtists; kind: "artist"; big: true }
}
