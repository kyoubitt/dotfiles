pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// What the computer is playing, as 32 bars of 0 to 100. One cava for everybody, and only while somebody listens.
Singleton {
    id: root
    property int listeners: 0
    property list<real> points: []
    onListenersChanged: if (listeners === 0) points = []

    readonly property string settings: `[general]
framerate = 30
bars = 32
[input]
method = pulse
source = auto
[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
ascii_max_range = 100
channels = mono
mono_option = average
[smoothing]
noise_reduction = 30
`
    Process {
        running: root.listeners > 0
        // cava only takes its settings as a file
        command: ["sh", "-c", 'printf %s "$1" > "$2" && exec cava -p "$2"', "sh", root.settings, Directories.cache + "/spectrum.conf"]
        stdout: SplitParser { onRead: line => { if (root.listeners > 0) root.points = line.split(";").filter(n => n !== "").map(Number) } }
    }
}
