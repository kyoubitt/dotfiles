import QtQuick
import qs.services
import qs.modules.bars

// The to-do list, with a line at the bottom to write a new one.
CardFrame {
    id: root
    implicitWidth: 300; implicitHeight: 290
    readonly property var open: Todo.list.map((t, i) => ({ text: t.content, done: t.done, at: i })).filter(t => !t.done)
    CardHead { y: 8; icon: "checklist"; text: "Tasks" }
    CardFigure { anchors.right: parent.right; text: root.open.length; size: 22; color: BarStyle.accent }
    CardLabel { y: 46; visible: root.open.length === 0; text: "All done"; font.pixelSize: BarStyle.px(13) }
    ListView {
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 42; bottom: add.top; bottomMargin: 8 }
        clip: true; boundsBehavior: Flickable.StopAtBounds; model: root.open
        delegate: Item {
            id: row
            required property var modelData
            width: ListView.view.width; height: 32
            Rectangle { id: box; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; radius: 9; color: tick.hovered ? BarStyle.accent : "transparent"; border { width: 2; color: tick.hovered ? BarStyle.accent : BarStyle.faint } }
            BarText { anchors { left: box.right; leftMargin: 10; right: parent.right; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; text: row.modelData.text }
            HoverHandler { id: tick; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: Todo.markDone(row.modelData.at) }
        }
    }
    Item {
        id: add
        anchors.bottom: parent.bottom; width: parent.width; height: 32
        function save(): void { if (field.text.trim() !== "") Todo.addTask(field.text.trim()); field.text = "" }
        PanelButton { id: plus; size: 32; radius: 16; iconSize: 16; icon: "add"; onTapped: { if (field.text === "") field.forceActiveFocus(); else add.save() } }
        TextInput {
            id: field
            anchors { left: plus.right; leftMargin: 6; right: parent.right; verticalCenter: parent.verticalCenter }
            color: BarStyle.text; selectionColor: BarStyle.accent; selectedTextColor: BarStyle.inkOnAccent; clip: true
            font.family: BarStyle.displayFont; font.pixelSize: BarStyle.px(13); renderType: Text.CurveRendering; font.hintingPreference: Font.PreferNoHinting
            onAccepted: add.save()
            CardLabel { lit: true; anchors.verticalCenter: parent.verticalCenter; visible: field.text === "" && !field.activeFocus; text: "New task" }
        }
    }
}
