pragma Singleton

import QtQuick
import Quickshell
import qs.modules.common
import qs.services
import qs.modules.iris.style

// Sizes and colours shared by the bars. Colours come straight from the
// wallust palette, so a wallpaper change re-tints every bar.
Singleton {
    // The shell's one set of colours: iNiR's Material 3 layers and text (Appearance.colors, from the wallpaper), with the
    // accent from the wallpaper's palette or the one picked in Settings. Everything else reads these.
    readonly property var c: Appearance.colors
    // One typeface for the whole shell. Clocks and titles are the same face, heavier.
    readonly property string displayFont: Appearance.font.family.expressive
    readonly property var axes: displayFont === "Google Sans Flex" ? ({ "ROND": 100 }) : ({})
    // The bar's tabs hang from the screen's edge and flare into it; `gutter` is the gap round the few things that float.
    readonly property bool strip: Config.options?.bars?.top?.look === "strip"
    readonly property int flare: Math.round(18 * Math.min(1, corners))
    readonly property int gutter: 8
    readonly property int underBar: barHeight + gutter
    readonly property int barHeight: Math.max(28, Config.options?.bars?.top?.height ?? 36)
    readonly property real corners: Math.max(0, Math.min(150, look?.shape?.corners ?? 100)) / 100
    readonly property int radiusSheet: Math.round(22 * corners)
    readonly property int radiusPane: Math.round(26 * corners)
    // The umbra: the wallpaper's own darkest colour, taken most of the way to black. Windows are this; panels are clear
    // glass with a little of it in them (Settings > Panels > Glass darkness).
    readonly property var look: Config.options?.bars
    // A theme picked in Settings > Look keeps its own ground, a little deeper so text reads on the glass.
    readonly property bool themed: (look?.theme ?? "wallpaper") !== "wallpaper"
    // The three looks (Settings > Look, or the button in the quick panel). Everything made of glass follows.
    readonly property var looks: [{ v: "clear", l: "Clear", i: "water_drop" }, { v: "frosted", l: "Frosted", i: "blur_on" }, { v: "dark", l: "Dark", i: "dark_mode" }]
    readonly property string glassStyle: GameMode.plain ? "dark" : ["clear", "dark"].includes(look?.glass?.style) ? look.glass.style : "frosted"
    function nextLook(): void { Config.setNestedValue("bars.glass.style", looks[(looks.findIndex(k => k.v === glassStyle) + 1) % 3].v) }
    readonly property bool clear: glassStyle === "clear"
    readonly property bool solid: glassStyle === "dark"
    readonly property string tint: look?.glass?.tint ?? "theme"
    readonly property bool pale: tint === "white" && !solid                  // milk glass: the text turns dark
    function deep(k: color, top: real): color {
        const m = Math.max(k.r, k.g, k.b, 0.001), q = Math.min(1, top / m)
        return Qt.rgba(k.r * q, k.g * q, k.b * q, 1)
    }
    readonly property color umbra: tint === "black" ? "#000000" : tint === "clear" ? "#0b0b0d" : pale ? "#f4f4f7"
        : tint === "accent" ? deep(accent, 0.2) : deep(WallustTheme.rawBackground, themed ? 0.17 : 0.062)
    // Wallpaper glass: what opens shows the blurred wallpaper through a mid-dark shade of the wallpaper's own colour. The
    // shade is only as thick as white text needs over the brightest part of the picture, so a dark picture shows most.
    readonly property ColorQuantizer seen: ColorQuantizer { depth: 3; rescaleSize: 32; source: !solid && (Config.options?.background?.wallpaperPath ?? "") !== "" ? Qt.resolvedUrl("file://" + Config.options.background.wallpaperPath) : "" }
    function luma(k: color): real { return 0.3 * k.r + 0.59 * k.g + 0.11 * k.b }
    readonly property color average: {
        const l = seen.colors, n = Math.max(1, l.length)
        return Qt.rgba(l.reduce((a, k) => a + k.r, 0) / n, l.reduce((a, k) => a + k.g, 0) / n, l.reduce((a, k) => a + k.b, 0) / n, 1)
    }
    readonly property real brightest: seen.colors.reduce((a, k) => Math.max(a, luma(k), 0.62 * Math.max(k.r, k.g, k.b)), 0.3) * 1.06
    readonly property color shade: solid || pale || tint !== "theme" ? umbra : themed ? deep(WallustTheme.rawBackground, 0.17) : deep(Qt.hsva(Math.max(0, average.hsvHue), Math.min(0.6, average.hsvSaturation * 1.7), average.hsvValue, 1), 0.105)
    readonly property real wish: Math.max(0, Math.min(100, look?.glassTint ?? 65)) / 100            // Settings > Panels > Glass darkness; 65 is what the text needs
    // how bright the picture is: 0 for a dark one, 1 for a pale one. The clear bar has no blur to calm what is behind it.
    readonly property real glare: Math.max(0, Math.min(1, (luma(average) - 0.3) / 0.3))
    // Orbit's glass (music/parts/OrbitStyle), for everything: a deeper shade of the ground, never thinner than the text on it needs
    // over the wallpaper's worst spot. Darkness only adds to that. (The rule lives here too: OrbitStyle reads BarStyle, not the other way round.)
    readonly property bool lightGround: luma(surface) > 0.5
    readonly property color deepShade: lightGround ? Qt.tint(surface, Qt.rgba(1, 1, 1, 0.6)) : Qt.rgba(surface.r * 0.5, surface.g * 0.5, surface.b * 0.5, 1)
    readonly property real worst: lightGround ? seen.colors.reduce((a, k) => Math.min(a, luma(k)), 0.3) * 0.9 : Math.min(1, brightest)
    function thick(k: color, wished: real, style: string, small = false): real {
        if (style === "dark") return 1
        const limit = lightGround ? (style === "clear" ? 0.66 : 0.71) : (style === "clear" ? 0.35 : 0.313)
        const least = Math.max(0, Math.min(0.96, (worst - limit) / (worst - luma(k) || 1)))
        return Math.max(style === "clear" ? (small ? 0.65 + Math.max(0, wish - 0.4) * 0.5 : 0.82 + Math.max(0, wish - 0.4) * 0.22) : Math.min(0.96, wished + (wish - 0.4) * 0.3), least)
    }
    readonly property color ground: solid ? surface : deepShade
    readonly property real glassTint: thick(ground, 0.73, glassStyle)
    readonly property real baseTint: solid ? 1 : clear ? Math.min(0.95, wish * (tint === "clear" ? 0.5 : 1) * (0.75 + 0.45 * glare)) : glassTint
    readonly property bool frosted: glassStyle === "frosted" && (look?.glass?.blur ?? true)
    readonly property bool blur: frosted                 // clear glass is sharp: you see what is really behind it
    // up to 100 % it is hardly more than a hint; from there on it can be seen
    readonly property real rim: (v => v <= 1 ? v : 1 + (v - 1) * 4)(Math.max(0, Math.min(200, look?.glass?.rim ?? 100)) / 100) * (clear ? 1.25 : solid ? 0.45 : 1)
    readonly property real bend: Math.max(0, Math.min(200, look?.glass?.bend ?? 100)) / 100
    readonly property real thin: solid ? 1 : clear ? 0.86 : 0.96           // the bar is a little clearer than what opens from it
    readonly property color glass: Qt.alpha(ground, glassTint)                       // panes with text in them
    // clear glass over a page of text: a panel is thicker than a pill with a word or two, else the page reads through it
    readonly property color glassPill: Qt.alpha(ground, thick(ground, 0.73, glassStyle, true))
    readonly property color glassSide: Qt.alpha(deepShade, glassTint)                // a sidebar; the page beside it is `pageVeil` laid over the same glass
    readonly property color pageVeil: {
        if (solid) return surface
        const p = thick(surface, 0.80, glassStyle), o = 1 - (1 - p) / (1 - glassTint)
        if (o < 0.05) return Qt.alpha(text, 0.04)
        const mix = (s, d) => Math.max(0, Math.min(1, (s * p - d * glassTint * (1 - o)) / o))
        return Qt.rgba(mix(surface.r, deepShade.r), mix(surface.g, deepShade.g), mix(surface.b, deepShade.b), o)
    }
    readonly property color barShade: clear ? umbra : ground
    readonly property color glassClear: Qt.alpha(barShade, baseTint * thin)          // the bar, the volume pill: a word or two
    // a tab is as clear as the bar and gets the popup's tint as it grows into one
    function pouring(p: real): color { const q = Math.max(0, Math.min(1, p)); const a = barShade, b = ground; return Qt.rgba(a.r + (b.r - a.r) * q, a.g + (b.g - a.g) * q, a.b + (b.b - a.b) * q, baseTint * thin * (1 - q) + glassTint * q) }
    readonly property color ice: pale ? "#17171b" : Qt.tint(themed ? Qt.tint("#f2f2f5", Qt.alpha(WallustTheme.textPrimary, 0.5)) : "#e9e9ee", Qt.rgba(accent.r, accent.g, accent.b, 0.08))
    // The scheme picked on the Colours page: Dark, Ink or Light take the surfaces, text and accent from the solved palette
    // (the same one the dock and launcher use); Auto keeps the wallpaper's Material layers.
    readonly property bool schemed: ["dark", "ink", "light"].includes(String(Config.options?.iris?.appearance?.scheme ?? "auto"))
    readonly property color plate: surface
    readonly property color surface: schemed ? IrisStyle.surfaceOpaque : shade
    readonly property color card: schemed ? Qt.alpha(IrisStyle.text, 0.07) : Qt.alpha(ice, 0.075)
    readonly property color cardHigh: schemed ? Qt.alpha(IrisStyle.text, 0.13) : Qt.alpha(ice, 0.14)
    // the same two without glass, for what floats on its own
    readonly property color cardSolid: Qt.tint(surface, card)
    readonly property color cardHighSolid: Qt.tint(surface, cardHigh)
    readonly property color text: schemed ? IrisStyle.text : ice
    readonly property color subtext: schemed ? IrisStyle.subtext : Qt.tint(shade, Qt.rgba(ice.r, ice.g, ice.b, solid ? 0.86 : 0.94))
    readonly property color border: Qt.tint(surface, Qt.rgba(text.r, text.g, text.b, 0.14))
    readonly property color faint: Qt.alpha(text, 0.55)        // off, empty, not yet
    readonly property color accent: schemed ? IrisStyle.accent : pale ? deep(WallustTheme.accent, 0.5) : WallustTheme.accent
    // not called onAccent: beside a property `accent` QML takes that for a handler, and it would stay black
    readonly property color inkOnAccent: schemed ? IrisStyle.inkOnAccent : pale ? Qt.rgba(1, 1, 1, 1) : WallustTheme.textOnAccent
    // tonal accent: the accent faintly over the surface, for selected chips, tonal buttons, icon tiles
    readonly property color accentContainer: Qt.tint(card, Qt.rgba(accent.r, accent.g, accent.b, 0.26))
    readonly property color inkOnAccentContainer: Qt.tint(text, Qt.rgba(accent.r, accent.g, accent.b, 0.35))
    // state layers: the text colour faintly over a surface (hover 8 %, press 12 %)
    readonly property color plateHover: Qt.tint(plate, Qt.rgba(text.r, text.g, text.b, 0.08))
    readonly property color plateActive: Qt.tint(plate, Qt.rgba(text.r, text.g, text.b, 0.12))

    // shared look tokens for the other bar widgets
    readonly property color hoverFill: Qt.rgba(text.r, text.g, text.b, 0.08)
    readonly property color pressFill: Qt.rgba(text.r, text.g, text.b, 0.12)
    readonly property color picked: Qt.rgba(text.r, text.g, text.b, 0.15)            // the open page, the lit row
    readonly property color track: Qt.rgba(text.r, text.g, text.b, 0.24)             // the empty part of a line
    readonly property color focusRing: Qt.rgba(accent.r, accent.g, accent.b, 0.9)

    readonly property real textScale: Math.max(80, Math.min(125, look?.shape?.text ?? 100)) / 100
    // second lines and labels one step bigger than drawn: under 12 px letters have too few pixels to look sharp
    function px(n: real): int { return Math.round((n >= 10 && n <= 13 ? n + 1 : n) * textScale) }
    readonly property int fontSize: px(13)
    readonly property int iconSize: 18
    readonly property int gap: 6
    readonly property int padding: 10

    // One look for every card, panel and chip: the same corners, the same hairline edge, the same shadow and motion.
    readonly property int radiusSmall: Math.round(8 * corners)      // buttons, fields
    readonly property int radiusMedium: Math.round(12 * corners)     // cards
    readonly property int radiusLarge: Math.round(18 * corners)      // panels, banners
    readonly property color edge: "transparent"                 // panels and cards have no outline
    readonly property real shadowOpacity: 0.3
    // Motion (Settings > Look): every length goes through ms(). Liquid overshoots a little and settles, Quick is short
    // and flat, Off is at once.
    readonly property string motion: look?.motion ?? "liquid"
    readonly property bool liquid: motion === "liquid"
    readonly property real pace: motion === "off" || GameMode.still ? 0 : motion === "quick" ? 0.55 : 1
    function ms(n: real): int { return Math.round(n * pace) }
    readonly property int motionFast: ms(120)
    readonly property int motionNormal: ms(180)
    readonly property int motionSlow: ms(240)
    readonly property int settle: liquid ? Easing.OutBack : Easing.OutCubic      // things that move to a place
    readonly property real give: 0.9                                             // how far past it they go
    readonly property var easeEmphasized: [0.05, 0.7, 0.1, 1.0, 1, 1]

    // wttr.in weather codes -> Material symbol and plain text.
    // Warnings and "critical" stay red whatever the wallpaper is: one place to change it.
    // state colours that stay legible on the Light scheme's pale surfaces
    readonly property bool lightScheme: (schemed && IrisStyle.light) || (!schemed && pale)
    readonly property color success: lightScheme ? "#1f7a43" : "#7bd88f"
    readonly property color warning: lightScheme ? "#a85f00" : "#f5b85a"
    readonly property color danger: pale && !schemed ? "#b3261e" : c.colError
    readonly property color warm: "#e8a77c"
    readonly property color cool: "#7fb6e6"
}
