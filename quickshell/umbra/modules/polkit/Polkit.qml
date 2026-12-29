import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.modules.bars

// The password window for admin actions: one window, on the screen you are using, only while something asks.
LazyLoader {
    active: PolkitService.available && PolkitService.active
    PanelWindow {
        id: win
        anchors { top: true; left: true; right: true; bottom: true }
        color: "transparent"
        WlrLayershell.namespace: "quickshell:umbra-password"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        WlrLayershell.layer: WlrLayer.Overlay
        exclusionMode: ExclusionMode.Ignore
        BackgroundEffect.blurRegion: Region { item: BarStyle.blur ? content.pane : null; radius: BarStyle.radiusPane }
        PolkitContent { id: content; anchors.fill: parent }
    }
}
