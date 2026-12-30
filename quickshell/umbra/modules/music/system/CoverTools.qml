pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Picks a picture for a playlist cover and turns it into what Spotify takes: a square JPEG in base64, 256 KB at most.
Singleton {
    id: root

    function pick(then: var): void {
        if (chooser.running) return
        chooser.then = then; chooser.running = true
    }
    function jpegBase64(path: string, then: var): void { shrink.createObject(root, { path: path, then: then }) }

    Process {
        id: chooser
        property var then
        command: ["zenity", "--file-selection", "--title=Choose a cover", "--filename=" + Quickshell.env("HOME") + "/Pictures/", "--file-filter=Pictures | *.jpg *.jpeg *.png *.webp *.bmp *.gif"]
        stdout: StdioCollector { onStreamFinished: { const p = text.replace(/\n$/, ""); if (p.length > 0) chooser.then(p) } }
    }
    Component {
        id: shrink
        Process {
            id: job
            property string path
            property var then
            running: true
            command: ["sh", "-c", "magick \"$1[0]\" -auto-orient -resize '640x640^' -gravity center -extent 640x640 -background black -alpha remove -strip -define jpeg:extent=180KB jpg:- | base64 -w0", "_", job.path]
            stdout: StdioCollector { onStreamFinished: { job.then(text); job.destroy() } }
        }
    }
}
