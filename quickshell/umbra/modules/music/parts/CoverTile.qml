import QtQuick
import qs.modules.music

// A playlist, album or artist as a big cover with its name under it. A click opens it, the button on the cover plays it.
Item {
    id: root
    property var item: null
    property string kind: "playlist"            // playlist | album | artist | liked
    property string sub: ""
    readonly property bool playing: MusicStore.playingContext(root.item?.uri ?? "")
    height: width + 58
    Cover { id: art; size: root.width; round: root.kind === "artist"; icon: root.kind === "liked" ? "favorite" : root.kind === "artist" ? "person" : "music_note"; url: root.kind === "liked" ? "" : MusicStore.artOf(root.item, true)
        Rectangle { visible: hov.hovered; anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.25) } }
    Column {
        y: root.width + 10; width: parent.width
        Label { width: parent.width; height: 24; text: root.item?.name ?? ""; color: root.playing ? OrbitStyle.accent : OrbitStyle.text; horizontalAlignment: root.kind === "artist" ? Text.AlignHCenter : Text.AlignLeft }
        Label { width: parent.width; height: 22; size: 14; color: OrbitStyle.sub; horizontalAlignment: root.kind === "artist" ? Text.AlignHCenter : Text.AlignLeft
            text: root.sub !== "" ? root.sub : root.kind === "album" ? MusicStore.artistsOf(root.item) : root.kind === "artist" ? "Artist" : root.item?.owner?.display_name ? "By " + root.item.owner.display_name : "Playlist" }
    }
    HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor; onHoveredChanged: hovered ? warm.restart() : warm.stop() }
    Timer { id: warm; interval: 180; onTriggered: if (root.kind === "playlist" || root.kind === "album") MusicApi.warm(root.kind, root.item?.id ?? "") }     // asked ahead: the click opens it filled in
    TapHandler { onTapped: MusicStore.go(root.kind, root.kind === "liked" ? null : root.item) }
    TapHandler { acceptedButtons: Qt.RightButton; enabled: root.kind !== "liked"; onTapped: e => { const p = root.mapToItem(null, e.position.x, e.position.y); MusicStore.openListMenu(root.kind, root.item, p.x, p.y) } }
    Rectangle {
        visible: hov.hovered && !!root.item?.uri
        x: root.kind === "artist" ? Math.round((root.width - width) / 2) : root.width - width - 10; y: root.width - height - 10; width: 48; height: 48; radius: 24
        color: play.hovered ? Qt.lighter(OrbitStyle.button, 1.08) : OrbitStyle.button
        OrbitIcon { anchors.centerIn: parent; name: root.playing ? "pause" : "play_arrow"; fill: 1; size: 26; color: OrbitStyle.ink }
        Hit { id: play; anchors.fill: parent; onTapped: MusicStore.playCard(root.item) }
    }
}
