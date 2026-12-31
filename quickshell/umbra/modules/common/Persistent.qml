pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// What the shell remembers over a restart and nobody sets in the settings.
Singleton {
    id: root
    property alias states: kept
    property bool ready: false
    FileView {
        id: file
        path: Directories.state + "/states.json"
        printErrors: false
        onLoaded: root.ready = true
        onLoadFailed: { root.ready = true; writeAdapter() }
        onAdapterUpdated: soon.restart()
        JsonAdapter {
            id: kept
            property JsonObject idle: JsonObject { property bool inhibit: false }
            // `start` is when it began, or how long it had run once it is paused
            property JsonObject timer: JsonObject {
                property JsonObject stopwatch: JsonObject {      // hundredths of a second
                    property bool running: false
                    property bool paused: false
                    property real start: 0
                    property list<var> laps: []
                }
                property JsonObject countdown: JsonObject {      // seconds
                    property bool running: false
                    property bool paused: false
                    property real start: 0
                    property int duration: 60
                }
            }
        }
    }
    Timer { id: soon; interval: 100; onTriggered: file.writeAdapter() }
}
