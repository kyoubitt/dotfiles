pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Bluetooth
import qs
import qs.services
import qs.modules.common
import qs.modules.desktopWidgets
import "ilya" as Ilya

// One popup at a time, grown out of a bar tab (GlobalStates.barPopup): today, media, volume, network, battery and
// system details. Click outside or Escape closes it. The desktop menu is the one popup that opens at the pointer.
Scope {
    id: root

    readonly property var popup: GlobalStates.barPopup
    property bool wasOpen: false
    property var lastSpec: null
    property string lastSide: "middle"

    readonly property bool overview: NiriService.inOverview
    onOverviewChanged: if (overview) GlobalStates.barPopup = null

    // `ipc call barpopup open <kind>` opens a popup centred on the screen's top; `close` closes it.
    IpcHandler {
        target: "barpopup"
        function open(kind: string): void { BarState.sidebar = ""; GlobalStates.barPopup = { kind: root.names[kind] ?? kind, x: 960, side: "", tab: "" } }
        function close(): void { GlobalStates.barPopup = null }
        function toggle(kind: string): void { if (root.kind === (root.names[kind] ?? kind)) close(); else open(kind) }
    }

    // Every popup is one of the bar's tabs grown down: file, size, and which tab it belongs to when nothing was clicked.
    // h 0 takes the content's own height.
    readonly property var kinds: ({
        today: { src: Qt.resolvedUrl("TodayPopup.qml"), w: 1000, h: 0, at: "middle" },
        media: { src: Qt.resolvedUrl("ilya/media/MusicPopup.qml"), w: 625, h: 565, at: "left" },
        volume: { src: Qt.resolvedUrl("ilya/volume/VolumePopup.qml"), w: 410, h: 0, at: "right" },
        network: { src: Qt.resolvedUrl("ilya/network/NetworkPopup.qml"), w: 600, h: 460, at: "right" },
        battery: { src: Qt.resolvedUrl("ilya/battery/BatteryPopup.qml"), w: 440, h: 0, at: "right" },
        system: { src: Qt.resolvedUrl("ilya/syspanel/SystemPanel.qml"), w: 440, h: 0, at: "right" },
        notifications: { src: Qt.resolvedUrl("NotificationCentre.qml"), w: 420, h: 0, at: "right" },
        sysmon: { src: Qt.resolvedUrl("ilya/sysmon/SystemMonitorPopup.qml"), w: 520, h: 0, at: "right" }
    })
    // other names people and old keybinds use
    readonly property var names: ({ calendar: "today", weather: "today", clock: "today", brightness: "system" })
    readonly property string kind: names[popup?.kind ?? ""] ?? (popup?.kind ?? "")
    readonly property var spec: kinds[kind] ?? null
    readonly property string side: spec ? (popup?.side || spec.at) : ""
    readonly property int top: BarStyle.barHeight
    function place(side: string, w: real, full: real): real { return side === "left" ? 0 : side === "right" ? full - w : Math.round((full - w) / 2) }
    function close(): void { GlobalStates.barPopup = null }

    // Created once and shown/hidden, so a click never waits for the window to be built.
    Item {
        PanelWindow {
            id: win
            visible: (root.popup !== null || BarState.left.p + BarState.middle.p + BarState.right.p > 0.001) && !NiriService.inOverview && !GlobalStates.screenLocked
            screen: Quickshell.screens.find(s => s.name === GlobalStates.focusedScreen?.name) ?? Quickshell.screens[0]
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            anchors { left: true; right: true; top: true; bottom: true }
            WlrLayershell.namespace: "quickshell:umbra-bar-popup"
            WlrLayershell.layer: BarState.covered ? WlrLayer.Overlay : WlrLayer.Top
            onVisibleChanged: if (!visible) { BarState.popupTaken = false; handover.seen = 0 }
            // today is steered with the arrow keys, so it takes them as it opens
            WlrLayershell.keyboardFocus: root.kind === "today" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand

            // The bar strip stays clickable, so another bar item can be pressed while a popup is open.
            mask: Region { item: backdrop }
            MouseArea {
                id: backdrop; y: root.top; width: parent.width; height: parent.height - root.top
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                // a right-click elsewhere while the desktop menu is open moves it there; any other click just closes
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton && root.popup?.kind === "desktopmenu") {
                        const x = Math.round(mouse.x), y = Math.round(mouse.y + root.top)
                        GlobalStates.barPopup = null
                        Qt.callLater(() => { GlobalStates.barPopup = { kind: "desktopmenu", x: x, y: y, tab: "" } })
                    } else root.close()
                }
            }
            // two drawn frames, then the bar hands its glass over
            FrameAnimation {
                id: handover
                property int seen: 0
                running: win.visible && seen < 3
                onTriggered: if (++seen > 2) BarState.popupTaken = true
            }
            Item { focus: true; Keys.onEscapePressed: root.close() }

            Shortcut { sequence: "Escape"; enabled: root.popup !== null; onActivated: root.close() }

            // Each tab and what has grown out of it. Two can be on screen for a moment, one leaving while the other arrives.
            component Fall: GlassSheet {
                required property string side
                readonly property var sheet: BarState.sheet(side)
                visible: sheet.p > 0.001
                color: BarStyle.pouring(sheet.p)
                readonly property real from: BarStyle.strip ? BarStyle.barHeight : 0
                y: from; width: sheet.width; height: root.top - from + sheet.drop
                x: root.place(side, width, win.width)
                cornerStart: side === "left"; cornerEnd: side === "right"
            }
            Fall { id: fallLeft; side: "left" }
            Fall { id: fallMiddle; side: "middle" }
            Fall { id: fallRight; side: "right" }
            BackgroundEffect.blurRegion: Region {
                SheetBlur { sheet: fallLeft }
                SheetBlur { sheet: fallMiddle }
                SheetBlur { sheet: fallRight }
                Region { item: BarStyle.blur && (card.visible) ? card : null; radius: BarStyle.radiusLarge }
            }

            // The content keeps its full size and is uncovered as the sheet grows over it.
            Item {
                id: stage
                readonly property var sheet: BarState.sheet(root.lastSide)
                clip: true
                y: root.top; width: sheet.width; height: sheet.drop
                x: root.place(root.lastSide, width, win.width)
                visible: pl.active
                readonly property real enter: Math.max(0, Math.min(1, sheet.p * 4))
                opacity: enter
                MouseArea { anchors.fill: parent }
                TouchSense {}
                // push it back up to close it
                DragHandler {
                    id: push
                    property real up: 0
                    target: null; acceptedDevices: PointerDevice.TouchScreen; xAxis.enabled: false; dragThreshold: 24
                    onActiveTranslationChanged: if (active) up = -activeTranslation.y
                    onActiveChanged: if (active) up = 0; else if (up > 70) root.close()
                }
                Loader {
                    id: pl
                    active: false
                    width: item?.contentWidth ?? root.lastSpec?.w ?? 0
                    height: root.lastSpec ? (root.lastSpec.h > 0 ? root.lastSpec.h : Math.min(win.height - root.top - 24, item?.contentHeight ?? 420)) : 0
                    x: root.lastSide === "left" ? 0 : root.lastSide === "right" ? parent.width - width : Math.round((parent.width - width) / 2)
                    y: Math.round((1 - stage.enter) * 14)
                    onLoaded: { item.visible = true; if (root.popup?.tab && item.gotoTab) item.gotoTab(root.popup.tab) }
                }
                Binding { target: stage.sheet; property: "w"; value: pl.width; when: pl.active && root.spec !== null }
                Binding { target: stage.sheet; property: "h"; value: pl.height; when: pl.active && root.spec !== null }
                Connections {
                    target: stage.sheet
                    function onPChanged(): void { if (stage.sheet.p < 0.001 && !root.spec) pl.active = false }
                }
            }
            Connections {
                target: root
                function onPopupChanged() {
                    if (root.popup && !root.wasOpen) Ilya.Sounds.popupOpened()
                    else if (!root.popup && root.wasOpen) Ilya.Sounds.popupClosed()
                    root.wasOpen = !!root.popup
                    if (root.spec) {
                        root.lastSpec = root.spec
                        root.lastSide = root.side
                        if (pl.source !== root.spec.src) { pl.active = false; pl.source = root.spec.src }
                        pl.active = true
                        if (pl.item) { pl.item.visible = true; if (root.popup.tab && pl.item.gotoTab) pl.item.gotoTab(root.popup.tab) }
                    }
                    for (const s of ["left", "middle", "right"]) BarState.sheet(s).open = root.spec !== null && root.side === s
                }
            }

            Rectangle {
                id: card
                visible: root.spec === null && body.sourceComponent !== null
                readonly property int pad: 14
                width: Math.max(220, body.implicitWidth + 2 * pad)
                height: body.implicitHeight + 2 * pad
                readonly property bool atPointer: root.popup?.y !== undefined
                x: atPointer ? Math.round(Math.max(8, Math.min(win.width - width - 8, root.popup?.x ?? 0)))
                             : Math.round(Math.max(8, Math.min(win.width - width - 8, (root.popup?.x ?? 0) - width / 2)))
                y: atPointer ? Math.round(Math.max(8, Math.min(win.height - height - 8, root.popup?.y ?? 0))) : root.top + 8
                transformOrigin: Item.TopLeft
                scale: open ? 1 : 0.9
                Behavior on scale { NumberAnimation { duration: BarStyle.ms(150); easing.type: Easing.OutBack; easing.overshoot: 1.05 } }
                radius: BarStyle.radiusLarge
                antialiasing: true
                color: "transparent"
                GlassPane { anchors.fill: parent; radius: card.radius }
                opacity: 0
                property real slide: 8
                transform: Translate { y: card.slide }
                readonly property bool open: win.visible
                onOpenChanged: { opacity = open ? 1 : 0; slide = open ? 0 : 8 }
                Behavior on opacity { NumberAnimation { duration: BarStyle.ms(100); easing.type: Easing.OutCubic } }
                Behavior on slide { NumberAnimation { duration: BarStyle.ms(100); easing.type: Easing.OutCubic } }
                MouseArea { anchors.fill: parent }

                Loader {
                    id: body
                    x: card.pad; y: card.pad
                    property real implicitWidth: item?.implicitWidth ?? 0
                    property real implicitHeight: item?.implicitHeight ?? 0
                    sourceComponent: ({ clipboard: clipboard, desktopmenu: desktopmenu })[root.popup?.kind ?? ""] ?? null
                }
            }

            // The desktop menu, after ilyamiro's: right-click the bare desktop, or a desktop widget.
            Component {
                id: desktopmenu
                Column {
                    id: dm
                    spacing: 6
                    readonly property string widget: root.popup?.widget ?? ""
                    function run(f) { Ilya.Sounds.playSfx("reusables/clickbutton/click.wav", 0.6); root.close(); f() }
                    readonly property var icons: [
                        { i: "shuffle", t: "Shuffle", f: () => Quickshell.execDetached(["qs", "ipc", "--pid", String(Quickshell.processId), "call", "wallpaper", "random"]) },
                        { i: "bedtime", t: Hyprsunset.active ? "Night on" : "Night", on: Hyprsunset.active, f: () => Hyprsunset.toggle() },
                        { i: "refresh", t: "Reload", f: () => Quickshell.reload(false) },
                        { i: "lock", t: "Lock", f: () => Quickshell.execDetached(["qs", "ipc", "--pid", String(Quickshell.processId), "call", "lockScreen", "lock"]) }
                    ]
                    readonly property var rows: widget !== "" ? [
                        { i: "tune", t: "Edit widgets", f: () => Quickshell.execDetached(["qs", "ipc", "--pid", String(Quickshell.processId), "call", "widgetboard", "open"]) },
                        { i: "delete", t: "Remove this widget", danger: true, f: () => DesktopWidgets.set(dm.widget, false) }
                    ] : [
                        { i: "wallpaper", t: "Select wallpaper", f: () => Quickshell.execDetached(["qs", "ipc", "--pid", String(Quickshell.processId), "call", "wallpaper", "toggle"]) },
                        { i: "widgets", t: "Widget editor", f: () => Quickshell.execDetached(["qs", "ipc", "--pid", String(Quickshell.processId), "call", "widgetboard", "open"]) },
                        { i: "palette", t: "Colours", f: () => Quickshell.execDetached(["qs", "ipc", "--pid", String(Quickshell.processId), "call", "settings", "page", "Colours"]) },
                        { i: "settings", t: "Settings", f: () => { GlobalStates.settingsOpen = true } }
                    ]
                    // every part eases in one after another once the card has opened
                    component Enter: SequentialAnimation {
                        id: en
                        property Item target
                        property int order: 0
                        running: true
                        PropertyAction { target: en.target; property: "opacity"; value: 0 }
                        PauseAnimation { duration: 50 + en.order * 32 }
                        NumberAnimation { target: en.target; property: "opacity"; to: 1; duration: BarStyle.ms(180); easing.type: Easing.OutCubic }
                    }
                    Row {
                        id: iconRow
                        visible: dm.widget === ""
                        spacing: 6
                        Repeater {
                            model: dm.icons
                            delegate: Item {
                                id: ib
                                required property var modelData
                                required property int index
                                width: 56; height: 62
                                Enter { target: ib; order: ib.index }
                                Rectangle {
                                    id: ibBg
                                    anchors.fill: parent; radius: BarStyle.radiusSmall
                                    color: ima.pressed ? BarStyle.pressFill : (ib.modelData.on ? BarStyle.accent : (ima.containsMouse ? BarStyle.hoverFill : BarStyle.card))
                                    scale: ima.pressed ? 0.95 : 1
                                    Behavior on color { ColorAnimation { duration: BarStyle.ms(120) } }
                                    Behavior on scale { NumberAnimation { duration: BarStyle.ms(120); easing.type: Easing.OutCubic } }
                                    Column {
                                        anchors.centerIn: parent; spacing: 4
                                        BarIcon { anchors.horizontalCenter: parent.horizontalCenter; name: ib.modelData.i; size: 22; color: ib.modelData.on ? BarStyle.onAccent : BarStyle.text }
                                        BarText { anchors.horizontalCenter: parent.horizontalCenter; text: ib.modelData.t; font.pixelSize: BarStyle.px(11); color: ib.modelData.on ? BarStyle.onAccent : BarStyle.subtext }
                                    }
                                }
                                MouseArea { id: ima; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: dm.run(ib.modelData.f) }
                            }
                        }
                    }
                    Repeater {
                        model: dm.rows
                        delegate: Item {
                            id: rw
                            required property var modelData
                            required property int index
                            width: 236; height: 42
                            Enter { target: rw; order: (dm.widget === "" ? 4 : 0) + rw.index }
                            Rectangle {
                                anchors.fill: parent; radius: BarStyle.radiusSmall
                                color: rma.pressed ? BarStyle.pressFill : rma.containsMouse ? (rw.modelData.danger ? Qt.alpha(BarStyle.danger, 0.18) : BarStyle.hoverFill) : "transparent"
                                scale: rma.pressed ? 0.98 : 1
                                Behavior on color { ColorAnimation { duration: BarStyle.ms(120) } }
                                Behavior on scale { NumberAnimation { duration: BarStyle.ms(120); easing.type: Easing.OutCubic } }
                            }
                            // the icon sits in a small tile that takes the accent while the row is under the pointer
                            Rectangle {
                                x: 6; anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30; radius: 10
                                color: rma.containsMouse ? (rw.modelData.danger ? Qt.alpha(BarStyle.danger, 0.22) : BarStyle.accentContainer) : "transparent"
                                Behavior on color { ColorAnimation { duration: BarStyle.ms(120) } }
                                BarIcon { anchors.centerIn: parent; name: rw.modelData.i; size: 20; color: rw.modelData.danger ? BarStyle.danger : BarStyle.accent }
                            }
                            BarText { x: 46; anchors.verticalCenter: parent.verticalCenter; text: rw.modelData.t; color: rw.modelData.danger ? BarStyle.danger : BarStyle.text }
                            MouseArea { id: rma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: dm.run(rw.modelData.f) }
                        }
                    }
                }
            }

            Component {
                id: clipboard
                Column {
                    id: clipCol
                    spacing: 4
                    property var rows: []
                    Process {
                        running: true
                        command: ["sh", "-c", "cliphist list | head -8"]
                        stdout: StdioCollector { onStreamFinished: clipCol.rows = text.split("\n").filter(l => l.length > 0) }
                    }
                    BarText { text: "Clipboard"; font.weight: Font.DemiBold }
                    BarText { visible: clipCol.rows.length === 0; text: "Empty"; color: BarStyle.subtext }
                    Repeater {
                        model: clipCol.rows
                        delegate: Item {
                            required property string modelData
                            width: 280; height: 28
                            Rectangle { anchors.fill: parent; radius: 10; color: ca.containsMouse ? BarStyle.plateHover : "transparent" }
                            BarText { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 264; elide: Text.ElideRight; text: modelData.replace(/^\d+\s+/, "") }
                            MouseArea {
                                id: ca; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | cliphist decode | wl-copy", "sh", modelData]); root.close() }
                            }
                        }
                    }
                }
            }
        }
    }
}
