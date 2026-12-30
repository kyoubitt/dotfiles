pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common

// The themes of Settings > Look: "wallpaper" (colours from the picture) and the palettes in themes/. Picking one runs the
// same script as a new wallpaper, so the terminals, the prompt and the login screen change with the shell.
Singleton {
    id: root

    readonly property string current: Config.options?.bars?.theme ?? "wallpaper"
    property var list: []               // { id, name, folder, picture, back, ink, accent, special, colors }

    function pick(id: string): void {
        if (id !== "wallpaper" && !root.list.some(t => t.id === id)) return
        Config.setNestedValue("bars.theme", id)
        root.wanted = id
        root.preview()
        later.restart()
    }
    // on the screen at once; the apps follow
    function preview(): void {
        const t = root.list.find(t => t.id === root.wanted), a = root.accent
        const raw = t ? { special: t.special, colors: a ? Object.assign({}, t.colors, { color4: a, color12: a }) : t.colors } : null
        Palettes.show(Palettes.keyOf(root.wanted, Config.options?.background?.wallpaperPath ?? "", a), raw)
    }
    property string wanted: current
    // a picked accent goes the same way, so the apps get it too
    readonly property string accent: Config.options?.colours?.accent ?? ""
    property bool awake: false
    onAccentChanged: if (awake) { wanted = current; preview(); later.restart() }
    Timer { running: Config.ready; interval: 1500; onTriggered: root.awake = true }
    // the settings file is written first: the script writes to it too
    Timer {
        id: later
        interval: 60
        onTriggered: { Config.flushWrites(); written.restart() }
    }
    Timer {
        id: written
        interval: 30
        onTriggered: Quickshell.execDetached(["bash", Quickshell.shellPath("scripts/colors/switchwall.sh"), "--noswitch", "--theme", root.wanted, "--mode", "dark"])
    }

    // Eclipse, the file manager, is made of the same glass: this is where it reads it
    readonly property string glass: JSON.stringify({ shade: String(BarStyle.surface), tint: Math.round(BarStyle.glassTint * 1000) / 1000 })
    onGlassChanged: tell.restart()
    Timer { id: tell; running: true; interval: 700; onTriggered: if (Config.ready) glassFile.setText(root.glass + "\n") }
    FileView { id: glassFile; path: Quickshell.env("HOME") + "/.local/state/umbra/glass.json"; printErrors: false }

    // the terminal follows its switch and the size of the screen as well
    readonly property string terminal: `${Config.options?.appearance?.wallpaperTheming?.tuneTerminal ?? true} ${Quickshell.screens.map(s => s.height).join(" ")}`
    onTerminalChanged: if (awake) tune.restart()
    Timer { id: tune; interval: 600; onTriggered: Quickshell.execDetached(["bash", Quickshell.shellPath("scripts/colors/applycolor.sh"), "--terminal"]) }

    Process {
        running: true
        command: ["sh", "-c", "cd \"$1\" && for f in *.json; do p=$(find \"$HOME/Pictures/Wallpapers/$(jq -r .folder \"$f\")/\" -type f \\( -iname '*.jpg' -o -iname '*.png' -o -iname '*.webp' \\) 2>/dev/null | sort | head -1); jq -c --arg id \"${f%.json}\" --arg p \"$p\" '{id: $id, name, folder, picture: $p, back: .special.background, ink: .special.foreground, accent, special, colors}' \"$f\"; done", "sh", Quickshell.shellPath("themes")]
        stdout: StdioCollector { onStreamFinished: root.list = text.trim().split("\n").filter(l => l.length > 0).map(l => JSON.parse(l)) }
    }
}
