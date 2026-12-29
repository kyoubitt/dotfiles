import QtQuick
import Umbra

// One tab: a folder with its history, as a grid or a list.
FocusScope {
    id: root
    property alias folder: dir
    property string start
    property string first                       // chosen when the folder opens
    property bool naming: false                 // the next new thing gets its name typed in right away
    property bool grid: true
    property int size: 112
    property bool oneClick: false
    property string renaming: ""
    property var back: []
    property var ahead: []
    readonly property var view: grid ? gv : lv
    signal menu(point at)
    signal open(string path, bool isDir, bool tab)
    signal act(string what)
    signal dropped(var drop, string path)

    Folder { id: dir; onArrived: row => { root.show(row); if (root.naming) root.renaming = dir.get(row).path; root.naming = false } }
    Component.onCompleted: { dir.path = start; if (first !== "") dir.chooseWhenThere([first]) }

    function go(path: string): void {
        if (path === "" || path === dir.path) return
        if (dir.path !== "") back = [...back, dir.path].slice(-60)
        ahead = []; to(path)
    }
    function to(path: string): void { renaming = ""; dir.path = path; gv.contentY = 0; lv.contentY = 0; root.forceActiveFocus() }
    function goBack(): void { if (!back.length) return; const p = back[back.length - 1], was = dir.path; back = back.slice(0, -1); ahead = [...ahead, was]; to(p); if (Desk.parentOf(was) === p) dir.chooseWhenThere([was]) }
    function goAhead(): void { if (!ahead.length) return; const p = ahead[ahead.length - 1]; ahead = ahead.slice(0, -1); back = [...back, dir.path]; to(p) }
    function goUp(): void { const was = dir.path, p = Desk.parentOf(was); if (p !== "") { go(p); dir.chooseWhenThere([was]) } }
    function show(row: int): void { if (row >= 0) view.positionViewAtIndex(row, GridView.Contain) }
    function step(dx: int, dy: int, range: bool): void {
        const n = dir.count; if (n === 0) return
        const at = dir.current, across = grid ? gv.across : 1
        let to = at < 0 ? 0 : at + dx * (grid ? 1 : 0) + dy * across
        if (at >= 0 && to >= n && dy > 0 && Math.floor(at / across) < Math.floor((n - 1) / across)) to = n - 1
        if (to < 0 || to >= n) return
        dir.choose(to, range ? "range" : "one"); show(to)
    }
    function rename(): void { if (dir.chosenCount === 1 && !dir.isTrash) renaming = dir.chosen()[0] }
    function tap(row: int, m: var): void {
        root.forceActiveFocus(); root.renaming = ""
        dir.choose(row, m.modifiers & Qt.ControlModifier ? "flip" : m.modifiers & Qt.ShiftModifier ? "range" : "one")
    }

    // typing letters goes to the first thing that starts with them
    property string letters: ""
    Timer { id: forget; interval: 900; onTriggered: root.letters = "" }
    Keys.onPressed: e => {
        const ctrl = e.modifiers & Qt.ControlModifier, alt = e.modifiers & Qt.AltModifier, shift = e.modifiers & Qt.ShiftModifier
        e.accepted = true
        if (alt) {
            if (e.key === Qt.Key_Left) goBack(); else if (e.key === Qt.Key_Right) goAhead(); else if (e.key === Qt.Key_Up) goUp(); else if (e.key === Qt.Key_Return) act("facts"); else e.accepted = false
        } else if (ctrl) {
            if (e.key === Qt.Key_A) dir.chooseAll(); else if (e.key === Qt.Key_C) act("copy"); else if (e.key === Qt.Key_X) act("cut"); else if (e.key === Qt.Key_V) act("paste"); else e.accepted = false
        } else switch (e.key) {
            case Qt.Key_Left: step(-1, 0, shift); break
            case Qt.Key_Right: step(1, 0, shift); break
            case Qt.Key_Up: step(0, -1, shift); break
            case Qt.Key_Down: step(0, 1, shift); break
            case Qt.Key_PageUp: step(0, -Math.max(1, Math.floor(view.height / (grid ? gv.cellHeight : 40)) - 1), shift); break
            case Qt.Key_PageDown: step(0, Math.max(1, Math.floor(view.height / (grid ? gv.cellHeight : 40)) - 1), shift); break
            case Qt.Key_Home: dir.choose(0, shift ? "range" : "one"); show(0); break
            case Qt.Key_End: dir.choose(dir.count - 1, shift ? "range" : "one"); show(dir.count - 1); break
            case Qt.Key_Return: case Qt.Key_Enter: act("open"); break
            case Qt.Key_Backspace: goUp(); break
            case Qt.Key_Delete: act(shift || dir.isTrash ? "destroy" : "trash"); break
            case Qt.Key_F2: rename(); break
            case Qt.Key_Menu: menu(root.mapToItem(null, root.width / 2, 80)); break
            case Qt.Key_Escape: if (dir.query !== "") { dir.query = "" } else dir.chooseNone(); break
            default:
                if (e.key === Qt.Key_Space && (letters === "" || dir.rowStarting(letters + " ", 0) < 0)) { act("peek"); break }
                if (e.text.length === 1 && e.text >= " " && e.text !== "\x7f") {
                    const again = letters === e.text
                    if (!again) letters += e.text
                    forget.restart()
                    const row = dir.rowStarting(letters, Math.max(0, dir.current) + (again ? 1 : 0))
                    if (row >= 0) { dir.choose(row, "one"); show(row) }
                } else e.accepted = false
        }
    }

    // ---- What gets dragged out: the files themselves
    Item {
        id: carried
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
        Drag.onDragFinished: Drag.active = false
        function lift(item: Item): void {
            const paths = dir.chosen()
            Drag.mimeData = { "text/uri-list": Desk.uris(paths).join("\r\n") + "\r\n", "text/plain": paths.join("\n") }
            badge.n = paths.length
            badge.grabToImage(r => { carried.Drag.imageSource = r.url; carried.Drag.active = true })
        }
    }
    Rectangle {
        id: badge
        property int n: 1
        x: -500; width: bt.width + 46; height: 36; radius: 18; color: Look.accent
        Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: badge.n > 1 ? "stacks" : "draft"; size: 18; fill: 1; color: Look.onAccent }
        Txt { id: bt; x: 36; anchors.verticalCenter: parent.verticalCenter; text: badge.n === 1 ? "1 thing" : badge.n + " things"; font.weight: Font.DemiBold; color: Look.onAccent }
    }
    // what a click, a double click, a long press and a pull do on one thing; both views use it
    component Hand: MouseArea {
        id: hand
        property int row
        property string path
        property bool isDir
        property bool chosen
        property point at
        property bool pulled: false
        property bool finger: false                     // touched, not clicked; only the press tells
        property bool late: false                       // it was chosen already: letting go chooses only this one
        anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        pressAndHoldInterval: 450
        onPressed: m => {
            at = Qt.point(m.x, m.y); pulled = false; finger = m.source !== Qt.MouseEventNotSynthesized
            late = chosen && !(m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))
            if (m.button === Qt.MiddleButton) return
            if (!late) root.tap(row, m); else root.forceActiveFocus()
        }
        onPositionChanged: m => {
            if (!(pressedButtons & Qt.LeftButton) || pulled || dir.isTrash || finger) return
            if (Math.abs(m.x - at.x) + Math.abs(m.y - at.y) > 10) { pulled = true; carried.lift(hand) }
        }
        onClicked: m => {
            if (pulled) return
            if (m.button === Qt.RightButton) root.menu(mapToItem(null, m.x, m.y))
            else if (m.button === Qt.MiddleButton) { if (isDir) root.open(path, true, true) }
            else if (m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) return
            else { if (late) root.tap(row, m); if (root.oneClick || finger) root.open(path, isDir, false) }
        }
        onDoubleClicked: m => { if (m.button === Qt.LeftButton && !root.oneClick && !(m.modifiers & Qt.ControlModifier)) root.open(path, isDir, false) }
        onPressAndHold: m => { if (finger) { pulled = true; root.menu(mapToItem(null, m.x, m.y)) } }
    }
    component Into: DropArea {
        property string path
        anchors.fill: parent; keys: ["text/uri-list"]
        onDropped: d => root.dropped(d, path)
    }
    component Renamer: Field {
        id: rn
        property string path
        property string name
        property bool ended: false
        function end(keep: bool): void { if (ended) return; ended = true; if (keep && text !== name) Ops.rename(path, text); root.renaming = ""; root.forceActiveFocus() }
        implicitHeight: 30; color: Look.solid
        Component.onCompleted: { text = name; input.forceActiveFocus(); const dot = name.lastIndexOf("."); if (dot > 0 && !Desk.isDir(path)) input.select(0, dot); else input.selectAll() }
        onDone: end(true); onGaveUp: end(false)
        input.onActiveFocusChanged: if (!input.activeFocus) end(true)
    }

    // ---- The empty space: pull a box round things, right click for the folder's menu, drop into it
    DropArea { anchors.fill: parent; keys: ["text/uri-list"]; enabled: !dir.isTrash; onDropped: d => root.dropped(d, dir.path) }
    MouseArea {
        id: field
        anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton
        property point from
        property var before: []
        property bool boxing: false
        onPressed: m => { root.forceActiveFocus(); root.renaming = ""; from = Qt.point(m.x, m.y + root.view.contentY); boxing = false; if (!(m.modifiers & Qt.ControlModifier)) dir.chooseNone() }
        onPositionChanged: m => {
            if (!(pressedButtons & Qt.LeftButton)) return
            const y = m.y + root.view.contentY
            if (!boxing && Math.abs(m.x - from.x) + Math.abs(y - from.y) < 8) return
            boxing = true
            box.x = Math.min(from.x, m.x); box.width = Math.abs(m.x - from.x); box.at = Math.min(from.y, y); box.height = Math.abs(y - from.y)
            const rows = [], x0 = box.x - root.view.x, x1 = x0 + box.width, y0 = box.at - root.view.y, y1 = y0 + box.height
            if (root.grid) {
                const c0 = Math.max(0, Math.floor((x0 + 10) / gv.cellWidth)), c1 = Math.min(gv.across - 1, Math.floor((x1 - 10) / gv.cellWidth))
                for (let r = Math.max(0, Math.floor((y0 + 10) / gv.cellHeight)); r <= Math.floor((y1 - 10) / gv.cellHeight); r++) for (let c = c0; c <= c1; c++) { const i = r * gv.across + c; if (i < dir.count) rows.push(i) }
            } else for (let r = Math.max(0, Math.floor(y0 / 40)); r <= Math.min(dir.count - 1, Math.floor(y1 / 40)); r++) rows.push(r)
            dir.chooseRows(rows, !!(m.modifiers & Qt.ControlModifier))
            edge.by = m.y < 30 ? -14 : m.y > height - 30 ? 14 : 0
        }
        onReleased: m => { edge.by = 0; if (m.button === Qt.RightButton) root.menu(mapToItem(null, m.x, m.y)); boxing = false }
        Timer { id: edge; property int by: 0; interval: 16; repeat: true; running: by !== 0; onTriggered: root.view.contentY = Math.max(0, Math.min(Math.max(0, root.view.contentHeight - root.view.height), root.view.contentY + by)) }
    }

    GridView {
        id: gv
        readonly property int across: Math.max(1, Math.floor(width / cellWidth))
        visible: root.grid; enabled: visible
        anchors { fill: parent; leftMargin: 6 + Math.max(0, (parent.width - 12 - Math.max(1, Math.floor((parent.width - 12) / (root.size + 44))) * cellWidth) / 2); rightMargin: 0; topMargin: 4 }
        width: 0
        cellWidth: Math.floor((root.width - 12) / Math.max(1, Math.floor((root.width - 12) / (root.size + 44)))); cellHeight: root.size + 58
        model: root.grid ? dir : null
        acceptedButtons: Qt.NoButton; boundsBehavior: Flickable.StopAtBounds; reuseItems: true; keyNavigationEnabled: false; cacheBuffer: 600; clip: true
        bottomMargin: 70
        delegate: Item {
            id: card
            required property int index
            required property string path
            required property string name
            required property bool isDir
            required property string kind
            required property real time
            required property bool isLink
            required property bool isHidden
            required property bool chosen
            required property string where
            width: gv.cellWidth; height: gv.cellHeight
            opacity: Desk.cut.includes(path) ? 0.4 : isHidden ? 0.6 : 1
            Rectangle {
                anchors { fill: parent; margins: 4 }
                radius: Look.medium; color: card.chosen ? Qt.alpha(Look.accent, 0.22) : Look.text
                opacity: card.chosen ? 1 : hh.containsMouse || into.containsDrag ? 0.06 : 0
                border.width: card.chosen || into.containsDrag ? 1.5 : 0; border.color: Look.accent
                Behavior on opacity { NumberAnimation { duration: Look.ms(90) } }
            }
            Thing { x: (parent.width - width) / 2; y: 12; width: Math.min(card.width - 24, root.size * 1.25); height: root.size - 8; path: card.path; kind: card.kind; time: card.time; link: card.isLink }
            Txt {
                id: nm
                visible: root.renaming !== card.path
                x: 10; y: root.size + 10; width: parent.width - 20; height: card.where !== "" ? 18 : 36; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignTop
                text: card.name; wrapMode: Text.Wrap; maximumLineCount: card.where !== "" ? 1 : 2; elide: Text.ElideRight; font.pixelSize: Look.px(12.5)
            }
            Txt { visible: card.where !== ""; x: 10; y: root.size + 28; width: parent.width - 20; horizontalAlignment: Text.AlignHCenter; text: card.where; elide: Text.ElideMiddle; font.pixelSize: Look.px(11); color: Look.subtext }
            Hand { id: hh; row: card.index; path: card.path; isDir: card.isDir; chosen: card.chosen }
            Into { id: into; path: card.path; enabled: card.isDir && !card.chosen && !dir.isTrash }
            Loader { active: root.renaming === card.path; x: 8; y: root.size + 6; width: parent.width - 16; sourceComponent: Renamer { path: card.path; name: card.name } }
        }
    }

    ListView {
        id: lv
        visible: !root.grid; enabled: visible
        anchors { fill: parent; leftMargin: 6; rightMargin: 6; topMargin: 34 }
        model: root.grid ? null : dir
        acceptedButtons: Qt.NoButton; boundsBehavior: Flickable.StopAtBounds; reuseItems: true; keyNavigationEnabled: false; cacheBuffer: 400; clip: true
        bottomMargin: 70
        delegate: Item {
            id: line
            required property int index
            required property string path
            required property string name
            required property bool isDir
            required property string kind
            required property real time
            required property real size
            required property bool isLink
            required property bool isHidden
            required property bool chosen
            required property string where
            width: lv.width; height: 40
            opacity: Desk.cut.includes(path) ? 0.4 : isHidden ? 0.6 : 1
            Rectangle { anchors { fill: parent; topMargin: 1; bottomMargin: 1 } radius: Look.small; color: line.chosen ? Qt.alpha(Look.accent, 0.22) : Look.text; opacity: line.chosen ? 1 : lh.containsMouse || linto.containsDrag ? 0.06 : 0; border.width: linto.containsDrag ? 1.5 : 0; border.color: Look.accent }
            Thing { x: 8; y: 5; width: 38; height: 30; path: line.path; kind: line.kind; time: line.time; link: line.isLink }
            Txt { visible: root.renaming !== line.path; x: 56; height: parent.height; width: parent.width - 56 - 270; elide: Text.ElideMiddle; text: line.name }
            Txt { visible: line.where !== ""; anchors { right: parent.right; rightMargin: 270 } height: parent.height; width: Math.min(implicitWidth, parent.width * 0.3); elide: Text.ElideMiddle; text: line.where; color: Look.subtext; font.pixelSize: Look.px(12) }
            Txt { anchors { right: parent.right; rightMargin: 160 } height: parent.height; text: line.isDir ? "" : Desk.bytes(line.size); color: Look.subtext }
            Txt { anchors { right: parent.right; rightMargin: 14 } height: parent.height; text: Desk.when(line.time); color: Look.subtext }
            Hand { id: lh; row: line.index; path: line.path; isDir: line.isDir; chosen: line.chosen }
            Into { id: linto; path: line.path; enabled: line.isDir && !line.chosen && !dir.isTrash }
            Loader { active: root.renaming === line.path; x: 50; y: 5; width: parent.width - 330; sourceComponent: Renamer { path: line.path; name: line.name } }
        }
    }
    // the list's headings: a click sorts, a second one turns it round
    Item {
        visible: !root.grid
        anchors { left: parent.left; right: parent.right; leftMargin: 6; rightMargin: 6 }
        height: 32
        component Head: Item {
            id: hd
            property string label
            property string by
            width: ht.width + 24; height: 32
            Txt { id: ht; anchors.verticalCenter: parent.verticalCenter; text: hd.label; font.pixelSize: Look.px(12); font.weight: Font.DemiBold; color: dir.sortBy === hd.by ? Look.accent : Look.subtext }
            Icon { visible: dir.sortBy === hd.by; x: ht.width + 2; anchors.verticalCenter: parent.verticalCenter; name: dir.backwards ? "arrow_drop_up" : "arrow_drop_down"; size: 20; color: Look.accent }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { if (dir.sortBy === hd.by) dir.backwards = !dir.backwards; else { dir.backwards = false; dir.sortBy = hd.by } } }
        }
        Head { x: 56; label: "Name"; by: "name" }
        Head { anchors { right: parent.right; rightMargin: 136 } label: "Size"; by: "size" }
        Head { anchors { right: parent.right; rightMargin: 0 } label: "Changed"; by: "time" }
    }

    Rectangle { id: box; property real at: 0; visible: field.boxing; y: at - root.view.contentY; radius: 4; color: Qt.alpha(Look.accent, 0.14); border.width: 1; border.color: Look.accent }

    // where you are in a long folder
    Rectangle {
        readonly property real part: root.view.height / Math.max(1, root.view.contentHeight + 70)
        visible: part < 1
        anchors { right: parent.right; rightMargin: 2 }
        width: barMa.containsMouse || barMa.pressed ? 8 : 4; radius: 4; color: Look.text; opacity: barMa.pressed ? 0.5 : root.view.moving || barMa.containsMouse ? 0.35 : 0.15
        height: Math.max(36, root.view.height * part)
        y: root.view.y + (root.view.height - height) * Math.max(0, Math.min(1, root.view.contentY / Math.max(1, root.view.contentHeight + 70 - root.view.height)))
        Behavior on width { NumberAnimation { duration: Look.ms(100) } }
        MouseArea {
            id: barMa
            property real grab
            anchors { fill: parent; leftMargin: -8 } hoverEnabled: true; preventStealing: true
            onPressed: m => grab = m.y
            onPositionChanged: m => { if (!pressed) return; const v = root.view, y = mapToItem(root, 0, m.y - grab).y - v.y; v.contentY = Math.max(0, Math.min(1, y / (v.height - parent.height))) * Math.max(0, v.contentHeight + 70 - v.height) }
        }
    }

    // nothing here, or not allowed
    Column {
        visible: dir.count === 0 && (!dir.busy || dir.error !== "")
        anchors.centerIn: parent; spacing: 10
        Icon { anchors.horizontalCenter: parent.horizontalCenter; name: dir.error !== "" ? "lock" : dir.query !== "" ? "search_off" : dir.isTrash ? "delete" : "folder_open"; size: 54; color: Look.faint }
        Txt { anchors.horizontalCenter: parent.horizontalCenter; text: dir.error !== "" ? dir.error : dir.query !== "" ? "Nothing here is called “" + dir.query + "”" : dir.isTrash ? "The trash is empty" : "This folder is empty"; font.pixelSize: Look.px(15); color: Look.subtext }
    }
}
