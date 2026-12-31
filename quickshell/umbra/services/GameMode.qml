pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.services

// Game mode: while a game is open, messages wait and the shell does without animations, blur and moving sound bars. It starts
// by itself with the game's first window, in any size, or by hand, and ends with the game or by hand.
// Nothing it changes is saved, so there is nothing to put back after a crash.
Singleton {
    id: root

    readonly property var options: Config.options?.gameMode ?? ({})
    readonly property bool active: byHand || playing
    property bool byHand: false
    property bool playing: false
    readonly property bool quiet: active && (options.quiet ?? true)                    // messages wait, urgent ones don't
    readonly property bool disableAnimations: options.disableAnimations ?? true
    readonly property bool disableEffects: options.disableEffects ?? true
    readonly property bool plain: active && disableEffects
    readonly property bool still: active && disableAnimations
    readonly property bool visualizersSuppressed: plain
    readonly property bool disableReloadToasts: options.disableReloadToasts ?? true

    property double since: 0
    onActiveChanged: {
        if (active) { since = Date.now(); return }
        // who wrote meanwhile, in one message
        const w = Focus.waited(since)
        if ((options.quiet ?? true) && w.count > 0) Quickshell.execDetached(["notify-send", "-a", "Game mode", "--", w.count === 1 ? "1 message waited" : w.count + " messages waited", w.names])
    }

    function toggle(): void { if (active) deactivate(); else activate() }
    function activate(): void { byHand = true }
    // by hand it also stays off for the game that is running
    function deactivate(): void { byHand = false; if (playing) { refused = games; playing = false } }
    property var games: []                      // the open ones, by window
    property var refused: []

    IpcHandler {
        target: "gamemode"
        function toggle(): void { root.toggle() }
        function activate(): void { root.activate() }
        function deactivate(): void { root.deactivate() }
        function status(): string { return root.byHand ? "on" : root.playing ? "on, by itself" : "off" }
    }

    // ---- is it a game?
    // shops and starters call themselves games too
    readonly property var starters: /^(steam|steamwebhelper|lutris|net\.lutris|heroic|com\.heroicgameslauncher|com\.usebottles|bottles|org\.prismlauncher|prismlauncher|minecraft-?launcher|itch|io\.itch|gamehub|cartridges|page\.kramo|faugus|protonup|net\.davidotek|goverlay|mangojuice|es-de)/i
    readonly property var named: /^(steam_app_|steam_proton|gamescope|minecraft|net\.minecraft|cs2$|dota2$|hl2_linux|retroarch|org\.libretro|osu!?$|factorio|love$|scummvm|dosbox)|\.exe$|\.x86(_64)?$/i
    function isGame(window: var): bool {
        const id = String(window?.app_id ?? "")
        if (id === "") return false
        const own = (options.apps ?? []).some(a => a !== "" && id.toLowerCase().includes(String(a).toLowerCase()))
        return own || !starters.test(id) && (named.test(id) || [...(DesktopEntries.heuristicLookup(id)?.categories ?? [])].includes("Game"))
    }
    // niri does not say it, but a full screen window is as large as its screen; a maximised one leaves the bar
    function isWindowFullscreen(window: var): bool {
        const size = window?.layout?.window_size, screen = NiriService.outputs[NiriService.workspaces[window?.workspace_id]?.output]?.logical
        return !!size && !!screen && size[0] >= screen.width - 4 && size[1] >= screen.height - 4
    }

    property bool hasAnyFullscreenWindow: false
    function look(): void {
        hasAnyFullscreenWindow = (NiriService.windows ?? []).some(w => root.isWindowFullscreen(w))
        const all = NiriService.windows ?? []
        const now = all.filter(w => root.isGame(w)).map(w => w.id)
        if (now.join() !== games.join()) games = now
        refused = refused.length === 0 ? refused : refused.filter(id => now.includes(id))
        playing = (options.auto ?? true) && now.some(id => !refused.includes(id))
    }
    // many windows can change at once
    Timer { id: soon; interval: 40; onTriggered: root.look() }
    Connections {
        target: NiriService
        function onWindowsChanged() { if (!soon.running) soon.start() }
    }
    onOptionsChanged: soon.restart()
    Component.onCompleted: soon.restart()
}
