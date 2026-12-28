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
    // One typeface for the whole shell: the terminal's. Clocks and titles are the same face, heavier.
    readonly property string displayFont: Appearance.font.family.expressive
    readonly property int displayWeight: Font.Bold
    // The bar tabs' height, and the flare where a sheet meets the screen edge.
    readonly property int barHeight: Math.max(28, Config.options?.bars?.top?.height ?? 36)
    readonly property int flare: 14
    readonly property int radiusSheet: 18
    // The umbra: the wallpaper's own darkest colour, taken most of the way to black. Every panel is this.
    readonly property color shade: {
        const k = WallustTheme.rawBackground, m = Math.max(k.r, k.g, k.b, 0.001), q = Math.min(1, 0.062 / m)
        return Qt.rgba(k.r * q, k.g * q, k.b * q, 1)
    }
    readonly property color ice: Qt.tint("#e9e9ee", Qt.rgba(accent.r, accent.g, accent.b, 0.08))
    // The scheme picked on the Colours page: Dark, Ink or Light take the surfaces, text and accent from the solved palette
    // (the same one the dock and launcher use); Auto keeps the wallpaper's Material layers.
    readonly property bool schemed: ["dark", "ink", "light"].includes(String(Config.options?.iris?.appearance?.scheme ?? "auto"))
    readonly property color plate: surface
    readonly property color pillPlate: card
    // the bar plates: the surface with a little text and accent in it, a touch see-through
    readonly property color plateTint: surface
        ? Qt.alpha(Qt.tint(Qt.tint(IrisStyle.surfaceOpaque, Qt.rgba(text.r, text.g, text.b, 0.07)), Qt.rgba(accent.r, accent.g, accent.b, 0.08)), 0.9)
        : Qt.alpha(Qt.tint(Qt.tint(WallustTheme.rawBackground, Qt.rgba(WallustTheme.textPrimary.r, WallustTheme.textPrimary.g, WallustTheme.textPrimary.b, 0.07)), Qt.rgba(accent.r, accent.g, accent.b, 0.08)), 0.88)
    readonly property color surface: schemed ? IrisStyle.surfaceOpaque : shade
    readonly property color card: schemed ? IrisStyle.surfaceHighOpaque : Qt.tint(shade, Qt.rgba(ice.r, ice.g, ice.b, 0.055))
    readonly property color cardHigh: schemed ? IrisStyle.surfaceHighestOpaque : Qt.tint(shade, Qt.rgba(ice.r, ice.g, ice.b, 0.11))
    readonly property color text: schemed ? IrisStyle.text : ice
    readonly property color subtext: schemed ? IrisStyle.subtext : Qt.tint(shade, Qt.rgba(ice.r, ice.g, ice.b, 0.62))
    readonly property color border: Qt.tint(surface, Qt.rgba(text.r, text.g, text.b, 0.14))
    readonly property color faint: Qt.tint(surface, Qt.rgba(text.r, text.g, text.b, 0.34))        // off, empty, not yet
    readonly property color accent: schemed ? IrisStyle.accent : WallustTheme.accent
    readonly property color onAccent: schemed ? IrisStyle.inkOnAccent : WallustTheme.textOnAccent
    // tonal accent: the accent faintly over the surface, for selected chips, tonal buttons, icon tiles
    readonly property color accentContainer: Qt.tint(card, Qt.rgba(accent.r, accent.g, accent.b, 0.26))
    readonly property color onAccentContainer: Qt.tint(text, Qt.rgba(accent.r, accent.g, accent.b, 0.35))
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

    readonly property int fontSize: 13
    readonly property int iconSize: 18
    readonly property int gap: 6
    readonly property int padding: 10

    // One look for every card, panel and chip: the same corners, the same hairline edge, the same shadow and motion.
    readonly property int radiusSmall: 8      // buttons, fields
    readonly property int radiusMedium: 12     // cards
    readonly property int radiusLarge: 18      // panels, banners
    readonly property int radiusXL: 24         // big surfaces
    readonly property color edge: "transparent"                 // panels and cards have no outline
    readonly property real shadowOpacity: 0.3
    readonly property int motionFast: 120      // iNiR elementMoveFast
    readonly property int motionNormal: 190    // iNiR elementResize
    readonly property int motionSlow: 320      // iNiR elementMove (expressive)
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
    readonly property bool lightScheme: schemed && IrisStyle.light
    readonly property color success: lightScheme ? "#1f7a43" : "#7bd88f"
    readonly property color warning: lightScheme ? "#a85f00" : "#f5b85a"
    readonly property color danger: c.colError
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
