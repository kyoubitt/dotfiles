import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.services

// Favourite apps, folders and files as icons: a click opens, a right click takes one off, and dropping something on it adds
// it. The plus searches the apps, or takes a path or an address.
Item {
    id: root
    property int columns: Math.max(3, Math.floor(width / 68))
    property bool adding: false
    readonly property bool dropping: drop.containsDrag
    readonly property real wanted: (adding ? 48 : 0) + (cells.count > 0 ? Math.ceil(cells.count / columns) * cell : 0) + (hint.visible ? hint.height : 0)
    readonly property int cell: 76
    implicitHeight: wanted
    readonly property var hits: {
        const q = field.text.trim()
        if (!adding) return []
        if (/^([\/~]|https?:\/\/)/.test(q)) return []
        return (q === "" ? AppSearch.list : AppSearch.fuzzyQuery(q)).filter(e => !e.noDisplay).slice(0, columns * 3)
    }
    onAddingChanged: if (adding) field.forceActiveFocus()
    function close(): void { adding = false; field.text = "" }
    onVisibleChanged: if (visible) Shortcuts.look()
    Component.onCompleted: Shortcuts.look()

    Rectangle {
        visible: root.adding
        width: parent.width; height: 40; radius: BarStyle.radiusMedium; color: BarStyle.card
        BarText { x: 14; anchors.verticalCenter: parent.verticalCenter; visible: field.text === ""; text: "Search an app, or paste a path"; color: BarStyle.subtext; font.pixelSize: BarStyle.px(13) }
        TextInput {
            id: field
            x: 14; width: parent.width - 54; height: parent.height; verticalAlignment: TextInput.AlignVCenter; clip: true
            color: BarStyle.text; font.family: BarStyle.displayFont; font.pixelSize: BarStyle.fontSize
            selectionColor: BarStyle.accent; selectedTextColor: BarStyle.inkOnAccent
            Keys.onEscapePressed: root.close()
            onAccepted: { if (root.hits.length > 0 && text.trim() !== "") Shortcuts.add("app:" + root.hits[0].id); else if (!Shortcuts.add(text)) return; root.close() }
        }
        PanelButton { anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } size: 32; tone: "plain"; icon: "close"; tip: "Done"; onTapped: root.close() }
    }
    Flickable {
        id: flick
        y: root.adding ? 48 : 0; width: parent.width; height: parent.height - y; clip: true
        contentHeight: grid.height; boundsBehavior: Flickable.StopAtBounds; interactive: contentHeight > height + 1
        Grid {
            id: grid
            columns: root.columns
            Repeater {
                id: cells
                model: ScriptModel { values: root.adding ? root.hits.map(e => "app:" + e.id) : Shortcuts.list.concat(["+"]) }
                delegate: BarButton {
                    id: one
                    required property string modelData
                    readonly property bool plus: modelData === "+"
                    readonly property bool gone: !plus && Shortcuts.gone(modelData)
                    width: Math.floor(root.width / root.columns); height: root.cell; tone: "plain"; radius: BarStyle.radiusMedium
                    onTapped: { if (plus) root.adding = true; else if (root.adding) { Shortcuts.add(modelData); root.close() } else Shortcuts.open(modelData) }
                    onSecondary: if (!plus && !root.adding) Shortcuts.remove(modelData)
                    Item {
                        anchors.fill: parent; opacity: one.gone ? 0.4 : 1
                        ClippingRectangle {
                            visible: !one.plus; anchors.horizontalCenter: parent.horizontalCenter; y: 9; width: 38; height: 38; radius: 8; color: "transparent"
                            Image { anchors.fill: parent; source: one.plus ? "" : Shortcuts.icon(one.modelData); sourceSize: Qt.size(76, 76); fillMode: Image.PreserveAspectFit; asynchronous: true }
                        }
                        BarIcon { visible: one.plus; anchors.horizontalCenter: parent.horizontalCenter; y: 15; name: "add"; size: 26; color: BarStyle.subtext }
                        BarText { x: 4; y: 53; width: parent.width - 8; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: one.plus ? "Add" : Shortcuts.name(one.modelData); font.pixelSize: BarStyle.px(11); color: one.plus || one.gone ? BarStyle.subtext : BarStyle.text }
                    }
                    BarTip { text: one.plus || root.adding ? "" : one.gone ? "It is gone. Right click removes it" : Shortcuts.name(one.modelData) + ". Right click removes it"; external: one.hovered && text !== "" }
                }
            }
        }
    }
    BarText { id: hint; visible: !root.adding && Shortcuts.list.length === 0; y: root.cell; width: parent.width; height: implicitHeight + 6; wrapMode: Text.WordWrap; text: "Or drop an app, a folder or a file here"; color: BarStyle.subtext; font.pixelSize: BarStyle.px(13) }
    Rectangle { anchors.fill: parent; radius: BarStyle.radiusMedium; color: Qt.alpha(BarStyle.accent, 0.25); visible: root.dropping }
    DropArea { id: drop; anchors.fill: parent; onDropped: d => { if (d.hasUrls) Shortcuts.take(d) } }
}
