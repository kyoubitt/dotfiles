import QtQuick
import qs.modules.music.system
import Quickshell
import Quickshell.Widgets
import qs.modules.common
import qs.modules.music.orbit
import qs.modules.music

// You: your Spotify picture and name, what Spotify lets an app show, the way to edit it (Spotify only allows that on
// its own site), your devices, and sign out.
Flickable {
    id: root
    property var devices: []
    contentHeight: col.implicitHeight + 70
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    Component.onCompleted: MusicApi.devices(d => { if (root) root.devices = d })

    Column {
        id: col
        x: 34; y: 26; width: root.width - 68; spacing: 18
        // small window / side panel open: smaller picture, buttons wrap, player cards stack
        readonly property bool narrow: width < 640
        readonly property real pic: narrow ? 120 : 170
        Row {
            spacing: col.narrow ? 20 : 26
            ClippingRectangle {
                width: col.pic; height: col.pic; radius: col.pic / 2; color: MusicStore.accent
                Image { anchors.fill: parent; source: CoverCache.src((MusicStore.me?.images ?? [])[0]?.url ?? ""); sourceSize: Qt.size(340, 340); fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: true; mipmap: true; smooth: true; visible: status === Image.Ready }
                EText { anchors.centerIn: parent; visible: !(MusicStore.me?.images ?? []).length; text: (MusicStore.name || "?").charAt(0).toUpperCase(); font.pixelSize: 64; font.weight: Font.Bold; color: MusicStore.onAccent }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter; spacing: 6
                width: col.width - col.pic - (col.narrow ? 20 : 26)
                EText { text: "Profile"; font.pixelSize: 12; font.weight: Font.DemiBold; color: OrbitStyle.subtext }
                EText { text: MusicStore.name; font.pixelSize: col.narrow ? 32 : 40; font.weight: Font.Bold; width: parent.width; elide: Text.ElideRight }
                EText { color: OrbitStyle.subtext
                    text: MusicStore.lists.length + " playlists" + ((MusicStore.me?.followers?.total ?? -1) >= 0 ? "  ·  " + MusicStore.me.followers.total + " followers" : "") }
                Flow {
                    width: parent.width; spacing: 10; topPadding: 8
                    Pill { text: "Edit profile"; icon: "edit"; onTapped: Quickshell.execDetached(["xdg-open", "https://www.spotify.com/account/profile/"]) }
                    Pill { text: "Account"; icon: "manage_accounts"; filled: false; onTapped: Quickshell.execDetached(["xdg-open", "https://www.spotify.com/account/overview/"]) }
                    Pill { text: "Sign out"; icon: "logout"; filled: false; onTapped: MusicApi.signOut() }
                }
            }
        }
        EText { text: "Player"; font.pixelSize: 21; font.weight: Font.DemiBold; topPadding: 10 }
        Flow {
            width: col.width; spacing: 12
            Repeater {
                model: [{ v: "app", t: "Spotify app", s: "Controls the Spotify app you already run", i: "desktop_windows" },
                        { v: "soloist", t: "Orbit player", s: !SoloistPlayer.installed ? "Needs Spotify's Soloist (see the README)" : (SoloistPlayer.loggedIn ? "Plays on its own: the Spotify app can stay closed" : "Pick \"Orbit\" once in the Spotify app's device list"), i: "bolt" }]
                delegate: Rectangle {
                    id: en
                    required property var modelData
                    readonly property bool on: EchoPlayer.engine === modelData.v
                    width: col.narrow ? col.width : Math.floor((col.width - 12) / 2); height: Math.max(92, enCol.implicitHeight + 32); radius: 30
                    color: on ? Qt.rgba(MusicStore.accent.r, MusicStore.accent.g, MusicStore.accent.b, 0.22) : (enHov.hovered ? OrbitStyle.plateHover : OrbitStyle.plate)
                    border.width: 1; border.color: on ? MusicStore.accent : OrbitStyle.border
                    Behavior on color { ColorAnimation { duration: 90 } }
                    Cookie { x: 18; anchors.verticalCenter: parent.verticalCenter; width: 48; height: 48; color: en.on ? MusicStore.accent : Qt.rgba(1, 1, 1, 0.1); lobes: 8; amp: 0.07 }
                    OrbitIcon { x: 31; anchors.verticalCenter: parent.verticalCenter; name: en.modelData.i; size: 22; color: en.on ? MusicStore.onAccent : OrbitStyle.text }
                    Column { id: enCol; x: 84; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 104; spacing: 3
                        EText { text: en.modelData.t; font.weight: Font.DemiBold }
                        EText { width: parent.width; wrapMode: Text.Wrap; text: en.modelData.s; font.pixelSize: 12; color: OrbitStyle.subtext } }
                    HoverHandler { id: enHov }
                    TapHandler { onTapped: { Config.setNestedValue("music.engine", en.modelData.v); if (en.modelData.v === "soloist") SoloistPlayer.start(); else SoloistPlayer.stop(); EchoPlayer.stop() } }
                }
            }
        }
        EText { visible: EchoPlayer.engine === "soloist" && SoloistPlayer.note.length > 0; text: SoloistPlayer.note; color: OrbitStyle.danger; font.pixelSize: 12 }
        EText { visible: EchoPlayer.note.length > 0; text: EchoPlayer.note; color: OrbitStyle.danger; font.pixelSize: 12 }
        EText { text: "Play on"; font.pixelSize: 21; font.weight: Font.DemiBold; topPadding: 10 }
        EText { visible: root.devices.length === 0; text: "No Spotify device is awake. Open Spotify on a device, or start the Orbit player."; color: OrbitStyle.subtext }
        Flow {
            width: parent.width; spacing: 10
            Repeater {
                model: root.devices
                delegate: Rectangle {
                    id: dv
                    required property var modelData
                    width: 260; height: 76; radius: 30
                    color: modelData.is_active ? Qt.rgba(MusicStore.accent.r, MusicStore.accent.g, MusicStore.accent.b, 0.22) : (dvHov.hovered ? OrbitStyle.plateHover : OrbitStyle.plate)
                    border.width: 1; border.color: modelData.is_active ? MusicStore.accent : OrbitStyle.border
                    Behavior on color { ColorAnimation { duration: 90 } }
                    OrbitIcon { x: 20; anchors.verticalCenter: parent.verticalCenter; size: 28; color: dv.modelData.is_active ? MusicStore.accent : OrbitStyle.subtext
                        name: dv.modelData.type === "Smartphone" ? "smartphone" : (dv.modelData.type === "Speaker" ? "speaker" : "computer") }
                    Column { x: 64; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 80
                        EText { width: parent.width; elide: Text.ElideRight; text: dv.modelData.name; font.weight: Font.DemiBold }
                        EText { text: dv.modelData.is_active ? "Playing here" : dv.modelData.type; font.pixelSize: 12; color: OrbitStyle.subtext } }
                    HoverHandler { id: dvHov }
                    TapHandler { onTapped: { MusicApi.transfer(dv.modelData.id); MusicStore.tell("Playing on " + dv.modelData.name); MusicApi.devices(d => { if (root) root.devices = d }) } }
                }
            }
        }
        // ---- Discord status
        EText { text: "Discord status"; font.pixelSize: 21; font.weight: Font.DemiBold; topPadding: 10 }
        EText { width: parent.width; wrapMode: Text.Wrap; color: OrbitStyle.subtext; font.pixelSize: 13
            text: Discord.clientId.length === 0
                ? "Show what you're listening to on your Discord profile. Make a free app at discord.com/developers/applications (call it Orbit: that's the name Discord shows), copy its Application ID and paste it here."
                : (Discord.connected ? "On: Discord shows the song while music plays." : "Waiting for Discord: it connects when the Discord app is open.") }
        Row {
            spacing: 10
            Rectangle {
                width: 300; height: 40; radius: 8; color: Qt.rgba(1, 1, 1, 0.08); border.width: dId.activeFocus ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.5)
                TextInput {
                    id: dId
                    x: 12; width: parent.width - 24; anchors.verticalCenter: parent.verticalCenter
                    color: "#FFFFFF"; font.family: "Inter"; font.pixelSize: 13; clip: true; selectByMouse: true
                    text: Discord.clientId
                    validator: RegularExpressionValidator { regularExpression: /[0-9]{0,24}/ }
                    onEditingFinished: Discord.setClientId(text)
                }
                EText { x: 12; height: 40; visible: dId.text.length === 0; text: "Application ID"; font.pixelSize: 13; color: Qt.rgba(1, 1, 1, 0.4) }
            }
            Rectangle {
                visible: Discord.clientId.length > 0; anchors.verticalCenter: parent.verticalCenter
                width: 10; height: 10; radius: 5; color: Discord.connected ? "#1ED760" : "#FFB347"
            }
            EText { visible: Discord.clientId.length > 0; anchors.verticalCenter: parent.verticalCenter; text: "Turn off"; font.pixelSize: 13; font.underline: offH.hovered; color: Qt.rgba(1, 1, 1, 0.7)
                Hit { id: offH; anchors.fill: parent; onTapped: { Discord.setClientId(""); dId.text = "" } } }
        }

        EText { text: "Trash bin"; font.pixelSize: 21; font.weight: Font.DemiBold; topPadding: 10 }
        EText { text: MusicStore.trash.length === 0 ? "Songs you throw away are skipped and listed here." : MusicStore.trash.length + " songs are skipped." ; color: OrbitStyle.subtext }
        Pill { visible: MusicStore.trash.length > 0; text: "Bring them all back"; filled: false; onTapped: { MusicStore.clearTrash() } }
    }
}
