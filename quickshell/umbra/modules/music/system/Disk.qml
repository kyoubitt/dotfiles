pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Reads and writes Orbit's saved pages in the background, so the window never waits on a file.
Singleton {
    id: root

    signal readDone(int token, string text)
    function read(path: string, token: int): void { reader.createObject(root, { token: token, path: path }) }
    function write(path: string, text: string): void { root.waiting.push({ path: path, text: text }); root.next() }

    Component {
        id: reader
        FileView {
            id: file
            property int token
            printErrors: false
            onLoaded: { root.readDone(token, file.text()); file.destroy() }
            onLoadFailed: { root.readDone(token, ""); file.destroy() }
        }
    }
    // one after the other, so the last version written is the one that stays
    property var waiting: []
    property bool busy: false
    function next(): void {
        if (root.busy || root.waiting.length === 0) return
        root.busy = true
        const job = root.waiting.shift()
        writer.createObject(root, { path: job.path }).setText(job.text)
    }
    Component {
        id: writer
        FileView {
            id: out
            preload: false; printErrors: false; atomicWrites: true
            onSaved: done()
            onSaveFailed: error => { console.log("[orbit] could not save", out.path); done() }
            function done(): void { root.busy = false; Qt.callLater(root.next); out.destroy() }
        }
    }
}
