pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// The colours a theme or a wallpaper had last time, shown the moment it is picked. switchwall.sh works them out again behind
// it, for the apps as well, and keeps them here (~/.cache/umbra/palettes); until it is done, `waiting` is the palette on its
// way and what is still being written for the one before is not shown.
Singleton {
    id: root
    readonly property string folder: Directories.genericCache.toString().replace("file://", "") + "/umbra/palettes"
    property string waiting: ""
    signal shown(palette: var)              // wallust's sixteen, for WallustTheme and WallustColors
    signal shades(palette: var)             // matugen's shades, for MaterialThemeLoader
    signal done()                           // the files are new: read them

    function keyOf(theme: string, picture: string, accent: string): string {
        return (theme !== "" && theme !== "wallpaper" ? theme : Qt.md5(picture)) + (accent !== "" ? "-" + accent.replace("#", "") : "")
    }
    // `raw`: the theme's own file, for the first time
    function show(key: string, raw: var): void {
        waiting = key; late.restart()
        const p = read(palette, key + ".json") ?? raw, m = read(more, key + ".m3.json")
        if (p) shown(p)
        if (m) shades(m)
    }
    function read(file: var, name: string): var { file.path = folder + "/" + name; file.reload(); if (!file.waitForJob()) return null; try { return JSON.parse(file.text()) } catch (e) { return null } }
    function finish(): void { waiting = ""; late.stop(); done() }
    FileView { id: palette; blockLoading: true; printErrors: false }
    FileView { id: more; blockLoading: true; printErrors: false }
    FileView { id: now; path: root.folder + "/now"; watchChanges: true; printErrors: false; onFileChanged: reload(); onLoaded: if (root.waiting !== "" && text().trim() === root.waiting) root.finish() }
    // it never came (no wallust, a picture it cannot read): what the files say counts
    Timer { id: late; interval: 9000; onTriggered: root.finish() }
}
