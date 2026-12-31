pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// Hands matugen's shades to Appearance: from its file, whenever that is written, or from Palettes, which has them at once
// for a wallpaper that was used before.
Singleton {
    id: root

    FileView {
        id: file
        path: Directories.shadesPath
        watchChanges: true; printErrors: false
        onFileChanged: settle.restart()
        onLoaded: {
            if (Palettes.waiting !== "") return
            // caught half written: once more in a moment
            try { Appearance.take(JSON.parse(text())) } catch (e) { settle.restart() }
        }
    }
    Timer { id: settle; interval: 60; onTriggered: file.reload() }
    Connections {
        target: Palettes
        function onShades(palette: var): void { Appearance.take(palette) }
        function onDone(): void { file.reload() }
    }
}
