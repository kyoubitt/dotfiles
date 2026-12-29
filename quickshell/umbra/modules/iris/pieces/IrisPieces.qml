pragma Singleton

import QtQuick
import Quickshell
import qs.services
import qs.modules.common

// Stand-in for iNiR's floating-pieces registry. Apps are never detached from
// the dock here, so every query answers "not floating".
Singleton {
    function appPieceId(appId: string): string { return "app:" + String(appId ?? "").toLowerCase() }
    function appFloating(appId: string): bool { return false }
    function appIcon(appId: string, toplevels: var): string {
        const id = String(appId ?? "")
        // The game window's class is "Minecraft* <version>"; the shared icon
        // guess gives it the launcher's icon, so the dock uses the game's own.
        if (/^minecraft/i.test(id)) return Directories.assetsPath + "/icons/minecraft.png"
        // the shell's own windows: the settings, or Orbit when nothing else is open
        if (AppSearch.isShell(id)) return AppSearch.windowIcon(id, titleOf(toplevels))
        const entry = AppSearch.lookupDesktopEntry(id)
        const icon = entry?.icon || AppSearch.guessIcon(id)
        // no such icon (e.g. a dialog of class "GTK Application"): a plain app icon, not Qt's checkerboard
        return icon.startsWith("/") || icon.startsWith("umbra:") || AppSearch.iconExists(icon) ? icon : "application-x-executable"
    }
    function titleOf(toplevels: var): string { const t = (toplevels ?? []).map(k => String(k?.title ?? "")); return t.length > 0 && t.every(k => k === "Orbit") ? "Orbit" : t.find(k => k !== "Orbit") ?? "" }
    function labelOf(kind: string): string { return String(kind ?? "") }
    readonly property string defaultPlace: ""
    function placeApp(appId: string, place: string, x: real, y: real): void {}
    function removeApp(appId: string): void {}
}
