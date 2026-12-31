pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.bars

// The dock: a sheet of glass out of the bottom edge (or a pane that floats above it) with the apps on it. Icons swell under
// the pointer and can be dragged into another order; a right click lists an app's windows.
Variants {
    model: Quickshell.screens
    PanelWindow {
        id: win
        required property var modelData
        readonly property var options: Config.options?.iris?.dock ?? ({})
        readonly property bool rests: (options.style ?? "tiles") === "tiles" || (options.notch ?? false)       // on the edge, else it floats
        readonly property int icon: Math.max(24, Math.min(80, options.iconSize ?? 40))
        readonly property real most: options.magnification ?? true ? Math.max(1, Math.min(2, (options.magnifySize ?? 150) / 100)) : 1
        readonly property int gap: 20
        readonly property int pad: 16
        readonly property int lift: rests ? 0 : 8
        readonly property int plateH: icon + 28 + Math.round(icon * (most - 1) * 0.4 * swell)      // it swells a little too
        readonly property int desk: (NiriService.allWorkspaces ?? []).find(s => s.output === modelData.name && s.is_active)?.id ?? -1
        readonly property var here: (NiriService.windows ?? []).filter(w => w.workspace_id === desk)
        readonly property bool full: here.some(w => w.is_focused && GameMode.isWindowFullscreen(w))
        readonly property bool main: modelData.name === (GlobalStates.focusedScreen?.name ?? modelData.name)
        // the launcher and the volume pill come up in the same place
        readonly property bool aside: NiriService.inOverview || full || (main && (GlobalStates.searchOpen || BarState.pillLow))

        screen: modelData
        visible: !GlobalStates.screenLocked && !BarState.editingBar && !BarState.board && DockApps.keys.length > 0
        color: "transparent"
        anchors { left: true; right: true; bottom: true }
        implicitHeight: Math.ceil(icon * most) + 28 + lift + 48           // with room for the name above
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell:umbra-dock"
        WlrLayershell.layer: WlrLayer.Top
        mask: Region { item: win.out ? zone : strip }
        BackgroundEffect.blurRegion: Region {
            SheetBlur { sheet: sheet; on: win.rests && win.shown > 0.01; at: Qt.point(plate.x, plate.y) }
            Region { item: BarStyle.blur && !win.rests && win.shown > 0.01 ? plate : null; radius: pane.radius }
        }

        // ---- out or away
        property bool near: false
        readonly property bool out: !aside && (!(options.autoHide ?? true) || near || menu.visible || here.length === 0)
        property real shown: out ? 1 : 0
        Behavior on shown { NumberAnimation { duration: BarStyle.ms(win.out ? 260 : 200); easing.type: Easing.OutCubic } }
        // while the pointer is on the dock, the volume pill stands above it
        Binding { target: BarState; property: "dockHeld"; when: win.main; value: hand.containsMouse && win.out ? win.plateH + win.lift + 24 : 0 }
        Timer { id: wait; interval: 140; onTriggered: win.near = true }                 // resting on the edge, not crossing it
        Timer { id: leave; interval: 400; onTriggered: win.near = false }
        Item {
            id: strip
            anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
            width: Math.min(parent.width, win.base + 240); height: 2
            HoverHandler { onHoveredChanged: hovered ? wait.start() : wait.stop() }
        }

        // ---- where everything is. The icons' places without the swelling; that then spreads to both sides of the pointer.
        readonly property var keys: order ?? DockApps.keys
        property var order: null                                   // while one is being dragged
        readonly property int cell: icon + gap
        readonly property real base: keys.length * cell - gap + 2 * pad
        readonly property real left: (width - base) / 2
        property real px: width / 2
        property real swell: (hand.containsMouse || menu.visible) && most > 1 ? 1 : 0
        Behavior on swell { NumberAnimation { duration: BarStyle.ms(150); easing.type: Easing.OutCubic } }
        readonly property var spots: {
            const n = keys.length, sizes = []
            let extra = 0
            for (let i = 0; i < n; i++) {
                const far = Math.abs(px - (left + pad + i * cell + icon / 2)) / (cell * 2.2)
                const s = icon * (1 + (most - 1) * swell * (far < 1 ? 0.5 + 0.5 * Math.cos(Math.PI * far) : 0))
                sizes.push(s); extra += s - icon
            }
            const along = Math.max(0, Math.min(1, (px - left) / Math.max(1, base))), start = left - extra * along, out = []
            let x = start + pad
            for (const s of sizes) { out.push({ x: x, size: s }); x += s + gap }
            return { icons: out, x: start, width: base + extra }
        }
        function at(x: real): int { return spots.icons.findIndex(s => x >= s.x - gap / 2 && x < s.x + s.size + gap / 2) }

        Item {
            id: plate
            x: win.spots.x; width: win.spots.width; height: win.plateH
            y: win.height - (height + win.lift) * win.shown
            visible: win.shown > 0.001
            GlassSheet { id: sheet; anchors.fill: parent; visible: win.rests; edge: "bottom"; color: BarStyle.glassClear }
            GlassPane { id: pane; anchors.fill: parent; visible: !win.rests; radius: Math.min(height / 2, BarStyle.radiusPane); color: BarStyle.glassClear }
            Loader {
                anchors { fill: parent; margins: 6 }
                active: (win.options.cava?.enable ?? true) && win.options.cava?.style === "inside" && NowPlaying.isPlaying && win.shown > 0
                sourceComponent: SoundWave { threads: 3; thick: 2; glow: 5; opacity: 0.6 }
            }
        }
        // from the screen's edge to the top of the tallest icon
        Item { id: zone; x: win.spots.x - 8; width: win.spots.width + 16; y: win.height - height; height: Math.max(win.plateH, win.icon * (1 + (win.most - 1) * win.swell) + 20) + win.lift }

        Repeater {
            model: ScriptModel { values: win.keys }
            Item {
                id: app
                required property string modelData
                required property int index
                readonly property var it: DockApps.apps[modelData] ?? null
                readonly property var spot: win.spots.icons[index] ?? ({ x: 0, size: win.icon })
                readonly property bool held: hand.held === modelData
                readonly property int unread: win.options.badges ?? true ? DockApps.badge(it) : 0
                width: spot.size; height: width
                // moved by the others: glide there. Under the pointer: be there.
                property real slot: index
                Behavior on slot { enabled: win.order !== null; NumberAnimation { duration: BarStyle.ms(160); easing.type: Easing.OutCubic } }
                x: held ? hand.mouseX - width / 2 : spot.x + (slot - index) * win.cell
                y: plate.y + win.plateH - 16 - height
                z: held ? 2 : 0
                visible: win.shown > 0.001
                scale: hand.pressed && hand.over === index && !hand.dragging ? 0.92 : 1
                Behavior on scale { NumberAnimation { duration: BarStyle.ms(90) } }
                // drawn at its largest and made smaller, so it stays sharp
                AppIcon { anchors.centerIn: parent; iconSize: Math.ceil(win.icon * win.most); width: iconSize; height: iconSize; scale: app.width / iconSize; icon: app.it?.icon ?? "" }
                Rectangle {
                    visible: app.unread > 0
                    anchors { right: parent.right; top: parent.top; margins: -3 }
                    height: 17; width: Math.max(17, count.implicitWidth + 9); radius: 8.5; color: BarStyle.accent
                    BarText { id: count; anchors.centerIn: parent; text: app.unread > 99 ? "99+" : app.unread; font.pixelSize: BarStyle.px(10); font.weight: Font.Bold; color: BarStyle.inkOnAccent }
                }
                Row {
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: 4 }
                    spacing: 3
                    readonly property int at: Math.min(2, app.it?.windows.findIndex(w => w.is_focused) ?? -1)
                    Repeater {
                        model: Math.min(3, app.it?.windows.length ?? 0)
                        Rectangle {
                            required property int index
                            readonly property bool here: index === (parent?.at ?? -1)
                            width: here ? 12 : 4; height: 4; radius: 2; color: here ? BarStyle.text : BarStyle.faint
                            Behavior on width { NumberAnimation { duration: BarStyle.motionFast } }
                        }
                    }
                }
            }
        }

        // the name of the one under the pointer
        Rectangle {
            readonly property var spot: win.spots.icons[hand.over] ?? null
            visible: hand.containsMouse && !hand.dragging && !menu.visible && spot !== null && win.shown > 0.9
            x: spot ? Math.max(4, Math.min(win.width - width - 4, spot.x + spot.size / 2 - width / 2)) : 0
            y: plate.y - height - 20
            readonly property int many: DockApps.apps[win.keys[hand.over]]?.windows.length ?? 0
            width: name.implicitWidth + (many > 1 ? count.implicitWidth + 7 : 0) + 20; height: 28; radius: 14
            color: WallustTheme.rawBackground; border { width: 1; color: Qt.tint(color, Qt.alpha(WallustTheme.textPrimary, 0.28)) }
            BarText { id: name; x: 10; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: BarStyle.px(12); text: DockApps.apps[win.keys[hand.over]]?.name ?? "" }
            BarText { id: count; visible: parent.many > 1; anchors { left: name.right; leftMargin: 7; verticalCenter: parent.verticalCenter } font.pixelSize: BarStyle.px(12); text: parent.many; color: BarStyle.warning }
        }

        MouseArea {
            id: hand
            property int over: -1
            property string held: ""
            property real from: 0
            readonly property bool dragging: held !== ""
            x: 0; y: zone.y; width: win.width; height: zone.height
            enabled: win.out; hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: over >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
            onContainsMouseChanged: { if (containsMouse) { leave.stop(); win.near = true } else { leave.restart(); if (!pressed) over = -1 } }
            onPositionChanged: m => {
                win.px = m.x
                over = win.at(m.x)
                if (pressedButtons & Qt.LeftButton && !dragging && (win.options.reorder ?? true) && Math.abs(m.x - from) > 10) {
                    const k = win.keys[win.at(from)]
                    if (k) { win.order = [...DockApps.keys]; held = k }
                }
                if (!dragging) return
                const list = [...win.order], was = list.indexOf(held), now = Math.max(0, Math.min(list.length - 1, over < 0 ? (m.x < win.width / 2 ? 0 : list.length - 1) : over))
                if (was !== now) { list.splice(was, 1); list.splice(now, 0, held); win.order = list }
            }
            onPressed: m => { from = m.x; win.px = m.x; over = win.at(m.x) }
            onReleased: m => {
                if (!dragging) return
                DockApps.keys = win.order.filter(k => DockApps.apps[k]); held = ""; win.order = null
            }
            onCanceled: { held = ""; win.order = null }
            onClicked: m => {
                const app = DockApps.apps[win.keys[win.at(m.x)]]
                if (!app || Math.abs(m.x - from) > 10) return
                if (m.button === Qt.RightButton) menu.open(app, win.spots.icons[win.at(m.x)], plate.y)
                else if (m.button === Qt.MiddleButton) DockApps.start(app)
                else DockApps.press(app)
            }
        }

        DockMenu { id: menu; anchor.window: win }
    }
}
