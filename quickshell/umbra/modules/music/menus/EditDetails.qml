import QtQuick
import qs.modules.music.system
import qs.modules.music

// The cover, name and description of a playlist of yours.
Sheet {
    id: root
    readonly property var pl: MusicStore.editList
    shown: pl !== null
    onClosed: root.close()
    box.width: 560; box.height: 316
    property string newCover: ""          // a picture you picked (file:///...), shown at once
    property string b64: ""               // the same picture as Spotify wants it
    property bool busy: false
    property string origDesc: ""

    function plain(t: string): string {
        return String(t ?? "").replace(/<[^>]+>/g, "").replace(/&#x27;|&#39;/g, "'").replace(/&quot;/g, "\"").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&#x2F;/g, "/")
    }
    onPlChanged: {
        if (!pl) return
        nameBox.text = pl.name ?? ""
        root.origDesc = root.plain(pl.description ?? "")
        descIn.text = root.origDesc
        root.newCover = ""; root.b64 = ""; root.busy = false
        nameBox.input.forceActiveFocus(); nameBox.input.selectAll()
    }
    function close(): void { if (!root.busy) MusicStore.editList = null }
    function choose(): void {
        CoverTools.pick(p => CoverTools.jpegBase64(p, b => {
            if (b.length === 0) { MusicStore.tell("Couldn't read that picture"); return }
            root.newCover = "file://" + p.split("/").map(encodeURIComponent).join("/")
            root.b64 = b
        }))
    }
    function save(): void {
        if (!pl || root.busy) return
        const id = pl.id
        const name = nameBox.text.trim()
        const desc = descIn.text.trim()
        if (name.length === 0) { MusicStore.tell("Give it a name"); return }
        const fields = {}
        if (name !== (pl.name ?? "")) fields.name = name
        if (desc !== root.origDesc) fields.description = desc
        let pending = 0, failed = ""
        const finish = () => {
            if (--pending > 0) return
            root.busy = false
            if (failed.length > 0) MusicStore.tell(failed)
            else { MusicStore.tell("Saved"); MusicStore.editList = null }
        }
        if (Object.keys(fields).length > 0) {
            pending++
            MusicApi.editPlaylist(id, fields, ok => { if (ok) MusicStore.playlistEdited(id, fields); else failed = "Couldn't save the details"; finish() })
        }
        if (root.b64.length > 0) {
            pending++
            const local = root.newCover
            MusicApi.uploadCover(id, root.b64, (ok, st) => {
                if (ok) MusicStore.setCoverOverride(id, local)
                else failed = (st === 401 || st === 403) ? "Covers need one more Spotify permission: sign out and back in once in Settings > Account" : "Couldn't upload the cover"
                finish()
            })
        }
        if (pending === 0) { MusicStore.editList = null; return }
        root.busy = true
    }


    Label { x: 24; y: 16; height: 32; size: 20; text: "Edit details" }
    IconButton { x: parent.width - 52; y: 12; icon: "close"; tip: "Close"; onTapped: root.close() }
    Cover {
        x: 24; y: 64; size: 172; fresh: root.newCover !== ""; url: root.newCover !== "" ? root.newCover : MusicStore.artOf(root.pl, true)
        Rectangle { visible: ch.hovered; anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.6); Label { anchors.fill: parent; horizontalAlignment: Text.AlignHCenter; text: "Choose a picture"; color: "#ffffff" } }
        Hit { id: ch; anchors.fill: parent; onTapped: root.choose() }
    }
    Field { id: nameBox; x: 212; y: 64; width: parent.width - 236; height: 40; hint: "Name"; input.maximumLength: 100; input.onAccepted: root.save(); input.KeyNavigation.tab: descIn; onEscaped: root.close() }
    Rectangle {
        x: 212; y: 112; width: nameBox.width; height: 124; radius: OrbitStyle.radius; color: descIn.activeFocus ? OrbitStyle.picked : OrbitStyle.hover
        TapHandler { onTapped: descIn.forceActiveFocus() }
        Flickable {
            id: descFlick
            x: 12; y: 10; width: parent.width - 24; height: parent.height - 20; contentHeight: descIn.contentHeight; clip: true; boundsBehavior: Flickable.StopAtBounds
            TextEdit {
                id: descIn
                width: descFlick.width; wrapMode: TextEdit.Wrap; color: OrbitStyle.text; selectionColor: OrbitStyle.button; selectedTextColor: OrbitStyle.ink
                font.family: "Inter"; font.pixelSize: 16; font.weight: 500; font.hintingPreference: Font.PreferNoHinting; selectByMouse: true
                Keys.onEscapePressed: root.close()
                KeyNavigation.tab: nameBox.input; KeyNavigation.priority: KeyNavigation.BeforeItem
                onCursorRectangleChanged: { if (cursorRectangle.y + cursorRectangle.height > descFlick.contentY + descFlick.height) descFlick.contentY = cursorRectangle.y + cursorRectangle.height - descFlick.height; else if (cursorRectangle.y < descFlick.contentY) descFlick.contentY = cursorRectangle.y }
            }
        }
        Label { visible: descIn.text === ""; x: 12; y: 8; height: 24; text: "Description"; color: OrbitStyle.faint }
    }
    Row { anchors { right: parent.right; rightMargin: 24; bottom: parent.bottom; bottomMargin: 20 } spacing: 8
        PushButton { text: "Cancel"; onTapped: root.close() }
        PushButton { main: true; busy: root.busy; text: root.busy ? "Saving" : "Save"; onTapped: root.save() } }
}
