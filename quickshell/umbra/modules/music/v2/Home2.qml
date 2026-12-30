import QtQuick
import Quickshell.Widgets
import qs.modules.music.orbit
import qs.modules.music

// Home: a greeting, what is playing with its words beside it, then big sharp covers.
Flickable {
    id: root
    contentHeight: col.implicitHeight + 64
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    readonly property var p: Playback.player
    readonly property real dpr: Screen.devicePixelRatio
    readonly property string greeting: { const h = new Date().getHours(); return h < 5 ? "Still up" : h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening" }

    Column {
        id: col
        x: 32; y: 24; width: root.width - 64; spacing: 36

        OText { height: 40; text: root.greeting + (MusicStore.name.length > 0 ? ", " + MusicStore.name.split(" ")[0] : ""); font.pixelSize: 32; font.weight: Font.Bold }

        // what is playing, and its words
        Rectangle {
            id: tile
            width: parent.width; height: 220; radius: 28
            // tinted by the cover of what is playing, so the tile changes with the song
            gradient: Gradient { orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Qt.rgba(MusicStore.accent.r, MusicStore.accent.g, MusicStore.accent.b, 0.34) }
                GradientStop { position: 0.6; color: Qt.rgba(MusicStore.accent.r, MusicStore.accent.g, MusicStore.accent.b, 0.10) }
                GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.04) } }
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.10)
            readonly property real textW: Math.max(220, Math.min(360, width * 0.32))

            ClippingRectangle {
                x: 20; y: 20; width: 180; height: 180; radius: 18; color: Qt.rgba(1, 1, 1, 0.08)
                Image { anchors.fill: parent; source: CoverCache.src(root.p?.trackArtUrl ?? ""); sourceSize: Qt.size(Math.ceil(180 * root.dpr), Math.ceil(180 * root.dpr)); fillMode: Image.PreserveAspectCrop; smooth: true; mipmap: true; cache: true; asynchronous: true }
            }
            Column {
                x: 220; y: 24; width: tile.textW; spacing: 4
                OText { height: 16; text: Playback.isPlaying ? "NOW PLAYING" : "PAUSED"; font.pixelSize: 11; font.letterSpacing: 1.2; font.weight: Font.Medium; color: Qt.rgba(1, 1, 1, 0.5) }
                OText { width: parent.width; height: 32; text: root.p?.trackTitle ?? "Nothing playing"; font.pixelSize: 24; font.weight: Font.DemiBold }
                OText { width: parent.width; height: 24; text: root.p?.trackArtist ?? ""; font.pixelSize: 14; font.weight: Font.Medium; color: Qt.rgba(1, 1, 1, 0.65) }
                OText {
                    visible: (MusicStore.ctx?.name ?? "").length > 0; width: parent.width; height: 20
                    text: "From " + (MusicStore.ctx?.name ?? ""); font.pixelSize: 12; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.45)
                    TapHandler { onTapped: MusicStore.openContext() }
                }
            }
            Row {
                x: 220; y: parent.height - 20 - 48; spacing: 12
                Rectangle {
                    width: 48; height: 48; radius: 24; color: ptap.pressed ? Qt.darker("#F2F2F2", 1.15) : "#F2F2F2"
                    OrbitIcon { anchors.centerIn: parent; name: Playback.isPlaying ? "pause" : "play_arrow"; fill: 1; size: 28; color: "#0E0E10" }
                    TapHandler { id: ptap; onTapped: Playback.toggle() }
                }
                Rectangle {
                    height: 48; width: lyr.implicitWidth + 44; radius: 24; color: lh.hovered ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.12)
                    Behavior on color { ColorAnimation { duration: 120 } }
                    HoverHandler { id: lh; cursorShape: Qt.PointingHandCursor }
                    Row { anchors.centerIn: parent; spacing: 8
                        OrbitIcon { anchors.verticalCenter: parent.verticalCenter; name: "lyrics"; size: 24; color: "#FFFFFF" }
                        OText { id: lyr; anchors.verticalCenter: parent.verticalCenter; text: "Lyrics"; font.pixelSize: 14; elide: Text.ElideNone } }
                    TapHandler { onTapped: MusicStore.immersive = true }
                }
            }
            // the words fill the rest of the tile
            Rectangle { x: 220 + tile.textW + 16; y: 28; width: 1; height: parent.height - 56; color: Qt.rgba(1, 1, 1, 0.10) }
            LyricsMini {
                x: 220 + tile.textW + 40; y: 16; width: parent.width - x - 28; height: parent.height - 32
                onOpened: MusicStore.immersive = true
            }
        }

        Shelf2 { label: "Jump back in"; title: "Where you left off"; model: MusicStore.quickTiles; kind: "mixed" }
        Shelf2 { label: "Your library"; title: "Playlists"; model: MusicStore.lists.filter(l => l).slice(0, 16); kind: "playlist" }
        Shelf2 { label: "Recently played"; title: "Albums"; model: MusicStore.recent; kind: "album" }
        Shelf2 { label: "On rotation"; title: "Artists"; model: MusicStore.topArtistsList; kind: "artist" }
        Shelf2 { label: "From your listening"; title: "More albums"; model: MusicStore.topAlbums; kind: "album" }
    }
}
