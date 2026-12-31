pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// Pictures of the open windows, for Super+Esc, Alt+Tab and the screenshot tool; WindowShot shows them. With the plugin
// they come from the graphics card (`direct`) and nothing here has to work. Without it, whoever shows them asks for
// screenshots (captureIds), which stay in ~/.cache/umbra-shell/window-previews until the window is closed.
Singleton {
    id: root

    readonly property string folder: Directories.genericCache + "/umbra-shell/window-previews"
    property var previewCache: ({})         // window id -> { timestamp }
    function getPreviewUrl(id: int): string { return id in previewCache ? `file://${folder}/window-${id}.jpg?${previewCache[id].timestamp}` : "" }

    // scripts/shell.sh says whether the plugin is there
    property var plug: null
    readonly property bool direct: plug?.works ?? false
    onDirectChanged: if (!direct) captureIds(NiriService.windows.map(w => w.id))   // it gave up while someone was looking

    property bool begun: false
    function initialize(): void {
        if (begun) return
        begun = true
        if (Quickshell.env("UMBRA_WINDOWS") === "1") {
            const part = Qt.createComponent("WindowsPlug.qml")
            if (part.status === Component.Ready) plug = part.createObject(root)
            else console.warn("[Window pictures] the plugin does not load, screenshots take over:", part.errorString())
        }
        old.running = true
    }
    // from before: shown at first (0 is long ago), but renewed at the next chance
    Process {
        id: old
        command: ["sh", "-c", 'mkdir -p "$1" && ls "$1"', "sh", root.folder]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = {}
                for (const name of text.split("\n")) { const id = name.match(/^window-(\d+)\.jpg$/)?.[1]; if (id) found[id] = { timestamp: 0 } }
                root.previewCache = Object.assign(found, root.previewCache)
                root.tidy()
            }
        }
    }

    // ---- the pictures of closed windows go
    Connections { target: NiriService; enabled: root.begun; function onWindowsChanged(): void { calm.restart() } }
    Timer { id: calm; interval: 1000; onTriggered: root.tidy() }
    function tidy(): void {
        const open = NiriService.windows.map(w => w.id), gone = Object.keys(previewCache).filter(id => !open.includes(Number(id)))
        plug?.keep(open)
        if (gone.length === 0) return
        const left = Object.assign({}, previewCache)
        for (const id of gone) delete left[id]
        previewCache = left
        Quickshell.execDetached(["rm", "-f", ...gone.map(id => `${folder}/window-${id}.jpg`)])
    }

    // ---- new ones, without losing the clipboard (see scripts/capture-previews.sh)
    function captureIds(ids: var): void {
        initialize()
        if (direct || shoot.running || !ids?.length) return
        shoot.ids = ids; shoot.running = true
    }
    Process {
        id: shoot
        property var ids: []
        command: ["bash", Quickshell.shellPath("scripts/capture-previews.sh"), ...ids.map(String)]
        onExited: code => {
            if (code !== 0) return console.warn("[Window pictures] none this time, code", code)
            const now = Date.now()
            const next = Object.assign({}, root.previewCache)
            for (const id of ids) next[id] = { timestamp: now }
            root.previewCache = next
        }
    }
}
