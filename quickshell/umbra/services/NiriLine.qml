import QtQuick
import Quickshell
import Quickshell.Io

// A connection to niri that comes back by itself. A file of its own: a shell that is running while it is updated doesn't find
// new parts inside a file it already knows.
Socket {
    id: line
    property int misses: 0
    signal opened()
    path: Quickshell.env("NIRI_SOCKET") ?? ""
    connected: path !== ""
    onConnectionStateChanged: if (connected) { misses = 0; opened() } else if (path !== "") again.start()
    function say(what: var): void { write(JSON.stringify(what) + "\n"); flush() }
    // niri went away: it is asked again, less and less often
    readonly property Timer again: Timer { interval: Math.min(15000, 400 * 2 ** Math.min(6, line.misses)); onTriggered: { line.misses++; line.connected = false; line.connected = true } }
}
