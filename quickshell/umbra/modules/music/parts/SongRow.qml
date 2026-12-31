import QtQuick
import qs.modules.music

// One song in a list: its cover, its name, who it is by (under the name when there is little room), then the album. A click picks it, a double click (or the arrow in front) plays it. The buttons take
// the place of the length while the pointer is on the row. Names of artists and albums are links.
Item {
    id: root
    required property var track
    required property SongColumns cols
    property int number: 0                     // 0: no number
    property bool selected: false
    property bool joinUp: false                // picked rows next to each other read as one block
    property bool joinDown: false
    property bool draggable: false
    property var menuExtra: ({})
    signal play()
    signal pick()
    signal toggled()                           // Ctrl+click
    signal ranged()                            // Shift+click
    signal asked(point at)                     // its menu
    signal dragStarted()
    signal dragMoved(point scenePos)
    signal dragEnded()
    width: ListView.view ? ListView.view.width : parent?.width ?? 600
    height: OrbitStyle.row
    readonly property bool current: (Playback.player?.trackTitle ?? "") === (track?.name ?? "#")
    readonly property bool playing: current && Playback.isPlaying
    readonly property bool liked: MusicApi.likedMemo[root.track?.id ?? ""] === true     // only what is known already: no request per row
    readonly property color side: OrbitStyle.sub
    function start(): void { if (root.current) { Playback.toggle(); return } root.playNow() }
    function playNow(): void { Playback.optimistic(root.track?.name ?? "", MusicStore.artistsOf(root.track), MusicStore.artOf(root.track, true)); root.play() }

    Rectangle {
        x: 20; width: parent.width - 40; height: parent.height
        color: root.selected ? OrbitStyle.picked : hov.hovered ? OrbitStyle.hover : "transparent"
        topLeftRadius: root.joinUp ? 0 : OrbitStyle.radius; topRightRadius: topLeftRadius
        bottomLeftRadius: root.joinDown ? 0 : OrbitStyle.radius; bottomRightRadius: bottomLeftRadius
    }
    Item {
        visible: root.cols.numbers; x: 28; width: 40; height: parent.height
        Label { visible: root.number > 0 && !root.current && !hov.hovered; width: 32; height: parent.height; horizontalAlignment: Text.AlignRight; text: root.number; color: OrbitStyle.faint }
        OrbitIcon { visible: root.current || hov.hovered; x: 12; anchors.verticalCenter: parent.verticalCenter; size: 20; fill: 1
            name: hov.hovered ? (root.playing ? "pause" : "play_arrow") : root.playing ? "volume_up" : "volume_mute"; color: hov.hovered ? OrbitStyle.text : OrbitStyle.accent }
        Hit { anchors.fill: parent; onTapped: root.start() }
    }
    Loader { active: root.cols.art; x: root.cols.coverX; anchors.verticalCenter: parent.verticalCenter; sourceComponent: Cover { size: 44; url: MusicStore.artOf(root.track, true) } }
    // without numbers the arrow is on the cover
    Rectangle { visible: !root.cols.numbers && (hov.hovered || root.playing); x: root.cols.coverX; anchors.verticalCenter: parent.verticalCenter; width: 44; height: 44; radius: 4; color: Qt.rgba(0, 0, 0, 0.6)
        OrbitIcon { anchors.centerIn: parent; size: 22; fill: 1; color: "#ffffff"; name: hov.hovered ? (root.playing ? "pause" : "play_arrow") : "volume_up" }
        Hit { anchors.fill: parent; onTapped: root.start() } }
    Label { x: root.cols.titleX; y: root.cols.withArtist ? 0 : 7; width: root.cols.titleW; height: root.cols.withArtist ? parent.height : 24; text: root.track?.name ?? ""; color: root.current ? (root.selected ? OrbitStyle.accentPicked : OrbitStyle.accent) : OrbitStyle.text }
    ArtistLinks { readonly property bool own: root.cols.withArtist; x: own ? root.cols.artistX : root.cols.titleX; y: own ? Math.round((parent.height - height) / 2) : 31; width: own ? root.cols.artistW : root.cols.titleW; height: own ? 24 : 22; size: own ? 16 : 14; artists: root.track?.artists ?? []; fallback: MusicStore.artistsOf(root.track); color: root.side }
    Label { visible: root.cols.withAlbum; x: root.cols.albumX; width: Math.min(implicitWidth, root.cols.albumW); height: parent.height; text: root.track?.album?.name ?? ""
        font.underline: alb.hovered; color: alb.hovered ? OrbitStyle.text : root.side
        Hit { id: alb; anchors.fill: parent; enabled: !!root.track?.album?.id; onTapped: MusicStore.go("album", root.track.album) } }
    Label { visible: root.cols.withDate; x: root.cols.dateX; width: 120; height: parent.height; color: root.side
        text: { const s = root.track?.added_at; if (!s) return ""; const d = new Date(s); return Qt.formatDate(d, d.getFullYear() === new Date().getFullYear() ? "d MMM" : "d MMM yyyy") } }
    Label { visible: root.cols.withPlays; x: root.cols.dateX; width: 90; height: parent.height; text: (root.track?.plays ?? 0) > 0 ? PlayLog.count(root.track.plays) : "" }
    Label { visible: !hov.hovered; anchors { right: parent.right; rightMargin: 32 } width: 60; height: parent.height; horizontalAlignment: Text.AlignRight; color: root.side
        text: { const s = Math.round((root.track?.duration_ms ?? 0) / 1000); return s > 0 ? Math.floor(s / 60) + ":" + (s % 60 < 10 ? "0" : "") + (s % 60) : "" } }
    Loader {
        active: hov.hovered
        anchors { right: parent.right; rightMargin: 25; verticalCenter: parent.verticalCenter }
        sourceComponent: Row {
            IconButton { width: 36; height: 36; icon: "queue_music"; tip: "Add to queue"; onTapped: { MusicStore.know([root.track]); MusicApi.queue(root.track.uri); MusicStore.tell("Added to the queue") } }
            IconButton { width: 36; height: 36; icon: root.liked ? "check_circle" : "add_circle"; on: root.liked; tip: "Add to a playlist"; onTapped: MusicStore.pickTrack = root.track }
            IconButton { id: dots; width: 36; height: 36; icon: "more_horiz"; onTapped: root.asked(dots.mapToItem(null, 0, 38)) }
        }
    }
    HoverHandler { id: hov }
    TapHandler { acceptedButtons: Qt.LeftButton; acceptedModifiers: Qt.ControlModifier; onTapped: root.toggled() }
    TapHandler { acceptedButtons: Qt.LeftButton; acceptedModifiers: Qt.ShiftModifier; onTapped: root.ranged() }
    TapHandler { acceptedButtons: Qt.LeftButton; acceptedModifiers: Qt.NoModifier; onTapped: root.pick(); onDoubleTapped: root.playNow() }
    TapHandler { acceptedButtons: Qt.RightButton; onTapped: e => root.asked(root.mapToItem(null, e.position.x, e.position.y)) }
    TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: { MusicStore.know([root.track]); MusicApi.queue(root.track.uri); MusicStore.tell("Added to the queue") } }
    // drag a song (or the picked ones) onto a playlist in the sidebar, or to a new place in your own playlist
    DragHandler {
        target: null
        enabled: root.draggable
        acceptedButtons: Qt.LeftButton
        grabPermissions: PointerHandler.CanTakeOverFromItems | PointerHandler.CanTakeOverFromHandlersOfDifferentType | PointerHandler.ApprovesTakeOverByAnything
        onActiveChanged: active ? root.dragStarted() : root.dragEnded()
        onCentroidChanged: if (active) root.dragMoved(centroid.scenePosition)
    }
}
