pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.UPower
import qs
import qs.services
import qs.modules.bars
import qs.modules.common
import qs.modules.desktopWidgets
import qs.modules.dock

// The desktop itself, one for every screen: the wallpaper, the cards on it, and the music along its lower edge. In the
// overview it steps aside for OverviewBackdrop.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: panelRoot
        required property var modelData
        screen: modelData
        visible: !NiriService.inOverview
        color: "transparent"
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "quickshell:wBackground"
        // Click-to-type for the notes and to-do cards, only while the pointer is on one: a press on the bar is lost when
        // it takes the keyboard from the desktop.
        WlrLayershell.keyboardFocus: BarState.deskTyping ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        // Draws the picture and changes it with a transition (fade, wipe, circle, blinds, zoom...).
        WallpaperStage {
            anchors.fill: parent
            source: WallpaperState.still === "" ? "" : "file://" + WallpaperState.still
            ahead: WallpaperState.ahead === "" ? "" : "file://" + WallpaperState.ahead
            video: WallpaperState.options.video ?? true ? WallpaperState.video : ""
            paused: !panelRoot.visible || GlobalStates.screenLocked || GameMode.active || WallpaperState.picking || ((WallpaperState.options.battery ?? true) && UPower.onBattery)
        }

        // Right-click on the bare desktop: the desktop menu (shuffle wallpaper, night light, widgets, settings).
        Item {
            anchors.fill: parent
            // the same with a finger held on it
            TapHandler { acceptedDevices: PointerDevice.TouchScreen; longPressThreshold: 0.55; onLongPressed: { BarState.touched(); BarState.sidebar = ""; GlobalStates.barPopup = { kind: "desktopmenu", x: Math.round(point.scenePosition.x), y: Math.round(point.scenePosition.y), tab: "" } } }
            TapHandler {
                acceptedButtons: Qt.RightButton; acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onTapped: point => { BarState.sidebar = ""; GlobalStates.barPopup = { kind: "desktopmenu", x: Math.round(point.scenePosition.x), y: Math.round(point.scenePosition.y), tab: "" } }
            }
        }

        // Floating desktop cards (media, clock, weather, stats, greeting,
        // timer panel...), drawn in the wallpaper layer so apps cover them.
        WidgetLayer {
            anchors.fill: parent
        }

        ScreenEdges { anchors.fill: parent; screen: panelRoot.modelData }

        // The music spectrum as a soft hill along the bottom of the screen, part of the wallpaper layer so apps cover it
        // (Settings > Dock > Spectrum).
        Loader {
            active: (Config.options?.iris?.dock?.cava?.style ?? "wave") === "wave" && (Config.options?.iris?.dock?.cava?.enable ?? true)
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: Math.min(260, Math.round(parent.height * 0.24))
            sourceComponent: DockWave {}
        }
    }
}
