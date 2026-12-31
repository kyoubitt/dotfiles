pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.modules.common

// The wallpaper once more, soft, behind everything. The overview stands on it. It is always there: it is also what niri
// softens behind see-through windows and panels, so the glass shows the shell's own wallpaper and never one another
// program still holds.
Variants {
    model: Quickshell.screens

    PanelWindow {
        required property var modelData
        screen: modelData
        color: "transparent"
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "quickshell:wOverviewBackdrop"

        // A small picture is enough, and one that is softened once: nothing on the screen can get into it.
        Image {
            id: picture
            anchors.fill: parent
            source: Wallpapers.effectiveWallpaperUrl; sourceSize.height: 270
            fillMode: Image.PreserveAspectCrop; asynchronous: true; retainWhileLoading: true
            layer.enabled: Appearance.effects
            // without the padding off, its edges would be see-through
            layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 64; autoPaddingEnabled: false }
        }
        Rectangle { anchors.fill: parent; visible: NiriService.inOverview; color: "#47000000" }
    }
}
