import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.bars
import qs.services
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland

Scope {
    id: notificationPopup

    property var excludedScreenNames: []

    // Settings > Alerts: top or bottom, and how wide
    readonly property var look: Config.options?.bars?.notifications ?? ({})
    readonly property bool isTop: look.position !== "bottom"
    readonly property bool isLeft: (Config.options?.notifications?.position ?? "").endsWith("Left")
    readonly property var targetScreens: {
        const screens = Quickshell.screens
        const list = Config.options?.notifications?.screenList ?? []
        let selected = screens
        if (list && list.length > 0) {
            const matched = screens.filter(screen => {
                const screenName = screen?.name ?? ""
                return screenName.length > 0 && list.includes(screenName)
            })
            selected = matched.length > 0 ? matched : screens
        }
        return selected.filter(screen => !notificationPopup.excludedScreenNames.includes(screen?.name ?? ""))
    }

    Component.onCompleted: Notifications.ensureInitialized()

    Loader {
        id: popupLoader
        property bool resident: Notifications.popupList.length > 0
        active: resident

        Connections {
            target: Notifications
            function onPopupListChanged() {
                if (Notifications.popupList.length > 0) {
                    popupCloseGrace.stop()
                    popupLoader.resident = true
                } else {
                    popupCloseGrace.restart()
                }
            }
        }

        Timer {
            id: popupCloseGrace
            interval: 450
            onTriggered: popupLoader.resident = Notifications.popupList.length > 0
        }

        sourceComponent: Variants {
            model: notificationPopup.targetScreens

            PanelWindow {
                id: popupWindow
                required property var modelData
                screen: modelData
                visible: (Notifications.popupList.length > 0) && !GlobalStates.screenLocked

                WlrLayershell.namespace: "quickshell:notificationPopup"
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                exclusiveZone: 0

                // Only capture input on actual notification area
                mask: Region {
                    item: listview
                }

                anchors {
                    top: notificationPopup.isTop
                    bottom: !notificationPopup.isTop
                    left: notificationPopup.isLeft
                    right: !notificationPopup.isLeft
                }
                color: "transparent"
                // the room above and below is for the sheet's flares; above it is also the corner tab's
                readonly property int gap: 2 * BarStyle.flare + 4
                BackgroundEffect.blurRegion: SheetBlur { sheet: pane }
                implicitWidth: notificationPopup.look.width ?? 380
                implicitHeight: Math.min(listview.contentHeight + 2 * gap + 24, screen?.height * 0.8 ?? 600)

                SoftWallpaper { id: paper; screen: Qt.size(popupWindow.modelData.width, popupWindow.modelData.height); on: BarStyle.blur }
                // one sheet out of the screen's side holds every banner
                GlassSheet {
                    edge: notificationPopup.isLeft ? "left" : "right"
                    id: pane
                    wall: paper
                    offset: Qt.point(notificationPopup.isLeft ? 0 : paper.width - popupWindow.width, notificationPopup.isTop ? (BarState.barShown ? BarStyle.barHeight : 0) : paper.height - popupWindow.height)
                    property real out: Notifications.popupList.length > 0 && listview.contentHeight > 0 ? 1 : 0
                    Behavior on out { NumberAnimation { duration: BarStyle.ms(130); easing.type: Easing.OutCubic } }
                    width: parent.width * out
                    height: listview.height + 16
                    x: notificationPopup.isLeft ? 0 : parent.width - width
                    y: listview.y - 8
                    visible: out > 0.01
                    Behavior on height { NumberAnimation { duration: BarStyle.ms(180); easing.type: Easing.OutCubic } }
                }

                NotificationListView {
                    id: listview
                    x: 8; width: parent.width - 16
                    y: notificationPopup.isTop ? popupWindow.gap : parent.height - height - popupWindow.gap
                    height: contentHeight
                    // Size to content — don't stretch to fill PanelWindow
                    // The heightBuffer only enlarges the window (prevents Wayland clipping)
                    // but the listview stays content-sized so no empty space is visible
                    implicitHeight: contentHeight
                    // Clip content to prevent overflow while PanelWindow resizes asynchronously
                    clip: true
                    popup: true
                }
            }
        }
    }
}
