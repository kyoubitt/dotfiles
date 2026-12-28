import QtQuick
import Quickshell
import Quickshell.Bluetooth
import qs
import qs.services
import qs.modules.common
import "ilya" as Ilya

// One item in a bar tab: an icon, a number where the number says something, nothing else. The item whose popup is open
// turns into a solid accent chip; that is the only colour in the bar.
Item {
    id: root

    property string kind: ""
    property int barHeight: BarStyle.barHeight
    property bool preview: false

    readonly property bool lit: !preview && BarState.litItem === kind
    readonly property color ink: lit ? BarStyle.onAccent : BarStyle.text
    readonly property color inkSoft: lit ? BarStyle.onAccent : BarStyle.subtext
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

    component Chip: Rectangle {
        property bool on: false
        property bool hot: false
        height: root.barHeight - 10; radius: BarStyle.radiusSmall
        anchors.verticalCenter: parent?.verticalCenter
        color: on ? BarStyle.accent : hot ? BarStyle.hoverFill : "transparent"
        Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
    }

    // icon and optional number: every status item is this
    component Status: Item {
        id: st
        property string icon: ""
        property string label: ""
        property bool dim: false
        property real fill: 0
        property string tip: ""
        property color tone: root.ink
        signal tapped()
        signal alternate()
        signal wheeled(int dir)
        implicitWidth: line.width + 16; height: root.barHeight
        Chip { width: parent.width; on: root.lit; hot: ma.containsMouse }
        Row {
            id: line
            anchors.centerIn: parent; spacing: 6
            BarIcon { anchors.verticalCenter: parent.verticalCenter; name: st.icon; size: 18; fill: st.fill; color: root.lit ? root.ink : st.dim ? BarStyle.faint : st.tone }
            BarText { visible: st.label !== ""; anchors.verticalCenter: parent.verticalCenter; text: st.label; color: root.lit ? root.ink : st.dim ? BarStyle.faint : root.ink }
        }
        MouseArea {
            id: ma
            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: !root.preview
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onClicked: m => { if (m.button === Qt.LeftButton) st.tapped(); else st.alternate() }
            onWheel: w => st.wheeled(w.angleDelta.y > 0 ? 1 : -1)
        }
        BarTip { text: st.tip; external: ma.containsMouse }
    }

    Loader {
        id: body
        sourceComponent: ({ left: cTools, workspaces: cSpaces, media: cMedia, timedate: cClock, dnd: cBell, wifi: cWifi, bt: cBt, vol: cVol, bat: cBat })[root.kind] ?? null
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
                            color: dot.w?.is_active ? BarStyle.accent : dot.used ? BarStyle.subtext : BarStyle.cardHigh
                            Behavior on width { NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: BarStyle.motionNormal } }
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; enabled: !root.preview; onClicked: NiriService.switchToWorkspace(dot.w.idx) }
                    }
                }
            }
        }
    }

    Component {
        id: cMedia
        Item {
            id: med
            readonly property var p: NowPlaying.player
            readonly property bool has: root.preview || (p?.trackTitle ?? "") !== ""
            implicitWidth: has ? song.width + 40 : 0; height: root.barHeight
            visible: has
            Chip { width: parent.width; on: root.lit; hot: mma.containsMouse }
            BarIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: NowPlaying.isPlaying ? "graphic_eq" : "music_note"; size: 18; color: root.lit ? root.ink : NowPlaying.isPlaying ? BarStyle.accent : BarStyle.subtext }
            BarText {
                id: song
                x: 32; anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth + 1, 210); elide: Text.ElideRight
                text: root.preview ? "Song title" : (med.p?.trackTitle ?? "")
                color: root.ink
            }
            MouseArea {
                id: mma
                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: !root.preview
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                onClicked: m => { if (m.button === Qt.LeftButton) root.open("media"); else med.p?.togglePlaying() }
                onWheel: w => { if (w.angleDelta.y > 0) med.p?.previous(); else med.p?.next() }
            }
            BarTip { text: med.p?.trackArtist ?? ""; external: mma.containsMouse }
        }
    }

    // date, time and temperature: one item, and the only way in to the calendar and the weather
    Component {
        id: cClock
        Item {
            readonly property var opts: Config.options?.bars?.top ?? ({})
            implicitWidth: clockRow.width + 24; height: root.barHeight
            Chip { width: parent.width; on: root.lit; hot: cma.containsMouse }
            Row {
                id: clockRow
                anchors.centerIn: parent; spacing: 12
                BarText { visible: parent.parent.opts.clockShowDate ?? true; anchors.verticalCenter: parent.verticalCenter; text: Qt.formatDate(DateTime.clock.date, "ddd d"); color: root.inkSoft }
                BarText { anchors.verticalCenter: parent.verticalCenter; text: DateTime.time; font.pixelSize: 15; font.weight: Font.Bold; color: root.ink }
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
            tip: Notifications.silent ? "Do not disturb is on" : "Notifications"
            onTapped: BarState.toggleSidebar("right")
            onAlternate: Notifications.toggleSilent()
        }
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
            label: String(Math.round(v * 100))
            dim: off
            onTapped: root.open("volume")
            onAlternate: if (a) a.muted = !a.muted
            onWheeled: dir => { if (a) a.volume = Math.max(0, Math.min(1, v + dir * 0.02)) }
        }
    }
    Component {
        id: cBat
        Status {
            readonly property int pct: Math.round(Battery.percentage * 100)
            icon: Battery.isPluggedIn ? "battery_charging_full" : pct > 90 ? "battery_full" : "battery_" + Math.max(0, Math.min(6, Math.round(pct / 100 * 7))) + "_bar"
            fill: 1
            label: String(pct)
            tone: Battery.isPluggedIn ? BarStyle.success : pct <= 15 ? BarStyle.danger : pct <= 30 ? BarStyle.warning : root.ink
            onTapped: root.open("battery")
        }
    }
}
