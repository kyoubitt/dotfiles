pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.desktopWidgets
import qs.modules.bars
import qs.modules.iris.dock
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.UPower

Variants {
    id: root
    model: Quickshell.screens

    PanelWindow {
        id: panelRoot
        required property var modelData

        // Waffle background config
        readonly property var wBg: Config.options.waffles?.background ?? {}
        readonly property var wEffects: wBg.effects ?? {}

        // Wallpaper source
        readonly property string wallpaperSource: {
            if (wBg.useMainWallpaper ?? true) return WallpaperState.still;
            return wBg.wallpaperPath || WallpaperState.still;
        }

        readonly property string wallpaperUrl: {
            const path = wallpaperSource;
            if (!path) return "";
            if (path.startsWith("file://")) return path;
            return "file://" + path;
        }

        screen: modelData
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "quickshell:wBackground"
        // Click-to-type for the notes and to-do cards, only while the pointer is on one: a press on the bar is lost when
        // it takes the keyboard from the desktop.
        WlrLayershell.keyboardFocus: BarState.deskTyping ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"

        // Hide when fullscreen
        property bool hasFullscreenWindow: {
            if (CompositorService.isNiri && NiriService.windows) {
                return NiriService.windows.some(w => w.is_focused && w.is_fullscreen)
            }
            return false
        }
        
        // Hide wallpaper (show only backdrop for overview)
        readonly property bool backdropOnly: wBg.backdrop?.hideWallpaper ?? false
        
        readonly property bool overviewBackdropActive: {
            const backdrop = wBg.backdrop ?? {};
            return (backdrop.enable ?? false) && NiriService.inOverview;
        }

        visible: !backdropOnly
            && !overviewBackdropActive
            && (GlobalStates.screenLocked || !hasFullscreenWindow || !(wBg.hideWhenFullscreen ?? true))

        // Dynamic focus based on windows
        property bool hasWindowsOnCurrentWorkspace: {
            try {
                if (CompositorService.isNiri && typeof NiriService !== "undefined" && NiriService.windows && NiriService.workspaces) {
                    const allWs = Object.values(NiriService.workspaces);
                    if (!allWs || allWs.length === 0) return false;
                    const currentNumber = NiriService.getCurrentWorkspaceNumber();
                    const currentWs = allWs.find(ws => ws.idx === currentNumber);
                    if (!currentWs) return false;
                    return NiriService.windows.some(w => w.workspace_id === currentWs.id);
                }
                return false;
            } catch (e) { return false; }
        }

        property bool focusWindowsPresent: !GlobalStates.screenLocked && hasWindowsOnCurrentWorkspace
        property real focusPresenceProgress: focusWindowsPresent ? 1 : 0
        Behavior on focusPresenceProgress {
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

        // Blur progress
        property real blurProgress: {
            const blurEnabled = (wEffects.enableBlur ?? false);
            const blurRadius = Number(wEffects.blurRadius) || 32;
            if (!blurEnabled || blurRadius <= 0) return 0;
            
            const blurStatic = Math.max(0, Math.min(100, Number(wEffects.blurStatic) || 0));
            const dynamicPart = (100 - blurStatic) * focusPresenceProgress;
            return (blurStatic + dynamicPart) / 100;
        }

        Item {
            anchors.fill: parent
            clip: true

            // Draws the picture and changes it with a transition (fade, wipe, circle, blinds, zoom...).
            WallpaperStage {
                id: wallpaper
                anchors.fill: parent
                source: panelRoot.wallpaperUrl
                ahead: WallpaperState.ahead === "" ? "" : "file://" + WallpaperState.ahead
                video: (panelRoot.wBg.useMainWallpaper ?? true) && (WallpaperState.options.video ?? true) ? WallpaperState.video : ""
                paused: !panelRoot.visible || GlobalStates.screenLocked || GameMode.active || WallpaperState.picking || ((WallpaperState.options.battery ?? true) && UPower.onBattery)

                layer.enabled: Appearance.effectsEnabled && panelRoot.blurProgress > 0
                layer.effect: MultiEffect {
                    source: wallpaper
                    anchors.fill: wallpaper
                    blurEnabled: true
                    blur: panelRoot.blurProgress
                    blurMax: Number(panelRoot.wEffects.blurRadius) || 32
                }
            }

            // Dim overlay
            Rectangle {
                anchors.fill: parent
                color: {
                    if (typeof NiriService !== "undefined" && NiriService.inOverview) {
                        return Qt.rgba(0, 0, 0, 0.45);
                    }
                    const baseN = Number(panelRoot.wEffects.dim) || 0;
                    const dynN = Number(panelRoot.wEffects.dynamicDim) || 0;
                    const extra = panelRoot.focusPresenceProgress > 0 ? dynN * panelRoot.focusPresenceProgress : 0;
                    const total = Math.max(0, Math.min(100, baseN + extra));
                    return Qt.rgba(0, 0, 0, total / 100);
                }
                Behavior on color { ColorAnimation { duration: 200 } }
            }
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
            sourceComponent: IrisDockWave { }
        }
    }
}
