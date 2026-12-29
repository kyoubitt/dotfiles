pragma ComponentBehavior: Bound

import QtQuick
import QtQml.Models
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.modules.common
import qs.services
import qs.modules.notificationPopup as INiRNotif
import "ilya/popouts"

// The bar: three tabs of clear glass that hang from the top edge and flare into it. A popup is its tab grown down. Tools, workspaces and the song on the left; date, time and
// temperature in the middle; status on the right. Only the tabs take input.
//
// Autohide (default on): the bar slides away once the pointer has been off it
// for 400 ms and returns when the pointer touches the top edge. With autohide
// off and `reserve` on, the compositor gives it its own strip.
Scope {
    id: top

    // Pinned open by the `bar` IPC, independent of the pointer.
    property bool forced: false

    BarPopupHost {}
    TrayBase {}
    Sidebars {}
    Osd {}
    AppSwitcher {}
    ScreenshotTool {}
    WallpaperPicker {}
    SettingsWindow {}
    WidgetBoard {}
    BarEditor {}
    // the equaliser goes on by itself after a login, not only once its panel has been opened
    readonly property bool equaliser: Equaliser.on
    LazyLoader { active: Config.ready && !["corner", "waffle"].includes(Config.options?.bars?.notifications?.engine ?? "bar"); component: NotificationIsland {} }
    LazyLoader { active: Config.ready && Config.options?.bars?.notifications?.engine === "corner"; component: INiRNotif.NotificationPopup {} }
    NotifRuleSweep {}

    property string debug: ""

    IpcHandler {
        target: "focus"
        function toggle(): void { BarTools.toggleFocusMode() }
        function on(): void { BarTools.setFocusMode(true) }
        function off(): void { BarTools.setFocusMode(false) }
    }

    IpcHandler {
        target: "bar"
        function reveal(): void { top.forced = true }
        function hide(): void { top.forced = false }
        function toggle(): void { top.forced = !top.forced }
        // What the smart-hide rule currently sees, for checking the odd layouts.
        function status(): string { return top.debug }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData

            readonly property var options: Config.options?.bars?.top ?? ({})
            readonly property int barHeight: BarStyle.barHeight
            // tabs: three floating pills. strip: the same three on one full-width bar.
            readonly property bool strip: options.look === "strip"
            // `autoHide` is the user's switch (always slide away). `smartHide` only does it in the odd layout where a
            // fullscreen window and an ordinary one share the workspace, so the bar would sit across the fullscreen one.
            readonly property bool userAutoHide: options.autoHide ?? false
            readonly property bool smartHide: options.smartHide ?? true
            readonly property var activeWorkspace: (NiriService.allWorkspaces ?? []).find(ws => ws.output === win.modelData.name && ws.is_active)
            readonly property var tiled: (NiriService.windows ?? []).filter(w => w.workspace_id === win.activeWorkspace?.id && !w.is_floating)
            // niri reports no fullscreen flag: a fullscreen window is exactly as large as the output. The odd layout
            // is a focused window narrow enough to leave room (a "half" window) with a fullscreen one in the
            // column beside it, so part of that fullscreen window is on screen under the bar. A wide focused window
            // (a maximised browser) hides its neighbours, and a lone fullscreen window already covers the bar.
            function isFull(w): bool {
                return (w.layout?.window_size?.[0] ?? 0) >= win.modelData.width - 2 && (w.layout?.window_size?.[1] ?? 0) >= win.modelData.height - 2
            }
            // The window flagged focused is kept current by NiriService; the workspace's `active_window_id` copy in
            // `allWorkspaces` is not, so it is only the fallback (focus on another output).
            readonly property var focusedTile: win.tiled.find(w => w.is_focused) ?? win.tiled.find(w => w.id === win.activeWorkspace?.active_window_id) ?? null
            readonly property bool mixedFullscreen: {
                const f = win.focusedTile
                if (!f || win.isFull(f) || (f.layout?.window_size?.[0] ?? 0) >= win.modelData.width - 40) return false
                const col = f.layout?.pos_in_scrolling_layout?.[0] ?? -1
                return win.tiled.some(w => win.isFull(w) && Math.abs((w.layout?.pos_in_scrolling_layout?.[0] ?? -99) - col) === 1)
            }
            Binding {
                target: top; property: "debug"
                value: JSON.stringify({ nsActive: NiriService.activeWindow?.id ?? null, flags: (NiriService.windows ?? []).filter(w => w.is_focused).map(w => w.id), mixed: win.mixedFullscreen, autoHide: win.autoHide, shown: win.shown, focused: win.focusedTile?.id ?? null, workspace: win.activeWorkspace?.id ?? null,
                    pointerOn: win.pointerOn, forced: top.forced, popup: GlobalStates.barPopup !== null, sidebar: BarState.sidebar,
                    tiled: win.tiled.map(w => [w.id, w.layout?.window_size, w.layout?.pos_in_scrolling_layout]) })
            }
            readonly property bool autoHide: userAutoHide || (smartHide && mixedFullscreen)
            // Windows only get the strip while the bar is there; hidden, they use the whole screen (no blank gap).
            readonly property bool reserve: !autoHide && (options.reserve ?? true)
            readonly property bool hiddenByState: NiriService.inOverview || GlobalStates.screenLocked

            // Revealed while the pointer is on the bar, a popup is open, or autohide is off.
            property bool pointerOn: false
            readonly property bool revealOnHover: options.revealOnHover ?? true
            readonly property bool shown: !autoHide || pointerOn || top.forced || GlobalStates.barPopup !== null || (BarState.sidebar !== "" && !win.mixedFullscreen)

            // Which block sits in which tab (Settings > Bar). A block in no list goes to its usual place.
            readonly property var defaultSide: ({ left: "left", workspaces: "left", media: "left", timedate: "middle", sysmon: "right", cpuram: "right", info: "right", tray: "right", dnd: "right", clip: "right", wifi: "right", bt: "right", vol: "right", bat: "right", focus: "hidden", vis: "hidden" })
            readonly property var layout: {
                const l = { left: [].concat(options.layoutLeft ?? []), middle: [].concat(options.layoutMiddle ?? []), right: [].concat(options.layoutRight ?? []), hidden: [].concat(options.layoutHidden ?? []) }
                const seen = {}
                for (const k in l) for (const id of l[k]) seen[id] = true
                for (const id in win.defaultSide) if (!seen[id]) {
                    // the clipboard is newer than most saved bars: it goes beside the bell, wherever that is
                    const by = id === "clip" ? Object.keys(l).find(k => k !== "hidden" && l[k].includes("dnd")) : null
                    if (by) l[by].splice(l[by].indexOf("dnd") + 1, 0, id); else l[win.defaultSide[id]].push(id)
                }
                for (const k in l) l[k] = l[k].filter(id => id in win.defaultSide)
                return l
            }

            // One tab. While its popup is open it widens to the popup's width and the popup carries on below it, so the
            // two read as one sheet growing out of the edge (BarPopupHost draws the lower part).
            component Tab: Item {
                id: tab
                required property string side
                readonly property var sheet: BarState.sheet(side)
                readonly property bool primary: win.modelData.name === (GlobalStates.focusedScreen?.name ?? win.modelData.name)
                readonly property real own: row.width > 0 ? row.width + 12 : 0
                // popups grow out of this width
                Binding { target: tab.sheet; property: "rest"; value: tab.own; when: tab.primary }
                Binding { target: BarState.island; property: "rest"; value: tab.own; when: tab.primary && tab.side === "middle" }
                readonly property bool hosts: primary && side === "middle"
                readonly property var grown: hosts && BarState.island.p > sheet.p ? BarState.island : sheet
                height: win.barHeight
                width: primary ? Math.max(own, grown.width) : own
                visible: width > 0
                property alias glass: glass
                GlassSheet {
                    id: glass
                    anchors.fill: parent; visible: !win.strip && !(tab.primary && (BarState.popupTaken && tab.sheet.p > 0 || tab.hosts && BarState.islandTaken))
                    radius: Math.min(BarStyle.radiusSheet, height / 2)
                    readonly property real p: tab.primary ? tab.grown.p : 0
                    color: BarStyle.pouring(p)
                    glow: glow.light; glowDeep: win.barHeight
                    after: tab.primary && p > 0.001 ? tab.grown.drop : 0
                    cornerStart: tab.side === "left"; cornerEnd: tab.side === "right"
                }
                BarGlow { id: glow; height: win.barHeight; onLightChanged: if (tab.primary) tab.sheet.light = light }
                Row {
                    id: row
                    x: tab.side === "left" ? 6 : tab.side === "right" ? tab.width - width - 6 : Math.round((tab.width - width) / 2)
                    Loader { active: tab.side === "right" && BarTools.recording; visible: active; sourceComponent: BarBlock { blockId: "rec"; barHeight: win.barHeight; screen: win.modelData; revealed: win.shown; glow: glow } }
                    Loader { active: tab.side === "right" && BarState.capsOn; visible: active; sourceComponent: BarBlock { blockId: "caps"; barHeight: win.barHeight; screen: win.modelData; revealed: win.shown; glow: glow } }
                    Repeater {
                        model: win.layout[tab.side]
                        delegate: BarBlock { required property string modelData; blockId: modelData; barHeight: win.barHeight; screen: win.modelData; revealed: win.shown; glow: glow; alone: win.layout[tab.side].length === 1 }
                    }
                }
                HoverHandler { onHoveredChanged: hovered ? win.enter() : win.leave() }
                TouchSense {}
                // pull a tab down with a finger: the quick panel, today, or the notifications
                DragHandler {
                    property bool done: false
                    target: null; acceptedDevices: PointerDevice.TouchScreen; xAxis.enabled: false
                    onActiveChanged: { BarState.touched(); if (active) done = false }
                    onActiveTranslationChanged: {
                        if (!active || done || activeTranslation.y < 24) return
                        done = true
                        if (tab.side === "left") BarState.toggleSidebar("left")
                        else { BarState.sidebar = ""; GlobalStates.barPopup = { kind: tab.side === "middle" ? "today" : "notifications", x: 0, side: tab.side, tab: "" } }
                    }
                }
            }

            screen: modelData
            color: "transparent"
            visible: !hiddenByState
            onHiddenByStateChanged: if (hiddenByState) BarState.closeAll()
            readonly property bool onScreen: win.shown && !win.hiddenByState
            onOnScreenChanged: BarState.barShown = onScreen
            Component.onCompleted: BarState.barShown = onScreen
            anchors { top: true; left: true; right: true }
            // the flares under the two corner tabs need a little room below the bar
            implicitHeight: barHeight + BarStyle.flare + 2
            exclusionMode: reserve ? ExclusionMode.Normal : ExclusionMode.Ignore
            exclusiveZone: reserve ? barHeight : 0
            WlrLayershell.namespace: "quickshell:umbra-bar-top"
            // what the compositor softens behind the glass
            BackgroundEffect.blurRegion: Region {
                Region { item: BarStyle.blur && (win.onScreen && win.strip && !BarState.editingBar) ? stripPane : null }
                component TabBlur: SheetBlur { required property Item tab; sheet: tab.glass; on: win.onScreen && tab.glass.visible && !BarState.editingBar; at: Qt.point(tab.x, 0) }
                TabBlur { tab: left }
                TabBlur { tab: centre }
                TabBlur { tab: right }
            }
            WlrLayershell.layer: !BarState.covered && (BarState.popupTaken || BarState.islandTaken) ? WlrLayer.Overlay : WlrLayer.Top

            // Hidden: only a thin strip along the top edge listens, to bring the bar back.
            mask: Region {
                Region { item: edge }
                Region { item: left }
                Region { item: centre }
                Region { item: right }
            }

            Timer { id: hideDelay; interval: 600; onTriggered: win.pointerOn = false }
            function enter(): void { hideDelay.stop(); win.pointerOn = true }
            function leave(): void { hideDelay.restart() }

            Item {
                id: edge
                width: parent.width
                // Hidden: a thin trigger strip. Shown: the whole gap above the capsules, so a pointer still
                // resting on the screen edge counts as on the bar (else the bar slid out under it, the strip
                // came back, and it re-opened: shows for a moment, then goes).
                height: 3
                // Resting on the edge, not just crossing it, brings the bar back.
                HoverHandler {
                    id: edgeHover
                    enabled: win.revealOnHover || win.shown
                    onHoveredChanged: if (win.shown && win.autoHide) { hovered ? win.enter() : win.leave() }
                }
                Timer { id: dwell; interval: 150; running: edgeHover.hovered && !win.shown; onTriggered: win.enter() }
            }

            Item {
                id: content
                width: parent.width
                height: parent.height
                y: win.shown ? 0 : -(win.barHeight + BarStyle.flare + 4)
                opacity: win.shown && !BarState.editingBar ? 1 : 0
                Behavior on y { NumberAnimation { duration: BarStyle.ms(140); easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: BarStyle.ms(110) } }

                // right-click anywhere on the bar that a block does not take itself: the same menu as on the desktop
                TapHandler {
                    acceptedButtons: Qt.RightButton; acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onTapped: point => { BarState.sidebar = ""; GlobalStates.barPopup = { kind: "desktopmenu", x: Math.round(point.scenePosition.x - 20), y: BarStyle.underBar, tab: "" } }
                }

                GlassPane { id: stripPane; visible: win.strip; width: parent.width; height: win.barHeight; radius: 0; color: BarStyle.glassClear }
                Tab { id: left; side: "left" }
                Tab { id: right; side: "right"; x: parent.width - width }
                // in the middle, unless a long song title needs the room
                Tab { id: centre; side: "middle"; x: grown.p > 0.001 ? Math.round((parent.width - width) / 2) : Math.max(left.own + 2 * BarStyle.flare + 4, Math.min(Math.round((parent.width - width) / 2), parent.width - right.own - width - 2 * BarStyle.flare - 4)) }
            }
        }
    }
}
