pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// The themes of Settings > Look: "wallpaper" (colours from the picture) and the palettes in themes/. Picking one runs the
// same script as a new wallpaper, so the terminals, the prompt and the login screen change with the shell.
Singleton {
    id: root

    readonly property string current: Config.options?.bars?.theme ?? "wallpaper"
    property var list: []               // { id, name, folder, back, ink, accent }

    function pick(id: string): void {
        if (id !== "wallpaper" && !root.list.some(t => t.id === id)) return
        Config.setNestedValue("bars.theme", id)
        root.wanted = id
        later.restart()
    }
    property string wanted: current
    // a picked accent goes the same way, so the apps get it too
    readonly property string accent: Config.options?.colours?.accent ?? ""
    property bool awake: false
    onAccentChanged: if (awake) { wanted = current; later.restart() }
    Timer { running: Config.ready; interval: 1500; onTriggered: root.awake = true }
    // the settings file is written first: the script writes to it too
    Timer {
        id: later
        interval: 400
        onTriggered: Quickshell.execDetached(["bash", Quickshell.shellPath("scripts/colors/switchwall.sh"), "--noswitch", "--theme", root.wanted, "--mode", "dark"])
    }

    // the terminal follows its switch and the size of the screen as well
    readonly property string terminal: `${Config.options?.appearance?.wallpaperTheming?.tuneTerminal ?? true} ${Quickshell.screens.map(s => s.height).join(" ")}`
    onTerminalChanged: if (awake) tune.restart()
    Timer { id: tune; interval: 600; onTriggered: Quickshell.execDetached(["bash", Quickshell.shellPath("scripts/colors/applycolor.sh"), "--terminal"]) }

    Process {
        running: true
        command: ["sh", "-c", "cd \"$1\" && for f in *.json; do jq -c --arg id \"${f%.json}\" '{id: $id, name, folder, back: .special.background, ink: .special.foreground, accent}' \"$f\"; done", "sh", Quickshell.shellPath("themes")]
        stdout: StdioCollector { onStreamFinished: root.list = text.trim().split("\n").filter(l => l.length > 0).map(l => JSON.parse(l)) }
    }
}
