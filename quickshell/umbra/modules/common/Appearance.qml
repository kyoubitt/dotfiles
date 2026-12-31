pragma Singleton

import QtQuick
import Quickshell
import qs.services

// What the whole shell shares about its look: the two typefaces, whether costly effects are drawn, and the shades matugen
// works out from the wallpaper (WallpaperShades reads them). BarStyle builds everything else on top.
Singleton {
    id: root

    // Settings > Look > Font, or the first of these that is installed
    readonly property string face: Config.options?.bars?.shape?.font || (["Google Sans Flex", "Rubik", "Cantarell", "Noto Sans"].find(f => Qt.fontFamilies().includes(f)) ?? "sans-serif")
    readonly property string icons: "Material Symbols Rounded"
    readonly property bool effects: !(Config.options?.performance?.lowPower ?? false) && !GameMode.plain

    // matugen's names without their underscores; these stand until its file is read
    property var shades: ({
        background: "#06070b", surfacecontainerlow: "#0b0e16", error: "#ffb4ab", errorcontainer: "#93000a", onerrorcontainer: "#ffdad6",
        secondarycontainer: "#242c40", onsecondarycontainer: "#d6ddf0", tertiary: "#d1c3c6", tertiarycontainer: "#31292b", ontertiarycontainer: "#c1b4b7"
    })
    function take(palette: var): void {
        const next = Object.assign({}, shades)
        for (const name in palette) if (/^#[0-9a-f]{6,8}$/i.test(palette[name])) next[name.replace(/_/g, "").toLowerCase()] = palette[name]
        shades = next
    }
    readonly property color ground: shades.background
    readonly property bool dark: ground.hslLightness < 0.5
    readonly property color low: shades.surfacecontainerlow
    readonly property color alarm: shades.error
    readonly property color alarmPlate: shades.errorcontainer
    readonly property color alarmInk: shades.onerrorcontainer
    readonly property color second: shades.secondarycontainer
    readonly property color secondInk: shades.onsecondarycontainer
    readonly property color third: shades.tertiary
    readonly property color thirdPlate: shades.tertiarycontainer
    readonly property color thirdInk: shades.ontertiarycontainer
}
