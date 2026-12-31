pragma ComponentBehavior: Bound

import QtQuick
import qs
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.music

// Orbit, a QML client for Spotify, in its own window. It drives your Spotify (Premium): Spotify plays, this looks
// and controls. `ipc call music toggle|open|close|page <name>`.
Scope {
    id: root

    property bool open: false
    Connections { target: GlobalStates; function onMusicRequestChanged() { root.open = true; focusIt.tries = 0; focusIt.restart() } }

    IpcHandler {
        target: "music"
        function toggle(): void { root.open = !root.open }
        function open(): void { root.open = true }
        function launch(): void { GlobalStates.musicRequest++ }      // what the app menu does
        function close(): void { root.open = false }
        function goto(kind: string, id: string, name: string): void { root.open = true; MusicStore.go(kind, { id: id, name: name, uri: "spotify:" + kind + ":" + id }) }
        function playpause(): void { Playback.toggle() }
        function next(): void { console.log("[skip] ipc next"); Playback.next() }
        function prev(): void { Playback.previous() }
        function mini(): void { MusicStore.miniOpen = !MusicStore.miniOpen }
        function seek(seconds: real): void { const p = Playback.player; if (p) p.position = seconds }
        function volume(percent: int): void { MusicStore.setVolume(percent) }
        function page(name: string): void { root.open = true; if (name === "immersive") MusicStore.immersive = true; else { MusicStore.immersive = false; MusicStore.go(name, null) } }
    }
    // A new window can land on a workspace you are not looking at (the app menu is a layer, not a window), so once it
    // exists it is brought into focus, which also switches to its workspace.
    // The window belongs to the shell, so a shell restart closes it. It writes down that it is open (with the time, a few
    // seconds apart), and a shell that starts within half a minute of that opens it again: restarts no longer hide it.
    FileView {
        id: openFile
        path: Quickshell.env("HOME") + "/.local/state/umbra-music/open.json"
        onLoaded: { try { const d = JSON.parse(openFile.text()); if (d.open === true && Date.now() - (d.t ?? 0) < 30000) root.open = true } catch (e) {} }
    }
    function noteOpen(): void { openFile.setText(JSON.stringify({ open: root.open, t: Date.now() })) }
    Timer { interval: 4000; repeat: true; running: root.open; onTriggered: root.noteOpen() }
    Timer {
        id: focusIt; interval: 300; repeat: true; property int tries: 0
        onTriggered: {
            const w = (NiriService.windows ?? []).find(x => x.title === "Orbit")
            if (w) { Quickshell.execDetached(["niri", "msg", "action", "focus-window", "--id", String(w.id)]); running = false }
            else if (++tries > 10) running = false
        }
    }
    onOpenChanged: { if (!root.open) { MusicStore.menu = null; MusicStore.commandOpen = false; MusicStore.tipOwner = null; MusicStore.tipText = "" }   // menus don't wait in a closed window
        if (root.open) root.built = true; root.noteOpen(); console.log("[orbit-win] open=" + root.open + " at " + new Date().toISOString().slice(11, 23)); if (root.open) { focusIt.tries = 0; focusIt.restart() } MusicStore.active = root.open; if (!root.open) MusicStore.immersive = false }

    // the mini player: its own small window, there or not whether the big one is open
    LazyLoader { active: MusicStore.miniOpen; component: MiniPlayer {} }

    // Closed, the window is kept for five minutes, so opening it again is instant; after that its memory is given back.
    property bool built: false
    Timer { interval: 300000; running: root.built && !root.open; onTriggered: root.built = false }
    DiscordStatus {}
    LazyLoader {
        active: root.open || root.built
        component: FloatingWindow {
            id: win
            title: "Orbit"
            implicitWidth: 1220
            implicitHeight: 780
            color: "transparent"          // niri blurs the wallpaper behind it (background-effect in config.kdl)
            visible: root.open
            onVisibleChanged: { console.log("[orbit-win] visible=" + visible); if (!visible) root.open = false }

            // the full-screen lyrics take the whole screen, whatever size the window has; after them it is as it was
            Connections { target: MusicStore; function onImmersiveChanged() { win.fullscreen = MusicStore.immersive && MusicApi.signedIn; if (MusicStore.immersive) sure.restart(); else sure.stop() } }
            // asked once more when the window did not get the whole screen (it still thought it had it)
            Timer { id: sure; interval: 350; onTriggered: if (MusicStore.immersive && MusicApi.signedIn && win.screen && win.width < win.screen.width - 1) { win.fullscreen = false; win.fullscreen = true } }

            SignIn { visible: !MusicApi.signedIn; onCloseWindow: root.open = false }

            // ---- the app
            // while the full-screen player is open the app behind it takes no input at all: clicks on the lyrics used to reach
            // the song list hidden behind them and played those songs (Road trip rows 1-4 kept starting). It isn't drawn
            // either: both are glass, so it would show through.
            Frame { id: frame; visible: MusicApi.signedIn && !MusicStore.immersive; enabled: visible; onCloseWindow: root.open = false }
            Loader { anchors.fill: parent; active: MusicStore.immersive && MusicApi.signedIn; sourceComponent: FullPlayer { onCloseWindow: root.open = false } }

            Menu { z: 50 }
            PlaylistPicker { z: 52 }
            EditDetails { z: 55 }
            CommandBox { z: 57; onNewList: frame.newList() }
            ShortcutSheet { z: 58 }
            TipLabel { z: 70 }

            // ---- a short message (with a button when there is something to do, like Undo)
            Popup {
                id: saying
                property string last: ""                          // still there while it fades out
                Connections { target: MusicStore; function onNoteChanged() { if (MusicStore.note !== "") saying.last = MusicStore.note } }
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 144 }
                width: said.implicitWidth + 32 + (act.visible ? act.width + 4 : 0); height: 40; radius: 8; z: 60
                opacity: MusicStore.note.length > 0 ? 1 : 0; visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: OrbitStyle.fast } }
                Label { id: said; x: 16; height: 40; text: saying.last; elide: Text.ElideNone }
                PushButton { id: act; visible: MusicStore.noteLabel.length > 0; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } text: MusicStore.noteLabel; activeFocusOnTab: false
                    onTapped: { const f = MusicStore.noteFn; MusicStore.noteLabel = ""; MusicStore.noteFn = null; MusicStore.note = ""; if (f) f() } }
            }

            Shortcut { sequences: ["Ctrl+K"]; enabled: MusicApi.signedIn; onActivated: { MusicStore.menu = null; MusicStore.commandOpen = !MusicStore.commandOpen } }
            Shortcut { sequences: ["Ctrl+,"]; enabled: MusicApi.signedIn; onActivated: { MusicStore.commandOpen = false; MusicStore.openSettings("") } }
            Shortcut { sequences: ["Ctrl+F"]; enabled: frame.enabled; onActivated: frame.key("filter") }
            Shortcut { sequence: "Alt+Left"; onActivated: MusicStore.back() }
            Shortcut { sequence: "Alt+Right"; onActivated: MusicStore.forward() }

            // ---- keys: space, N, P, F for the full player, / to search
            Item {
                id: keys
                anchors.fill: parent; focus: true
                // a menu or a text field that closes leaves the focus nowhere: the keys take it back
                readonly property var held: keys.Window.activeFocusItem
                readonly property bool lost: !held || !held.visible
                onHeldChanged: back.restart()
                onLostChanged: back.restart()
                Timer { id: back; interval: 160; onTriggered: keys.take() }      // a menu that is only fading in counts as there
                function take(): void {
                    let up = keys.parent
                    while (up && up !== held) up = up.parent
                    if (lost || up) keys.forceActiveFocus()
                }
                Keys.onPressed: event => {
                    if (!MusicApi.signedIn) { if (event.key === Qt.Key_Escape) { root.open = false; event.accepted = true } return }
                    const shift = event.modifiers & Qt.ShiftModifier, ctrl = event.modifiers & Qt.ControlModifier, enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                    // the list on the page first
                    const list = MusicStore.immersive ? "" : ctrl ? (event.key === Qt.Key_A ? "all" : "") : event.key === Qt.Key_J ? (shift ? "growdown" : "down") : event.key === Qt.Key_K ? (shift ? "growup" : "up")
                        : enter ? "play" : event.key === Qt.Key_E ? "queue" : event.key === Qt.Key_A ? "add" : event.key === Qt.Key_Delete ? "remove" : event.text === "." ? "menu" : ""
                    if (list !== "") { event.accepted = true; frame.key(list); return }
                    if (ctrl) return
                    if (event.text === "?") MusicStore.helpOpen = !MusicStore.helpOpen
                    else if (event.key === Qt.Key_Space) Playback.toggle()
                    else if ((event.modifiers & Qt.ShiftModifier) && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) {
                        const p = Playback.player; if (p) p.position = Math.max(0, Math.min((p.length || 1) - 1, Playback.now() + (event.key === Qt.Key_Right ? 10 : -10))) }
                    else if (event.key === Qt.Key_Up && !(event.modifiers & Qt.AltModifier)) MusicStore.setVolume(Math.min(100, MusicStore.volume + 5))
                    else if (event.key === Qt.Key_Down && !(event.modifiers & Qt.AltModifier)) MusicStore.setVolume(Math.max(0, MusicStore.volume - 5))
                    else if (event.key === Qt.Key_0) MusicStore.toggleMute()
                    else if (event.key === Qt.Key_S) MusicStore.toggleShuffle()
                    else if (event.key === Qt.Key_R) MusicStore.cycleRepeat()
                    else if (event.key === Qt.Key_Q) MusicStore.togglePanel("queue")
                    else if (event.key === Qt.Key_W) MusicStore.immersive = !MusicStore.immersive
                    else if (event.key === Qt.Key_I) MusicStore.togglePanel("song")
                    else if (event.key === Qt.Key_1) MusicStore.go("home", null)
                    else if (event.key === Qt.Key_2) MusicStore.go("liked", null)
                    else if (event.key === Qt.Key_3) MusicStore.go("stats", null)
                    else if (event.key === Qt.Key_B || event.text === "+") MusicStore.plus()
                    else if (event.key === Qt.Key_N) { console.log("[skip] N key"); Playback.next() }
                    else if (event.key === Qt.Key_P) Playback.previous()
                    else if (event.key === Qt.Key_F) MusicStore.immersive = !MusicStore.immersive
                    else if (event.key === Qt.Key_M) MusicStore.miniOpen = !MusicStore.miniOpen
                    else if (event.key === Qt.Key_Slash) MusicStore.commandOpen = true
                    else if (event.key === Qt.Key_H) MusicStore.back()
                    else if (event.key === Qt.Key_L) MusicStore.forward()
                    else if (event.key === Qt.Key_Escape) { if (MusicStore.helpOpen) MusicStore.helpOpen = false; else if (MusicStore.commandOpen) MusicStore.commandOpen = false; else if (MusicStore.menu !== null) MusicStore.menu = null; else if (MusicStore.editList !== null) MusicStore.editList = null; else if (MusicStore.pickTrack !== null) MusicStore.pickTrack = null; else if (MusicStore.hasSelection) MusicStore.clearSelection(); else if (MusicStore.immersive) MusicStore.immersive = false; else if (MusicStore.panel !== "") MusicStore.panel = ""; else if (MusicStore.page === "settings") MusicStore.closeSettings(); else root.open = false }
                    else return
                    event.accepted = true
                }
            }
        }
    }
}
