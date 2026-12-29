import QtQuick
import QtCore

Window {
    id: win
    width: 1080; height: 680; minimumWidth: 460; minimumHeight: 340
    visible: true; color: "transparent"
    title: (pane ? (Desk.crumbs(pane.folder.path).slice(-1)[0]?.name ?? "") + " – " : "") + "Files"
    readonly property Pane pane: panes.count > 0 ? panes.itemAt(tab) : null
    readonly property var folder: pane?.folder ?? null
    property int tab: 0
    property bool sideOpen: width > 720
    property bool searching: false
    property bool typing: false

    Settings {
        id: keep
        location: "file://" + Desk.home + "/.config/umbra-shell/files.ini"
        property bool grid: true
        property int size: 112
        property bool hidden: false
        property string sortBy: "name"
        property bool backwards: false
        property string last: ""
    }
    ListModel { id: tabs }
    Component.onCompleted: { const lastOne = Look.option("start", "home") === "last" && startDir === Desk.home && startPick === "" && Desk.isDir(keep.last); tabs.append({ at: lastOne ? keep.last : startDir, pick: startPick }) }
    onClosing: e => { if (Ops.busy) { e.accepted = false; ask.show({ title: "Something is still being copied", text: "Closing stops it. What is already finished stays, and nothing is left half done.", icon: "content_copy", buttons: [{ t: "Close anyway", f: () => { Ops.cancel(); Qt.quit() } }, { t: "Keep going", main: true, f: () => {} }] }) } }

    function openTab(path: string): void { tabs.append({ at: path, pick: "" }); tab = tabs.count - 1; Qt.callLater(focus) }
    function closeTab(i: int): void { if (tabs.count === 1) { win.close(); return } const t = tab > i || tab === tabs.count - 1 ? Math.max(0, tab - 1) : tab; tabs.remove(i); tab = t; Qt.callLater(focus) }
    function focus(): void { pane?.forceActiveFocus() }
    function say(text: string, bad: bool, undo: bool): void { note.text = text; note.bad = bad; note.undo = undo; note.shown = true; noteOff.restart() }
    function open(path: string, isDir: bool, inTab: bool): void {
        if (folder.isTrash) { act("peek"); return }
        if (isDir) { if (inTab) openTab(path); else pane.go(path); return }
        const why = Desk.open(path); if (why !== "") say(why, true, false)
    }
    function act(what: string): void {
        const l = folder.chosen()
        switch (what) {
        case "open": if (l.length === 1) open(l[0], Desk.isDir(l[0]), false); else if (l.length > 1 && l.length <= 12) l.forEach(p => open(p, Desk.isDir(p), true)); break
        case "copy": if (l.length) { Desk.copy(l, false); say(l.length === 1 ? "Copied, paste it where you want it" : l.length + " things copied, paste them where you want them", false, false) } break
        case "cut": if (l.length && !folder.isTrash) Desk.copy(l, true); break
        case "paste": {
            const c = Desk.clip()
            if (folder.isTrash || !c.paths?.length) return
            Ops.put(c.paths, folder.path, c.cut); if (c.cut) Desk.forgetCut(); break
        }
        case "trash": if (l.length && !folder.isTrash) Ops.trash(l); break
        case "destroy":
            if (!l.length) return
            if (!folder.isTrash) { say("Things go to the trash first. Delete them there for good", false, false); return }
            ask.show({ title: l.length === 1 ? "Delete “" + folder.get(folder.rowOf(l[0])).name + "” for good?" : "Delete " + l.length + " things for good?", text: "This can't be undone.", icon: "delete_forever", buttons: [{ t: "Keep", f: () => {} }, { t: "Delete for good", bad: true, f: () => Ops.destroy(l) }] }); break
        case "empty": folder.chooseAll(); act("destroy"); break
        case "restore": if (l.length) Ops.restore(l); break
        case "peek": case "facts": if (folder.current >= 0 && l.length) peek.show(folder.get(folder.current)); break
        case "new": {
            if (!folder.writable) return
            let n = "New folder", k = 2; while (folder.rowOf(folder.path + "/" + n) >= 0) n = "New folder " + k++
            pane.naming = true; Ops.newFolder(folder.path, n); break
        }
        }
    }
    function drop(d: var, path: string): void {
        const l = Desk.paths(d.urls).filter(p => Desk.parentOf(p) !== path || path === "trash:")
        if (!l.length) return
        d.accept(Qt.CopyAction)                           // we do the moving ourselves; the other program must not delete anything
        if (path === "trash:") { Ops.trash(l); return }
        const k = Desk.keys()
        Ops.put(l, path, k & Qt.ControlModifier ? false : k & Qt.ShiftModifier ? true : Desk.sameDrive(l[0], path))
    }
    function menu(at: point): void {
        const l = folder.chosen(), one = l.length === 1 ? folder.get(folder.rowOf(l[0])) : null, trash = folder.isTrash
        let m = []
        if (trash) m = l.length ? [{ i: "restore_from_trash", t: "Put back", f: () => act("restore") }, { i: "visibility", t: "Look", k: "Space", f: () => act("peek") }, null, { i: "delete_forever", t: "Delete for good", k: "Del", bad: true, f: () => act("destroy") }]
            : [{ i: "delete_forever", t: "Empty the trash", bad: true, off: folder.count === 0, f: () => act("empty") }]
        else if (l.length) {
            m.push({ i: "open_in_new", t: "Open", k: "Enter", f: () => act("open") })
            if (one?.isDir) m.push({ i: "tab", t: "Open in a new tab", f: () => openTab(one.path) }, { i: "terminal", t: "Terminal here", f: () => Desk.terminal(one.path) })
            else if (one) m.push({ i: "apps", t: "Open with", sub: () => { const a = Desk.apps(one.path); return a.length ? a.map(x => ({ i: x.first ? "star" : "launch", t: x.name, f: () => Desk.openWith(x.id, l, false) })).concat([null, { i: "star", t: "Always open with", sub: () => a.map(x => ({ i: x.first ? "star" : "launch", t: x.name, f: () => { Desk.openWith(x.id, l, true); say(x.name + " opens these from now on", false, false) } })) }]) : [{ i: "block", t: "No program for this was found", off: true }] } })
            if (one) m.push({ i: "visibility", t: "Look", k: "Space", f: () => act("peek") })
            if (one?.kind === "image") m.push({ i: "wallpaper", t: "Set as wallpaper", f: () => Desk.wallpaper(one.path) })
            if (one && folder.query !== "") m.push({ i: "folder_open", t: "Show in its folder", f: () => { const p = one.path; pane.go(Desk.parentOf(p)); folder.chooseWhenThere([p]) } })
            m.push(null, { i: "content_copy", t: "Copy", k: "Ctrl C", f: () => act("copy") }, { i: "content_cut", t: "Cut", k: "Ctrl X", f: () => act("cut") })
            if (one) m.push({ i: "edit", t: "Rename", k: "F2", f: () => pane.rename() }, { i: "link", t: "Copy where it is", f: () => Desk.copyText(one.path) })
            m.push(null, { i: "delete", t: "Move to the trash", k: "Del", bad: true, f: () => act("trash") })
        } else m = [
            { i: "create_new_folder", t: "New folder", k: "Ctrl Shift N", off: !folder.writable, f: () => act("new") }, { i: "content_paste", t: "Paste", k: "Ctrl V", off: !Desk.canPaste || !folder.writable, f: () => act("paste") },
            { i: "select_all", t: "Choose everything", k: "Ctrl A", f: () => folder.chooseAll() }, null, { i: "terminal", t: "Terminal here", f: () => Desk.terminal(folder.path) }, { i: "sort", t: "Sort by", sub: sorts }]
        pop.show(m, at)
    }
    function sorts(): var {
        const s = (t, by) => ({ i: folder.sortBy === by ? "check" : "sort", t: t, f: () => { keep.sortBy = by; keep.backwards = false } })
        return [s("Name", "name"), s("Last changed", "time"), s("Size", "size"), s("Kind", "kind"), null, { i: keep.backwards ? "check" : "swap_vert", t: "The other way round", f: () => keep.backwards = !keep.backwards }]
    }

    component Key: Shortcut { enabled: !ask.shown && !peek.shown && !pop.shown }
    Key { sequence: "Ctrl+T"; onActivated: win.openTab(win.folder.path) }
    Key { sequence: "Ctrl+W"; onActivated: win.closeTab(win.tab) }
    Key { sequence: "Ctrl+Tab"; onActivated: { win.tab = (win.tab + 1) % tabs.count; win.focus() } }
    Key { sequence: "Ctrl+Shift+Tab"; onActivated: { win.tab = (win.tab - 1 + tabs.count) % tabs.count; win.focus() } }
    Key { sequence: "Ctrl+L"; onActivated: win.typing = true }
    Key { sequence: "Ctrl+F"; onActivated: win.searching = true }
    Key { sequence: "Ctrl+H"; onActivated: keep.hidden = !keep.hidden }
    Key { sequence: "Ctrl+Z"; onActivated: Ops.undo() }
    Key { sequence: "Ctrl+Shift+N"; onActivated: win.act("new") }
    Key { sequence: "Ctrl+1"; onActivated: keep.grid = true }
    Key { sequence: "Ctrl+2"; onActivated: keep.grid = false }
    Key { sequences: ["Ctrl++", "Ctrl+="]; onActivated: keep.size = Math.min(208, keep.size + 24) }
    Key { sequence: "Ctrl+-"; onActivated: keep.size = Math.max(64, keep.size - 24) }
    Key { sequence: "F5"; onActivated: win.folder.reload() }
    Key { sequence: "F9"; onActivated: win.sideOpen = !win.sideOpen }

    Connections {
        target: Ops
        function onSaid(text, bad, undo) { win.say(text, bad, undo) }
        function onMade(paths) { if (win.folder && paths.some(p => Desk.parentOf(p) === win.folder.path)) win.folder.chooseWhenThere(paths.filter(p => Desk.parentOf(p) === win.folder.path)) }
        function onAsk(from, to) {
            const f = p => { const x = Desk.isDir(p), d = info(p); return { path: p, isDir: x, kind: d.kind, time: d.time, size: d.size } }
            ask.show({ title: to.slice(to.lastIndexOf("/") + 1) + " is already there", icon: "file_copy", all: true, pair: { a: f(from), b: f(to) }, esc: a => Ops.answer(0, a),
                text: "Replacing puts the one that is there into the trash.", buttons: [{ t: "Skip", f: a => Ops.answer(0, a) }, { t: "Replace", f: a => Ops.answer(2, a) }, { t: "Keep both", main: true, f: a => Ops.answer(1, a) }] })
        }
    }
    function info(p: string): var { return Desk.entry(p) }
    Connections {
        target: Places
        function onSaid(text, bad) { win.say(text, bad, false) }
        function onReady(id, path) { win.pane.go(path) }
        // the drive you are looking at went away
        function onChanged() { if (win.folder && !Desk.isDir(win.folder.path) && !win.folder.path.startsWith(Desk.home)) win.pane.go(Desk.home) }
    }

    Rectangle { anchors.fill: parent; color: Look.glass }

    Side {
        id: side
        x: win.sideOpen ? 10 : -width - 4; y: 10; width: 208; height: parent.height - 20; z: win.width > 720 ? 0 : 60
        Behavior on x { NumberAnimation { duration: Look.ms(200); easing.type: Easing.OutCubic } }
        here: win.folder?.path ?? ""
        onGo: (path, inTab) => { if (inTab) win.openTab(path); else win.pane.go(path); if (win.width <= 720) win.sideOpen = false }
        onMenu: (l, at) => pop.show(l, at)
        onDropped: (d, path) => win.drop(d, path)
        Rectangle { anchors.fill: parent; z: -1; radius: Look.large; visible: win.width <= 720; color: Look.solid }
    }
    onWidthChanged: { if (width <= 720 && wasWide) sideOpen = false; else if (width > 720 && !wasWide) sideOpen = true; wasWide = width > 720 }
    property bool wasWide: true

    Item {
        id: main
        anchors { fill: parent; leftMargin: win.width > 720 && win.sideOpen ? 228 : 10; rightMargin: 10; topMargin: 10; bottomMargin: 10 }
        Behavior on anchors.leftMargin { NumberAnimation { duration: Look.ms(200); easing.type: Easing.OutCubic } }

        // ---- The top row
        Row {
            id: nav
            spacing: 0; height: 40
            Btn { anchors.verticalCenter: parent.verticalCenter; icon: "side_navigation"; tip: "Places  (F9)"; onTapped: win.sideOpen = !win.sideOpen }
            Btn { anchors.verticalCenter: parent.verticalCenter; icon: "arrow_back"; tip: "Back"; enabled: (win.pane?.back.length ?? 0) > 0; onTapped: win.pane.goBack() }
            Btn { anchors.verticalCenter: parent.verticalCenter; icon: "arrow_forward"; tip: "Forward"; enabled: (win.pane?.ahead.length ?? 0) > 0; onTapped: win.pane.goAhead() }
            Btn { anchors.verticalCenter: parent.verticalCenter; icon: "arrow_upward"; tip: "One up  (Backspace)"; enabled: Desk.parentOf(win.folder?.path ?? "/") !== ""; onTapped: win.pane.goUp() }
        }
        Rectangle {
            id: pathBar
            x: nav.width + 6; y: 2; width: tools.x - x - 8; height: 36; radius: Math.min(Look.medium, 18); color: Look.card; clip: true
            MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: win.typing = true }
            ListView {
                id: crumbs
                visible: !win.typing && !win.searching
                anchors { fill: parent; leftMargin: 6; rightMargin: 40 }
                orientation: ListView.Horizontal; interactive: contentWidth > width; boundsBehavior: Flickable.StopAtBounds
                model: Desk.crumbs(win.folder?.path ?? "/"); onCountChanged: Qt.callLater(positionViewAtEnd)
                delegate: Item {
                    id: cr
                    required property var modelData
                    required property int index
                    readonly property bool last: index === crumbs.count - 1
                    width: ct.width + 16 + (last ? 0 : 14); height: 36
                    Rectangle { x: 0; y: 4; width: ct.width + 16; height: 28; radius: Look.small; color: Look.text; opacity: cma.containsMouse || cdrop.containsDrag ? 0.09 : 0 }
                    Txt { id: ct; x: 8; height: parent.height; width: Math.min(implicitWidth, 220); elide: Text.ElideMiddle; text: cr.modelData.name; font.weight: cr.last ? Font.DemiBold : Font.Normal; color: cr.last ? Look.text : Look.subtext }
                    Icon { visible: !cr.last; x: ct.width + 14; height: parent.height; name: "chevron_right"; size: 16; color: Look.faint }
                    MouseArea { id: cma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; acceptedButtons: Qt.LeftButton | Qt.MiddleButton; onClicked: m => { if (m.button === Qt.MiddleButton) win.openTab(cr.modelData.path); else if (cr.last) win.typing = true; else win.pane.go(cr.modelData.path) } }
                    DropArea { id: cdrop; anchors.fill: parent; keys: ["text/uri-list"]; onDropped: d => win.drop(d, cr.modelData.path) }
                }
            }
            Loader {
                active: win.typing; anchors.fill: parent
                sourceComponent: Field {
                    color: "transparent"
                    Component.onCompleted: { text = win.folder.isTrash ? "trash:" : win.folder.path; input.forceActiveFocus(); input.selectAll() }
                    onDone: { const p = Desk.typed(text, win.folder.path); if (Desk.isDir(p)) { win.typing = false; win.pane.go(p); win.focus() } else if (Desk.isDir(Desk.parentOf(p)) && Desk.entry(p).there) { win.typing = false; win.pane.go(Desk.parentOf(p)); win.folder.chooseWhenThere([p]) } else win.say("There is no folder called " + text, true, false) }
                    onGaveUp: { win.typing = false; win.focus() }
                    input.onActiveFocusChanged: if (!input.activeFocus) win.typing = false
                    input.onTextEdited: hints.model = Desk.complete(text, win.folder.path)
                    input.Keys.onTabPressed: { const h = Desk.complete(text, win.folder.path); if (h.length) { text = h[0] + "/"; hints.model = Desk.complete(text, win.folder.path) } }
                    Component.onDestruction: hints.model = []
                }
            }
            Loader {
                active: win.searching; anchors.fill: parent
                sourceComponent: Field {
                    color: "transparent"; icon: "search"; ghost: "Search here and in the folders below"
                    Component.onCompleted: { text = win.folder.query; input.forceActiveFocus() }
                    onTextChanged: win.folder.query = text
                    onDone: { if (win.folder.count > 0) win.folder.choose(0, "one"); win.focus() }
                    onGaveUp: { win.folder.query = ""; win.searching = false; win.focus() }
                }
            }
            Btn { anchors { right: parent.right; rightMargin: 2; verticalCenter: parent.verticalCenter } size: 32; iconSize: 18; icon: win.searching ? "close" : "search"; onTapped: { if (win.searching) { win.folder.query = ""; win.searching = false; win.focus() } else { win.typing = false; win.searching = true } } }
        }
        Row {
            id: tools
            anchors.right: parent.right; height: 40
            Btn { anchors.verticalCenter: parent.verticalCenter; icon: keep.grid ? "view_list" : "grid_view"; tip: keep.grid ? "As a list" : "As a grid"; onTapped: keep.grid = !keep.grid }
            Btn {
                id: more
                anchors.verticalCenter: parent.verticalCenter; icon: "more_horiz"
                onTapped: pop.show([
                    { i: "create_new_folder", t: "New folder", k: "Ctrl Shift N", off: !win.folder.writable, f: () => win.act("new") }, { i: "tab", t: "New tab", k: "Ctrl T", f: () => win.openTab(win.folder.path) }, null,
                    { i: "undo", t: Ops.undoTitle === "" ? "Undo" : "Undo " + Ops.undoTitle, k: "Ctrl Z", off: Ops.undoTitle === "", f: () => Ops.undo() }, { i: "content_paste", t: "Paste", k: "Ctrl V", off: !Desk.canPaste || !win.folder.writable, f: () => win.act("paste") }, null,
                    { i: "sort", t: "Sort by", sub: win.sorts }, { i: keep.hidden ? "check" : "visibility_off", t: "Hidden files", k: "Ctrl H", f: () => keep.hidden = !keep.hidden },
                    { i: "zoom_in", t: "Larger", k: "Ctrl +", off: !keep.grid || keep.size >= 208, f: () => keep.size = Math.min(208, keep.size + 24) }, { i: "zoom_out", t: "Smaller", k: "Ctrl −", off: !keep.grid || keep.size <= 64, f: () => keep.size = Math.max(64, keep.size - 24) }],
                    more.mapToItem(null, more.width - 230, more.height + 6))
            }
        }

        // ---- Tabs, once there are two
        Row {
            id: strip
            y: 46; width: parent.width; height: tabs.count > 1 ? 36 : 0; spacing: 4; clip: true
            Behavior on height { NumberAnimation { duration: Look.ms(140); easing.type: Easing.OutCubic } }
            Repeater {
                model: tabs
                delegate: Rectangle {
                    id: tb
                    required property int index
                    readonly property bool on: index === win.tab
                    width: Math.min(190, (strip.width - 40) / tabs.count - 4); height: 32; radius: Look.small; color: on ? Look.cardHigh : tma.containsMouse ? Look.card : "transparent"
                    Txt { x: 12; width: parent.width - 42; height: parent.height; elide: Text.ElideRight; text: Desk.crumbs(panes.itemAt(tb.index)?.folder.path ?? "/").slice(-1)[0]?.name ?? ""; font.weight: tb.on ? Font.DemiBold : Font.Normal; color: tb.on ? Look.text : Look.subtext }
                    MouseArea { id: tma; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.MiddleButton; onClicked: m => { if (m.button === Qt.MiddleButton) win.closeTab(tb.index); else { win.tab = tb.index; win.focus() } } }
                    Btn { anchors { right: parent.right; rightMargin: 3; verticalCenter: parent.verticalCenter } size: 26; iconSize: 15; icon: "close"; onTapped: win.closeTab(tb.index) }
                    DropArea { anchors.fill: parent; keys: ["text/uri-list"]; onEntered: hop.start(); onExited: hop.stop(); onDropped: d => win.drop(d, panes.itemAt(tb.index).folder.path); Timer { id: hop; interval: 600; onTriggered: win.tab = tb.index } }
                }
            }
            Btn { size: 32; iconSize: 18; icon: "add"; onTapped: win.openTab(win.folder.path) }
        }

        Item {
            anchors { left: parent.left; right: parent.right; top: strip.bottom; topMargin: tabs.count > 1 ? 4 : 0; bottom: parent.bottom }
            Repeater {
                id: panes
                model: tabs
                onItemAdded: Qt.callLater(win.focus)
                delegate: Pane {
                    required property int index
                    required property string at
                    required property string pick
                    anchors.fill: parent; start: at; first: pick
                    visible: index === win.tab; enabled: visible
                    grid: keep.grid; size: keep.size; oneClick: Look.option("oneClick", false) === true
                    folder.hidden: keep.hidden; folder.sortBy: keep.sortBy; folder.backwards: keep.backwards
                    onMenu: p => win.menu(p); onOpen: (p, d, t) => win.open(p, d, t); onAct: w => win.act(w); onDropped: (d, p) => win.drop(d, p)
                    folder.onPathChanged: { win.searching = false; if (!folder.isTrash) keep.last = folder.path }
                }
            }
        }

        // ---- What is going on, at the bottom
        Rectangle {
            id: job
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 }
            property bool shown: false
            Timer { interval: 250; running: Ops.busy; onTriggered: job.shown = true }             // short ones don't flash up
            Connections { target: Ops; function onChanged() { if (!Ops.busy) job.shown = false } }
            visible: opacity > 0; opacity: shown ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Look.ms(130) } }
            width: Math.min(parent.width - 20, 440); height: 54; radius: 27; color: Look.solid; border.width: 1; border.color: Look.cardHigh
            Txt { x: 22; y: 8; width: parent.width - 150; elide: Text.ElideMiddle; text: Ops.title + (Ops.waiting > 0 ? "  (" + Ops.waiting + " waiting)" : ""); font.weight: Font.DemiBold }
            Txt { anchors { right: parent.right; rightMargin: 56 } y: 8; text: Ops.total > 0 ? Desk.bytes(Ops.done) + " of " + Desk.bytes(Ops.total) : ""; font.pixelSize: Look.px(12); color: Look.subtext }
            Rectangle { x: 22; y: 34; width: parent.width - 78; height: 6; radius: 3; color: Look.cardHigh; Rectangle { width: parent.width * Ops.progress; height: 6; radius: 3; color: Look.accent; Behavior on width { NumberAnimation { duration: 110 } } } }
            Btn { anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } icon: "close"; onTapped: Ops.cancel() }
        }
        Rectangle {
            id: note
            property string text
            property bool bad
            property bool undo
            property bool shown: false
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: job.shown ? 70 : 8 }
            visible: opacity > 0; opacity: shown ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Look.ms(130) } }
            width: Math.min(parent.width - 20, nt.implicitWidth + 58 + (undo ? 76 : 0)); height: 42; radius: 21; color: Look.solid; border.width: 1; border.color: Look.cardHigh
            Icon { x: 14; anchors.verticalCenter: parent.verticalCenter; name: note.bad ? "error" : "check_circle"; size: 20; fill: 1; color: note.bad ? Look.danger : Look.success }
            Txt { id: nt; x: 42; height: parent.height; width: parent.width - 58 - (note.undo ? 76 : 0); elide: Text.ElideRight; text: note.text }
            Btn { visible: note.undo; anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter } size: 32; label: "Undo"; onTapped: { note.shown = false; Ops.undo() } }
            HoverHandler { id: nh; onHoveredChanged: if (!hovered) noteOff.restart() }
            Timer { id: noteOff; interval: note.bad ? 7000 : 4500; onTriggered: if (!nh.hovered) note.shown = false }
        }
        Txt {
            anchors { right: parent.right; bottom: parent.bottom; rightMargin: 14; bottomMargin: 6 }
            visible: !job.visible && !note.visible && !!win.folder
            text: !win.folder ? "" : win.folder.chosenCount > 0 ? win.folder.chosenCount + " chosen" + (win.folder.chosenSize > 0 ? ", " + Desk.bytes(win.folder.chosenSize) : "") : win.folder.busy && win.folder.query !== "" ? "Searching…" : win.folder.count === 0 ? "" : (win.folder.more ? "more than " : "") + win.folder.count + (win.folder.count === 1 ? " thing" : " things")
            font.pixelSize: Look.px(12); color: Look.subtext
            Rectangle { z: -1; anchors { fill: parent; margins: -7; leftMargin: -12; rightMargin: -12 } radius: height / 2; color: Look.solid; visible: parent.text !== ""; opacity: 0.9 }
        }
        // what a half-typed path could become
        Rectangle {
            visible: hints.count > 0 && win.typing; x: pathBar.x; y: 42; width: Math.min(420, pathBar.width); height: hints.count * 32 + 10; radius: Look.medium; color: Look.solid; border.width: 1; border.color: Look.cardHigh; z: 40
            Column { x: 5; y: 5; width: parent.width - 10; Repeater { id: hints; model: []; delegate: Item { required property string modelData; width: parent.width; height: 32; Rectangle { anchors.fill: parent; radius: Look.small; color: Look.text; opacity: hm.containsMouse ? 0.08 : 0 } Txt { x: 10; height: 32; width: parent.width - 20; elide: Text.ElideLeft; text: modelData } MouseArea { id: hm; anchors.fill: parent; hoverEnabled: true; onPressed: { const p = Desk.typed(modelData, win.folder.path); win.typing = false; win.pane.go(p); win.focus() } } } } }
        }
    }

    Peek {
        id: peek
        onStep: by => { const n = win.folder.current + by; if (n >= 0 && n < win.folder.count) { win.folder.choose(n, "one"); win.pane.show(n); show(win.folder.get(n)) } }
        onOpen: { close(); if (!win.folder.isTrash) win.open(it.path, it.isDir, false) }
        onClosed: win.focus()
    }
    Ask { id: ask; onClosed: win.focus() }
    Pop { id: pop; onClosed: win.focus() }
}
