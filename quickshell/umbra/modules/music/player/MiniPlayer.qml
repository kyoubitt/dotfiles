import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.modules.music

// The mini player: a small card over everything. Cover, song, the line being sung, the three controls and the like
// button, a thin progress line along the bottom. Drag it anywhere; it stays there until the shell restarts. M (in Orbit) or
// the button in the player bar opens and closes it.
PanelWindow {
    id: win
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "umbra:orbit-mini"
    color: "transparent"
    mask: Region { item: body }
    function hold(v: real, most: real): real { return Math.max(8, Math.min(most - 8, v)) }

    readonly property var p: Playback.player
    property real pos: 0
    Timer { interval: 250; repeat: true; running: true; triggeredOnStart: true; onTriggered: win.pos = Playback.now() }

    // the line being sung (minus the audio delay), as in the full player
    readonly property string line: {
        if (!LyricsStore.synced || !Playback.isPlaying) return ""
        const t = win.pos - Playback.latency, ls = LyricsStore.lines ?? []
        let s = ""
        for (const l of ls) { if (l.t >= 0 && l.t <= t) s = l.s; else if (l.t > t) break }
        return s
    }

    ClippingRectangle {
        id: body
        width: 420; height: 132
        x: MusicStore.miniX >= 0 ? win.hold(MusicStore.miniX, win.width - width) : win.width - width - 24
        y: MusicStore.miniX >= 0 ? win.hold(MusicStore.miniY, win.height - height) : win.height - height - 24
        radius: 12
        color: OrbitStyle.popup

        // drag anywhere that is not a button
        MouseArea {
            anchors.fill: parent
            property point at
            onPressed: mouse => at = Qt.point(mouse.x, mouse.y)
            onPositionChanged: mouse => { const x = body.x + mouse.x - at.x, y = body.y + mouse.y - at.y; MusicStore.miniX = win.hold(x, win.width - body.width); MusicStore.miniY = win.hold(y, win.height - body.height) }
            onDoubleClicked: { MusicStore.miniOpen = false; GlobalStates.musicRequest++ }     // double click: back to the big window
        }

        Cover { x: 12; y: 12; size: 108; url: win.p?.trackArtUrl ?? "" }

        Column {
            x: 134; y: 12; width: parent.width - 134 - 64; spacing: 0
            Label { width: parent.width; height: 24; text: win.p?.trackTitle ?? "Nothing playing"; font.weight: 650 }
            Label { width: parent.width; height: 20; text: win.p?.trackArtist ?? ""; size: 14; color: OrbitStyle.sub }
            Label { width: parent.width; height: 20; text: win.line; size: 14; color: OrbitStyle.accent; opacity: win.line.length > 0 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 150 } } }
        }

        Row {
            visible: hov.hovered; anchors { right: parent.right; top: parent.top; margins: 6 }
            IconButton { width: 28; height: 28; icon: "open_in_full"; size: 14; onTapped: GlobalStates.musicRequest++ }
            IconButton { width: 28; height: 28; icon: "close"; size: 16; onTapped: MusicStore.miniOpen = false }
        }

        Row {
            x: 126; y: 82
            IconButton { width: 36; height: 36; icon: "skip_previous"; fill: 1; onTapped: MusicStore.skip(-1) }
            IconButton { width: 36; height: 36; icon: Playback.isPlaying ? "pause" : "play_arrow"; fill: 1; size: 22; color: OrbitStyle.text; onTapped: Playback.toggle() }
            IconButton { width: 36; height: 36; icon: "skip_next"; fill: 1; onTapped: MusicStore.skip(1) }
            IconButton { width: 36; height: 36; icon: MusicStore.liked ? "check_circle" : "add_circle"; on: MusicStore.liked; onTapped: MusicStore.toggleLike() }
        }

        // progress along the bottom edge
        Rectangle { x: 0; y: parent.height - 3; width: parent.width; height: 3; color: OrbitStyle.track }
        Rectangle { x: 0; y: parent.height - 3; height: 3; color: OrbitStyle.accent
            width: (win.p && win.p.length > 0) ? parent.width * Math.min(1, win.pos / win.p.length) : 0 }

        HoverHandler { id: hov }
    }
}
