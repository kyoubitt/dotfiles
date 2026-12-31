pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.modules.bars

// An app's name, its windows when there is more than one, and what can be done with it.
PopupWindow {
    id: root
    property var app: null
    readonly property int many: app?.windows.length ?? 0
    readonly property var rows: !app ? [] : (many > 1 ? app.windows.slice(0, 8).map(w => ({ icon: w.is_focused ? "radio_button_checked" : "web_asset", text: w.title || app.name, run: () => NiriService.focusWindow(w.id) })) : []).concat(
        app.entry ? [{ icon: "open_in_new", text: "New window", run: () => DockApps.start(app) }] : [],
        [{ icon: "close", bad: true, text: many > 1 ? "Close all windows" : "Close window", run: () => app.windows.forEach(w => NiriService.closeWindow(w.id)) }])
    function open(a: var, spot: var, plate: real): void {
        app = a
        anchor.rect.x = Math.round(spot.x); anchor.rect.y = Math.round(plate - 6); anchor.rect.width = Math.round(spot.size); anchor.rect.height = 1
        visible = true
    }
    anchor.edges: Edges.Top
    anchor.gravity: Edges.Top
    grabFocus: true
    color: "transparent"
    implicitWidth: 200; implicitHeight: list.height + 14
    BackgroundEffect.blurRegion: Region { item: BarStyle.blur ? pane : null; radius: pane.radius }
    GlassPane {
        id: pane
        anchors.fill: parent; radius: BarStyle.radiusLarge
        focus: true
        Keys.onEscapePressed: root.visible = false
        Column {
            id: list
            x: 6; y: 6; width: parent.width - 12
            BarText { x: 10; width: parent.width - 20; height: 26; elide: Text.ElideRight; text: root.app?.name ?? ""; font.pixelSize: BarStyle.px(12) }
            Repeater {
                model: root.rows
                BarButton {
                    id: row
                    required property var modelData
                    readonly property color tint: modelData.bad ? BarStyle.danger : BarStyle.text
                    tone: "plain"; width: list.width; height: 30; radius: BarStyle.radiusMedium
                    onTapped: { root.visible = false; modelData.run() }
                    BarIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: row.modelData.icon; size: 15; color: row.tint }
                    BarText { anchors { left: parent.left; leftMargin: 33; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } text: row.modelData.text; font.pixelSize: BarStyle.px(12); color: row.tint; elide: Text.ElideRight }
                }
            }
        }
    }
}
