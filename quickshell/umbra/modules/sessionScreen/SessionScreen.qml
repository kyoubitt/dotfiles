pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.bars
import qs.modules.lockScreen

// The power menu: the lock screen's wallpaper and clock with a row of lenses to hold (PowerLens). Arrows choose, holding Enter
// does what holding the mouse does. Once one has filled, ExitFx plays its way out and says when the command may go. Lock has
// no effect of its own: the menu stays until the lock screen lies over it, with the same picture, so the desktop never shows.
Scope {
    id: root
    readonly property var all: [
        { id: "logout", icon: "logout", label: "Log out", tells: "Closes your windows and goes to the login screen", weight: 0.9, ends: true, run: ["niri", "msg", "action", "quit", "--skip-confirmation"] },
        { id: "lock", icon: "lock", label: "Lock", tells: "Your windows stay open", weight: 0.6, run: ["/usr/bin/qs", "ipc", "--pid", String(Quickshell.processId), "call", "lockScreen", "lock"] },
        { id: "sleep", icon: "bedtime", label: "Sleep", tells: "Your windows stay open, and it uses almost no battery", weight: 0.8, run: ["systemctl", "suspend"] },
        { id: "restart", icon: "restart_alt", label: "Restart", tells: "Closes everything and starts again", weight: 1.3, ends: true, run: ["systemctl", "reboot"] },
        { id: "off", icon: "power_settings_new", label: "Shut down", tells: "Closes everything and turns off", weight: 1.6, ends: true, danger: true, run: ["systemctl", "poweroff"] }
    ]
    // pacman keeps this file while it installs something
    FileView {
        path: GlobalStates.sessionOpen ? "/var/lib/pacman/db.lck" : ""; printErrors: false
        onLoaded: root.updating = true
        onLoadFailed: why => root.updating = why === FileViewError.PermissionDenied
    }
    property bool updating: false

    IpcHandler {
        target: "sessionScreen"
        function toggle(): void { GlobalStates.sessionOpen = !GlobalStates.sessionOpen }
        function open(): void { GlobalStates.sessionOpen = true }
        function close(): void { GlobalStates.sessionOpen = false }
    }

    LazyLoader {
        active: GlobalStates.sessionOpen
        PanelWindow {
            id: win
            readonly property var actions: root.all.filter(a => ![...(Config.options?.bars?.power?.hidden ?? [])].includes(a.id))
            property int selected: -1               // with the keys
            property int hovered: -1
            property var going: null                // the action that was held to the end
            property bool sent: false
            readonly property bool locking: going?.id === "lock"
            property real come: 0                   // the menu appears, 0 to 1
            property real go: 0                     // and leaves
            NumberAnimation on come { from: 0; to: 1; duration: BarStyle.motionNormal }
            NumberAnimation on go { id: leaving; running: false; from: 0; to: 1; duration: win.locking ? 340 : 240; easing.type: Easing.InOutCubic }

            color: "transparent"; exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            WlrLayershell.namespace: "quickshell:sessionScreen"

            function held(action: var): void {
                if (going) return
                going = action
                leaving.start()
                if (locking) send(); else fx.begin(action.id, BarStyle.accent)
                patience.start()
            }
            function send(): void { if (!sent) { sent = true; Quickshell.execDetached([...going.run]) } }
            function close(): void { if (going) send(); GlobalStates.sessionOpen = false }
            // in case the effect is not drawn, or the lock screen doesn't come
            Timer { id: patience; interval: win.locking ? 1500 : fx.fireAt + 700; onTriggered: if (win.locking || !win.sent) win.close() }
            Connections { target: GlobalStates; enabled: win.locking; function onScreenLockedChanged(): void { if (GlobalStates.screenLocked) win.close() } }

            Item {
                id: scene
                anchors.fill: parent
                opacity: Math.min(1, win.come * 2.5)
                focus: true
                Component.onCompleted: forceActiveFocus()
                function choose(step: int): void { const n = win.actions.length; win.selected = win.selected < 0 ? (step > 0 ? 0 : n - 1) : (win.selected + step + n) % n }
                function isEnter(e: var): bool { return !e.isAutoRepeat && win.selected >= 0 && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) }
                Keys.onEscapePressed: GlobalStates.sessionOpen = false
                Keys.onLeftPressed: choose(-1)
                Keys.onRightPressed: choose(1)
                Keys.onPressed: e => { if (isEnter(e)) lenses.itemAt(win.selected).press() }
                Keys.onReleased: e => { if (isEnter(e)) lenses.itemAt(win.selected).release() }

                // what is under a finished effect stops drawing
                LockBackdrop { id: wall; anchors.fill: parent; bare: true; visible: !fx.covered }
                ShaderEffectSource { id: behind; anchors.fill: parent; sourceItem: wall; visible: false }
                Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.36 * (1 - win.go)); visible: !fx.covered }
                TapHandler { enabled: !win.going; onTapped: GlobalStates.sessionOpen = false }
                LockClock {
                    k: Math.max(0.3, Math.min(scene.height / 1080, scene.width / 560))
                    x: Math.round((scene.width - width) / 2); y: Math.round(scene.height * 0.11 - 24 * (1 - Math.min(1, win.come * 1.6)))
                    opacity: fx.covered ? 0 : win.locking ? 1 : 1 - win.go
                }

                Item {
                    id: row
                    readonly property int step: 128 + 36
                    width: win.actions.length * step - 36; height: 168
                    x: Math.round((scene.width - width) / 2); y: Math.round(Math.min(scene.height * 0.54, scene.height - height - 100))
                    opacity: fx.covered ? 0 : 1
                    Repeater {
                        id: lenses
                        model: win.actions
                        PowerLens {
                            required property var modelData
                            required property int index
                            // one after the other, each from a little further down
                            readonly property real up: 1 - (1 - Math.max(0, Math.min(1, (win.come - 0.07 * index) / 0.7))) ** 3
                            action: modelData
                            x: index * row.step; y: 30 * (1 - up)
                            backdrop: behind; origin: Qt.point(row.x + x, row.y + y)
                            selected: win.selected === index
                            opacity: up * (win.going === modelData && !win.locking ? 1 : 1 - win.go)
                            onHoveredChanged: { if (hovered) { win.selected = -1; win.hovered = index } else if (win.hovered === index) win.hovered = -1 }
                            onActivated: win.held(modelData)
                            onTapped: { hint.told = "Keep holding to " + modelData.label.toLowerCase(); quiet.restart() }
                        }
                    }
                    BarText {
                        id: hint
                        property string told: ""
                        readonly property var about: win.going ?? win.actions[win.hovered >= 0 ? win.hovered : win.selected] ?? null
                        // what would be cut off
                        readonly property string warning: !about?.ends ? "" : root.updating && about.id !== "logout" ? "Updates are being installed. Wait until they are done."
                            : BarTools.recording ? "Your screen recording stops here. Stop it first to be sure it is saved." : ""
                        Timer { id: quiet; interval: 1800; onTriggered: hint.told = "" }
                        y: row.height + 34; anchors.horizontalCenter: parent.horizontalCenter
                        text: warning || told || about?.tells || "Hold a button to use it"
                        color: warning ? BarStyle.warning : "#ffffff"; opacity: win.come * (1 - win.go); style: Text.Raised; styleColor: "#80000000"
                        font.pixelSize: BarStyle.px(15); font.weight: warning ? Font.DemiBold : Font.Medium
                    }
                }
            }
            ExitFx { id: fx; anchors.fill: parent; onFire: win.send(); onFinished: win.close() }
        }
    }
}
