import QtQuick
import qs.modules.music

// A playlist, album, artist or Liked Songs on one line: a small cover, its name and one detail. A click opens it, the
// arrow on the cover plays it.
Item {
    id: root
    property var item: null
    property string kind: "playlist"            // playlist | album | artist | liked
    property real size: 64
    property string sub: ""                     // instead of the usual second line
    readonly property string name: kind === "liked" ? "Liked Songs" : item?.name ?? ""
    readonly property bool playing: kind !== "liked" && MusicStore.playingContext(root.item?.uri ?? "")
    height: size + 8
    Rectangle { x: -4; width: parent.width; height: parent.height; radius: OrbitStyle.radius; color: hov.hovered ? OrbitStyle.hover : "transparent" }
    Cover { id: art; y: 4; size: root.size; round: root.kind === "artist"; icon: root.kind === "liked" ? "favorite" : root.kind === "artist" ? "person" : "music_note"; url: root.kind === "liked" ? "" : MusicStore.artOf(root.item, true) }
    Column {
        x: root.size + 16; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x - 12
        Label { width: parent.width; height: 24; text: root.name; color: root.playing ? OrbitStyle.accent : OrbitStyle.text }
        Label { width: parent.width; height: 22; size: 14; color: OrbitStyle.sub
            text: root.sub !== "" ? root.sub : root.kind === "album" ? "Album by " + MusicStore.artistsOf(root.item) : root.kind === "artist" ? "Artist" : "Playlist" }
    }
    HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor; onHoveredChanged: hovered ? warm.restart() : warm.stop() }
    Timer { id: warm; interval: 180; onTriggered: if (root.kind === "playlist" || root.kind === "album") MusicApi.warm(root.kind, root.item?.id ?? "") }     // asked ahead: the click opens it filled in
    TapHandler { onTapped: MusicStore.go(root.kind, root.kind === "liked" ? null : root.item) }
    TapHandler { acceptedButtons: Qt.RightButton; enabled: root.kind !== "liked"; onTapped: e => { const p = root.mapToItem(null, e.position.x, e.position.y); MusicStore.openListMenu(root.kind, root.item, p.x, p.y) } }
    Rectangle {
        visible: hov.hovered && root.kind !== "liked" && !!root.item?.uri
        x: art.x; y: art.y; width: art.width; height: art.height; radius: art.radius; color: Qt.rgba(0, 0, 0, play.hovered ? 0.65 : 0.5)
        OrbitIcon { anchors.centerIn: parent; name: root.playing ? "pause" : "play_arrow"; fill: 1; size: 26; color: "#ffffff" }
        Hit { id: play; anchors.fill: parent; onTapped: MusicStore.playCard(root.item) }
    }
}
