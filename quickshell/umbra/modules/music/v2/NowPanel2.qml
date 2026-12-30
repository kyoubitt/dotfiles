import QtQuick
import Quickshell.Widgets
import qs.modules.music.orbit
import qs.modules.music

// The right-hand panel, like Spotify's "Now playing view": a big sharp cover, the song, its words, and what is next.
// Toggled by the queue button in the player. Everything is on the 4 px grid.
Rectangle {
    id: root
    width: 340
    radius: MusicStore.glass ? 20 : 8
    color: MusicStore.glass ? Qt.rgba(1, 1, 1, 0.06) : "#121212"
    border.width: MusicStore.glass ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.16)
    readonly property var p: Playback.player
    readonly property real dpr: Screen.devicePixelRatio
    readonly property real art: width - 32

    Flickable {
        anchors.fill: parent; anchors.margins: 0
        contentHeight: col.implicitHeight + 32
        clip: true; boundsBehavior: Flickable.StopAtBounds
        Column {
            id: col
            x: 16; y: 16; width: parent.width - 32; spacing: 16
            OText { height: 20; text: MusicStore.ctx?.name ? MusicStore.ctx.name : "Now playing"; font.pixelSize: 14; font.weight: Font.DemiBold; color: Qt.rgba(1, 1, 1, 0.85)
                width: parent.width }
            ClippingRectangle {
                width: root.art; height: root.art; radius: 16; color: Qt.rgba(1, 1, 1, 0.08); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
                Image { anchors.fill: parent; source: CoverCache.src(root.p?.trackArtUrl ?? ""); sourceSize: Qt.size(Math.ceil(root.art * root.dpr), Math.ceil(root.art * root.dpr)); fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: true; cache: true }
            }
            Column {
                width: parent.width; spacing: 2
                OText { width: parent.width; height: 32; text: root.p?.trackTitle ?? "Nothing playing"; font.pixelSize: 24; font.weight: Font.DemiBold }
                OText { width: parent.width; height: 20; text: root.p?.trackArtist ?? ""; font.pixelSize: 14; font.weight: Font.Medium; color: Qt.rgba(1, 1, 1, 0.65) }
            }
            // the words
            Rectangle {
                width: parent.width; height: 160; radius: 16
                color: Qt.rgba(1, 1, 1, 0.06); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
                OText { x: 16; y: 12; height: 16; text: "LYRICS"; font.pixelSize: 11; font.letterSpacing: 1.2; color: Qt.rgba(1, 1, 1, 0.5) }
                LyricsMini { x: 16; y: 36; width: parent.width - 32; height: parent.height - 48; onOpened: MusicStore.immersive = true }
            }
            // what is next
            OText { visible: SoloistPlayer.nextTracks.length > 0; height: 16; text: "NEXT IN QUEUE"; font.pixelSize: 11; font.letterSpacing: 1.2; color: Qt.rgba(1, 1, 1, 0.5) }
            Repeater {
                model: SoloistPlayer.nextTracks.slice(0, 5)
                delegate: Item {
                    id: qi
                    required property var modelData
                    required property int index
                    width: col.width; height: 56
                    Rectangle { anchors.fill: parent; radius: 12; color: qh.hovered ? Qt.rgba(1, 1, 1, 0.07) : "transparent" }
                    ClippingRectangle { x: 8; y: 8; width: 40; height: 40; radius: 8; color: Qt.rgba(1, 1, 1, 0.08)
                        Image { anchors.fill: parent; source: CoverCache.src(MusicStore.artOf(qi.modelData, true)); sourceSize: Qt.size(Math.ceil(40 * root.dpr), Math.ceil(40 * root.dpr)); fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: true; cache: true } }
                    Column { x: 60; y: 8; width: parent.width - 68; spacing: 0
                        OText { width: parent.width; height: 22; text: qi.modelData.name; font.pixelSize: 14 }
                        OText { width: parent.width; height: 18; text: MusicStore.artistsOf(qi.modelData); font.pixelSize: 12; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.55) } }
                    HoverHandler { id: qh; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: SoloistPlayer.playFromNext(qi.index) }
                }
            }
        }
    }
}
