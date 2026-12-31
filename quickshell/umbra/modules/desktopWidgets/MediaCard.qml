import QtQuick
import Quickshell.Widgets
import qs.services
import qs.modules.bars

// The song: its cover down the left side, and beside it the title, a line you can drag, and the keys.
CardFrame {
    id: root
    implicitWidth: 380; implicitHeight: 176
    readonly property var p: NowPlaying.player
    readonly property bool has: (p?.trackTitle ?? "") !== ""
    readonly property real length: p?.length ?? 0
    property real at: 0
    function look(): void { if (!bar.pressed) at = p?.position ?? 0 }
    onPChanged: look()
    Timer { interval: 500; repeat: true; running: root.visible && root.has; triggeredOnStart: true; onTriggered: root.look() }
    ClippingRectangle {
        id: cover
        width: 144; height: 144; radius: BarStyle.radiusLarge; color: "transparent"
        BarIcon { anchors.centerIn: parent; visible: art.status !== Image.Ready; name: "music_note"; fill: 1; size: 80; color: BarStyle.text; opacity: 0.8 }
        Image { id: art; anchors.fill: parent; source: root.p?.trackArtUrl ?? ""; sourceSize: Qt.size(288, 288); fillMode: Image.PreserveAspectCrop; asynchronous: true }
    }
    Item {
        anchors { left: cover.right; leftMargin: 14; right: parent.right; top: parent.top; bottom: parent.bottom }
        CardLabel { id: from; readonly property string who: root.p?.identity ?? ""; text: who.charAt(0).toUpperCase() + who.slice(1); opacity: 0.6; font.pixelSize: BarStyle.px(11) }
        BarText { id: title; anchors.top: from.bottom; width: parent.width; elide: Text.ElideRight; text: root.has ? root.p.trackTitle : "Nothing playing"; font.pixelSize: BarStyle.px(15) }
        CardLabel { anchors.top: title.bottom; width: parent.width; elide: Text.ElideRight; text: root.has ? root.p.trackArtist ?? "" : ""; font.pixelSize: BarStyle.px(13) }
        MouseArea {
            id: bar
            visible: root.length > 0; y: 85; width: parent.width; height: 22; enabled: root.p?.canSeek ?? true
            function to(x: real): void { root.at = Math.max(0, Math.min(1, x / width)) * root.length }
            onPressed: m => to(m.x); onPositionChanged: m => to(m.x); onReleased: if (root.p) root.p.position = root.at
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: BarStyle.track
                Rectangle { height: 4; radius: 2; color: BarStyle.text; width: parent.width * Math.max(0, Math.min(1, root.at / Math.max(1, root.length))) }
            }
        }
        Row {
            anchors { bottom: parent.bottom; bottomMargin: -1 } spacing: 6; enabled: root.has; opacity: enabled ? 1 : 0.4
            component Key: BarButton { id: k; property string icon; width: 32; height: 32; radius: width / 2; anchors.verticalCenter: parent.verticalCenter; BarIcon { anchors.centerIn: parent; name: k.icon; size: 18; fill: 1; color: k.ink } }
            Key { icon: "skip_previous"; onTapped: NowPlaying.previous() }
            Key { tone: "filled"; width: 38; height: 38; icon: NowPlaying.isPlaying ? "pause" : "play_arrow"; onTapped: NowPlaying.togglePlaying() }
            Key { icon: "skip_next"; onTapped: NowPlaying.next() }
        }
    }
}
