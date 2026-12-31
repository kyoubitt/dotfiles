import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.bars

// Settings > Alerts > Corner: messages stand on one sheet out of the screen's side, a banner for each app.
Scope {
    id: root
    readonly property var options: Config.options?.bars?.notifications ?? ({})
    readonly property bool low: options.position === "bottom"
    Component.onCompleted: Notifications.ensureInitialized()

    readonly property bool any: Notifications.popupList.length > 0
    // the window outlives the last one, for the sheet to close
    onAnyChanged: if (any) closing.stop(); else closing.restart()
    Timer { id: closing; interval: 450 }

    LazyLoader {
        active: (root.any || closing.running) && !GlobalStates.screenLocked
        PanelWindow {
            id: win
            readonly property int room: 2 * BarStyle.flare + 4         // the sheet's flares, and above it the corner tab's
            screen: Quickshell.screens.find(s => s.name === GlobalStates.focusedScreen?.name) ?? Quickshell.screens[0]
            color: "transparent"
            anchors { right: true; top: !root.low; bottom: root.low }
            implicitWidth: root.options.width ?? 380
            implicitHeight: Math.min(screen.height * 0.8, column.height + 2 * room + 24)
            exclusiveZone: 0
            mask: Region { item: flick }
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell:umbra-banners"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            BackgroundEffect.blurRegion: SheetBlur { sheet: sheet }

            SoftWallpaper { id: wall; screen: Qt.size(win.screen.width, win.screen.height); on: BarStyle.blur }
            GlassSheet {
                id: sheet
                property real out: 0
                readonly property bool open: root.any && column.height > 0
                Component.onCompleted: out = Qt.binding(() => open ? 1 : 0)
                Behavior on out { NumberAnimation { duration: BarStyle.ms(130); easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: BarStyle.ms(180); easing.type: Easing.OutCubic } }
                edge: "right"; wall: wall; visible: out > 0.01
                offset: Qt.point(wall.width - win.width, root.low ? wall.height - win.height : BarState.barShown ? BarStyle.barHeight : 0)
                width: win.width * out; height: flick.height + 16; x: win.width - width; y: flick.y - 8
            }
            Flickable {
                id: flick
                x: 8; y: root.low ? win.height - height - win.room : win.room
                width: win.width - 16; height: Math.min(column.height, win.height - 2 * win.room)
                contentHeight: column.height; clip: true; interactive: contentHeight > height
                Column {
                    id: column
                    width: flick.width; spacing: 3
                    Repeater {
                        model: ScriptModel { values: Notifications.popupApps }
                        delegate: Banner { required property string modelData; width: column.width; app: modelData }
                    }
                }
            }
        }
    }
}
