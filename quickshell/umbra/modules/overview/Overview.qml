pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.bars

// Super+Esc: every workspace as a card over the soft wallpaper, with small pictures of its windows. The view starts on the
// workspace you are on and draws back until all of them are there; choosing one flies into it.
// Click a window or a card to go there, drag a window onto another card to move it, middle click closes it. Typing
// searches windows and apps. `ipc call overview toggle`; Super+Esc comes in through the switcher's pipe.
Scope {
    id: root
    property bool open: false
    property bool alive: false              // the window exists: from opening until it has flown out
    Component.onCompleted: WindowPreviewService.initialize()

    function show(): void {
        if (open || GlobalStates.screenLocked) return
        BarState.closeOverlays()
        BarState.closeAll()
        alive = true; open = true
        capture.restart()
    }
    function hide(): void { open = false }
    function toggle(): void {
        // niri's own view (three or four fingers up) can be there instead: then this closes that one
        if (NiriService.inOverview) NiriService.toggleOverview()
        else if (open) hide()
        else show()
    }
    Connections { target: BarState; function onCloseOverlays(): void { root.hide() } function onOverview(): void { root.toggle() } }
    Connections { target: GlobalStates; function onScreenLockedChanged(): void { if (GlobalStates.screenLocked) { root.open = false; root.alive = false } } }

    // The wallpaper at the two sizes the view draws it, loaded beforehand: Qt hands the same picture to the view at once,
    // where reading a 4K file takes longer than the whole opening.
    readonly property string wallpaper: { const p = Config.options?.background?.wallpaperPath ?? ""; return p === "" || p.startsWith("file://") ? p : "file://" + p }
    Variants {
        model: [180, 540]
        Image { required property int modelData; source: root.wallpaper; sourceSize.height: modelData; fillMode: Image.PreserveAspectCrop; asynchronous: true }
    }

    // new pictures once the view stands still: the cached ones are there from the first moment
    Timer {
        id: capture
        interval: 320
        onTriggered: {
            const now = Date.now(), on = (NiriService.allWorkspaces ?? []).find(w => w.is_focused)?.id
            const here = w => w.workspace_id === on ? 1 : 0
            const old = (NiriService.windows ?? []).filter(w => { const c = WindowPreviewService.previewCache[w.id]; return !c || now - c.timestamp > 15000 }).sort((a, b) => here(b) - here(a)).map(w => w.id)
            if (root.open && old.length > 0) WindowPreviewService.captureIds(old)
        }
    }
    IpcHandler {
        target: "overview"
        function toggle(): void { root.toggle() }
        function open(): void { root.show() }
        function close(): void { root.hide() }
        function status(): string { return root.open ? "open" : root.alive ? "closing" : "closed" }
    }

    LazyLoader {
        active: root.alive
        component: OverviewWindow { host: root }
    }
}
