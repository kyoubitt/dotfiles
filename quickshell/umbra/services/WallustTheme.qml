pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// Wallust-driven palette for the widgets panel (modules/widgets/) -
// deliberately separate from ScreenColors (which is material-color-generated
// off the bar's own pipeline) since the widgets panel was designed against
// wallust's own color roles specifically.
Singleton {
    id: root

    // Translucent again - the opaque phase was a workaround for
    // WlrLayer.Bottom not alpha-compositing correctly on this system. The
    // panel has been back on WlrLayer.Top since (confirmed correct
    // blending there via pixel sampling), so there's no reason to stay
    // opaque. These specific alpha values (not the ~0.32-0.40 "glassmorphism
    // spec" numbers) are the ones already proven legible against this
    // wallpaper earlier this session - lower reads as washed-out gray, not
    // a usable backdrop for the text on top of it.
    property color bgBase: alpha("#1A1412", 0.62)
    property color bgCard: alpha("#1E1614", 0.68)
    // the palette's own background and foreground, un-faded, for the bar and its popups
    property color rawBackground: "#1A1412"
    property color textPrimary: "#E0C097"
    property color textSecondary: "#A08A75"
    property color wallAccent: "#D4A373"
    // A colour picked in settings wins over the wallpaper's.
    readonly property string pick: Config.options?.colours?.accent ?? ""
    property color accent: root.pick.length > 0 ? root.pick : root.wallAccent
    // Translucent warm-tinted hairline, not a flat gray - reads as part
    // of the glass rather than a hard outline.
    property color cardBorder: alpha("#E0C097", 0.13)
    // Opaque dark text for content sitting on a solid accent fill (e.g.
    // the calendar's "today" circle) - bgBase itself is translucent, so
    // using it directly there would be nearly invisible against the
    // accent behind it.
    property color textOnAccent: "#1A1412"

    // Manual hex parsing rather than Qt.color(), which isn't a
    // guaranteed-available global - this only depends on Qt.rgba().
    function alpha(hex, a) {
        const h = hex.replace("#", "")
        const r = parseInt(h.substring(0, 2), 16) / 255
        const g = parseInt(h.substring(2, 4), 16) / 255
        const b = parseInt(h.substring(4, 6), 16) / 255
        return Qt.rgba(r, g, b, a)
    }

    // two neighbours of the accent for things that run from one colour to another (the equaliser, the sound waves): the
    // wallpaper's own colours that differ from it, made as bright as it is; beside a picked accent, that accent turned a little
    property var wallTones: []
    readonly property var tones: {
        const a = root.accent, h = Math.max(0, a.hsvHue), s = a.hsvSaturation, v = Math.max(0.72, a.hsvValue)
        const turn = by => Qt.hsva((h + by + 1) % 1, Math.max(0.25, s), Math.min(1, v * 1.05), 1)
        const away = c => { const d = Math.abs(c.hsvHue - h); return Math.min(d, 1 - d) }
        const far = root.pick.length > 0 ? [] : root.wallTones.map(c => Qt.color(c)).filter(c => c.hsvSaturation > 0.18 && away(c) > 0.035 && away(c) < 0.4).sort((x, y) => away(y) - away(x))
        const lit = c => Qt.hsva(c.hsvHue, Math.min(0.75, Math.max(0.3, c.hsvSaturation)), v, 1)
        return far.length > 1 ? [lit(far[0]), lit(far.find(c => Math.abs(c.hsvHue - far[0].hsvHue) > 0.05) ?? far[1])] : far.length === 1 ? [lit(far[0]), turn(0.06)] : [turn(-0.07), turn(0.07)]
    }

    function applyColors(data) {
        try {
            const special = data.special ?? {}
            const colors = data.colors ?? {}
            if (special.background) {
                root.bgBase = alpha(special.background, 0.62)
                root.bgCard = alpha(special.background, 0.68)
            }
            if (special.background) root.rawBackground = special.background
            if (special.foreground) root.textPrimary = special.foreground
            if (colors.color8) root.textSecondary = colors.color8
            if (colors.color4) root.wallAccent = colors.color4
            root.wallTones = [1, 2, 3, 5, 6].map(i => colors["color" + i]).filter(c => c)
        } catch (e) {
            console.warn("[WallustTheme] Failed to apply colors:", e)
        }
    }

    FileView {
        id: fv
        path: `${Quickshell.env("HOME")}/.cache/wallust/colors.json`
        watchChanges: true
        onFileChanged: reload()
        onLoaded: if (Palettes.waiting === "") root.applyColors(JSON.parse(fv.text()))
    }
    Connections { target: Palettes; function onShown(palette: var): void { root.applyColors(palette) } function onDone(): void { fv.reload() } }

    // wallust writes the file a moment after the wallpaper is applied, and a replaced file can slip past the file
    // watcher: read it again shortly after every wallpaper change so the colours never lag behind.
    readonly property string _wallpaper: Config.options?.background?.wallpaperPath ?? ""
    on_WallpaperChanged: recheck.restart()
    Timer { id: recheck; interval: 1800; onTriggered: fv.reload() }
}
