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
    readonly property int displayWeight: Font.Bold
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
    readonly property color shade: tint === "black" ? "#000000" : tint === "clear" ? "#0b0b0d" : pale ? "#f4f4f7"
        : tint === "accent" ? deep(accent, 0.2) : deep(WallustTheme.rawBackground, themed ? 0.17 : 0.062)
    // how bright the picture is: 0 for a dark one, 1 for a pale one. Clear glass has no blur to calm what is behind it, so
    // over a bright picture it takes more shade.
    readonly property ColorQuantizer seen: ColorQuantizer { depth: 0; rescaleSize: 32; source: clear && (Config.options?.background?.wallpaperPath ?? "") !== "" ? Qt.resolvedUrl("file://" + Config.options.background.wallpaperPath) : "" }
    readonly property color average: seen.colors[0] ?? "#000000"
    readonly property real glare: Math.max(0, Math.min(1, (0.3 * average.r + 0.59 * average.g + 0.11 * average.b - 0.3) / 0.3))
    readonly property real baseTint: solid ? 1 : Math.min(0.95, Math.max(0, Math.min(100, look?.glassTint ?? 65)) / 100 * (tint === "clear" ? 0.5 : 1) * (clear ? 0.75 + 0.45 * glare : 0.95))
    // Clear glass is for the bar and the dock, which lie on the wallpaper. What opens has text in it and can lie over anything:
    // it is always soft and nearly solid, so every panel looks the same.
    readonly property real glassTint: clear ? Math.max(0.9, baseTint) : baseTint
    readonly property bool frosted: glassStyle === "frosted" && (look?.glass?.blur ?? true)
    readonly property bool blur: frosted || (clear && (look?.glass?.blur ?? true))                 // what opens; the bar and the dock only when `frosted`
    readonly property real rim: Math.max(0, Math.min(200, look?.glass?.rim ?? 100)) / 100 * (clear ? 1.25 : solid ? 0.45 : 1)
    readonly property real bend: Math.max(0, Math.min(200, look?.glass?.bend ?? 100)) / 100
    readonly property real thin: solid ? 1 : clear ? 0.86 : 0.96           // the bar is a little clearer than what opens from it
    readonly property color glass: Qt.alpha(surface, glassTint)                       // panes with text in them
    readonly property color glassClear: Qt.alpha(surface, baseTint * thin)           // the bar, the volume pill: a word or two
    // a tab is as clear as the bar and gets the popup's tint as it grows into one
    function pouring(p: real): color { const q = Math.max(0, Math.min(1, p)); return Qt.alpha(surface, baseTint * thin * (1 - q) + glassTint * q) }
    readonly property color ice: pale ? "#17171b" : Qt.tint(themed ? Qt.tint("#f2f2f5", Qt.alpha(WallustTheme.textPrimary, 0.5)) : "#e9e9ee", Qt.rgba(accent.r, accent.g, accent.b, 0.08))
    // The scheme picked on the Colours page: Dark, Ink or Light take the surfaces, text and accent from the solved palette
    // (the same one the dock and launcher use); Auto keeps the wallpaper's Material layers.
    readonly property bool schemed: ["dark", "ink", "light"].includes(String(Config.options?.iris?.appearance?.scheme ?? "auto"))
    readonly property color plate: surface
    readonly property color pillPlate: card
    readonly property color surface: schemed ? IrisStyle.surfaceOpaque : frosted && !pale ? Qt.tint(shade, Qt.alpha(ice, 0.055)) : shade
    readonly property color card: schemed ? Qt.alpha(IrisStyle.text, 0.07) : Qt.alpha(ice, 0.075)
    readonly property color cardHigh: schemed ? Qt.alpha(IrisStyle.text, 0.13) : Qt.alpha(ice, 0.14)
    // the same two without glass, for what floats on its own
    readonly property color cardSolid: Qt.tint(surface, card)
    readonly property color cardHighSolid: Qt.tint(surface, cardHigh)
    readonly property color text: schemed ? IrisStyle.text : ice
    readonly property color subtext: schemed ? IrisStyle.subtext : Qt.tint(shade, Qt.rgba(ice.r, ice.g, ice.b, 0.86))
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
    readonly property color cardHover: Qt.tint(card, Qt.rgba(text.r, text.g, text.b, 0.08))

    // shared look tokens for the other bar widgets
    readonly property color plateGlass: Qt.rgba(1, 1, 1, 0.06)          // a chip or box on a dark scrim
    readonly property color hoverFill: Qt.rgba(text.r, text.g, text.b, 0.08)
    readonly property color pressFill: Qt.rgba(text.r, text.g, text.b, 0.12)
    readonly property color focusRing: Qt.rgba(accent.r, accent.g, accent.b, 0.9)
    readonly property int focusRingWidth: 2

    readonly property real textScale: Math.max(80, Math.min(125, look?.shape?.text ?? 100)) / 100
    function px(n: real): int { return Math.round(n * textScale) }
    readonly property int fontSize: px(13)
    readonly property int iconSize: 18
    readonly property int gap: 6
    readonly property int padding: 10

    // One look for every card, panel and chip: the same corners, the same hairline edge, the same shadow and motion.
    readonly property int radiusSmall: Math.round(8 * corners)      // buttons, fields
    readonly property int radiusMedium: Math.round(12 * corners)     // cards
    readonly property int radiusLarge: Math.round(18 * corners)      // panels, banners
    readonly property int radiusXL: Math.round(24 * corners)         // big surfaces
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
    readonly property var easeExpressive: [0.38, 1.21, 0.22, 1.0, 1, 1]
    readonly property var easeEmphasized: [0.05, 0.7, 0.1, 1.0, 1, 1]

    // wttr.in weather codes -> Material symbol and plain text.
    function weatherIcon(code: var): string {
        const c = parseInt(code)
        if (c === 113) return "sunny"
        if (c === 116) return "partly_cloudy_day"
        if (c === 119 || c === 122) return "cloud"
        if ([143, 248, 260].includes(c)) return "foggy"
        if ([200, 386, 389, 392, 395].includes(c)) return "thunderstorm"
        if ([179, 227, 230, 323, 326, 329, 332, 335, 338, 368, 371].includes(c)) return "weather_snowy"
        if ([182, 185, 281, 284, 311, 314, 317, 320, 350, 362, 365, 374, 377].includes(c)) return "weather_mix"
        if ([263, 266, 293, 296, 299, 302, 305, 308, 353, 356, 359].includes(c)) return "rainy"
        return "partly_cloudy_day"
    }
    // The weather icon takes the colour of the sky, softened so it still sits in the palette.
    function weatherColor(code: var): color {
        const c = parseInt(code)
        if (c === 113) return "#f2c46d"
        if (c === 116) return "#e9cf8f"
        if ([200, 386, 389, 392, 395].includes(c)) return "#f0b45a"
        if ([179, 227, 230, 323, 326, 329, 332, 335, 338, 368, 371].includes(c)) return "#cfe4f7"
        if ([263, 266, 293, 296, 299, 302, 305, 308, 353, 356, 359, 182, 185, 281, 284, 311, 314, 317, 320, 350, 362, 365, 374, 377].includes(c)) return "#7fb6e6"
        return BarStyle.subtext
    }
    // Warnings and "critical" stay red whatever the wallpaper is: one place to change it.
    // state colours that stay legible on the Light scheme's pale surfaces
    readonly property bool lightScheme: (schemed && IrisStyle.light) || (!schemed && pale)
    readonly property color success: lightScheme ? "#1f7a43" : "#7bd88f"
    readonly property color warning: lightScheme ? "#a85f00" : "#f5b85a"
    readonly property color danger: pale && !schemed ? "#b3261e" : c.colError
    readonly property color warm: "#e8a77c"
    readonly property color cool: "#7fb6e6"
    function weatherText(code: var): string {
        const c = parseInt(code)
        if (c === 113) return "Clear"
        if (c === 116) return "Partly cloudy"
        if (c === 119) return "Cloudy"
        if (c === 122) return "Overcast"
        if ([143, 248, 260].includes(c)) return "Fog"
        if ([200, 386, 389, 392, 395].includes(c)) return "Thunderstorm"
        if ([179, 227, 230, 323, 326, 329, 332, 335, 338, 368, 371].includes(c)) return "Snow"
        if ([182, 185, 281, 284, 311, 314, 317, 320, 350, 362, 365, 374, 377].includes(c)) return "Sleet"
        if ([263, 266, 293, 296, 299, 302, 305, 308, 353, 356, 359].includes(c)) return "Rain"
        return "Mixed"
    }
}
