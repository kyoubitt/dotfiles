import QtQuick
import qs.services

// Volume and brightness.
Column {
    id: root
    property var screen: null
    readonly property var mon: Brightness.getMonitorForScreen(root.screen) ?? Brightness.monitors[0]
    readonly property var a: Audio.sink?.audio ?? null
    spacing: 4
    Level {
        lead: 56
        value: Audio.value; off: root.a?.muted ?? false
        icon: off || value <= 0 ? "volume_off" : value < 0.5 ? "volume_down" : "volume_up"
        onMoved: v => { if (root.a && v > 0) root.a.muted = false; Audio.setSinkVolume(v) }
        onIconTapped: Audio.toggleMute()
    }
    Level {
        lead: 56
        visible: !!root.mon
        icon: "brightness_6"; value: root.mon?.brightness ?? 0
        onMoved: v => root.mon?.setBrightness(Math.max(0.05, v))
    }
}
