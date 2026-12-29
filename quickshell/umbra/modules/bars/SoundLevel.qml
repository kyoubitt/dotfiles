import QtQuick
import Quickshell.Services.Pipewire

// Five small bars that move with what is being recorded: the speakers, the microphone or the louder of the two.
Row {
    id: root
    property bool on: true
    property bool computer: true
    property bool mic: false
    property var past: [0, 0, 0, 0, 0]
    spacing: 2; height: 16
    PwObjectTracker { objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource].filter(n => n) }
    PwNodePeakMonitor { id: out; node: Pipewire.defaultAudioSink; enabled: root.on && root.computer }
    PwNodePeakMonitor { id: voice; node: Pipewire.defaultAudioSource; enabled: root.on && root.mic }
    Timer { interval: 90; repeat: true; running: root.on; onTriggered: root.past = [...root.past.slice(1), Math.min(1, Math.sqrt(Math.max(out.enabled ? out.peak || 0 : 0, voice.enabled ? voice.peak || 0 : 0)))] }
    Repeater {
        model: 5
        delegate: Rectangle {
            required property int index
            width: 3; radius: 1.5; anchors.verticalCenter: parent.verticalCenter
            height: 3 + 13 * (root.on ? root.past[index] : 0); color: root.on ? BarStyle.text : BarStyle.faint
            Behavior on height { NumberAnimation { duration: 90 } }
        }
    }
}
