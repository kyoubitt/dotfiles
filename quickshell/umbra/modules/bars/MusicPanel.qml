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
            EqWave { id: curve; width: parent.width; live: root.visible && root.page === "eq" && NowPlaying.isPlaying }
            EqPresets { width: parent.width; onPicked: b => { Equaliser.use(b); curve.strike() } }
            // what is rarely changed folds away; when something is set there, the line says so
            Item {
                id: fold
                property bool open: false
                readonly property string said: [Equaliser.balance !== 0 ? Math.abs(Equaliser.balance) + "% " + (Equaliser.balance < 0 ? "left" : "right") : "", Equaliser.mono ? "mono" : "", Equaliser.swap ? "sides swapped" : ""].filter(t => t).join(", ")
                width: parent.width; height: 36
                BarHoverFill { anchors.fill: parent; radius: 18; hovered: fh.hovered; pressed: fm.pressed }
                BarText { id: fl; x: 14; anchors.verticalCenter: parent.verticalCenter; text: "More"; font.weight: Font.DemiBold }
                BarText { x: fl.x + fl.width + 10; anchors.verticalCenter: parent.verticalCenter; text: fold.said; color: BarStyle.subtext; visible: !fold.open }
                BarIcon { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } name: "expand_more"; size: 20; color: BarStyle.subtext; rotation: fold.open ? 180 : 0; Behavior on rotation { NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutCubic } } }
                HoverHandler { id: fh; cursorShape: Qt.PointingHandCursor }
                MouseArea { id: fm; anchors.fill: parent; onClicked: fold.open = !fold.open }
            }
            // left and right
            Rectangle {
                visible: fold.open; width: parent.width; height: 92; radius: BarStyle.radiusLarge; color: BarStyle.card
                opacity: Equaliser.on ? 1 : 0.6
                Behavior on opacity { NumberAnimation { duration: BarStyle.motionNormal } }
                BarText { x: 16; y: 12; text: "Left" ; color: BarStyle.subtext }
                BarText { anchors { right: parent.right; rightMargin: 16 } y: 12; text: "Right"; color: BarStyle.subtext }
                BarText { anchors.horizontalCenter: parent.horizontalCenter; y: 12; text: bal.v === 0 ? "Centred" : Math.abs(bal.v) + "% " + (bal.v < 0 ? "L" : "R"); font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
                Item {
                    id: bal
                    x: 26; y: 38; width: parent.width - 52; height: 44
                    property int held: Equaliser.balance
                    readonly property int v: bm.pressed ? held : Equaliser.balance
                    property real knob: width * (v + 100) / 200
                    Behavior on knob { enabled: !bm.pressed; NumberAnimation { duration: BarStyle.motionFast; easing.type: Easing.OutCubic } }
                    Rectangle { x: -10; anchors.verticalCenter: parent.verticalCenter; width: parent.width + 20; height: 20; radius: 10; color: BarStyle.cardHigh }
                    Repeater { model: 9; Rectangle { required property int index; x: bal.width * index / 8 - 1; anchors.verticalCenter: parent.verticalCenter; width: 2; height: index === 4 ? 12 : 6; radius: 1; color: Qt.alpha(BarStyle.text, index === 4 ? 0.5 : 0.22) } }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; x: Math.min(parent.width / 2, bal.knob); width: Math.abs(bal.knob - parent.width / 2); height: 20; color: BarStyle.accent }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; x: bal.knob - width / 2; width: bm.pressed ? 32 : 28; height: width; radius: width / 2; color: "#ffffff"; Behavior on width { NumberAnimation { duration: BarStyle.motionFast } } }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    MouseArea {
                        id: bm
                        anchors { fill: parent; leftMargin: -14; rightMargin: -14 } preventStealing: true
                        // the middle holds on a little, it is where most people want it
                        function put(x: real): void { const n = Math.round(Math.max(-100, Math.min(100, (x - 14) / bal.width * 200 - 100))); bal.held = Math.abs(n) < 7 ? 0 : n; Equaliser.set("balance", bal.held); if (!Equaliser.on) Equaliser.set("on", true) }
                        onPressed: m => put(m.x); onPositionChanged: m => { if (pressed) put(m.x) }
                        onDoubleClicked: Equaliser.set("balance", 0)
                        onWheel: w => { const n = Math.max(-100, Math.min(100, Equaliser.balance + (w.angleDelta.y > 0 ? 5 : -5))); Equaliser.set("balance", n) }
                    }
                }
            }
            Row {
                id: opts
                visible: fold.open
                width: parent.width; spacing: 8
                readonly property real each: Math.floor((width - 16) / 3)
                Chip { width: opts.each; height: 38; radius: 19; text: "Mono"; on: Equaliser.mono; onTapped: Equaliser.set("mono", !Equaliser.mono) }
                Chip { width: opts.each; height: 38; radius: 19; text: "Swap sides"; on: Equaliser.swap; onTapped: Equaliser.set("swap", !Equaliser.swap) }
                Chip { width: opts.each; height: 38; radius: 19; text: "Lightning"; on: Equaliser.kept?.lightning ?? true; onTapped: { Equaliser.set("lightning", !(Equaliser.kept?.lightning ?? true)); curve.strike() } }
            }
        }
        Item {
            visible: root.page === "lyrics"; width: parent.width; height: 300
            LyricsView { anchors.fill: parent; baseActiveFont: BarStyle.px(17); activeLineColor: BarStyle.accent; inactiveLineColor: BarStyle.text; fontFamily: Ilya.ThemeBackend.fontFamily }
            BarText { visible: !Ilya.Lyrics.hasLyrics; anchors.centerIn: parent; color: BarStyle.subtext; text: !root.has ? "Nothing playing" : Ilya.Lyrics.loading ? "Looking for the words…" : "No words found for this song" }
        }
    }
}
