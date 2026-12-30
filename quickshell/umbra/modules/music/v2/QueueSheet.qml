import QtQuick
import Quickshell.Widgets
import qs.modules.music.orbit
import qs.modules.music

// What plays next. A card above the player bar: the song playing now, then the next ones. Click one to play it.
// Closes on a click outside or on the button again.
Item {
    id: root
    anchors.fill: parent
    readonly property bool shown: MusicStore.queueOpen
    visible: opacity > 0.01
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutQuad } }
    readonly property real dpr: Screen.devicePixelRatio
    // with the Spotify app as the player, Spotify is asked what comes next
    readonly property bool here: EchoPlayer.engine === "soloist"
    property var asked: []
    function ask(): void { MusicApi.playerQueue(q => { if (root) root.asked = (q?.queue ?? []).filter(t => t?.uri) }) }
    Connections { target: MusicStore; enabled: root.shown && !root.here; function onTrackKeyChanged() { root.ask() } }
    readonly property var upNext: root.here ? SoloistPlayer.nextTracks : root.asked
    readonly property int mine: !root.here ? 0 : SoloistPlayer.nextUserCount        // the first `mine` are your queue, the rest the list
    readonly property bool own: root.here && SoloistPlayer.ownFeed
    onShownChanged: if (shown && !root.here) root.ask(); else if (shown) SoloistPlayer.send({ command: "get_queue", limit: 20 })

    Hit { anchors.fill: parent; pointer: false; enabled: root.shown; onTapped: MusicStore.queueOpen = false }

    Rectangle {
        id: card
        width: 380; height: Math.min(parent.height - 140, 120 + Math.max(60, list.contentHeight) + 24)
        anchors { right: parent.right; rightMargin: 16; bottom: parent.bottom; bottomMargin: 104 + (root.shown ? 0 : -10) }
        Behavior on anchors.bottomMargin { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        radius: 24; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(0.15, 0.15, 0.18, 0.98) } GradientStop { position: 1; color: Qt.rgba(0.07, 0.07, 0.09, 0.98) } }
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
        Hit { anchors.fill: parent; pointer: false }

        EText { x: 24; y: 16; text: "Queue"; font.pixelSize: 17; font.weight: Font.Bold }
        // now playing
        Item {
            x: 8; y: 52; width: parent.width - 16; height: 56
            ClippingRectangle { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 44; height: 44; radius: 10; color: Qt.rgba(1, 1, 1, 0.08)
                Image { anchors.fill: parent; source: CoverCache.src(Playback.player?.trackArtUrl ?? ""); sourceSize: Qt.size(Math.ceil(44 * root.dpr), Math.ceil(44 * root.dpr)); fillMode: Image.PreserveAspectCrop; asynchronous: true } }
            EText { x: 64; y: 6; width: parent.width - 80; height: 22; text: Playback.player?.trackTitle ?? ""; elide: Text.ElideRight; font.pixelSize: 14; font.weight: Font.DemiBold; color: MusicStore.accent }
            EText { x: 64; y: 28; width: parent.width - 80; height: 20; text: "Now playing" + ((Playback.player?.trackArtist ?? "") ? " · " + Playback.player.trackArtist : ""); font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.55) }
        }
        Rectangle { x: 16; y: 112; width: parent.width - 32; height: 1; color: Qt.rgba(1, 1, 1, 0.10) }
        ListView {
            id: list
            x: 8; y: 120; width: parent.width - 16; height: parent.height - 132; clip: true; boundsBehavior: Flickable.StopAtBounds
            model: root.upNext
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                // a heading above the first of your queue, and above the first of the list
                readonly property string head: (index === 0 && root.mine > 0) ? "Next in queue" : (index === root.mine && root.own ? (MusicStore.fromName ? "Next from: " + MusicStore.fromName : "Next up") : "")
                width: list.width; height: 60 + (head !== "" ? 36 : 0)
                Item { visible: row.head !== ""; width: parent.width; height: 36
                    EText { x: 16; y: 10; text: row.head; font.pixelSize: 13; font.weight: Font.Bold; color: Qt.rgba(1, 1, 1, 0.7) }
                    Rectangle { visible: row.index === 0 && root.mine > 0; anchors.right: parent.right; anchors.rightMargin: 12; y: 6; height: 26; width: clr.implicitWidth + 24; radius: 13
                        color: clrH.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)
                        EText { id: clr; anchors.centerIn: parent; text: "Clear"; font.pixelSize: 12; font.weight: Font.DemiBold }
                        Hit { id: clrH; anchors.fill: parent; onTapped: { SoloistPlayer.clearQueue(); MusicStore.tell("Queue cleared") } } }
                }
                Item { y: row.head !== "" ? 36 : 0; width: parent.width; height: 60
                    Rectangle { anchors.fill: parent; radius: 14; color: rh.pressed ? Qt.rgba(1, 1, 1, 0.14) : (rh.hovered || xh.hovered ? Qt.rgba(1, 1, 1, 0.08) : "transparent") }
                    ClippingRectangle { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 44; height: 44; radius: 10; color: Qt.rgba(1, 1, 1, 0.08)
                        Image { anchors.fill: parent; source: CoverCache.src(MusicStore.artOf(row.modelData, true)); sourceSize: Qt.size(Math.ceil(44 * root.dpr), Math.ceil(44 * root.dpr)); fillMode: Image.PreserveAspectCrop; asynchronous: true } }
                    EText { x: 64; y: 8; width: parent.width - 80 - (xb.visible ? 36 : 0); height: 22; text: row.modelData.name || "…"; elide: Text.ElideRight; font.pixelSize: 14; font.weight: Font.Medium }
                    EText { x: 64; y: 30; width: parent.width - 80 - (xb.visible ? 36 : 0); height: 20; text: MusicStore.artistsOf(row.modelData); elide: Text.ElideRight; font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.55) }
                    Hit { id: rh; anchors.fill: parent
                        onTapped: { const t = row.modelData; Playback.optimistic(t.name ?? "", MusicStore.artistsOf(t), MusicStore.artOf(t, true)); if (root.here) SoloistPlayer.playFromNext(row.index); else MusicApi.playUris(root.asked.map(x => x.uri), row.index) } }
                    // remove (Orbit's own queue only: Soloist can't take a song out of its own)
                    Rectangle { id: xb; visible: root.own && (rh.hovered || xh.hovered); anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                        width: 30; height: 30; radius: 15; color: xh.hovered ? Qt.rgba(1, 1, 1, 0.16) : "transparent"
                        OrbitIcon { anchors.centerIn: parent; name: "close"; size: 18; color: Qt.rgba(1, 1, 1, xh.hovered ? 1 : 0.7) }
                        Hit { id: xh; anchors.fill: parent; onTapped: SoloistPlayer.removeFromNext(row.index) } }
                }
            }
            EText { visible: list.count === 0; anchors.centerIn: parent; text: "Nothing queued after this song"; font.pixelSize: 14; color: Qt.rgba(1, 1, 1, 0.5) }
        }
    }
}
