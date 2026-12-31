pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.modules.bars
import qs.modules.common
import qs.modules.common.widgets
import qs.services

// Mod+Q with "ask before closing" on (scripts/close-window.sh): a window of an app on the list, or with unsaved work, is only
// closed after a yes. Enter closes it, Shift+Enter ends an app that is stuck, Escape or a click beside the card leaves it.
Scope {
    id: root
    readonly property var options: Config.options?.closeConfirm ?? null
    property var asked: null                // the window in question, as it was when the keys were pressed

    // One press is one question. It also runs at the start: a press meant for a shell that just crashed closes nothing.
    Timer { id: deaf; interval: 600; running: true }
    IpcHandler {
        target: "closeConfirm"
        function trigger(): void {
            if (!(root.options?.enabled ?? false)) { Quickshell.execDetached(["niri", "msg", "action", "close-window"]); return }
            if (deaf.running) return
            deaf.start()
            if (NiriService.activeWindow?.id) root.consider(NiriService.activeWindow); else lookup.running = true
        }
        function close(): void { root.asked = null }
    }
    Process {
        id: lookup
        command: ["niri", "msg", "-j", "focused-window"]
        stdout: StdioCollector { onStreamFinished: { let w = null; try { w = JSON.parse(text) } catch (e) {} if (w?.id) root.consider(w) } }
    }

    function consider(w: var): void {
        const app = (w.app_id ?? "").toLowerCase()
        const unsaved = "*•●".includes((w.title ?? "").trim().charAt(0) || " ")
        if (unsaved || [...(options?.apps ?? [])].some(a => app.includes(a.toLowerCase()))) asked = w; else shut(w)
    }
    function shut(w: var): void { Quickshell.execDetached(["niri", "msg", "action", "close-window", "--id", String(w.id)]); asked = null }
    function end(w: var): void {
        // a process with more windows would take them all along
        if (!w.pid || NiriService.windows.some(o => o.pid === w.pid && o.id !== w.id)) return shut(w)
        Quickshell.execDetached(["kill", "-9", String(w.pid)]); asked = null
    }

    Variants {
        model: root.asked ? Quickshell.screens : []
        PanelWindow {
            id: win
            required property var modelData
            property var w: null
            property bool up: false
            Component.onCompleted: { w = root.asked; up = true }
            screen: modelData
            color: "transparent"; exclusionMode: ExclusionMode.Ignore
            anchors { left: true; right: true; top: true; bottom: true }
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            WlrLayershell.namespace: "quickshell:closeConfirm"

            Rectangle {
                anchors.fill: parent
                focus: true
                color: Qt.rgba(0, 0, 0, win.up ? 0.34 : 0)
                Behavior on color { ColorAnimation { duration: 150 } }
                Keys.onEscapePressed: root.asked = null
                Keys.onReturnPressed: e => e.modifiers & Qt.ShiftModifier ? root.end(win.w) : root.shut(win.w)
                Keys.onEnterPressed: e => e.modifiers & Qt.ShiftModifier ? root.end(win.w) : root.shut(win.w)
                TapHandler { onTapped: p => { if (!card.contains(card.mapFromItem(null, p.position))) root.asked = null } }
            }
            Rectangle {
                id: card
                anchors.centerIn: parent
                width: 380; height: 194; radius: 28
                color: BarStyle.surface
                opacity: win.up ? 1 : 0; scale: win.up ? 1 : 0.94
                Behavior on opacity { NumberAnimation { duration: 140 } }
                Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }

                AppIcon { id: icon; x: 24; y: 24; iconSize: 52; icon: AppSearch.lookupDesktopEntry(win.w?.app_id ?? "")?.icon || AppSearch.guessIcon(win.w?.app_id ?? "") }
                Column {
                    x: 90; width: card.width - x - 24; spacing: 2
                    anchors.verticalCenter: icon.verticalCenter
                    BarText { text: "Close this window?"; font.pixelSize: 16; font.weight: Font.DemiBold }
                    BarText { width: parent.width; elide: Text.ElideRight; text: win.w?.title || (win.w?.app_id ?? ""); font.pixelSize: 12; color: BarStyle.subtext }
                }
                Answer { x: 24; text: "Cancel"; onGiven: root.asked = null }
                Answer { x: 195; text: "Close"; yes: true; onGiven: root.shut(win.w) }
                BarText {
                    y: 148; width: parent.width; height: 22
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    text: "Force quit  (Shift+Enter)"; font.pixelSize: 11
                    color: stuck.containsMouse ? "#e07a6e" : BarStyle.subtext
                    Behavior on color { ColorAnimation { duration: 100 } }
                    MouseArea { id: stuck; anchors.fill: parent; anchors.leftMargin: 24; anchors.rightMargin: 24; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.end(win.w) }
                }
            }
        }
    }
}
