import QtQuick
import Quickshell.Widgets
import qs.modules.music.orbit
import qs.modules.music

// One song in a list. No row background: hover is a faint wash. Click plays it (inside its playlist or album when it
// has one). Hover brings "add to queue" and "add to a playlist". The playing song's title is white with a marker.
Item {
    id: root
    required property var track
    property var context: null
    property int number: 1
    property bool showAlbum: true
    property bool showDate: false
    property bool showArt: false          // artist pages: a small cover instead of the number
    property real titleX: 80
    property real titleW: 300
    property real albumX: 400
    property real albumW: 200
    property real dateX: 620
    property real dateW: 120
    property bool custom: false
    // selecting and dragging (Collection2 decides what they do)
    property bool selected: false
    property bool draggable: false
    signal chosen()
    signal toggled()                  // Ctrl+click
    signal ranged()                   // Shift+click
    signal dragStarted()
    signal dragMoved(point scenePos)
    signal dragEnded()
    readonly property real dpr: Screen.devicePixelRatio
    width: ListView.view ? ListView.view.width : 600
    height: 56

    readonly property bool current: (Playback.player?.trackTitle ?? "") === (track?.name ?? "#")
    readonly property bool playing: current && Playback.isPlaying
    readonly property color green: "#1ED760"
    readonly property bool liked: MusicApi.likedMemo[root.track?.id ?? ""] === true    // only what is already known: no request per row

    Rectangle { x: 16; width: parent.width - 32; height: parent.height; radius: 6; color: root.selected ? Qt.rgba(1, 1, 1, rowTap.pressed ? 0.24 : (hov.hovered ? 0.20 : 0.16)) : (rowTap.pressed ? Qt.rgba(1, 1, 1, 0.13) : (hov.hovered ? Qt.rgba(1, 1, 1, 0.08) : "transparent"))
        Behavior on color { ColorAnimation { duration: 70 } } }

    // number / play / equaliser, or a small cover
    Item {
        x: 32; width: 40; height: parent.height
        OText { visible: !root.showArt && !root.current && !hov.hovered; anchors.centerIn: parent; width: 40; horizontalAlignment: Text.AlignHCenter; text: root.number; font.family: OrbitStyle.mono; font.pixelSize: 12; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.5) }
        OrbitIcon { visible: root.current && !hov.hovered; anchors.centerIn: parent; name: root.playing ? "graphic_eq" : "volume_mute"; size: 20; color: root.green }
        OrbitIcon { visible: !root.showArt && hov.hovered; anchors.centerIn: parent; name: root.playing ? "pause" : "play_arrow"; fill: 1; size: 22; color: "#FFFFFF" }
        ClippingRectangle {
            visible: root.showArt; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; radius: 4; color: Qt.rgba(1, 1, 1, 0.08)
            Image { anchors.fill: parent; source: CoverCache.src(MusicStore.artOf(root.track, true)); sourceSize: Qt.size(Math.ceil(40 * root.dpr), Math.ceil(40 * root.dpr)); fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: true; cache: true }
        }
        // play glyph over the small cover while hovered (on top of the clip, not inside it)
        Rectangle { visible: root.showArt && hov.hovered; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; radius: 4; color: "#8C000000"
            OrbitIcon { anchors.centerIn: parent; name: root.playing ? "pause" : "play_arrow"; fill: 1; size: 22; color: "#FFFFFF" } }
    }
    Column {
        x: root.titleX; anchors.verticalCenter: parent.verticalCenter; width: root.titleW; spacing: 0
        OText { width: parent.width; height: 22; text: root.track?.name ?? ""; font.pixelSize: 14; font.weight: Font.Medium; color: root.current ? root.green : "#FFFFFF" }
        ArtistLinks { width: parent.width; height: 18; pixelSize: 12; artists: root.track?.artists ?? []; fallback: MusicStore.artistsOf(root.track)
            color: hov.hovered ? Qt.rgba(1, 1, 1, 0.8) : Qt.rgba(1, 1, 1, 0.55) }
    }
    // the album opens its page (only the words are a link: the rest of the row still plays the song)
    Item { visible: root.showAlbum; x: root.albumX; width: root.albumW; anchors.verticalCenter: parent.verticalCenter; height: 20
        OText { width: Math.min(implicitWidth, parent.width); height: 20; text: root.track?.album?.name ?? ""; font.pixelSize: 13; font.weight: Font.Normal
            font.underline: alh.hovered; color: alh.hovered ? "#FFFFFF" : (hov.hovered ? Qt.rgba(1, 1, 1, 0.8) : Qt.rgba(1, 1, 1, 0.55))
            Hit { id: alh; anchors.fill: parent; enabled: !!root.track?.album?.id; onTapped: MusicStore.go("album", root.track.album) } } }
    OText {
        visible: root.showDate; x: root.dateX; width: root.dateW; anchors.verticalCenter: parent.verticalCenter; height: 20
        text: root.track?.added_at ? Qt.formatDate(new Date(root.track.added_at), "MMM d, yyyy") : ""
        font.pixelSize: 13; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.55)
    }
    Row {
        anchors { right: parent.right; rightMargin: 96; verticalCenter: parent.verticalCenter }
        spacing: 2
        Repeater {
            model: [{ i: "queue_music", t: "q", tip: "Add to queue" }, { i: "add_circle", t: "p", tip: "Add to a playlist" }, { i: "more_horiz", t: "m", tip: "More" }]
            delegate: Item {
                id: ab
                required property var modelData
                // like Spotify: the buttons show on hover; a liked song keeps a green tick where the + goes
                visible: hov.hovered || abh.hovered || (ab.modelData.t === "p" && root.liked)
                width: 36; height: 36
                Rectangle { anchors.fill: parent; radius: 18; color: abh.hovered ? Qt.rgba(1, 1, 1, 0.14) : "transparent" }
                OrbitIcon { anchors.centerIn: parent; name: ab.modelData.t === "p" && root.liked ? "check_circle" : ab.modelData.i; fill: ab.modelData.t === "p" && root.liked ? 1 : 0; size: 20
                    color: ab.modelData.t === "p" && root.liked ? root.green : (abh.hovered ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.7)) }
                Hit { id: abh; anchors.fill: parent
                    onTapped: { if (ab.modelData.t === "q") { MusicStore.know([root.track]); MusicApi.queue(root.track.uri); MusicStore.tell("Added to the queue") } else if (ab.modelData.t === "m") MusicStore.menuTrack = root.track; else MusicStore.pickTrack = root.track } }
            }
        }
    }
    OText {
        anchors { right: parent.right; rightMargin: 40 } anchors.verticalCenter: parent.verticalCenter; width: 56; height: 20; horizontalAlignment: Text.AlignRight
        text: { const s = Math.round((root.track?.duration_ms ?? 0) / 1000); return Math.floor(s / 60) + ":" + (s % 60 < 10 ? "0" : "") + (s % 60) }
        font.family: OrbitStyle.mono; font.pixelSize: 12; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.5)
    }
    HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
    TapHandler { acceptedButtons: Qt.LeftButton; acceptedModifiers: Qt.ControlModifier; onTapped: root.toggled() }
    TapHandler { acceptedButtons: Qt.LeftButton; acceptedModifiers: Qt.ShiftModifier; onTapped: root.ranged() }
    // drag a song (or the selected ones) onto a playlist in the sidebar, or to a new place in your own playlist
    DragHandler {
        id: drag
        target: null
        enabled: root.draggable
        acceptedButtons: Qt.LeftButton
        grabPermissions: PointerHandler.CanTakeOverFromItems | PointerHandler.CanTakeOverFromHandlersOfDifferentType | PointerHandler.ApprovesTakeOverByAnything
        onActiveChanged: active ? root.dragStarted() : root.dragEnded()
        onCentroidChanged: if (active) root.dragMoved(centroid.scenePosition)
    }
    TapHandler { id: rowTap; acceptedButtons: Qt.LeftButton; acceptedModifiers: Qt.NoModifier
        onTapped: {
            Playback.optimistic(root.track?.name ?? "", MusicStore.artistsOf(root.track), MusicStore.artOf(root.track, true))
            if (root.custom) root.chosen(); else if (root.context) MusicApi.play(root.context.uri, true, root.track.uri); else MusicApi.play(root.track.uri, false, "")
        } }
    TapHandler { acceptedButtons: Qt.RightButton; onTapped: MusicStore.menuTrack = root.track }
    TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: { MusicStore.know([root.track]); MusicApi.queue(root.track.uri); MusicStore.tell("Added to the queue") } }   // middle-click: queue it
}
