pragma ComponentBehavior: Bound

import QtQuick
import qs
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.music.orbit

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
    onOpenChanged: { if (!root.open) { MusicStore.menuList = null; MusicStore.menuTrack = null; MusicStore.tipOwner = null; MusicStore.tipText = "" }   // menus don't wait in a closed window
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
            color: "#000000"
            visible: root.open
            onVisibleChanged: { console.log("[orbit-win] visible=" + visible); if (!visible) root.open = false }

            // ---- sign-in
            Item {
                anchors.fill: parent; visible: !MusicApi.signedIn
                Column {
                    anchors.centerIn: parent; width: 440; spacing: 14
                    Image { width: 72; height: 72; source: Qt.resolvedUrl("../../assets/icons/orbit.svg"); sourceSize: Qt.size(144, 144); smooth: true }
                    EText { text: "Orbit"; font.pixelSize: 30; font.weight: Font.DemiBold }
                    EText { width: parent.width; wrapMode: Text.Wrap; color: OrbitStyle.subtext
                        text: "A QML client for Spotify. Search, playlists and your stats, driving your own Spotify (Premium). Make a free Spotify app once:\n1. developer.spotify.com/dashboard > Create app\n2. Redirect URI: http://127.0.0.1:8898/callback\n3. Tick Web API, then paste its Client ID below." }
                    Rectangle {
                        width: parent.width; height: 44; radius: 23; color: OrbitStyle.plate; border.width: 1; border.color: idIn.activeFocus ? MusicStore.accent : OrbitStyle.border
                        TextInput {
                            id: idIn
                            x: 18; width: parent.width - 36; anchors.verticalCenter: parent.verticalCenter
                            color: OrbitStyle.text; font.pixelSize: OrbitStyle.fontSize; clip: true; selectByMouse: true
                            text: MusicApi.clientId
                            onEditingFinished: Config.setNestedValue("music.clientId", text.trim())
                        }
                        EText { x: 18; anchors.verticalCenter: parent.verticalCenter; visible: idIn.text.length === 0; text: "Client ID"; color: OrbitStyle.subtext }
                    }
                    Pill { text: MusicApi.busy ? "Waiting…" : "Sign in"; onTapped: { Config.setNestedValue("music.clientId", idIn.text.trim()); MusicApi.signIn() } }
                    EText { visible: MusicApi.status.length > 0; width: parent.width; wrapMode: Text.Wrap; text: MusicApi.status; color: OrbitStyle.danger }
                }
            }

            // ---- the app
            // while the full-window player is open the app behind it takes no input at all: clicks on the lyrics used to reach
            // the song list hidden behind them and played those songs (Road trip rows 1-4 kept starting)
            Shell2 { visible: MusicApi.signedIn; enabled: !MusicStore.immersive; onOpenImmersive: MusicStore.immersive = true }

            // full-window player, fading and rising over everything
            Loader {
                anchors.fill: parent
                active: MusicStore.immersive && MusicApi.signedIn
                sourceComponent: NowPlaying2 { onClosed: MusicStore.immersive = false }
                opacity: active ? 1 : 0           // no fade: a half-faded overlay showed the page behind it through the lyrics
            }

            // ---- the song menu and the playlist picker
            SongSheet { anchors.fill: parent; z: 50 }
            EditDetails { z: 55 }
            ShortcutsSheet { z: 58 }
            ListMenu { z: 57 }
            TipLabel { z: 70 }

            // ---- maximise and close (niri has no minimising)
            Row {
                z: 40; anchors { top: parent.top; right: parent.right; topMargin: 18; rightMargin: 12 } spacing: 2
                Repeater {
                    model: ["max", "close"]
                    delegate: Item {
                        id: cb
                        required property string modelData
                        readonly property bool isClose: modelData === "close"
                        width: 40; height: 36
                        Rectangle { anchors.fill: parent; radius: 8
                            color: cbh.pressed ? (cb.isClose ? "#C42B1C" : Qt.rgba(1, 1, 1, 0.16)) : (cbh.hovered ? (cb.isClose ? "#E81123" : Qt.rgba(1, 1, 1, 0.10)) : "transparent")
                            Behavior on color { ColorAnimation { duration: 60 } } }
                        OrbitIcon { anchors.centerIn: parent; size: 20; color: cbh.hovered ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.72)
                            name: cb.isClose ? "close" : win.maximized ? "filter_none" : "crop_square" }
                        Hit { id: cbh; anchors.fill: parent; pointer: false
                            onTapped: {
                                if (cb.isClose) root.open = false; else win.maximized = !win.maximized
                            } }
                    }
                }
            }

            // ---- a short message (with an action button when there is one, like Undo)
            Rectangle {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 112 }
                width: noteText.implicitWidth + 44 + (MusicStore.noteLabel.length > 0 ? undoText.implicitWidth + 28 : 0); height: 40; radius: 8; z: 60
                color: "#EDEDED"; opacity: MusicStore.note.length > 0 ? 1 : 0; visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 140 } }
                EText { id: noteText; x: 22; anchors.verticalCenter: parent.verticalCenter; text: MusicStore.note; font.weight: Font.Medium; color: "#000000" }
                EText { id: undoText; visible: MusicStore.noteLabel.length > 0; anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
                    text: MusicStore.noteLabel; font.weight: Font.Bold; color: "#000000"
                    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 3 } height: 1.5; color: "#000000" } }
                Hit { visible: MusicStore.noteLabel.length > 0; anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: undoText.implicitWidth + 40
                    onTapped: { const f = MusicStore.noteFn; MusicStore.noteLabel = ""; MusicStore.noteFn = null; if (f) f() } }
            }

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
                    if (event.text === "?") MusicStore.helpOpen = !MusicStore.helpOpen
                    else if (event.key === Qt.Key_Space) Playback.toggle()
                    else if ((event.modifiers & Qt.ShiftModifier) && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) {
                        const p = Playback.player; if (p) p.position = Math.max(0, Math.min((p.length || 1) - 1, Playback.now() + (event.key === Qt.Key_Right ? 10 : -10))) }
                    else if (event.key === Qt.Key_Up && !(event.modifiers & Qt.AltModifier)) MusicStore.setVolume(Math.min(100, MusicStore.volume + 5))
                    else if (event.key === Qt.Key_Down && !(event.modifiers & Qt.AltModifier)) MusicStore.setVolume(Math.max(0, MusicStore.volume - 5))
                    else if (event.key === Qt.Key_0) MusicStore.toggleMute()
                    else if (event.key === Qt.Key_S) MusicStore.toggleShuffle()
                    else if (event.key === Qt.Key_R) MusicStore.cycleRepeat()
                    else if (event.key === Qt.Key_Q) MusicStore.queueOpen = !MusicStore.queueOpen
                    else if (event.key === Qt.Key_B || event.text === "+") MusicStore.plus()
                    else if (event.key === Qt.Key_N) { console.log("[skip] N key"); Playback.next() }
                    else if (event.key === Qt.Key_P) Playback.previous()
                    else if (event.key === Qt.Key_F) MusicStore.immersive = !MusicStore.immersive
                    else if (event.key === Qt.Key_M) MusicStore.miniOpen = !MusicStore.miniOpen
                    else if (event.key === Qt.Key_Slash) MusicStore.go("search", null)
                    else if (event.key === Qt.Key_H) MusicStore.back()
                    else if (event.key === Qt.Key_L) MusicStore.forward()
                    else if (event.key === Qt.Key_Escape) { if (MusicStore.helpOpen) MusicStore.helpOpen = false; else if (MusicStore.menuList !== null) MusicStore.menuList = null; else if (MusicStore.pickTrack !== null) MusicStore.pickTrack = null; else if (MusicStore.hasSelection) MusicStore.clearSelection(); else if (MusicStore.immersive) MusicStore.immersive = false; else root.open = false }
                    else return
                    event.accepted = true
                }
            }
        }
    }
}
