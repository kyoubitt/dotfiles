pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// The song on your Discord profile. It needs the ID of a free Discord app, pasted once on Orbit's profile page; without one
// nothing runs. scripts/music/discord-status.py talks to the Discord app on this computer.
Singleton {
    id: root

    readonly property string clientId: Config.options?.music?.discordId ?? ""
    property bool connected: false
    property string want: "null"
    function setClientId(id: string): void { Config.setNestedValue("music.discordId", id.replace(/[^0-9]/g, "")) }
    function update(title: string, artist: string, art: string, playing: bool, pos: real, length: real): void {
        const from = Date.now() - pos * 1000, act = { type: 2, details: title.slice(0, 128), state: (artist || " ").slice(0, 128), assets: { large_text: title.slice(0, 128) } }
        if (art.startsWith("http")) act.assets.large_image = art
        if (length > 0) act.timestamps = { start: Math.round(from), end: Math.round(from + length * 1000) }
        root.want = JSON.stringify(playing && title.length > 0 ? act : null)
        if (talk.running) talk.write(root.want + "\n")
    }
    onClientIdChanged: { talk.running = false; Qt.callLater(() => talk.running = Qt.binding(() => root.clientId.length > 0)) }

    Process {
        id: talk
        running: root.clientId.length > 0
        stdinEnabled: true
        command: ["python3", "-I", Quickshell.shellPath("scripts/music/discord-status.py"), root.clientId]
        onStarted: write(root.want + "\n")
        onRunningChanged: if (!running) root.connected = false
        stdout: SplitParser { onRead: line => root.connected = line === "on" }
    }
}
