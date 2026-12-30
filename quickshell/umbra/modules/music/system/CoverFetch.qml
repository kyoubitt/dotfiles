pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Downloads covers, sends the requests QML's own XMLHttpRequest can't, and copies links.
Singleton {
    id: root

    signal done(string key, bool ok)
    signal sent(string id, int status, string text)
    function copyText(text: string): void { Quickshell.execDetached(["wl-copy", "--", text]) }
    function fetch(out: string, url: string, key: string): void { cover.createObject(root, { out: out, url: url, key: key }) }
    // the sign-in goes in over stdin, not on the command line, where every program could read it
    function send(id: string, method: string, url: string, auth: string, body: string): void {
        const q = s => JSON.stringify(s)
        request.createObject(root, { rid: id, config: "url = " + q(url) + "\nrequest = " + q(method) + "\nheader = " + q("Authorization: " + auth) + "\nheader = \"Content-Type: application/json\"\n" + (body.length > 0 ? "data-raw = " + q(body) + "\n" : "") })
    }

    Component {
        id: cover
        Process {
            id: get
            property string out
            property string url
            property string key
            running: true
            // Qt here has no WebP reader and Spotify serves some pictures as WebP: those become JPEG on the way in
            command: ["sh", "-c", "curl -sfL --max-time 15 -o \"$1.part\" -- \"$2\" || { rm -f \"$1.part\"; exit 1; }; if [ \"$(head -c4 \"$1.part\")\" = RIFF ]; then magick \"$1.part\" -resize '640x640>' -quality 92 \"jpg:$1\" && rm -f \"$1.part\"; else mv \"$1.part\" \"$1\"; fi", "_", get.out, get.url]
            onExited: code => { root.done(get.key, code === 0); get.destroy() }
        }
    }
    Component {
        id: request
        Process {
            id: req
            property string rid
            property string config
            running: true
            stdinEnabled: true
            command: ["curl", "-s", "--max-time", "20", "-w", "\\n%{http_code}", "-K", "-"]
            onStarted: { write(config); stdinEnabled = false }
            stdout: StdioCollector { onStreamFinished: { const i = text.lastIndexOf("\n"); root.sent(req.rid, parseInt(text.slice(i + 1)) || 0, text.slice(0, Math.max(0, i))); req.destroy() } }
        }
    }
}
