import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.modules.music.orbit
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
    readonly property real dpr: win.devicePixelRatio
    property real pos: 0
    Timer { interval: 250; repeat: true; running: true; triggeredOnStart: true; onTriggered: win.pos = Playback.now() }

    // the line being sung (minus the audio delay), as in the full player
    readonly property string line: {
        if (!LyricsStore.synced || !Playback.isPlaying) return ""
        const t = win.pos - Playback.latency + 0.1, ls = LyricsStore.lines ?? []
        let s = ""
        for (const l of ls) { if (l.t >= 0 && l.t <= t) s = l.s; else if (l.t > t) break }
        return s
    }

    ClippingRectangle {
        id: body
        width: 380; height: 124
        x: MusicStore.miniX >= 0 ? win.hold(MusicStore.miniX, win.width - width) : win.width - width - 24
        y: MusicStore.miniX >= 0 ? win.hold(MusicStore.miniY, win.height - height) : win.height - height - 24
        radius: 16
        color: "#F0141418"

        // the cover's colour, very soft, behind everything
        Image { anchors.fill: parent; source: CoverCache.src(win.p?.trackArtUrl ?? ""); sourceSize: Qt.size(12, 12); fillMode: Image.PreserveAspectCrop; smooth: true; asynchronous: true; opacity: 0.35 }
        Rectangle { anchors.fill: parent; radius: 16; color: "#8C000000" }

        // drag anywhere that is not a button
        MouseArea {
            anchors.fill: parent
            property point at
            onPressed: mouse => at = Qt.point(mouse.x, mouse.y)
            onPositionChanged: mouse => { const x = body.x + mouse.x - at.x, y = body.y + mouse.y - at.y; MusicStore.miniX = win.hold(x, win.width - body.width); MusicStore.miniY = win.hold(y, win.height - body.height) }
            onDoubleClicked: { MusicStore.miniOpen = false; GlobalStates.musicRequest++ }     // double click: back to the big window
        }

        ClippingRectangle {
            id: art
            x: 12; y: 12; width: 100; height: 100; radius: 8; color: Qt.rgba(1, 1, 1, 0.08)
            Image { anchors.fill: parent; source: CoverCache.src(win.p?.trackArtUrl ?? ""); sourceSize: Qt.size(Math.ceil(100 * win.dpr), Math.ceil(100 * win.dpr)); fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: true }
        }

        Column {
            x: 126; y: 12; width: parent.width - 126 - 64; spacing: 0
            OText { width: parent.width; height: 22; text: win.p?.trackTitle ?? "Nothing playing"; font.pixelSize: 14; font.weight: Font.DemiBold; color: "#FFFFFF" }
            OText { width: parent.width; height: 18; text: win.p?.trackArtist ?? ""; font.pixelSize: 12; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.6) }
            OText { width: parent.width; height: 20; text: win.line; font.pixelSize: 12; font.weight: Font.Medium; color: "#1ED760"; opacity: win.line.length > 0 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 150 } } }
        }

        // close (back to nothing; the big window stays as it was)
        Item {
            anchors { right: parent.right; top: parent.top; rightMargin: 6; topMargin: 6 } width: 28; height: 28
            opacity: hov.hovered ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 100 } }
            Rectangle { anchors.fill: parent; radius: 14; color: xh.hovered ? Qt.rgba(1, 1, 1, 0.16) : "transparent" }
            OrbitIcon { anchors.centerIn: parent; name: "close"; size: 18; color: "#FFFFFF" }
            Hit { id: xh; anchors.fill: parent; onTapped: MusicStore.miniOpen = false }
        }
        // back to the big window
        Item {
            anchors { right: parent.right; top: parent.top; rightMargin: 34; topMargin: 6 } width: 28; height: 28
            opacity: hov.hovered ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 100 } }
            Rectangle { anchors.fill: parent; radius: 14; color: oh.hovered ? Qt.rgba(1, 1, 1, 0.16) : "transparent" }
            OrbitIcon { anchors.centerIn: parent; name: "open_in_full"; size: 16; color: "#FFFFFF" }
            Hit { id: oh; anchors.fill: parent; onTapped: GlobalStates.musicRequest++ }
        }

        // controls
        Row {
            x: 120; y: 76; spacing: 2
            component MBtn: Item {
                id: mb
                property string icon
                property bool on: false
                property int size: 22
                signal tapped()
                width: 36; height: 36
                Rectangle { anchors.fill: parent; radius: 18; color: mh.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent" }
                OrbitIcon { anchors.centerIn: parent; name: mb.icon; fill: mb.on ? 1 : (mb.icon.startsWith("skip") ? 1 : 0); size: mb.size; color: mb.on ? "#1ED760" : (mh.hovered ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.8)) }
                scale: mh.pressed ? 0.92 : 1
                Behavior on scale { NumberAnimation { duration: 70 } }
                Hit { id: mh; anchors.fill: parent; onTapped: mb.tapped() }
            }
            MBtn { icon: "skip_previous"; onTapped: MusicStore.skip(-1) }
            Rectangle {
                width: 36; height: 36; radius: 18; color: "#FFFFFF"
                scale: ph.pressed ? 0.92 : (ph.hovered ? 1.06 : 1)
                Behavior on scale { NumberAnimation { duration: 80 } }
                OrbitIcon { anchors.centerIn: parent; name: Playback.isPlaying ? "pause" : "play_arrow"; fill: 1; size: 22; color: "#000000" }
                Hit { id: ph; anchors.fill: parent; onTapped: Playback.toggle() }
            }
            MBtn { icon: "skip_next"; onTapped: MusicStore.skip(1) }
            Item { width: 6; height: 1 }
            MBtn { icon: MusicStore.liked ? "check_circle" : "add_circle"; on: MusicStore.liked; size: 20; onTapped: MusicStore.toggleLike() }
        }

        // progress along the bottom edge
        Rectangle { x: 0; y: parent.height - 3; width: parent.width; height: 3; color: Qt.rgba(1, 1, 1, 0.10) }
        Rectangle { x: 0; y: parent.height - 3; height: 3; color: "#FFFFFF"
            width: (win.p && win.p.length > 0) ? parent.width * Math.min(1, win.pos / win.p.length) : 0 }

        HoverHandler { id: hov }
    }
}
