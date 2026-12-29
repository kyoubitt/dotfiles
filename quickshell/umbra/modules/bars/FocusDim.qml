import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// While you focus the wallpaper goes softly dark behind the windows. No surface at all the rest of the time.
Scope {
    id: root
    property bool there: false
    readonly property bool want: Focus.dim
    onWantChanged: if (want) there = true
    Component.onCompleted: if (want) there = true
    Variants {
        model: root.there ? Quickshell.screens : []
        PanelWindow {
            required property var modelData
            screen: modelData
            color: "transparent"; exclusionMode: ExclusionMode.Ignore
            anchors { left: true; right: true; top: true; bottom: true }
            WlrLayershell.layer: WlrLayer.Bottom; WlrLayershell.namespace: "quickshell:umbra-dim"
            mask: Region {}
            Rectangle {
                anchors.fill: parent; color: "black"
                property bool shown: false
                Component.onCompleted: shown = true
                opacity: shown && root.want ? 0.5 : 0
                Behavior on opacity { NumberAnimation { duration: BarStyle.ms(900); easing.type: Easing.InOutSine; onRunningChanged: if (!running && !root.want) root.there = false } }
            }
        }
    }
}
