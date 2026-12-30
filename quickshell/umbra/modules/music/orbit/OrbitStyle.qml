pragma Singleton

import QtQuick
import Quickshell
import qs.modules.common

// Orbit's own look: the same dark colours whatever the wallpaper is, so covers are what gives a page its colour.
Singleton {
    readonly property color plate: Qt.rgba(0.14, 0.14, 0.16, 0.34)      // glass: the blurred cover shows through
    readonly property color card: Qt.rgba(0.14, 0.14, 0.16, 0.30)
    readonly property color text: "#ededed"
    readonly property color subtext: "#9a9aa2"
    readonly property color border: Qt.rgba(1, 1, 1, 0.22)
    readonly property color accent: "#f2f2f2"
    readonly property color inkOnAccent: "#0e0e10"
    readonly property color accentContainer: Qt.tint(card, Qt.rgba(accent.r, accent.g, accent.b, 0.26))
    readonly property color plateHover: Qt.tint(plate, Qt.rgba(1, 1, 1, 0.08))
    readonly property color plateActive: Qt.tint(plate, Qt.rgba(1, 1, 1, 0.12))
    readonly property color danger: "#e8868a"
    readonly property int fontSize: 13
    readonly property int iconSize: 18
    readonly property int radiusSmall: 12
    readonly property int motionFast: 120
    readonly property string symbols: Appearance.font.family.iconMaterial
    readonly property string mono: Appearance.font.family.monospace
}
