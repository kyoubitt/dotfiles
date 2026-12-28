import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs.services
import "ilya" as Ilya
import "ilya/reusables/media"

// Music: the song and its controls, then the equaliser or the words.
Item {
    id: root
    readonly property real contentHeight: body.contentWantedHeight
    readonly property var p: NowPlaying.player
    readonly property bool has: (p?.trackTitle ?? "") !== ""
    readonly property real length: has ? Math.max(0, p?.length ?? 0) : 0
    property real at: 0
    property string page: "eq"
    function gotoTab(t: string): void { if (t === "eq" || t === "lyrics") page = t }
    function clock(s: real): string { s = Math.max(0, Math.floor(s)); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0") }

    Timer { running: root.visible && root.has; interval: 500; repeat: true; triggeredOnStart: true; onTriggered: { if (typeof root.p?.positionChanged === "function") root.p.positionChanged(); root.at = root.p?.position ?? 0 } }

    // the words are only looked for while they can be seen
    property bool reading: false
    readonly property bool wantsWords: visible && page === "lyrics" && has
    onWantsWordsChanged: words()
    onPChanged: if (reading) Ilya.Lyrics.customPlayer = p
    Component.onDestruction: if (reading) { Ilya.Lyrics.customPlayer = null; Ilya.Lyrics.unsubscribe() }
    function words(): void {
        if (wantsWords === reading) return
        reading = wantsWords
        Ilya.Lyrics.customPlayer = reading ? p : null
        if (reading) Ilya.Lyrics.subscribe(); else Ilya.Lyrics.unsubscribe()
    }

    component Key: Item {
        id: key
        property string icon
        property bool main: false
        signal tapped()
        width: main ? 48 : 40; height: width
        BarHoverFill { visible: !key.main; anchors.fill: parent; radius: width / 2; hovered: kh.hovered; pressed: km.pressed }
        Rectangle {
            visible: key.main; anchors.fill: parent; radius: width / 2; color: BarStyle.accent; scale: km.pressed ? 0.93 : kh.hovered ? 1.05 : 1
            Behavior on scale { NumberAnimation { duration: BarStyle.motionFast; easing.type: Easing.OutCubic } }
        }
        BarIcon { anchors.centerIn: parent; name: key.icon; size: key.main ? 26 : 24; fill: 1; color: key.main ? BarStyle.onAccent : BarStyle.text }
        HoverHandler { id: kh; cursorShape: Qt.PointingHandCursor }
        MouseArea { id: km; anchors.fill: parent; onClicked: { Ilya.Sounds.playSfx("reusables/iconbutton/click.wav", 0.6); key.tapped() } }
    }
    component Chip: Rectangle {
        id: chip
        property string text
        property bool on: false
        property int pad: 12
        signal tapped()
        width: ct.width + 2 * pad; height: 32; radius: 16
        color: on ? BarStyle.accent : ch.hovered ? BarStyle.cardHigh : BarStyle.card
        Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
        BarText { id: ct; anchors.centerIn: parent; text: chip.text; color: chip.on ? BarStyle.onAccent : BarStyle.text; font.weight: chip.on ? Font.DemiBold : Font.Normal }
        HoverHandler { id: ch; cursorShape: Qt.PointingHandCursor }
        MouseArea { anchors.fill: parent; onClicked: { Ilya.Sounds.playSfx("reusables/clickbutton/click.wav", 0.6); chip.tapped() } }
    }

    PanelBody {
        id: body
        gap: 14
        Item {
            width: parent.width; height: 116
            ClippingRectangle {
                id: cover
                y: 4; width: 108; height: 108; radius: BarStyle.radiusLarge; color: BarStyle.card
                Image { id: art; anchors.fill: parent; source: String(root.p?.trackArtUrl ?? ""); sourceSize: Qt.size(216, 216); fillMode: Image.PreserveAspectCrop; asynchronous: true }
                BarIcon { visible: art.status !== Image.Ready; anchors.centerIn: parent; name: "music_note"; size: 36; color: BarStyle.faint }
            }
            Item {
                x: 126; width: parent.width - x; height: parent.height
                BarText { y: 4; width: parent.width; elide: Text.ElideRight; text: root.has ? root.p.trackTitle : "Nothing playing"; font.pixelSize: BarStyle.px(18); font.weight: Font.DemiBold }
                BarText { y: 29; width: parent.width; elide: Text.ElideRight; text: root.has ? (root.p.trackArtist || root.p.identity || "") : "Play something and it shows up here"; color: BarStyle.subtext }
                Row {
                    visible: root.has
                    x: -8; anchors.bottom: parent.bottom; anchors.bottomMargin: 6; spacing: 4
                    Key { anchors.verticalCenter: parent.verticalCenter; icon: "skip_previous"; onTapped: NowPlaying.previous() }
                    Key { main: true; icon: NowPlaying.isPlaying ? "pause" : "play_arrow"; onTapped: NowPlaying.togglePlaying() }
                    Key { anchors.verticalCenter: parent.verticalCenter; icon: "skip_next"; onTapped: NowPlaying.next() }
                }
            }
        }
        Item {
            visible: root.length > 0
            width: parent.width; height: 32
            BarText { id: now; anchors.verticalCenter: parent.verticalCenter; width: 40; text: root.clock(seek.isDragging ? seek.value : root.at); color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
            WavySeekBar {
                id: seek
                anchors { left: now.right; right: all.left; leftMargin: 4; rightMargin: 4 } height: 26
                from: 0; to: root.length; playing: NowPlaying.isPlaying; waveColor: BarStyle.accent; active: root.visible
                property bool settling: false
                Timer { id: landed; interval: 900; onTriggered: seek.settling = false }
                onMoved: v => { if (!(root.p?.canSeek ?? true)) return; settling = true; landed.restart(); value = v; root.p.position = v; root.at = v }
                Binding { target: seek; property: "value"; value: root.at; when: !seek.isDragging && !seek.settling; restoreMode: Binding.RestoreNone }
            }
            BarText { id: all; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: 40; horizontalAlignment: Text.AlignRight; text: root.clock(root.length); color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
        }
        // more than one thing can play: which one these buttons are for
        Flow {
            visible: !NowPlaying.useOrbit && MprisController.players.length > 1
            width: parent.width; spacing: 6
            Repeater {
                model: ScriptModel { values: [...MprisController.players] }
                delegate: Chip { required property MprisPlayer modelData; text: modelData.identity || "Player"; on: modelData === root.p; onTapped: MprisController.setActivePlayer(modelData) }
            }
        }
        Item {
            width: parent.width; height: 38
            Segments {
                width: parent.width - (sw.visible ? 60 : 0)
                items: [{ v: "eq", t: "Equaliser", i: "tune" }, { v: "lyrics", t: "Lyrics", i: "lyrics" }]
                value: root.page; onPicked: v => root.page = v
            }
            BarSwitch { id: sw; visible: root.page === "eq"; anchors { right: parent.right; verticalCenter: parent.verticalCenter } checked: Equaliser.on; onToggled: Equaliser.set("on", !Equaliser.on) }
        }
        Column {
            visible: root.page === "eq"; width: parent.width; spacing: 14
            BarText { visible: Equaliser.failed; width: parent.width; wrapMode: Text.Wrap; color: BarStyle.danger; text: "The equaliser could not start. It needs PipeWire with pipewire-audio installed." }
            EqCurve { width: parent.width; live: root.visible && root.page === "eq" && NowPlaying.isPlaying }
            Flow {
                width: parent.width; spacing: 6
                Repeater { model: Equaliser.presets; delegate: Chip { required property var modelData; pad: 8; text: modelData.t; on: Equaliser.on && Equaliser.preset === modelData.t; onTapped: Equaliser.use(modelData.b) } }
            }
            Item {
                width: parent.width; height: 34; opacity: Equaliser.on ? 1 : 0.45; enabled: Equaliser.on
                BarText { id: lb; anchors.verticalCenter: parent.verticalCenter; text: "Left"; color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
                Item {
                    id: bal
                    anchors { left: lb.right; right: rb.left; leftMargin: 12; rightMargin: 12 } height: parent.height
                    property int held: Equaliser.balance
                    readonly property int v: bm.pressed ? held : Equaliser.balance
                    readonly property real knob: width * (v + 100) / 200
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 6; radius: 3; color: BarStyle.cardHigh }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; x: Math.min(parent.width / 2, bal.knob); width: Math.abs(bal.knob - parent.width / 2); height: 6; radius: 3; color: BarStyle.accent }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; x: bal.knob - 8; width: 16; height: 16; radius: 8; color: BarStyle.accent }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    MouseArea {
                        id: bm
                        anchors { fill: parent; leftMargin: -8; rightMargin: -8 } preventStealing: true
                        // the middle holds on a little, it is where most people want it
                        function put(x: real): void { const n = Math.round(Math.max(-100, Math.min(100, (x - 8) / bal.width * 200 - 100))); bal.held = Math.abs(n) < 7 ? 0 : n; Equaliser.set("balance", bal.held) }
                        onPressed: m => put(m.x); onPositionChanged: m => { if (pressed) put(m.x) }
                    }
                }
                BarText { id: rb; anchors { right: opts.left; rightMargin: 16; verticalCenter: parent.verticalCenter } text: "Right"; color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
                Row {
                    id: opts
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 6
                    Chip { text: "Mono"; on: Equaliser.mono; onTapped: Equaliser.set("mono", !Equaliser.mono) }
                    Chip { text: "Swap sides"; on: Equaliser.swap; onTapped: Equaliser.set("swap", !Equaliser.swap) }
                }
            }
        }
        Item {
            visible: root.page === "lyrics"; width: parent.width; height: 300
            LyricsView { anchors.fill: parent; baseActiveFont: BarStyle.px(17); activeLineColor: BarStyle.accent; inactiveLineColor: BarStyle.text; fontFamily: Ilya.ThemeBackend.fontFamily }
            BarText { visible: !Ilya.Lyrics.hasLyrics; anchors.centerIn: parent; color: BarStyle.subtext; text: !root.has ? "Nothing playing" : Ilya.Lyrics.loading ? "Looking for the words…" : "No words found for this song" }
        }
    }
}
