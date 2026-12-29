pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common

// What was copied: search, text and pictures, pinned pieces on top. A click copies and closes. From the keyboard: arrows
// and Enter copy, Shift+Enter pastes into the window you came from, Ctrl+P pins, Delete removes, Tab changes the filter.
// Opens from its icon in the bar or with Super+V.
Item {
    id: root
    readonly property real contentHeight: 14 + 34 + 10 + 38 + 10 + 38 + 10 + Math.max(60, Math.min(460, list.contentHeight)) + 16

    readonly property var pinned: Config.options?.bars?.clipboard?.pinned ?? []
    property string query: ""
    property string tab: "all"
    property int sel: 0
    property bool confirmWipe: false
    property string copied: ""

    readonly property var rows: {
        const q = root.query.trim().toLowerCase()
        const out = []
        if (root.tab !== "images") {
            for (const p of root.pinned) {
                if (q === "" || p.toLowerCase().includes(q)) out.push({ kind: "pin", text: p })
            }
        }
        for (const e of Cliphist.fuzzyQuery(root.query)) {
            const img = Cliphist.entryIsImage(e)
            if (root.tab === "images" && !img) continue
            if (root.tab === "text" && img) continue
            out.push({ kind: "entry", entry: e, image: img })
        }
        return out
    }
    onRowsChanged: root.sel = Math.min(root.sel, Math.max(0, root.rows.length - 1))

    function pinText(text: string): void {
        const t = text.length > 4000 ? text.slice(0, 4000) : text
        if (t.trim().length === 0 || root.pinned.includes(t)) return
        Config.options.bars.clipboard.pinned = [t].concat(root.pinned)
    }
    function unpinText(text: string): void { Config.options.bars.clipboard.pinned = root.pinned.filter(p => p !== text) }
    function copyRow(i: int, paste: bool, close: bool): void {
        const r = root.rows[i]
        if (!r) return
        if (r.kind === "pin") Quickshell.execDetached(["wl-copy", r.text])
        else Cliphist.copy(r.entry)
        root.copied = r.kind === "pin" || !r.image ? "Copied" : "Image copied"
        forget.restart()
        if (paste) Quickshell.execDetached(["sh", "-c", "sleep 0.25; ydotool key 29:1 47:1 47:0 29:0"])
        if (close || paste) BarState.closeAll()
    }
    function removeRow(i: int): void {
        const r = root.rows[i]
        if (!r) return
        if (r.kind === "pin") root.unpinText(r.text)
        else Cliphist.deleteEntry(r.entry)
    }
    function togglePin(i: int): void {
        const r = root.rows[i]
        if (!r) return
        if (r.kind === "pin") root.unpinText(r.text)
        else if (!r.image && !pinProc.running) {
            pinProc.command = ["sh", "-c", "printf '%s' \"$1\" | cliphist decode", "sh", r.entry]
            pinProc.running = true
        }
    }
    function cycleTab(): void { root.tab = root.tab === "all" ? "text" : (root.tab === "text" ? "images" : "all") }

    Process {
        id: pinProc
        stdout: StdioCollector { onStreamFinished: root.pinText(text) }
    }
    Timer { id: forget; interval: 1400; onTriggered: root.copied = "" }
    Component.onCompleted: { Cliphist.refresh(); input.forceActiveFocus() }

    PanelTitle {
        x: 18; y: 14; width: parent.width - 36
        title: root.copied !== "" ? root.copied : "Clipboard"
        BarButton {
            visible: root.rows.length > 0; tone: "plain"; width: wipeLabel.implicitWidth + 24; height: 34; radius: 17
            BarText { id: wipeLabel; anchors.centerIn: parent; text: root.confirmWipe ? "Really clear?" : "Clear all"; color: root.confirmWipe ? BarStyle.danger : BarStyle.subtext }
            onTapped: { if (root.confirmWipe) { Cliphist.wipe(); root.confirmWipe = false } else { root.confirmWipe = true; wipeReset.restart() } }
            Timer { id: wipeReset; interval: 2500; onTriggered: root.confirmWipe = false }
        }
    }
    Rectangle {
        id: search
        x: 18; y: 58; width: parent.width - 36; height: 38; radius: 19; color: BarStyle.card
        BarIcon { x: 13; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 18; color: BarStyle.subtext }
        BarText { x: 44; anchors.verticalCenter: parent.verticalCenter; visible: input.text.length === 0; text: "Search"; font.pixelSize: BarStyle.px(14); color: BarStyle.faint }
        TextInput {
            id: input
            x: 44; width: parent.width - 60; height: parent.height
            verticalAlignment: TextInput.AlignVCenter
            color: BarStyle.text
            font.family: wipeLabel.font.family; font.pixelSize: BarStyle.px(14)
            clip: true
            onTextChanged: { root.query = text; root.sel = 0; list.positionViewAtBeginning() }
            Keys.onPressed: event => {
                const ctrl = event.modifiers & Qt.ControlModifier
                if (event.key === Qt.Key_Escape) { BarState.closeAll(); event.accepted = true }
                else if (event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_J)) { root.sel = Math.min(root.rows.length - 1, root.sel + 1); event.accepted = true }
                else if (event.key === Qt.Key_Up || (ctrl && event.key === Qt.Key_K)) { root.sel = Math.max(0, root.sel - 1); event.accepted = true }
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { root.copyRow(root.sel, !!(event.modifiers & Qt.ShiftModifier), true); event.accepted = true }
                else if (event.key === Qt.Key_Tab) { root.cycleTab(); event.accepted = true }
                else if (ctrl && event.key === Qt.Key_P) { root.togglePin(root.sel); event.accepted = true }
                else if (event.key === Qt.Key_Delete && (ctrl || input.text.length === 0)) { root.removeRow(root.sel); event.accepted = true }
            }
        }
    }
    Segments {
        id: filter
        x: 18; y: 106; width: parent.width - 36
        items: [{ v: "all", t: "All" }, { v: "text", t: "Text" }, { v: "images", t: "Pictures" }]
        value: root.tab; onPicked: v => root.tab = v
    }

    // ---- The list
    ListView {
        id: list
        x: 10; y: 154; width: parent.width - 20; height: parent.height - y - 14
        clip: true
        spacing: 2
        boundsBehavior: Flickable.StopAtBounds
        model: root.rows
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
        currentIndex: root.sel
        highlightFollowsCurrentItem: false

        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool picked: root.sel === index && input.activeFocus
            readonly property bool isImage: modelData.kind === "entry" && modelData.image
            readonly property string entryId: modelData.kind === "entry" ? Cliphist.idOf(modelData.entry) : ""
            readonly property string preview: modelData.kind === "pin" ? modelData.text.replace(/\s+/g, " ") : modelData.entry.replace(/^\d+\t/, "").replace(/\s+/g, " ")
            width: list.width
            height: isImage ? 104 : 46
            radius: BarStyle.radiusMedium
            color: picked || rowHover.hovered ? BarStyle.card : "transparent"
            Behavior on color { ColorAnimation { duration: BarStyle.ms(90) } }
            Component.onCompleted: if (isImage) Cliphist.requestContent(modelData.entry)

            BarIcon {
                x: 14; anchors.verticalCenter: parent.verticalCenter
                name: row.modelData.kind === "pin" ? "push_pin" : (row.isImage ? "image" : "notes")
                fill: row.modelData.kind === "pin" ? 1 : 0
                size: 20
                color: row.modelData.kind === "pin" ? BarStyle.accent : BarStyle.subtext
            }
            BarText {
                visible: !row.isImage
                x: 46; anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 46 - (rowHover.hovered || BarState.touch ? 70 : 8)
                elide: Text.ElideRight
                text: row.preview; font.pixelSize: BarStyle.px(14)
            }
            Rectangle {
                visible: row.isImage
                x: 46; y: 6
                width: thumb.implicitHeight > 0 ? Math.min(parent.width - 46 - 78, Math.round((height - 4) * thumb.implicitWidth / thumb.implicitHeight) + 4) : 0
                height: parent.height - 12
                radius: 8; color: BarStyle.border
                Image {
                    id: thumb
                    anchors.fill: parent; anchors.margins: 2
                    source: Cliphist.contentCache[row.entryId] ?? ""
                    sourceSize.height: 200
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }
            }
            HoverHandler { id: rowHover }
            MouseArea {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom; right: parent.right; rightMargin: 72 }
                cursorShape: Qt.PointingHandCursor
                onClicked: root.copyRow(row.index, false, true)
            }
            Row {
                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                visible: rowHover.hovered || BarState.touch
                spacing: 0
                component Act: Rectangle {
                    id: act
                    property string icon
                    property bool lit: false
                    signal tapped()
                    width: 28; height: 28; radius: BarStyle.radiusSmall
                    color: actArea.pressed ? BarStyle.border : "transparent"
                    BarIcon { anchors.centerIn: parent; name: act.icon; size: 16; fill: act.lit ? 1 : 0; color: act.lit ? BarStyle.accent : BarStyle.subtext }
                    MouseArea { id: actArea; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: act.tapped() }
                }
                Act { visible: !row.isImage; icon: "push_pin"; lit: row.modelData.kind === "pin"; onTapped: root.togglePin(row.index) }
                Act { icon: "delete"; onTapped: root.removeRow(row.index) }
            }
        }
    }

    BarText {
        visible: root.rows.length === 0
        anchors.horizontalCenter: parent.horizontalCenter; y: 172
        text: root.query.length > 0 ? "No match" : "Nothing copied yet"; font.pixelSize: BarStyle.px(15); font.weight: Font.DemiBold; color: BarStyle.subtext
    }
}
