import QtQuick
import Quickshell.Widgets
import qs.modules.music.orbit
import qs.modules.music

// One album, playlist, artist or Liked Songs: a sharp square cover on the 4 px grid, a name and a line under it.
// Hover washes the cover faintly and fades in a white play circle. Nothing scales, so the picture is never resampled.
Item {
    id: root
    property var item: null
    property string kind: "playlist"          // playlist | album | artist | liked
    property int artSize: 184
    property string sub: ""                    // a line under the name instead of the usual one
    width: artSize
    height: artSize + 52
    readonly property real dpr: Screen.devicePixelRatio
    readonly property bool hot: hov.hovered

    ClippingRectangle {
        id: art
        width: root.artSize; height: root.artSize
        radius: root.kind === "artist" ? root.artSize / 2 : 16
        color: Qt.rgba(1, 1, 1, 0.08)
        border.width: 1; border.color: root.hot ? Qt.rgba(1, 1, 1, 0.30) : Qt.rgba(1, 1, 1, 0.10)
        Behavior on border.color { ColorAnimation { duration: 140 } }
        Rectangle { visible: root.kind === "liked"; anchors.fill: parent
            gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#4B3BFF" } GradientStop { position: 1; color: "#B9A9FF" } } }
        Image {
            visible: root.kind !== "liked"
            anchors.fill: parent
            source: CoverCache.src(MusicStore.artOf(root.item, true))
            sourceSize: Qt.size(Math.ceil(root.artSize * root.dpr), Math.ceil(root.artSize * root.dpr))
            fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: true; cache: true
        }
        OrbitIcon { visible: root.kind === "liked"; anchors.centerIn: parent; name: "favorite"; fill: 1; size: 56; color: "#FFFFFF" }
        Rectangle { anchors.fill: parent; color: "#FFFFFF"; opacity: root.hot ? 0.10 : 0; Behavior on opacity { NumberAnimation { duration: 120 } } }
    }
    Rectangle {
        visible: root.kind !== "liked" && !!root.item?.uri
        x: root.artSize - 44 - 12; y: root.artSize - 44 - 12; width: 44; height: 44; radius: 22
        color: MusicStore.accent; opacity: root.hot ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
        OrbitIcon { anchors.centerIn: parent; name: MusicStore.playingContext(root.item?.uri ?? "") ? "pause" : "play_arrow"; fill: 1; size: 26; color: MusicStore.onAccent }
        Hit { anchors.fill: parent; enabled: root.hot; onTapped: MusicStore.playCard(root.item) }   // only while shown, and the card underneath never also opens
    }
    OText {
        y: root.artSize + 12; width: root.artSize; height: 20
        text: root.kind === "liked" ? "Liked Songs" : (root.item?.name ?? "")
        font.pixelSize: 14; font.weight: Font.DemiBold
        horizontalAlignment: root.kind === "artist" ? Text.AlignHCenter : Text.AlignLeft
    }
    OText {
        y: root.artSize + 32; width: root.artSize; height: 16
        font.pixelSize: 12; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.55)
        horizontalAlignment: root.kind === "artist" ? Text.AlignHCenter : Text.AlignLeft
        text: root.sub !== "" ? root.sub : root.kind === "album" ? ((root.item?.release_date ?? "").slice(0, 4) + (root.item?.artists ? " · " + MusicStore.artistsOf(root.item) : ""))
            : (root.kind === "artist" ? "Artist" : (root.kind === "liked" ? "Playlist" : (root.item?.owner?.display_name ?? "Playlist")))
    }
    HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor; onHoveredChanged: hovered ? warmT.restart() : warmT.stop() }
    Timer { id: warmT; interval: 180; onTriggered: if (root.kind === "playlist" || root.kind === "album") MusicApi.warm(root.kind, root.item?.id ?? "") }   // asked ahead: the click opens it filled in
    TapHandler { onTapped: root.kind === "liked" ? MusicStore.go("liked", null) : MusicStore.go(root.kind, root.item) }
    TapHandler { acceptedButtons: Qt.RightButton; enabled: root.kind === "playlist" || root.kind === "album" || root.kind === "artist"
        onTapped: ev => { const p = root.mapToItem(null, ev.position.x, ev.position.y); MusicStore.openListMenu(root.kind, root.item, p.x, p.y) } }
}
