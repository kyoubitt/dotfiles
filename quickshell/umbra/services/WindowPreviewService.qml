pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions

// Pictures of the open windows, for Super+Esc, Alt+Tab and the screenshot tool; WindowShot shows them. With the plugin
// they come from the graphics card (`direct`) and nothing here has to work. Without it, whoever shows them asks for
// screenshots (captureIds), which stay in ~/.cache/inir/window-previews until the window is closed.
Singleton {
    id: root

    readonly property string previewDir: FileUtils.trimFileProtocol(Directories.genericCache) + "/inir/window-previews"
    
    // Map of windowId -> { path, timestamp }
    property var previewCache: ({})
    
    property bool initialized: false
    // scripts/shell.sh says whether the plugin is there
    property var plug: null
    readonly property bool direct: plug?.works ?? false
    onDirectChanged: if (!direct) captureIds((NiriService.windows ?? []).map(w => w.id))   // it gave up while someone was looking
    function plugIn(): void {
        if (plug || Quickshell.env("UMBRA_WINDOWS") !== "1") return
        const c = Qt.createComponent("WindowsPlug.qml")
        if (c.status === Component.Ready) plug = c.createObject(root)
        else console.warn("[WindowPreviewService] the plugin does not load, screenshots take over:", c.errorString())
    }
    property bool capturing: false
    
    function initialize(): void {
        if (initialized) return
        initialized = true
        plugIn()
        ensureDirProcess.running = true
    }
    
    Process {
        id: ensureDirProcess
        command: ["/usr/bin/mkdir", "-p", root.previewDir]
        onExited: scanProcess.running = true
    }
    
    Process {
        id: scanProcess
        command: ["/usr/bin/ls", "-1", root.previewDir]
        stdout: SplitParser {
            onRead: data => {
                const filename = data.trim()
                const match = filename.match(/^window-(\d+)\.jpg$/)
                if (match) {
                    const id = parseInt(match[1])
                    root.previewCache[id] = {
                        path: root.previewDir + "/" + filename,
                        timestamp: 0          // from before: shown at first, but renewed at the next chance
                    }
                }
            }
        }
        onExited: {
            root.previewCache = Object.assign({}, root.previewCache)
            root.cleanupOrphans()
        }
    }
    
    // Remove previews for windows that no longer exist
    function cleanupOrphans(): void {
        const windows = NiriService.windows ?? []
        const windowIds = new Set(windows.map(w => w.id))
        if (root.plug) root.plug.keep([...windowIds])
        
        const toDelete = []
        for (const id in previewCache) {
            if (!windowIds.has(parseInt(id))) {
                toDelete.push(id)
            }
        }
        
        if (toDelete.length > 0) {
            for (const id of toDelete) {
                delete previewCache[id]
            }
            previewCache = Object.assign({}, previewCache)
            
            // Delete files
            const cmd = ["/usr/bin/rm", "-f"]
            for (const id of toDelete) {
                cmd.push(root.previewDir + "/window-" + id + ".jpg")
            }
            Quickshell.execDetached(cmd)
        }
    }

    // Thumbnails for the given windows only, without losing the clipboard (see scripts/capture-previews.sh).
    function captureIds(ids): void {
        if (!initialized) initialize()
        if (direct || capturing || !ids || ids.length === 0) return
        capturing = true
        captureProcess.idsToCapture = ids
        captureProcess.command = ["/usr/bin/bash", Quickshell.shellPath("scripts/capture-previews.sh")].concat(ids.map(i => String(i)))
        captureProcess.running = true
    }

    Process {
        id: captureProcess
        property var idsToCapture: []

        stdout: SplitParser {
            onRead: (line) => console.log("[WindowPreviewService:capture]", line)
        }
        stderr: SplitParser {
            onRead: (line) => console.log("[WindowPreviewService:capture][err]", line)
        }
        
        onExited: (exitCode, exitStatus) => {
            root.capturing = false

            if (exitCode !== 0) {
                console.log("[WindowPreviewService] capture process failed", exitCode, exitStatus)
            } else {
                const timestamp = Date.now()
                for (const id of idsToCapture) {
                    const path = root.previewDir + "/window-" + id + ".jpg"
                    root.previewCache[id] = {
                        path: path,
                        timestamp: timestamp
                    }
                }
                root.previewCache = Object.assign({}, root.previewCache)
            }
            
            idsToCapture = []
        }
    }
    
    // Clean up when window closes
    Connections {
        target: NiriService
        enabled: root.initialized  // Skip event processing until initialized
        
        function onWindowsChanged(): void {
            cleanupTimer.restart()
        }
    }
    
    Timer {
        id: cleanupTimer
        interval: 1000
        onTriggered: root.cleanupOrphans()
    }
    
    // Public API
    function getPreviewUrl(windowId: int): string {
        const cached = previewCache[windowId]
        if (!cached) return ""
        return "file://" + cached.path + "?" + cached.timestamp
    }
}
