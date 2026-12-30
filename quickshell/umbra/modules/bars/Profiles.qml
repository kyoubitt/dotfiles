pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// Saved set-ups: a name, the wallpaper, the colour scheme and the main bar, dock and panel settings. Applying one
// puts all of it back at once. Kept in ~/.local/state/umbra-profiles.json.
Singleton {
    id: root

    // What a profile remembers besides the wallpaper.
    readonly property var keys: ["iris.appearance.scheme", "iris.wallust", "bars.top.autoHide", "bars.top.smartHide", "bars.top.showFocus",
        "bars.top.showTools", "bars.top.workspaceStyle", "bars.top.height", "bars.top.trayMax", "iris.dock.autoHide", "iris.dock.edge",
        "iris.dock.iconSize", "iris.dock.magnification", "bars.sidebars.edgeHover", "bars.sidebars.edgeSide", "bars.osd.enable", "bars.osd.position",
        "bars.theme", "colours.accent", "bars.glassTint", "bars.glass.style", "bars.glass.tint", "bars.glass.blur", "bars.glass.rim", "bars.glass.bend", "bars.shape.corners", "bars.shape.text", "bars.shape.font",
        "bars.motion", "bars.top.look", "bars.song.cover", "bars.song.bars", "bars.song.title"]

    property var list: []
    property string active: ""

    function capture(name: string): void {
        const n = name.trim()
        if (n.length === 0) return
        const settings = {}
        for (const k of root.keys) { const v = Config.getNestedValue(k, undefined); if (v !== undefined) settings[k] = v }
        const p = { name: n, wallpaper: Config.options?.background?.wallpaperPath ?? "", settings: settings, colours: [BarStyle.accent, BarStyle.surface, BarStyle.text].map(c => String(c)) }
        const at = root.list.findIndex(x => x.name === n)
        root.list = at < 0 ? root.list.concat([p]) : root.list.map((x, i) => i === at ? p : x)
        root.active = n
        root.save()
    }
    function apply(name: string): void {
        const p = root.list.find(x => x.name === name)
        if (!p) return
        for (const k of Object.keys(p.settings)) Config.setNestedValue(k, p.settings[k])
        if (p.settings["bars.theme"] !== undefined && !p.wallpaper) Themes.pick(p.settings["bars.theme"])
        if (p.wallpaper) WallpaperState.apply(p.wallpaper, "", 0.5, 0.5)
        root.active = name
        root.save()
    }
    function rename(name: string, to: string): void {
        const n = to.trim()
        if (n === "" || n === name || root.list.some(x => x.name === n)) return
        root.list = root.list.map(x => x.name === name ? Object.assign({}, x, { name: n }) : x)
        if (root.active === name) root.active = n
        root.save()
    }
    // a name to begin with: the wallpaper's own, or a number behind it when that one is taken
    function suggest(): string {
        const file = String(Config.options?.background?.wallpaperPath ?? "").split("/").pop().replace(/\.[^.]+$/, "").replace(/[-_]+/g, " ").trim()
        const base = file === "" ? "My look" : file.charAt(0).toUpperCase() + file.slice(1)
        let n = base
        for (let i = 2; root.list.some(x => x.name === n); i++) n = base + " " + i
        return n
    }
    function remove(name: string): void {
        root.list = root.list.filter(x => x.name !== name)
        if (root.active === name) root.active = ""
        root.save()
    }
    function save(): void { file.setText(JSON.stringify({ active: root.active, list: root.list })) }

    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.local/state/umbra-profiles.json"
        onLoaded: { try { const d = JSON.parse(file.text()); root.list = d.list ?? []; root.active = d.active ?? "" } catch (e) {} }
    }
}
