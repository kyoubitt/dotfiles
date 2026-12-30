import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.bars
import qs.modules.common
import qs

// The boot pictures are packed into the start files, so they can't follow the wallpaper by themselves. This says whether they
// still match (umbra-boot status) and opens a terminal for the rest, because that asks for the password.
Column {
    id: root
    spacing: 12
    property string state_: ""
    readonly property var says: ({ none: "Not put in yet. Look at it first if you like", current: "Matches your wallpaper", outdated: "Made from an earlier wallpaper" })
    readonly property string tool: Quickshell.env("HOME") + "/.local/bin/umbra-boot"
    // the terminal's window has to stay to be read
    function inTerminal(what: string): void {
        const t = Config.options?.apps?.terminal || "ghostty"
        Quickshell.execDetached([t, "-e", "bash", "-c", '"$1" "$2"; printf "\\nEnter closes this window"; read -r _', "_", root.tool, what])
        GlobalStates.settingsOpen = false
    }
    Process { id: look; running: true; command: [root.tool, "status"]; stdout: StdioCollector { onStreamFinished: root.state_ = text.trim() } stderr: StdioCollector {} }
    // back from the terminal: look again now and then while the page is open
    Timer { interval: 5000; running: root.visible; repeat: true; onTriggered: if (!look.running) look.running = true }
    Row {
        spacing: 10
        BarIcon { anchors.verticalCenter: parent.verticalCenter; name: root.state_ === "current" ? "check_circle" : root.state_ === "outdated" ? "update" : "dark_mode"; size: 20; fill: 1; color: root.state_ === "none" ? BarStyle.subtext : BarStyle.accent }
        BarText { anchors.verticalCenter: parent.verticalCenter; text: root.says[root.state_] ?? "Looking…" }
    }
    Row {
        spacing: 8
        component Chip: BarButton { id: chip; property string text; width: label.width + 32; height: 36; radius: 18; BarText { id: label; anchors.centerIn: parent; text: chip.text; font.weight: Font.Medium; color: chip.ink } }
        Chip { text: "Look at it"; onTapped: { Quickshell.execDetached([root.tool, "preview"]); GlobalStates.settingsOpen = false } }
        Chip { visible: root.state_ === "none" || root.state_ === "outdated"; tone: "filled"; text: root.state_ === "none" ? "Put it in" : "Update"; onTapped: root.inTerminal("install") }
        Chip { visible: root.state_ === "current" || root.state_ === "outdated"; text: "Take it out"; onTapped: root.inTerminal("undo") }
    }
}
