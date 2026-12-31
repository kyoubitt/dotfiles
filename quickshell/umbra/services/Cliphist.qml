pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions

// The clipboard's history, kept by cliphist. An entry is its line in `cliphist list`: a number, a tab, and the start of what
// was copied. The whole of it is only asked for once it is in sight.
Singleton {
    id: root

    property var entries: []
    readonly property int most: 400
    readonly property var prepared: entries.map(e => ({ words: Fuzzy.prepare(e.slice(e.indexOf("\t") + 1)), entry: e }))
    function fuzzyQuery(search: string): var { return search.trim() === "" ? entries : Fuzzy.go(search, prepared, { all: true, key: "words" }).map(hit => hit.obj.entry) }
    function idOf(entry: string): string { return entry.split("\t")[0] }
    function entryIsImage(entry: string): bool { return /^\d+\t\[\[ ?binary data .*\d+x\d+ ?\]\]$/.test(entry) }

    function refresh(): void { list.running = false; list.running = true }
    Process {
        id: list
        command: ["cliphist", "list"]
        stdout: StdioCollector { onStreamFinished: if (text !== "" || root.entries.length < 2) root.entries = text.split("\n").filter(l => l !== "").slice(0, root.most) }
    }
    Connections { target: Quickshell; function onClipboardTextChanged(): void { soon.restart() } }
    Timer { id: soon; interval: 500; onTriggered: root.refresh() }

    // cliphist finds an entry by its line
    readonly property string decode: 'printf "%s" "$1" | cliphist decode'
    function copy(entry: string): void { Quickshell.execDetached(["sh", "-c", decode + " | wl-copy", "sh", entry]) }

    // ---- the whole of an entry: its words, or for a picture the address of a file
    property var contentCache: ({})
    readonly property string pictures: Directories.cache + "/media/clipboard-thumbs"
    property var asked: ({})
    function requestContent(entry: string): void {
        const id = idOf(entry)
        if (id in asked) return
        asked[id] = true
        reader.createObject(root, { entry, id_: id, picture: entryIsImage(entry) ? pictures + "/" + id : "" })
    }
    Component {
        id: reader
        Process {
            id: read
            required property string entry
            required property string id_
            required property string picture
            running: true
            command: picture ? ["sh", "-c", 'mkdir -p "${2%/*}" && ' + root.decode + ' > "$2"', "sh", entry, picture] : ["sh", "-c", root.decode, "sh", entry]
            stdout: StdioCollector { id: words }
            onExited: code => {
                if (code === 0) root.contentCache = Object.assign({}, root.contentCache, { [id_]: picture ? "file://" + picture : words.text })
                else delete root.asked[id_]
                destroy()
            }
        }
    }

    // ---- taking out
    property var doomed: []
    function deleteEntry(entry: string): void { entries = entries.filter(e => e !== entry); doomed = [...doomed, entry]; if (!drop.running) drop.go() }
    Process {
        id: drop
        function go(): void { command = ["sh", "-c", 'printf "%s\\n" "$@" | cliphist delete', "sh", ...root.doomed]; root.doomed = []; running = true }
        onExited: Qt.callLater(() => { if (root.doomed.length > 0) go(); else root.refresh() })
    }
    function wipe(): void { entries = []; contentCache = {}; asked = {}; clear.running = true }
    Process { id: clear; command: ["cliphist", "wipe"]; onExited: root.refresh() }

    IpcHandler { target: "cliphistService"; function update(): void { root.refresh() } }
}
