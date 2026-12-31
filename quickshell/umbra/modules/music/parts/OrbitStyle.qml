pragma Singleton

import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.bars
import qs.modules.music

// Orbit's look, all of it from Umbra's own colours (BarStyle), so the wallpaper and the scheme change Orbit too.
// The window is one sheet of glass that niri blurs. The sides are a deeper shade of it, the page a thicker one.
// How thick follows the brightest part of the wallpaper: every text keeps a contrast of at least 4.5 to 1.
Singleton {
    id: root

    // ---- colour maths
    function mix(a: color, b: color, k: real): color { return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, 1) }
    function scale(c: color, k: real): color { return Qt.rgba(Math.min(1, c.r * k), Math.min(1, c.g * k), Math.min(1, c.b * k), 1) }
    function luma(c: color): real { return 0.3 * c.r + 0.59 * c.g + 0.11 * c.b }
    function lin(v: real): real { return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
    function lum(c: color): real { return 0.2126 * root.lin(c.r) + 0.7152 * root.lin(c.g) + 0.0722 * root.lin(c.b) }
    function contrast(a: color, b: color): real { const x = root.lum(a), y = root.lum(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05) }
    // the colour itself, moved toward white (or black) until it can be read on `ground`
    function legible(c: color, ground: color, least: real): color {
        const to = root.lum(ground) < 0.2 ? Qt.rgba(1, 1, 1, 1) : Qt.rgba(0, 0, 0, 1)
        // as bright as the colour itself can get first: white only comes in when that is not enough
        if (to.r === 1) { const top = Math.max(c.r, c.g, c.b, 0.01); for (let s = 1; s * top <= 0.96; s += 0.05) if (root.contrast(root.scale(c, s), ground) >= least) return root.scale(c, s); c = root.scale(c, 0.96 / top) }
        for (let k = 0; k < 1; k += 0.05) { const m = root.mix(c, to, k); if (root.contrast(m, ground) >= least) return m }
        return to
    }

    // ---- the glass
    readonly property bool overCover: MusicStore.immersive                // the full-screen lyrics: white on dark, whatever the scheme
    readonly property bool light: !root.overCover && root.luma(BarStyle.surface) > 0.5       // by the ground itself: Umbra's own flag calls the Black scheme light too
    readonly property string glass: BarStyle.solid || MusicStore.glassMode === "solid" ? "solid" : BarStyle.clear || MusicStore.glassMode === "clear" ? "clear" : "frosted"
    readonly property color surface: root.overCover && root.luma(BarStyle.surface) > 0.3 ? root.scale(BarStyle.surface, 0.16 / root.luma(BarStyle.surface)) : root.mix(BarStyle.surface, BarStyle.surface, 0)
    readonly property color deep: root.light ? root.mix(root.surface, "#ffffff", 0.6) : root.scale(root.surface, 0.5)
    // the brightest (dark look) or darkest (light look) a spot behind text may get, and what the wallpaper has
    readonly property real limit: root.light ? (root.glass === "clear" ? 0.66 : 0.71) : (root.glass === "clear" ? 0.384 : 0.313)
    readonly property real worst: root.light ? BarStyle.seen.colors.reduce((a, k) => Math.min(a, root.luma(k)), 0.3) * 0.9 : Math.min(1, BarStyle.brightest)
    function thick(tint: color, wish: real): real {
        if (root.glass === "solid") return 1
        const t = root.luma(tint), need = Math.max(0, Math.min(0.96, (root.worst - root.limit) / (root.worst - t || 1)))
        return root.glass === "clear" ? Math.max(0.55, need) : Math.max(wish + (BarStyle.wish - 0.4) * 0.3, need)
    }
    readonly property color page: Qt.alpha(root.surface, root.thick(root.surface, 0.80))
    readonly property color side: Qt.alpha(root.deep, root.thick(root.deep, 0.73))
    readonly property color popup: root.light ? root.mix(root.surface, "#ffffff", 0.6) : root.mix(root.surface, root.text, 0.04)
    readonly property color shadow: Qt.rgba(0, 0, 0, root.light ? 0.10 : 0.22)
    readonly property color scrim: Qt.rgba(0, 0, 0, root.light ? 0.25 : 0.40)
    // the hardest ground coloured text can stand on here: the wallpaper's worst spot through the glass
    function through(tint: color, thickness: real): real { return root.luma(tint) * thickness + root.worst * (1 - thickness) }
    readonly property real spot: root.light ? Math.max(root.limit, Math.min(root.through(root.surface, root.page.a), root.through(root.deep, root.side.a)))
        : Math.min(root.limit, Math.max(root.through(root.surface, root.page.a), root.through(root.deep, root.side.a)))
    readonly property color ground: Qt.rgba(root.spot, root.spot, root.spot, 1)
    // the top of a page takes the colour of its cover, held dark (or light) enough for the text on it
    function headOf(c: color): color {
        if (c.a < 0.5 || !MusicStore.coverColours) return root.page
        let m = root.mix(root.surface, c, root.light ? 0.24 : 0.34)
        if (root.light) { while (root.luma(m) < 0.8) m = root.mix(m, "#ffffff", 0.1) }
        else if (root.luma(m) > 0.27) m = root.scale(m, 0.27 / root.luma(m))
        return Qt.alpha(m, root.glass === "solid" ? 1 : 0.93)
    }

    // ---- text and fills
    readonly property color text: root.overCover ? "#ffffff" : root.light ? BarStyle.text : root.mix(BarStyle.text, "#ffffff", 0.5)
    readonly property color sub: root.mix(root.text, root.surface, root.glass === "clear" ? 0.08 : 0.13)
    readonly property color faint: root.mix(root.text, root.surface, root.glass === "clear" ? 0.13 : 0.22)
    readonly property color accent: root.legible(BarStyle.accent, root.ground, 4.6)
    readonly property color accentPicked: root.legible(BarStyle.accent, root.mix(root.ground, root.text, 0.15), 4.6)      // on a picked row
    readonly property color button: BarStyle.accent
    readonly property color ink: root.contrast(BarStyle.inkOnAccent, BarStyle.accent) >= 4.5 ? BarStyle.inkOnAccent : root.contrast("#000000", BarStyle.accent) >= root.contrast("#ffffff", BarStyle.accent) ? "#000000" : "#ffffff"
    readonly property color danger: root.legible(BarStyle.danger, root.ground, 4.6)
    readonly property color warning: root.legible(BarStyle.warning, root.ground, 4.6)
    readonly property color hover: Qt.alpha(root.text, 0.08)
    readonly property color press: Qt.alpha(root.text, 0.12)
    readonly property color picked: Qt.alpha(root.text, 0.15)
    readonly property color track: Qt.alpha(root.text, 0.24)       // the empty part of a line or a switch

    // ---- sizes: text 14, 16, 20, 28, 48; space in steps of 4
    readonly property int row: 60
    readonly property int radius: 8
    readonly property int radiusBig: 12
    readonly property int bar: 60
    readonly property int fast: BarStyle.ms(90)
    readonly property int slow: BarStyle.ms(160)
    readonly property string symbols: Appearance.font.family.iconMaterial
}
