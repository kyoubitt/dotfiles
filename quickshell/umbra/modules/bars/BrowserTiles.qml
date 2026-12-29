import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common.widgets

// The browsers that are installed; a tap makes one the browser for links and for Super+B (scripts/umbra browser).
Item {
    id: root
    property string now: ""
    property string wanted: ""
    readonly property var all: [...DesktopEntries.applications.values].filter(e => !e.noDisplay && [...(e.categories ?? [])].includes("WebBrowser")).sort((a, b) => a.name.localeCompare(b.name))
    // a browser that made its own entry ("userapp-Zen-…") is found by its name
    function isIt(e: var): bool { const n = root.now.replace(/\.desktop$/, ""); return n === e.id || !root.all.some(x => x.id === n) && n !== "" && n.toLowerCase().includes(e.name.split(" ")[0].toLowerCase()) }
    implicitHeight: Math.max(120, tiles.height)
    readonly property string tool: Quickshell.env("HOME") + "/.config/scripts/umbra"
    Process { id: look; running: true; command: [root.tool, "browser", "which"]; stdout: StdioCollector { onStreamFinished: root.now = text.trim() } }
    Process { id: put; command: [root.tool, "browser", root.wanted]; onExited: look.running = true }
    BarText { visible: root.all.length === 0; text: "No browser was found"; color: BarStyle.subtext }
    Flow {
        id: tiles
        width: parent.width; spacing: 12
        Repeater {
            model: root.all
            delegate: Rectangle {
                id: tile
                required property var modelData
                readonly property bool on: root.isIt(modelData)
                width: 150; height: 120; radius: BarStyle.radiusLarge
                color: on ? BarStyle.accentContainer : hov.hovered ? BarStyle.cardHigh : BarStyle.card
                border.width: on ? 2 : 0; border.color: BarStyle.accent
                Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
                SmartAppIcon { anchors.horizontalCenter: parent.horizontalCenter; y: 20; icon: tile.modelData.icon; iconSize: 48; scale: hov.hovered ? 1.06 : 1; Behavior on scale { NumberAnimation { duration: BarStyle.motionFast; easing.type: Easing.OutCubic } } }
                BarText { y: 82; width: parent.width - 16; x: 8; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: tile.modelData.name; font.weight: tile.on ? Font.DemiBold : Font.Normal; color: tile.on ? BarStyle.inkOnAccentContainer : BarStyle.text }
                HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: { root.wanted = tile.modelData.id + ".desktop"; root.now = root.wanted; put.running = true } }
            }
        }
    }
}
