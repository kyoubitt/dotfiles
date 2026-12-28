import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common

// The screen's edges: rest the pointer on a side to peek at its panel, or swipe in with a finger (from the bottom for the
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

    // With a window open the pointer lives at the left edge, so that one only listens on an empty workspace.
    function free(side: string): bool {
        if (side === "right") return true
        const ws = (NiriService.allWorkspaces ?? []).find(w => w.output === root.screen?.name && w.is_active)
        return !(NiriService.windows ?? []).some(w => w.workspace_id === ws?.id && !w.is_floating)
    }

    // Windows wider than the screen together hang over its edge and cover the zone in the gap. Only then does the right
    // edge get a window of its own.
    readonly property bool crowded: {
        const ws = (NiriService.allWorkspaces ?? []).find(w => w.output === root.screen?.name && w.is_active)
        const cols = {}
        for (const w of NiriService.windows ?? []) {
            if (w.workspace_id !== ws?.id || w.is_floating) continue
            const size = w.layout?.window_size ?? [0, 0], col = w.layout?.pos_in_scrolling_layout?.[0] ?? 0
            if (w.is_focused && size[0] >= root.width - 2 && size[1] >= root.height - 2) return false      // a game, a film
            cols[col] = Math.max(cols[col] ?? 0, size[0])
        }
        return Object.values(cols).reduce((sum, w) => sum + w + 8, 8) > root.width
    }
    LazyLoader {
        active: root.crowded && root.usable && (root.options.edgeHover ?? true) && (root.options.edgeSide ?? "both") !== "left"
        PanelWindow {
            screen: root.screen
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            implicitWidth: 2; implicitHeight: Math.round(root.height * 0.6)
            anchors.right: true
            WlrLayershell.namespace: "quickshell:umbra-sidebar-edge"
            WlrLayershell.layer: WlrLayer.Top
            Rest { side: "right"; x: 0; y: 0; height: parent.height }
        }
    }

    // An invisible zone on the middle of a side: the panel growing out of the edge is the feedback.
    component Rest: MouseArea {
        id: rest
        required property string side
        readonly property string chosen: root.options.edgeSide ?? "both"
        enabled: root.usable && !root.cooling && (root.options.edgeHover ?? true) && (chosen === "both" || chosen === side) && root.free(side)
        x: side === "right" ? root.width - width : 0
        y: Math.round(root.height * 0.2); width: 2; height: Math.round(root.height * 0.6)
        hoverEnabled: enabled; acceptedButtons: Qt.NoButton
        // Only a pointer that moved onto the edge counts, not one a closing window left there.
        property bool moved: false
        onPositionChanged: moved = true
        onExited: moved = false
        Timer { interval: 90; running: rest.containsMouse && rest.moved; onTriggered: BarState.peek(rest.side) }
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
