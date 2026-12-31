import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.common
import qs.modules.bars
import qs.services

// Small words of the shell's own under the top edge: the shell or niri read its settings again, or could not.
Scope {
    id: root
    property var showing: []            // { key, icon, title, detail, bad, stay }
    property int made: 0
    readonly property bool wanted: (Config.options?.reloadToasts?.enable ?? true) && !(GameMode.disableReloadToasts && (GameMode.active || GameMode.hasAnyFullscreenWindow))

    function say(toast: var): void {
        if (showing.some(t => t.title === toast.title)) return
        showing = [...showing, Object.assign({ key: ++made, icon: "check_circle", detail: "", bad: false, stay: 2000 }, toast)].slice(-5)
    }
    function drop(key: int): void { showing = showing.filter(t => t.key !== key) }

    // The shell joins niri again after its own reload, and niri then says that it has read its file: one word for both.
    property string news: ""
    function heard(what: string): void { if (news !== "Quickshell") news = what; soon.restart() }
    Timer { id: soon; interval: 800; onTriggered: { if (root.wanted && !calm.running) { root.say({ title: root.news + (root.news === "Niri" ? " config reloaded" : " reloaded") }); calm.restart() } root.news = "" } }
    Timer { id: calm; interval: 2500 }
    Connections {
        target: Quickshell
        function onReloadCompleted(): void { root.heard("Quickshell") }
        function onReloadFailed(error: string): void { root.say({ title: "Quickshell reload failed", detail: error, icon: "error", bad: true, stay: 8000 }) }
    }
    Connections {
        target: NiriService
        function onConfigLoadFinished(ok: bool, error: string): void {
            if (ok) root.heard("Niri")
            else root.say({ title: "Niri config reload failed", detail: error || "Run 'niri validate' for details", icon: "error", bad: true, stay: 8000 })
        }
    }

    LazyLoader {
        active: root.showing.length > 0
        PanelWindow {
            id: win
            color: "transparent"
            anchors { top: true; left: true; right: true }
            // under a message that hangs from the bar, not on it
            margins.top: 10 + BarState.island.drop + (BarState.island.p > 0 ? BarStyle.gutter : 0)
            implicitHeight: pile.height + 20
            exclusiveZone: 0
            mask: Region { item: pile }
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell:umbra-toasts"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            SoftWallpaper { id: soft; screen: Qt.size(win.screen?.width ?? 1920, win.screen?.height ?? 1080); on: BarStyle.blur }
            Column {
                id: pile
                y: 10; anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
                Repeater {
                    model: ScriptModel { values: root.showing; objectProp: "key" }
                    delegate: Toast {
                        anchors.horizontalCenter: parent.horizontalCenter
                        wall: soft
                        place: Qt.point(pile.x + x, win.margins.top + (BarState.barShown ? BarStyle.barHeight : 0) + pile.y + y)
                        onGone: root.drop(modelData.key)
                    }
                }
            }
        }
    }
}
