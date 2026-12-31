import QtQuick
import qs.modules.music

// One song that is coming: a small cover, its name, who it is by. A click plays it.
Item {
    id: root
    required property var track
    required property int at
    height: OrbitStyle.row
    readonly property bool hot: hit.hovered || out.hovered
    Rectangle { x: 8; width: parent.width - 16; height: parent.height; radius: OrbitStyle.radius; color: root.hot ? OrbitStyle.hover : "transparent" }
    Cover { x: 16; anchors.verticalCenter: parent.verticalCenter; size: 44; url: MusicStore.artOf(root.track, true) }
    Label { x: 72; y: 7; width: parent.width - x - (out.visible ? 60 : 16); height: 24; text: root.track?.name || "…" }
    Label { x: 72; y: 31; width: parent.width - x - (out.visible ? 60 : 16); height: 22; size: 14; text: MusicStore.artistsOf(root.track); color: OrbitStyle.sub }
    Hit { id: hit; anchors.fill: parent; onTapped: NextSongs.play(root.at) }
    TapHandler { acceptedButtons: Qt.RightButton; onTapped: e => { const p = root.mapToItem(null, e.position.x, e.position.y); MusicStore.songMenu(root.track, p.x, p.y, { play: () => NextSongs.play(root.at) }) } }
    IconButton { id: out; visible: NextSongs.own && root.hot; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } width: 36; height: 36; icon: "close"; size: 18; tip: "Take out of the queue"; onTapped: SoloistPlayer.removeFromNext(root.at) }
}
