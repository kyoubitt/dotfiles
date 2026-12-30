import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common

// The screen's edges: rest the pointer on a side to peek at its panel (not while a window covers that side), or swipe in with a finger (from the bottom for the
// apps). They live in the wallpaper's window and are reached through the gap round the windows, so they cost nothing:
// a window of their own takes about 25 MB each, however small it is.
Item {
    id: root

    property var screen: null
    readonly property var options: Config.options?.bars?.sidebars ?? ({})
    readonly property bool usable: BarState.sidebar === "" && !NiriService.inOverview && !GlobalStates.screenLocked

    // After a panel closes the edges stay quiet for a moment, so a pointer still resting there does not reopen it.
    property bool cooling: false
    Connections {
        target: BarState
        function onSidebarChanged(): void { if (BarState.sidebar === "") { root.cooling = true; cool.restart() } }
    }
    Timer { id: cool; interval: 600; onTriggered: root.cooling = false }

    // This lies in the wallpaper's window, so it only sees the pointer where no window covers the desktop. An edge may open
    // its panel when the pointer came to it over bare desktop; one that came over a window appears in the gap only.
    readonly property bool overWindows: options.edgeOverWindows ?? false
    property string free: ""
    HoverHandler {
        onHoveredChanged: if (!hovered) root.free = ""
        onPointChanged: {
            const p = point.position
            if (!hovered || p.y < root.height * 0.2 || p.y > root.height * 0.8 || p.x < 24 || p.x > root.width - 24) return
            const side = p.x < root.width / 2 ? "left" : "right"
            if (root.free !== side) root.free = side
        }
    }
    readonly property bool empty: { const ws = (NiriService.allWorkspaces ?? []).find(w => w.output === root.screen?.name && w.is_active); return !(NiriService.windows ?? []).some(w => w.workspace_id === ws?.id) }

    readonly property var here: { const ws = (NiriService.allWorkspaces ?? []).find(w => w.output === root.screen?.name && w.is_active); return (NiriService.windows ?? []).filter(w => w.workspace_id === ws?.id && !w.is_floating) }

    // Windows wider than the screen together hang over its edge and cover the zone in the gap. Only then do the edges
    // get windows of their own.
    readonly property bool crowded: {
        const cols = {}
        for (const w of root.here) {
            const size = w.layout?.window_size ?? [0, 0], col = w.layout?.pos_in_scrolling_layout?.[0] ?? 0
            if (w.is_focused && size[0] >= root.width - 2 && size[1] >= root.height - 2) return false      // a game, a film
            cols[col] = Math.max(cols[col] ?? 0, size[0])
        }
        return Object.values(cols).reduce((sum, w) => sum + w + 8, 8) > root.width
    }
    component Own: LazyLoader {
        id: own
        required property string side
        active: root.overWindows && root.crowded && root.usable && (root.options.edgeHover ?? true) && ["both", own.side].includes(root.options.edgeSide ?? "both")
        PanelWindow {
            screen: root.screen
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            implicitWidth: 2; implicitHeight: Math.round(root.height * 0.6)
            anchors { left: own.side === "left"; right: own.side === "right" }
            WlrLayershell.namespace: "quickshell:umbra-sidebar-edge"
            WlrLayershell.layer: WlrLayer.Top
            Rest { side: own.side; x: 0; y: 0; height: parent.height }
        }
    }
    Own { side: "left" }
    Own { side: "right" }

    // An invisible zone on the middle of a side: the panel growing out of the edge is the feedback.
    component Rest: MouseArea {
        id: rest
        required property string side
        readonly property string chosen: root.options.edgeSide ?? "both"
        enabled: root.usable && !root.cooling && (root.options.edgeHover ?? true) && (chosen === "both" || chosen === side)
        x: side === "right" ? root.width - width : 0
        y: Math.round(root.height * 0.2); width: 2; height: Math.round(root.height * 0.6)
        hoverEnabled: enabled; acceptedButtons: Qt.NoButton
        // Only a pointer that moved onto the edge counts, not one a closing window left there.
        property bool moved: false
        onPositionChanged: moved = true
        onExited: moved = false
        // beside a window the pointer comes past the left edge on its way to the text, so there it has to stay a little longer
        Timer { interval: rest.side === "left" && root.here.length > 0 ? 180 : 90; running: rest.containsMouse && rest.moved && (root.overWindows || root.empty || root.free === rest.side); onTriggered: BarState.peek(rest.side) }
    }
    // something dragged to the left edge opens the panel, to drop it on the shortcuts
    DropArea {
        y: Math.round(root.height * 0.2); width: 12; height: Math.round(root.height * 0.6); enabled: root.usable
        onEntered: d => d.accepted = d.hasUrls
        Timer { interval: 180; running: parent.containsDrag; onTriggered: { BarState.peek("left"); BarState.byDrag = true } }
    }
    // A finger cannot rest on an edge, so it swipes in.
    component Swipe: Item {
        id: swipe
        required property string from
        readonly property bool side: from !== "bottom"
        visible: BarState.hasTouch && (root.options.touchEdges ?? true) && root.usable
        width: side ? 16 : 360; height: side ? 320 : 16
        x: from === "left" ? 0 : from === "right" ? root.width - width : Math.round((root.width - width) / 2)
        y: side ? Math.round((root.height - height) / 2) : root.height - height
        DragHandler {
            target: null; acceptedDevices: PointerDevice.TouchScreen; dragThreshold: 14
            property bool done: false
            onActiveChanged: if (active) { done = false; BarState.touched() }
            onActiveTranslationChanged: {
                const t = activeTranslation
                if (!active || done || (swipe.from === "left" ? t.x : swipe.from === "right" ? -t.x : -t.y) < 36) return
                done = true
                if (swipe.side) BarState.toggleSidebar(swipe.from); else GlobalStates.searchOpen = true
            }
        }
    }
    Rest { side: "left" }
    Rest { side: "right" }
    Swipe { from: "left" }
    Swipe { from: "right" }
    Swipe { from: "bottom" }
}
