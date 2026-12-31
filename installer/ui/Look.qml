pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Colours, type and movement. All colours come from the wallpaper you are looking at, by the same rules as Umbra's glass.
Singleton {
    id: root
    readonly property string here: Qt.resolvedUrl(".").toString().replace(/\/*$/, "/")
    // from previews/list: { file, name, picture, soft, accent, average }
    property var walls: []
    property int wall: 0
    property int glass: 1                   // clear, frosted, dark
    property bool still: false              // reduced motion
    property bool keys: false               // the keyboard is in use, so show where it is
    readonly property int ms: still ? 0 : 240
    readonly property int quick: still ? 0 : 120

    property color accent: walls[wall]?.accent ?? "#A495C1"
    property color average: walls[wall]?.average ?? "#825762"
    Behavior on accent { ColorAnimation { duration: root.ms } }
    Behavior on average { ColorAnimation { duration: root.ms } }
    readonly property color shade: Qt.hsva(Math.max(0, average.hsvHue), Math.min(0.55, average.hsvSaturation * 1.1), 0.13, 1)
    readonly property color ink: Qt.hsva(Math.max(0, accent.hsvHue), Math.min(0.35, accent.hsvSaturation), 0.11, 1)   // on the accent
    // the accent as text: dark ones are lifted until they can be read
    readonly property color lit: Qt.hsva(Math.max(0, accent.hsvHue), Math.min(0.6, accent.hsvSaturation), Math.max(0.84, accent.hsvValue), 1)
    readonly property color text: Qt.tint("#efeff2", Qt.alpha(accent, 0.08))
    readonly property color sub: Qt.tint("#c9c9cf", Qt.alpha(accent, 0.12))
    readonly property color dim: "#0c0a0e"
    readonly property color bad: "#ff9c8f"

    readonly property string font: words.name
    readonly property string icons: signs.name
    readonly property string bar: letters.name          // the letters of the desktop itself
    FontLoader { id: words; source: root.here + "font/GoogleSans.ttf" }
    FontLoader { id: letters; source: root.here + "font/SumiMaple-Medium.ttf" }
    FontLoader { id: signs; source: root.here + "font/icons.ttf" }

    FileView {
        path: Qt.resolvedUrl("previews/list").toString().replace("file://", ""); blockLoading: true
        onLoaded: root.walls = text().split("\n").filter(l => l.startsWith("#") && l[1] !== " ").map(l => {
            const [accent, average, ...file] = l.split(" "), id = file.join(" ").split("/").pop().replace(/\.[a-z]+$/, "")
            const name = id.replace(/^(nord|gruvbox|osaka|everforest|rose-pine|catppuccin|material)-/, "").replace(/-/g, " ")
            return { file: file.join(" "), name: name[0].toUpperCase() + name.slice(1), picture: root.here + "previews/" + id + ".jpg", soft: root.here + "previews/" + id + "-soft.jpg", accent: accent, average: average }
        })
    }
}
