pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// Live wallust palette (~/.cache/wallust/colors.json, regenerated on every
// wallpaper switch by applycolor.sh) - the actual 16-color ANSI palette
// wallust produces, as opposed to ScreenColors' separate material-colors
// pipeline. For anything meant to read as "terminal/code themed" (like the
// clipboard panel's code previews), this is the palette that should drive
// it so those colors track the current wallpaper the same way a themed
// terminal would.
Singleton {
    id: root

    // Index-matched to color0..color15 (standard ANSI roles: 1 red, 2 green,
    // 3 yellow, 4 blue, 5 magenta, 6 cyan, 7 white, 8-15 bright variants).
    property list<color> colors: ["#888888", "#888888", "#888888", "#888888", "#888888", "#888888", "#888888", "#888888", "#888888", "#888888", "#888888", "#888888", "#888888", "#888888", "#888888", "#888888"]

    readonly property color red: colors[1]
    readonly property color green: colors[2]
    readonly property color yellow: colors[3]
    readonly property color magenta: colors[5]
    readonly property color cyan: colors[6]
    readonly property color brightBlack: colors[8]

    FileView {
        id: colorsFile
        path: Qt.resolvedUrl(`${Directories.genericCache}/wallust/colors.json`)
        watchChanges: true
        onFileChanged: reload()
        onLoaded: if (Palettes.waiting === "") { try { root.apply(JSON.parse(text())) } catch (e) {} }
    }
    function apply(data: var): void {
        const cols = root.colors.slice()
        for (let i = 0; i < 16; i++) {
            const c = data.colors?.[`color${i}`]
            if (c) cols[i] = c
        }
        root.colors = cols
    }
    Connections { target: Palettes; function onShown(palette: var): void { root.apply(palette) } function onDone(): void { colorsFile.reload() } }

    // wallust writes the file a moment after the wallpaper is applied, and a replaced file can slip past the file
    // watcher: read it again shortly after every wallpaper change so the colours never lag behind.
    readonly property string _wallpaper: Config.options?.background?.wallpaperPath ?? ""
    on_WallpaperChanged: recheck.restart()
    Timer { id: recheck; interval: 1800; onTriggered: colorsFile.reload() }
}
