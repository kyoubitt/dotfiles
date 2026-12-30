import QtQuick
import Quickshell.Widgets
import qs.modules.music.system
import qs.modules.music.orbit
import qs.modules.music

// "Edit details" for a playlist of yours, like Spotify's: the cover (click it to choose a picture), the name and the
// description. Opens over the page (MusicStore.editList), closes on Esc, a click outside or the ×.
Item {
    id: root
    anchors.fill: parent
    readonly property var pl: MusicStore.editList
    readonly property real dpr: Screen.devicePixelRatio
    property string newCover: ""          // a picture you picked (file:///...), shown at once
    property string b64: ""               // the same picture as Spotify wants it
    property bool busy: false
    property string origDesc: ""

    function plain(t: string): string {
        return String(t ?? "").replace(/<[^>]+>/g, "").replace(/&#x27;|&#39;/g, "'").replace(/&quot;/g, "\"").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&#x2F;/g, "/")
    }
    onPlChanged: {
        if (!pl) return
        nameIn.text = pl.name ?? ""
        root.origDesc = root.plain(pl.description ?? "")
        descIn.text = root.origDesc
        root.newCover = ""; root.b64 = ""; root.busy = false
        nameIn.forceActiveFocus(); nameIn.selectAll()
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
        const name = nameIn.text.trim()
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
                else failed = (st === 401 || st === 403) ? "Covers need one more Spotify permission: sign out and back in once (your profile, top right)" : "Couldn't upload the cover"
                finish()
            })
        }
        if (pending === 0) { MusicStore.editList = null; return }
        root.busy = true
    }

    visible: opacity > 0.01
    opacity: pl !== null ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutQuad } }

    Rectangle { anchors.fill: parent; color: "#73000000" }
    Hit { anchors.fill: parent; pointer: false; onTapped: root.close() }

    Rectangle {
        id: card
        anchors.centerIn: parent; anchors.verticalCenterOffset: root.pl !== null ? 0 : 12
        Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        scale: root.pl !== null ? 1 : 0.97
        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        width: 540; height: 344; radius: 12
        color: "#F7232327"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.10)
        Hit { anchors.fill: parent; pointer: false }
        Keys.onEscapePressed: root.close()

        EText { x: 24; y: 18; height: 32; text: "Edit details"; font.pixelSize: 22; font.weight: Font.Bold }
        Item { anchors { right: parent.right; rightMargin: 14 } y: 16; width: 36; height: 36
            Rectangle { anchors.fill: parent; radius: 18; color: xh.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent" }
            OrbitIcon { anchors.centerIn: parent; name: "close"; size: 22; color: Qt.rgba(1, 1, 1, 0.8) }
            Hit { id: xh; anchors.fill: parent; onTapped: root.close() } }

        // ---- the cover: hover shows "Choose photo", click picks one
        Item {
            id: coverBox
            x: 24; y: 68; width: 188; height: 188
            ClippingRectangle {
                anchors.fill: parent; radius: 6; color: Qt.rgba(1, 1, 1, 0.08)
                Image {
                    anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: true; cache: false
                    source: root.newCover.length > 0 ? root.newCover : CoverCache.src(MusicStore.artOf(root.pl, true))
                    sourceSize: Qt.size(Math.ceil(188 * root.dpr), Math.ceil(188 * root.dpr))
                }
            }
            OrbitIcon { visible: root.newCover.length === 0 && MusicStore.artOf(root.pl, true).length === 0 && !ch.hovered; anchors.centerIn: parent; name: "music_note"; size: 56; color: Qt.rgba(1, 1, 1, 0.5) }
            Rectangle {
                anchors.fill: parent; radius: 6; color: "#A6000000"
                opacity: ch.hovered ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 100 } }
                Column { anchors.centerIn: parent; spacing: 6
                    OrbitIcon { anchors.horizontalCenter: parent.horizontalCenter; name: "edit"; size: 40; color: "#FFFFFF" }
                    EText { anchors.horizontalCenter: parent.horizontalCenter; text: "Choose photo"; font.pixelSize: 14; font.weight: Font.Medium } }
            }
            Hit { id: ch; anchors.fill: parent; onTapped: root.choose() }
        }

        // ---- name and description
        component Field: Rectangle {
            property bool focused: false
            radius: 6; color: Qt.rgba(1, 1, 1, 0.08)
            border.width: focused ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.5)
        }
        Field {
            id: nameBox
            x: 228; y: 68; width: parent.width - 228 - 24; height: 44; focused: nameIn.activeFocus
            TextInput {
                id: nameIn
                x: 12; width: parent.width - 24; anchors.verticalCenter: parent.verticalCenter
                color: "#FFFFFF"; font.family: "Inter"; font.pixelSize: 14; font.weight: Font.Medium; clip: true; selectByMouse: true
                selectionColor: Qt.rgba(1, 1, 1, 0.3); maximumLength: 100
                Keys.onEscapePressed: root.close()
                Keys.onReturnPressed: root.save()
                KeyNavigation.tab: descIn
            }
            EText { x: 12; height: parent.height; visible: nameIn.text.length === 0; text: "Add a name"; font.pixelSize: 14; color: Qt.rgba(1, 1, 1, 0.4) }
            TapHandler { onTapped: nameIn.forceActiveFocus() }
        }
        Field {
            x: 228; y: 120; width: nameBox.width; height: 136; focused: descIn.activeFocus
            Flickable {
                id: descFlick
                x: 12; y: 10; width: parent.width - 24; height: parent.height - 20
                contentHeight: descIn.contentHeight; clip: true; boundsBehavior: Flickable.StopAtBounds
                TextEdit {
                    id: descIn
                    width: descFlick.width; wrapMode: TextEdit.Wrap
                    color: "#FFFFFF"; font.family: "Inter"; font.pixelSize: 13; selectByMouse: true; selectionColor: Qt.rgba(1, 1, 1, 0.3)
                    Keys.onEscapePressed: root.close()
                    onCursorRectangleChanged: { if (cursorRectangle.y + cursorRectangle.height > descFlick.contentY + descFlick.height) descFlick.contentY = cursorRectangle.y + cursorRectangle.height - descFlick.height }
                }
            }
            EText { x: 12; y: 10; height: 20; visible: descIn.text.length === 0; text: "Add an optional description"; font.pixelSize: 13; color: Qt.rgba(1, 1, 1, 0.4) }
            TapHandler { onTapped: descIn.forceActiveFocus() }
        }

        // ---- save
        Rectangle {
            anchors { right: parent.right; rightMargin: 24; bottom: parent.bottom; bottomMargin: 24 }
            width: saveText.implicitWidth + 44; height: 44; radius: 22
            color: "#FFFFFF"; opacity: root.busy ? 0.6 : 1
            scale: sh.pressed ? 0.96 : (sh.hovered ? 1.03 : 1)
            Behavior on scale { NumberAnimation { duration: 80 } }
            EText { id: saveText; anchors.centerIn: parent; text: root.busy ? "Saving…" : "Save"; color: "#000000"; font.pixelSize: 14; font.weight: Font.Bold }
            Hit { id: sh; anchors.fill: parent; onTapped: root.save() }
        }
        EText { x: 24; anchors { bottom: parent.bottom; bottomMargin: 34 } width: parent.width - 24 - 140; height: 16
            text: "Covers are sent to Spotify as a square JPEG."; font.pixelSize: 11; color: Qt.rgba(1, 1, 1, 0.45) }
    }
}
