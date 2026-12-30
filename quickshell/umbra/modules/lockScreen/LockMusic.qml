import QtQuick
import qs.services
import qs.modules.common
import qs.modules.bars

// The song on the lock screen, part of the column under the clock: title, artist and how far it is, straight on the wallpaper.
// The buttons come with the pointer or a key (`wake()`) and leave again. It appears with the first song heard and stays when
// paused, so the music can be started again without unlocking.
Item {
    id: root
    property real k: 1
    readonly property var player: NowPlaying.player
    readonly property bool playing: NowPlaying.isPlaying
    property bool heard: false
    readonly property bool shown: (Config.options?.bars?.lock?.music ?? true) && heard && !!player && (player.trackTitle ?? "") !== ""
    readonly property string art: shown ? String(player.trackArtUrl ?? "") : ""
    onPlayingChanged: if (playing) heard = true
    Component.onCompleted: { if (playing) heard = true; take() }
    visible: shown && opacity > 0; width: 460 * k; height: 150 * k

    // a new song: the words fade out, change and fade in
    readonly property string now: (player?.trackTitle ?? "") + "\n" + (player?.trackArtist ?? "")
    property string title: ""
    property string artist: ""
    function take(): void { title = player?.trackTitle ?? ""; artist = player?.trackArtist ?? "" }
    onNowChanged: change.restart()
    SequentialAnimation {
        id: change
        NumberAnimation { target: words; property: "opacity"; to: 0; duration: BarStyle.ms(90) }
        ScriptAction { script: root.take() }
        NumberAnimation { target: words; property: "opacity"; to: 1; duration: BarStyle.ms(200); easing.type: Easing.OutCubic }
    }
    property real at: 0
    function look(): void { const l = Number(player?.length ?? 0); at = l > 0 ? Math.max(0, Math.min(1, Number(player.position ?? 0) / l)) : 0 }
    onShownChanged: look()
    Timer { interval: 1000; repeat: true; triggeredOnStart: true; running: root.visible && root.playing; onTriggered: root.look() }

    property bool lit: false
    function wake(): void { lit = true; rest.restart() }
    Timer { id: rest; interval: 3000; onTriggered: root.lit = false }

    MouseArea { anchors.fill: parent; onClicked: root.wake() }        // a click beside the buttons is not one on the screen
    Item {
        id: words
        width: parent.width; height: 62 * root.k
        LockText { id: name; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: root.title; font.pixelSize: Math.round(25 * root.k); font.weight: Font.DemiBold }
        LockText { width: parent.width; y: 34 * root.k; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: root.artist; font.pixelSize: Math.round(18 * root.k); color: ScreenColors.soft }
    }
    Rectangle {
        x: Math.round((parent.width - width) / 2); y: 74 * root.k; width: 220 * root.k; height: Math.max(2, Math.round(3 * root.k)); radius: height / 2
        color: Qt.alpha(ScreenColors.bright, 0.25); visible: Number(root.player?.length ?? 0) > 0
        Rectangle { width: parent.width * root.at; height: parent.height; radius: parent.radius; color: ScreenColors.bright }
    }
    component Key: Item {
        id: key
        property string icon
        property bool can: false
        signal tapped()
        width: 52 * root.k; height: width; opacity: can ? 1 : 0.35
        BarIcon { anchors.centerIn: parent; name: key.icon; size: Math.round(32 * root.k); fill: 1; color: at.hovered && key.can ? ScreenColors.bright : ScreenColors.text }
        HoverHandler { id: at; cursorShape: Qt.PointingHandCursor }
        TapHandler { enabled: key.can; onTapped: { root.wake(); key.tapped() } }
    }
    Row {
        x: Math.round((parent.width - width) / 2); y: 90 * root.k; spacing: 14 * root.k
        enabled: root.lit; opacity: root.lit ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: BarStyle.ms(200); easing.type: Easing.OutCubic } }
        Key { icon: "skip_previous"; can: NowPlaying.canGoPrevious; onTapped: NowPlaying.previous() }
        Key { icon: root.playing ? "pause" : "play_arrow"; can: !!root.player; onTapped: NowPlaying.togglePlaying() }
        Key { icon: "skip_next"; can: NowPlaying.canGoNext; onTapped: NowPlaying.next() }
    }
}
