import QtQuick
import qs.modules.common
import qs.modules.bars

// A note that is saved as you write. It may stand in the panel too: what is written there shows here.
CardFrame {
    id: root
    implicitWidth: 300; implicitHeight: 220
    readonly property var store: Config.options?.desktopWidgets?.notes ?? null
    readonly property string saved: store?.text ?? ""
    onSavedChanged: if (!edit.activeFocus && edit.text !== saved) edit.text = saved
    Component.onCompleted: edit.text = saved
    Component.onDestruction: if (keep.running) root.write()
    function write(): void { if (store && store.text !== edit.text) store.text = edit.text }
    Timer { id: keep; interval: 700; onTriggered: root.write() }
    CardHead { id: head; icon: "edit_note"; text: "Notes" }
    CardLabel { anchors { right: parent.right; verticalCenter: head.verticalCenter } readonly property int many: edit.text.split(/\s+/).filter(w => w).length; visible: many > 0; text: many + (many === 1 ? " word" : " words") }
    Flickable {
        id: page
        anchors { left: parent.left; right: parent.right; top: head.bottom; topMargin: 8; bottom: parent.bottom }
        contentHeight: edit.implicitHeight; clip: true; boundsBehavior: Flickable.StopAtBounds
        TextEdit {
            id: edit
            width: page.width; height: Math.max(page.height, implicitHeight); wrapMode: TextEdit.Wrap
            color: BarStyle.text; selectionColor: BarStyle.accent; selectedTextColor: BarStyle.inkOnAccent
            font.family: BarStyle.displayFont; font.pixelSize: BarStyle.px(14); renderType: Text.CurveRendering; font.hintingPreference: Font.PreferNoHinting; font.weight: Font.Medium
            onTextChanged: if (text !== root.saved) keep.restart()
            onCursorRectangleChanged: { const r = cursorRectangle; if (r.y < page.contentY) page.contentY = r.y; else if (r.y + r.height > page.contentY + page.height) page.contentY = r.y + r.height - page.height }
        }
    }
    BarText { x: page.x; y: page.y; visible: edit.text === "" && !edit.activeFocus; text: "Write something"; color: BarStyle.subtext }
}
