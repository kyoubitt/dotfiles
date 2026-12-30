import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Widgets
import qs
import qs.services
import qs.modules.common
import "ilya" as Ilya

// One item in a bar tab: an icon, a number where the number says something, nothing else, and no box round it. One light
// per tab (BarGlow) slides to the item under the pointer and rests on the open one. Colour means something wants you.
Item {
    id: root

    property string kind: ""
    property int barHeight: BarStyle.barHeight
    property bool preview: false

    readonly property bool lit: !preview && BarState.litItem === kind
    readonly property color ink: BarStyle.text
    readonly property color inkSoft: BarStyle.subtext
    property var glow: null                    // the tab's light
    property bool alone: false                 // nothing else sits in this tab
    property string icon: ""
    property string label: ""
    property bool dim: false
    property real iconFill: 0
    property string tip: ""
    property int labelWidth: 0                 // room for the widest label, so the tab doesn't twitch as numbers change
    readonly property bool shows: kind === "bat" ? (Battery.available || preview) : true

    visible: shows
    width: !shows ? 0 : body.item?.implicitWidth ?? 0
    height: barHeight

    function press(): void {}
    function open(what: string): void { Ilya.Popups.toggle(what, root) }

    // the place the light goes to
    component Chip: Item {
        id: chip
        property bool on: false
        property bool hot: false
        property bool whole: false
        height: root.barHeight
        onOnChanged: root.glow?.mark(chip, on)
        onHotChanged: root.glow?.hover(chip, hot)
        Component.onDestruction: { root.glow?.mark(chip, false); root.glow?.hover(chip, false) }
    }

    // icon and optional number: every status item is this
    component Status: Item {
        id: st
        property string icon: ""
        property string label: ""
        property int number: -1            // shown instead of the label, rolling
        property bool dim: false
        property real fill: 0
        property string tip: ""
        property color tone: root.ink
        property bool news: false           // something new: the number is coloured
        property Component art: null         // drawn instead of the icon
        signal tapped()
        signal alternate()
        signal wheeled(var w)
        signal slid(real by)                // a finger along it, in notches
        implicitWidth: line.width + 18; height: root.barHeight
        Chip { width: parent.width; on: root.lit; hot: ma.containsMouse }
        Row {
            id: line
            anchors.centerIn: parent; spacing: 6
            BarIcon { visible: !st.art; anchors.verticalCenter: parent.verticalCenter; name: st.icon; size: 18; fill: st.fill; color: st.dim ? BarStyle.faint : st.tone }
            Loader { visible: !!st.art; anchors.verticalCenter: parent.verticalCenter; sourceComponent: st.art }
            BarText { visible: st.label !== ""; anchors.verticalCenter: parent.verticalCenter; text: st.label; font.weight: st.news ? Font.DemiBold : Font.Normal; color: st.news ? BarStyle.accent : st.dim ? BarStyle.faint : root.ink }
            RollingNumber { visible: st.number >= 0; anchors.verticalCenter: parent.verticalCenter; value: Math.max(0, st.number); color: st.dim ? BarStyle.faint : root.ink }
        }
        MouseArea {
            id: ma
            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: !root.preview
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onClicked: m => { if (m.button === Qt.LeftButton) st.tapped(); else st.alternate() }
            onWheel: w => st.wheeled(w)
            onPressAndHold: m => { if (BarState.touch) st.alternate() }
        }
        // a finger slides along it
        DragHandler {
            property real at: 0
            target: null; acceptedDevices: PointerDevice.TouchScreen; yAxis.enabled: false; enabled: !root.preview
            onActiveChanged: { at = 0; BarState.touched() }
            onActiveTranslationChanged: if (active) { st.slid((activeTranslation.x - at) / 7); at = activeTranslation.x }
        }
        BarTip { text: st.tip; external: ma.containsMouse }
    }

    Loader {
        id: body
        sourceComponent: ({ left: cTools, workspaces: cSpaces, media: cMedia, timedate: cClock, dnd: cBell, clip: cClip, wifi: cWifi, bt: cBt, vol: cVol, bat: cBat, rec: cRec, caps: cCaps })[root.kind] ?? null
    }

    Component {
        id: cTools
        Row {
            Repeater {
                model: [{ i: "settings", k: "settings", t: "Settings" }, { i: "search", k: "launcher", t: "Apps" }]
                delegate: Item {
                    id: tool
                    required property var modelData
                    width: 34; height: root.barHeight
                    Chip { width: parent.width; hot: tma.containsMouse }
                    BarIcon { anchors.centerIn: parent; name: tool.modelData.i; size: 18; color: tma.containsMouse ? BarStyle.text : BarStyle.subtext }
                    MouseArea { id: tma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: !root.preview; onClicked: Ilya.Popups.toggle(tool.modelData.k, root) }
                    BarTip { text: tool.modelData.t; external: tma.containsMouse }
                }
            }
        }
    }

    // the workspaces of this screen: small dots, the one in use a wide accent pill
    Component {
        id: cSpaces
        Item {
            id: ws
            readonly property string output: root.QsWindow.window?.screen?.name ?? NiriService.currentOutput
            readonly property var list: (NiriService.allWorkspaces ?? []).filter(w => w.output === ws.output).sort((a, b) => a.idx - b.idx)
            implicitWidth: dots.width + 16; height: root.barHeight
            Row {
                id: dots
                anchors.centerIn: parent; spacing: 0
                Repeater {
                    model: ws.list.length
                    delegate: Item {
                        id: dot
                        required property int index
                        readonly property var w: ws.list[index]
                        readonly property bool used: (NiriService.windows ?? []).some(n => n.workspace_id === dot.w?.id)
                        width: pip.width + 8; height: root.barHeight
                        Rectangle {
                            id: pip
                            anchors.centerIn: parent
                            width: dot.w?.is_active ? 22 : 8; height: 8; radius: 4
                            color: dot.w?.is_active ? BarStyle.text : dot.used ? BarStyle.faint : BarStyle.cardHigh
                            Behavior on width { NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: BarStyle.motionNormal } }
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; enabled: !root.preview; onClicked: NiriService.switchToWorkspace(dot.w.idx) }
                    }
                }
            }
        }
    }

    // the song: its cover, a few bars that move with it, and the title, which makes room for the controls under a pointer
    Component {
        id: cMedia
        Item {
            id: med
            readonly property var p: NowPlaying.player
            readonly property bool has: root.preview || (p?.trackTitle ?? "") !== ""
            readonly property var opts: Config.options?.bars?.song ?? ({})
            readonly property bool open: has && (mma.containsMouse || keys.hovered) && !root.preview && !BarState.touch
            readonly property color tone: root.ink
            // nothing chosen would leave nothing to click
            readonly property bool bare: !(opts.cover ?? true) && !(opts.bars ?? true) && !(opts.title ?? true)
            implicitWidth: line.width + 18; height: root.barHeight
            Chip { width: parent.width; on: root.lit; hot: mma.containsMouse }
            MouseArea {
                id: mma
                property real travelled: 0
                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: !root.preview
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                onClicked: m => { if (m.button === Qt.LeftButton) root.open("media"); else med.p?.togglePlaying() }
                onPressAndHold: if (BarState.touch) med.p?.togglePlaying()
                onWheel: w => { travelled += w.angleDelta.y; if (Math.abs(travelled) < 120) return; if (travelled > 0) med.p?.previous(); else med.p?.next(); travelled = 0 }
            }
            DragHandler {
                target: null; acceptedDevices: PointerDevice.TouchScreen; yAxis.enabled: false; enabled: !root.preview
                property real gone: 0
                onActiveTranslationChanged: if (active) gone = activeTranslation.x
                onActiveChanged: { BarState.touched(); if (active) gone = 0; else if (gone > 40) med.p?.previous(); else if (gone < -40) med.p?.next() }
            }
            Row {
                id: line
                x: 9; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                ClippingRectangle {
                    visible: med.opts.cover ?? true
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22; height: 22; radius: Math.min(11, Math.round(7 * BarStyle.corners)); color: BarStyle.cardHigh
                    Image { id: art; anchors.fill: parent; source: root.preview ? "" : String(med.p?.trackArtUrl ?? ""); sourceSize: Qt.size(44, 44); fillMode: Image.PreserveAspectCrop; asynchronous: true }
                    BarIcon { visible: art.status !== Image.Ready; anchors.centerIn: parent; name: "music_note"; size: 14; color: med.tone }
                }
                BarIcon { visible: med.bare; anchors.verticalCenter: parent.verticalCenter; name: "music_note"; size: 18; color: med.tone }
                SoundWave { visible: med.has && (med.opts.bars ?? true); anchors.verticalCenter: parent.verticalCenter; width: 34; height: 22; parts: 4; gain: 2.4; waves: 2; glow: 2.5; other: WallustTheme.tones[1]; live: visible && NowPlaying.isPlaying && !root.preview; color: med.tone; opacity: NowPlaying.isPlaying || root.preview ? 1 : 0.5 }
                Item {
                    id: words
                    visible: width > 0
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property real full: med.opts.title ?? true ? med.has && !root.preview ? 170 : Math.min(song.implicitWidth + 1, 170) : 0      // one width for every song, so what stands beside it keeps its place
                    width: Math.max(full, med.open ? controls.width : 0); height: 26
                    Behavior on width { NumberAnimation { duration: BarStyle.motionNormal; easing.type: BarStyle.settle; easing.overshoot: 0.6 } }
                    BarText {
                        id: song
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, med.open ? words.width - controls.width - 8 : words.full); elide: Text.ElideRight
                        visible: words.full > 0 && width > 14
                        text: root.preview ? "Song title" : med.has ? med.p.trackTitle : "Nothing playing"
                        color: root.ink; opacity: med.has ? 1 : 0.7
                    }
                    Row {
                        id: controls
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        opacity: med.open ? 1 : 0; visible: opacity > 0.01
                        Behavior on opacity { NumberAnimation { duration: BarStyle.motionFast } }
                        HoverHandler { id: keys }
                        Repeater {
                            model: [{ i: "skip_previous", f: () => med.p?.previous() }, { i: NowPlaying.isPlaying ? "pause" : "play_arrow", f: () => med.p?.togglePlaying() }, { i: "skip_next", f: () => med.p?.next() }]
                            delegate: Item {
                                id: key
                                required property var modelData
                                width: 24; height: 26
                                BarIcon { anchors.centerIn: parent; name: key.modelData.i; size: 18; fill: 1; color: root.ink; opacity: kma.containsMouse ? 1 : 0.7 }
                                MouseArea { id: kma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: key.modelData.f() }
                            }
                        }
                    }
                }
            }
            BarTip { text: med.has ? (med.p?.trackArtist ?? "") : "Music and equaliser"; external: mma.containsMouse && !keys.hovered }
        }
    }

    // date, time and temperature: one item, and the only way in to the calendar and the weather
    Component {
        id: cClock
        Item {
            readonly property var opts: Config.options?.bars?.top ?? ({})
            implicitWidth: clockRow.width + 24; height: root.barHeight
            Chip { width: parent.width; on: root.lit; hot: cma.containsMouse; whole: root.alone }
            Row {
                id: clockRow
                anchors.centerIn: parent; spacing: 12
                // the panel below says all of it, larger
                opacity: !root.preview && !BarStyle.strip && GlobalStates.barPopup?.kind === "today" ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: BarStyle.motionFast } }
                // focusing: a ring that empties
                Canvas {
                    id: focusRing
                    visible: Focus.on; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18
                    readonly property real level: Focus.level
                    readonly property color ink: Focus.paused ? root.inkSoft : BarStyle.accent
                    onLevelChanged: requestPaint(); onInkChanged: requestPaint(); onVisibleChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d"); c.reset(); c.lineWidth = 3; c.lineCap = "round"
                        c.strokeStyle = Qt.alpha(ink, 0.25); c.beginPath(); c.arc(9, 9, 7, 0, 2 * Math.PI); c.stroke()
                        c.strokeStyle = ink; c.beginPath(); c.arc(9, 9, 7, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * Math.max(0.01, level)); c.stroke()
                    }
                }
                BarText { visible: parent.parent.opts.clockShowDate ?? true; anchors.verticalCenter: parent.verticalCenter; text: Qt.formatDate(DateTime.clock.date, "ddd d"); color: root.inkSoft }
                BarText { anchors.verticalCenter: parent.verticalCenter; text: DateTime.time; font.pixelSize: BarStyle.px(15); font.weight: Font.DemiBold; color: root.ink }
                BarText { visible: (parent.parent.opts.showWeather ?? true) && text !== "" && !text.startsWith("--"); anchors.verticalCenter: parent.verticalCenter; text: String(Weather.data?.temp ?? "").replace(/[CF]$/, ""); color: root.inkSoft }
            }
            MouseArea { id: cma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: !root.preview; onClicked: root.open("today") }
        }
    }

    Component {
        id: cBell
        Status {
            icon: Notifications.silent ? "notifications_off" : "notifications"
            label: Notifications.unread > 0 && !Notifications.silent ? String(Math.min(99, Notifications.unread)) : ""
            dim: Notifications.silent
            news: label !== ""
            tone: news ? BarStyle.accent : root.ink
            fill: news ? 1 : 0
            tip: Notifications.silent ? "Do not disturb is on" : "Notifications"
            onTapped: root.open("notifications")
            onAlternate: Notifications.toggleSilent()
        }
    }
    // Caps Lock is on: a small key with an A
    Component {
        id: cCaps
        Status {
            tip: "Caps Lock is on"
            art: Component { Rectangle { width: 18; height: 18; radius: 5; color: BarStyle.accent; BarText { anchors.centerIn: parent; text: "A"; font.pixelSize: 12; font.weight: Font.Bold; color: BarStyle.inkOnAccent } } }
        }
    }
    // while the screen is being recorded: a red dot, the time, how loud it is, pause and stop
    Component {
        id: cRec
        Item {
            id: rec
            readonly property bool held: BarTools.recordPhase === "paused"
            readonly property bool saving: BarTools.recordPhase === "saving"
            readonly property bool heard: (BarTools.recordWant.computer || BarTools.recordWant.mic) ?? false
            implicitWidth: pill.width + 10; height: root.barHeight
            component Small: Item {
                id: sm
                property string icon
                property string tip
                property color tone: root.ink
                signal tapped()
                width: 26; height: 28
                Rectangle { anchors.centerIn: parent; width: 24; height: 24; radius: 12; color: sma.containsMouse ? BarStyle.cardHigh : "transparent"; Behavior on color { ColorAnimation { duration: BarStyle.motionFast } } }
                BarIcon { anchors.centerIn: parent; name: sm.icon; size: 18; fill: 1; color: sm.tone }
                MouseArea { id: sma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sm.tapped() }
                BarTip { text: sm.tip; external: sma.containsMouse }
            }
            Rectangle {
                id: pill
                anchors.centerIn: parent
                width: line.width + 14; height: 28; radius: 14
                color: Qt.alpha(BarStyle.danger, rec.held ? 0.08 : 0.18)
                Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
                Row {
                    id: line
                    x: 10; height: parent.height; spacing: 7
                    Rectangle {
                        width: 9; height: 9; radius: 4.5; anchors.verticalCenter: parent.verticalCenter
                        color: rec.held ? BarStyle.faint : BarStyle.danger
                        SequentialAnimation on opacity { running: BarTools.recordPhase === "on"; loops: Animation.Infinite; NumberAnimation { to: 0.45; duration: 900; easing.type: Easing.InOutSine } NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine } }
                    }
                    BarText { anchors.verticalCenter: parent.verticalCenter; text: rec.saving ? "Saving" : BarTools.clock(BarTools.recordSeconds); font.weight: Font.DemiBold; font.features: ({ tnum: 1 }); color: rec.held ? root.inkSoft : root.ink }
                    Loader {
                        active: rec.heard && !rec.saving; visible: active; anchors.verticalCenter: parent.verticalCenter
                        sourceComponent: SoundLevel { on: BarTools.recordPhase === "on"; computer: BarTools.recordWant.computer ?? false; mic: BarTools.recordWant.mic ?? false }
                    }
                    Row {
                        visible: !rec.saving
                        Small { icon: rec.held ? "play_arrow" : "pause"; tip: rec.held ? "Go on" : "Pause"; onTapped: BarTools.pauseRecording() }
                        Small { icon: "stop"; tip: "Stop and save"; tone: BarStyle.danger; onTapped: BarTools.stopRecording() }
                    }
                }
            }
        }
    }
    Component {
        id: cClip
        Status { icon: "content_paste"; tip: "Clipboard"; onTapped: root.open("clipboard") }
    }
    Component {
        id: cWifi
        Status {
            icon: NetLink.iwd ? NetLink.icon : Network.materialSymbol
            dim: !(NetLink.iwd ? NetLink.connected || NetLink.ethUp : Network.ethernet || Network.networkName !== "")
            tip: (NetLink.iwd ? NetLink.ssid : Network.networkName) || (Network.ethernet ? "Wired" : "Not connected")
            onTapped: root.open("wifi")
        }
    }
    Component {
        id: cBt
        Status {
            readonly property bool on: Bluetooth.defaultAdapter?.enabled ?? false
            readonly property var device: Bluetooth.devices.values.find(d => d.connected) ?? null
            icon: !on ? "bluetooth_disabled" : device ? "bluetooth_connected" : "bluetooth"
            dim: !on
            tip: device ? device.name : on ? "Bluetooth on" : "Bluetooth off"
            onTapped: root.open("bt")
        }
    }
    Component {
        id: cVol
        Status {
            readonly property var a: Audio.sink?.audio ?? null
            readonly property real v: a?.volume ?? 0
            readonly property bool off: (a?.muted ?? false) || v <= 0
            icon: off ? "volume_off" : v < 0.5 ? "volume_down" : "volume_up"
            number: Math.round(roll.shown * 100)
            dim: off
            onTapped: root.open("volume")
            onAlternate: if (a) a.muted = !a.muted
            Roll { id: roll; value: v; onMoved: to => { if (!a) return; if (to > 0 && a.muted) a.muted = false; a.volume = to } }
            onWheeled: w => roll.wheel(w)
            onSlid: by => roll.add(by)
        }
    }
    Component {
        id: cBat
        Status {
            readonly property int pct: Math.round(Battery.percentage * 100)
            label: String(pct)
            art: Component { BarBattery { level: Battery.percentage; charging: Battery.isPluggedIn; tone: Battery.isPluggedIn ? root.ink : Battery.percentage <= 0.15 ? BarStyle.danger : Battery.percentage <= 0.3 ? BarStyle.warning : root.ink } }
            onTapped: root.open("battery")
        }
    }
}
