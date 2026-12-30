import QtQuick
import Quickshell.Widgets
import qs.services
import qs.modules.music.orbit
import qs.modules.music

// The floating player: a glass capsule at the bottom. Song on the left, controls and a thin seek line in the middle,
// volume, lyrics and the full player on the right. Sizes are multiples of 4 so nothing sits on half a pixel at 125%.
Item {
    id: root
    height: 88
    signal openImmersive()

    readonly property var p: Playback.player
    property real pos: 0
    Connections { target: MusicStore; function onTrackKeyChanged() { root.pos = 0 } }
    Timer { interval: 200; repeat: true; running: root.visible && MusicStore.active; onTriggered: { if (root.p) { root.p.positionChanged(); root.pos = root.p.position } } }
    function clock(s: real): string { const n = Math.max(0, Math.round(s)); return Math.floor(n / 60) + ":" + (n % 60 < 10 ? "0" : "") + (n % 60) }

    component Btn: Item {
        id: b
        property string icon
        property bool on: false
        property int size: 24
        property real fill: 0
        property bool dot: true
        property string tip: ""
        signal tapped()
        width: 40; height: 40
        Rectangle { anchors.fill: parent; radius: 20; color: bh.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent"; Behavior on color { ColorAnimation { duration: 80 } } }
        OrbitIcon { anchors.centerIn: parent; name: b.icon; fill: b.on ? 1 : b.fill; size: b.size; color: b.on ? "#1ED760" : (bh.hovered ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.72)) }
        Rectangle { visible: b.on && b.dot; width: 4; height: 4; radius: 2; color: "#1ED760"; anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 5 }
        scale: bt.pressed ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: 70 } }
        HoverHandler { id: bh; cursorShape: Qt.PointingHandCursor; onHoveredChanged: if (b.tip) { if (hovered) MusicStore.showTip(b, b.tip); else MusicStore.hideTip(b) } }
        TapHandler { id: bt; onTapped: { MusicStore.hideTip(b); b.tapped() } }
    }

    Rectangle {
        anchors.fill: parent
        radius: MusicStore.glass ? 28 : 0
        color: MusicStore.glass ? Qt.rgba(1, 1, 1, 0.09) : "transparent"
        border.width: MusicStore.glass ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.20)

        // ---- the song
        Item {
            x: 16; width: Math.round(parent.width * 0.30 / 4) * 4; height: parent.height
            ClippingRectangle {
                id: art
                x: 0; y: 16; width: 56; height: 56; radius: 12; color: Qt.rgba(1, 1, 1, 0.08)
                Image { anchors.fill: parent; source: CoverCache.src(root.p?.trackArtUrl ?? ""); sourceSize: Qt.size(Math.ceil(56 * Screen.devicePixelRatio), Math.ceil(56 * Screen.devicePixelRatio)); fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: true; cache: true }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.openImmersive() }
            }
            // right-click the song: its menu (like, add to playlist, go to album / artist, copy link)
            TapHandler { acceptedButtons: Qt.RightButton; onTapped: { const it = MusicStore.player?.item; if (it && it.uri) MusicStore.menuTrack = it } }
            Column {
                id: songCol
                x: 72; y: 20; width: parent.width - 72 - 48; spacing: 4
                OText { id: titleText; width: Math.min(implicitWidth, parent.width); height: 24; text: root.p?.trackTitle ?? "Nothing playing"; font.pixelSize: 16; font.weight: Font.DemiBold; font.underline: albumHit.hovered
                    Hit { id: albumHit; anchors.fill: parent; onTapped: { const a = MusicStore.player?.item?.album; if (a && a.id) MusicStore.go("album", a) } } }
                ArtistLinks { width: parent.width; artists: MusicStore.player?.item?.artists ?? []; fallback: root.p?.trackArtist ?? "" }
            }
            Item { visible: MusicStore.suggestedNow; x: songCol.x + titleText.width + 44; y: 12; width: 28; height: 40
                OrbitIcon { anchors.centerIn: parent; name: "auto_awesome"; fill: 1; size: 18; color: "#1ED760" }
                HoverHandler { id: sgh; onHoveredChanged: hovered ? MusicStore.showTip(sgh, "Suggested by Spotify") : MusicStore.hideTip(sgh) } }
            Btn { x: songCol.x + titleText.width + 4; y: 12; dot: false; icon: MusicStore.liked ? "check_circle" : "add_circle"; size: 22; tip: MusicStore.liked ? "Add to playlist" : "Save to Liked Songs";  on: MusicStore.liked; visible: (root.p?.trackTitle ?? "") !== ""; onTapped: MusicStore.plus() }
        }

        // ---- controls and the seek line
        Column {
            width: Math.round(parent.width * 0.40 / 4) * 4; x: Math.round((parent.width - width) / 8) * 4; y: 12; spacing: 0
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; height: 48; spacing: 8
                Btn { anchors.verticalCenter: parent.verticalCenter; icon: MusicStore.smartShuffle ? "shuffle_smart" : "shuffle"; size: 22; tip: !MusicStore.shuffle ? "Shuffle" : (MusicStore.smartShuffle ? "Disable smart shuffle" : "Enable smart shuffle");  on: MusicStore.shuffle; onTapped: MusicStore.toggleShuffle() }
                Btn { anchors.verticalCenter: parent.verticalCenter; icon: "skip_previous"; fill: 1; size: 26; tip: "Previous";  onTapped: MusicStore.skip(-1) }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter; width: 44; height: 44; radius: 22; color: "#FFFFFF"
                    scale: pt.pressed ? 0.94 : (ph.hovered ? 1.06 : 1)
                    Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                    HoverHandler { id: ph; cursorShape: Qt.PointingHandCursor }
                    OrbitIcon { visible: !Playback.loading; anchors.centerIn: parent; name: Playback.isPlaying ? "pause" : "play_arrow"; fill: 1; size: 28; color: "#0E0E10" }
                    OrbitIcon { visible: Playback.loading; anchors.centerIn: parent; name: "progress_activity"; size: 26; color: "#0E0E10"
                        RotationAnimator on rotation { running: Playback.loading; from: 0; to: 360; duration: 900; loops: Animation.Infinite } }
                    TapHandler { id: pt; onTapped: Playback.toggle() }
                }
                Btn { anchors.verticalCenter: parent.verticalCenter; icon: "skip_next"; fill: 1; size: 26; tip: "Next";  onTapped: MusicStore.skip(1) }
                Btn { anchors.verticalCenter: parent.verticalCenter; icon: MusicStore.repeat === "track" ? "repeat_one" : "repeat"; size: 22; tip: MusicStore.repeat === "off" ? "Repeat" : (MusicStore.repeat === "track" ? "Repeat: this song" : "Repeat: on");  on: MusicStore.repeat !== "off"; onTapped: MusicStore.cycleRepeat() }
            }
            Item {
                width: parent.width; height: 20
                OText { x: 0; width: 44; height: 20; text: root.clock(root.pos); font.family: OrbitStyle.mono; font.pixelSize: 12; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.55) }
                ThinSeek {
                    x: 48; width: parent.width - 96; height: 20; tint: "#F2F2F2"; rest: Qt.rgba(1, 1, 1, 0.20)
                    progress: (root.p && root.p.length > 0) ? Math.min(1, root.pos / root.p.length) : 0
                    onSeek: f => { if (root.p && root.p.length > 0) { root.p.position = root.p.length * f; root.pos = root.p.position } }
                }
                OText { x: parent.width - 44; width: 44; height: 20; horizontalAlignment: Text.AlignRight; text: root.clock(root.p?.length ?? 0); font.family: OrbitStyle.mono; font.pixelSize: 12; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.55) }
            }
        }

        // ---- volume, lyrics, the full player
        Row {
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } spacing: 8
            Btn { visible: !MusicStore.narrow; icon: MusicStore.volume === 0 ? "volume_off" : (MusicStore.volume < 50 ? "volume_down" : "volume_up"); size: 22; tip: MusicStore.volume === 0 ? "Unmute" : "Mute";  onTapped: MusicStore.toggleMute() }
            OrbitSlider {
                // the wheel turns it too, 5 a notch
                WheelHandler { onWheel: e => MusicStore.setVolume(Math.max(0, Math.min(100, MusicStore.volume + (e.angleDelta.y > 0 ? 5 : -5)))) }
                visible: !MusicStore.narrow
                width: 96; anchors.verticalCenter: parent.verticalCenter; trackHeight: 12; showValue: false; step: 0.05; tone: "#F2F2F2"
                value: MusicStore.volume / 100
                onMoved: v => MusicStore.setVolume(Math.round(v * 100))
            }
            // Smart mix and the sleep timer live in one "more" menu (lit while either is on)
            Btn { icon: MusicStore.copiedId !== "" && MusicStore.copiedId === MusicStore.itemId ? "check" : "share"; size: 21; tip: "Copy song link to share"
                  on: MusicStore.copiedId !== "" && MusicStore.copiedId === MusicStore.itemId; dot: false; visible: MusicStore.itemId !== "" && !MusicStore.narrow
                  onTapped: MusicStore.share("track", MusicStore.itemId) }
            Btn { id: sleepBtn; icon: "more_horiz"; size: 22; tip: "More";  on: MusicStore.mix || MusicStore.sleepOn || MusicStore.suggest
                onTapped: { sleepMenu.at = sleepBtn.mapToItem(sleepMenu, sleepBtn.width / 2, 0); sleepMenu.open = !sleepMenu.open } }
            Btn { icon: "mic"; size: 22; tip: "Lyrics";  on: MusicStore.immersive; dot: false; onTapped: root.openImmersive() }
            Btn { icon: "queue_music"; size: 22; tip: "Queue";  on: MusicStore.queueOpen; onTapped: MusicStore.queueOpen = !MusicStore.queueOpen }
            Btn { icon: "picture_in_picture_alt"; size: 22; tip: "Mini player";  on: MusicStore.miniOpen; dot: false; onTapped: MusicStore.miniOpen = !MusicStore.miniOpen }
        }
    }

    // ---- the sleep timer's menu, above its button
    Item {
        id: sleepMenu
        property bool open: false
        property point at: Qt.point(0, 0)        // the button's top centre, taken when the menu opens
        parent: root.Window.window ? root.Window.window.contentItem : root
        anchors.fill: parent; z: 70
        visible: open
        Hit { anchors.fill: parent; pointer: false; onTapped: sleepMenu.open = false }
        Rectangle {
            x: Math.max(12, Math.min(parent.width - width - 12, sleepMenu.at.x - width / 2)); y: sleepMenu.at.y - height - 10
            width: 300; height: smCol.implicitHeight + 16; radius: 12
            color: "#F7232327"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.12)
            Hit { anchors.fill: parent; pointer: false }
            Column {
                id: smCol
                x: 8; y: 8; width: parent.width - 16
                // switches: name and one line of what it does, a green switch on the right
                Repeater {
                    model: [
                        { k: "suggest", i: "auto_awesome", t: "Suggested songs", d: "New songs that fit, now and then" },
                        { k: "autoplay", i: "all_inclusive", t: "Autoplay", d: "Keep playing when the list ends" },
                        { k: "mix", i: "shuffle_on", t: "Mix my playlists", d: "Songs from all your playlists" },
                        { k: "glass", i: "image", t: "Cover background", d: "Blurred album art behind the app" }
                    ]
                    delegate: Item {
                        id: sw
                        required property var modelData
                        readonly property bool on: sw.modelData.k === "suggest" ? MusicStore.suggest : sw.modelData.k === "autoplay" ? MusicStore.autoplay : sw.modelData.k === "glass" ? MusicStore.glass : MusicStore.mix
                        width: smCol.width; height: 52
                        Rectangle { anchors.fill: parent; radius: 6; color: swh.hovered ? Qt.rgba(1, 1, 1, 0.08) : "transparent" }
                        OrbitIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: sw.modelData.i; size: 20; color: sw.on ? "#1ED760" : Qt.rgba(1, 1, 1, 0.8) }
                        EText { x: 42; y: 8; width: parent.width - 42 - 58; height: 20; text: sw.modelData.t; font.pixelSize: 14; font.weight: Font.DemiBold; color: "#FFFFFF" }
                        EText { x: 42; y: 27; width: parent.width - 42 - 58; height: 16; text: sw.modelData.d; font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.55) }
                        Rectangle {     // the switch
                            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            width: 36; height: 20; radius: 10
                            color: sw.on ? "#1ED760" : Qt.rgba(1, 1, 1, 0.25)
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Rectangle { width: 14; height: 14; radius: 7; y: 3; x: sw.on ? parent.width - width - 3 : 3; color: sw.on ? "#000000" : "#FFFFFF"
                                Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } } }
                        }
                        Hit { id: swh; anchors.fill: parent
                            onTapped: {
                                if (sw.modelData.k === "suggest") { MusicStore.suggest = !MusicStore.suggest; MusicStore.tell(MusicStore.suggest ? "Suggested songs on" : "Suggested songs off") }
                                else if (sw.modelData.k === "autoplay") { MusicStore.autoplay = !MusicStore.autoplay; MusicStore.tell(MusicStore.autoplay ? "Autoplay on" : "Autoplay off") }
                                else if (sw.modelData.k === "glass") MusicStore.glass = !MusicStore.glass
                                else MusicStore.toggleMix()
                            } }
                    }
                }
                Rectangle { width: smCol.width; height: 1; color: Qt.rgba(1, 1, 1, 0.08) }
                EText { x: 10; height: 30; text: MusicStore.sleepOn ? "Sleep timer · " + MusicStore.sleepLeft : "Sleep timer"; font.pixelSize: 13; font.weight: Font.Bold; color: Qt.rgba(1, 1, 1, 0.7) }
                Repeater {
                    model: [{ l: "15 minutes", m: 15 }, { l: "30 minutes", m: 30 }, { l: "45 minutes", m: 45 }, { l: "1 hour", m: 60 }, { l: "End of this song", m: -1 }, { l: "Off", m: 0 }]
                    delegate: Item {
                        id: so
                        required property var modelData
                        readonly property bool shown: so.modelData.m !== 0 || MusicStore.sleepOn     // "Off" only while a timer runs
                        visible: shown
                        width: smCol.width; height: shown ? 38 : 0
                        Rectangle { anchors.fill: parent; radius: 6; color: soh.hovered ? Qt.rgba(1, 1, 1, 0.09) : "transparent" }
                        EText { x: 10; height: parent.height; text: so.modelData.l; font.pixelSize: 14; color: so.modelData.m === 0 ? "#FF8A80" : "#FFFFFF" }
                        Hit { id: soh; anchors.fill: parent; onTapped: { MusicStore.setSleep(so.modelData.m); sleepMenu.open = false } }
                    }
                }
            }
        }
    }
}
