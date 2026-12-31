import QtQuick
import Quickshell
import qs
import qs.modules.common
import qs.modules.bars
import qs.modules.music
import qs.modules.music.system

// Everything you can set in Orbit, on one page you scroll. The sections stand at the left edge (on half a screen: a line
// on top): a click glides to one, and the one you are looking at is lit.
Item {
    id: root
    readonly property var sections: [
        { v: "account", l: "Account", i: "person" }, { v: "playback", l: "Playback", i: "play_arrow" }, { v: "look", l: "Look", i: "visibility" },
        { v: "library", l: "Library", i: "library_music" }, { v: "shortcuts", l: "Shortcuts", i: "bolt" }]
    property string at: sections.some(s => s.v === MusicStore.settingsAt) ? MusicStore.settingsAt : "account"
    readonly property Flickable flick: body
    readonly property bool slim: width < 1000
    function key(k: string): bool {
        if (k !== "down" && k !== "up") return false
        const n = root.sections[root.sections.findIndex(s => s.v === root.at) + (k === "down" ? 1 : -1)]
        if (n) root.go(n.v, true)
        return true
    }
    function yOf(v: string): real { for (let i = 0; i < parts.count; i++) { const it = parts.itemAt(i); if (it && it.modelData.v === v) return Math.max(0, Math.min(all.y + it.y - (i === 0 ? all.y : 12), body.contentHeight - body.height)) } return 0 }
    function go(v: string, glides: bool): void {
        root.at = v; MusicStore.settingsAt = v
        glide.stop()
        if (glides) { glide.to = root.yOf(v); glide.start() } else body.contentY = root.yOf(v)
    }
    // scrolled by hand: the section at the top of the view is the lit one, the last one at the very end
    function look(): void {
        if (glide.running || !body.moved) return
        let v = root.sections[0].v
        for (let i = 0; i < parts.count; i++) { const it = parts.itemAt(i); if (it && all.y + it.y < body.contentY + body.height * 0.3) v = it.modelData.v }
        if (body.contentY >= body.contentHeight - body.height - 2) v = root.sections[root.sections.length - 1].v
        root.at = v; MusicStore.settingsAt = v
    }
    function caps(s: string): string { return s.replace(/(^|\s)\S/g, c => c.toUpperCase()) }       // (the list keeps them in small letters)
    function open(url: string): void { Quickshell.execDetached(["xdg-open", url]) }
    property var devices: []
    Component.onCompleted: MusicApi.devices(d => { if (root) root.devices = d ?? [] })

    // ---- one setting: a name, a line about it, and its control at the end (or under it, when it is a wide one)
    component Setting: Item {
        id: st
        property string name
        property string about: ""
        property string icon: ""
        property bool choice: false                  // one of a few: the picked one has a fill and a tick
        property bool on: false
        property bool under: false
        default property alias control: end.data
        signal tapped()
        width: parent?.width ?? 0; height: Math.max(68, words.height + 20 + (under ? end.height + 8 : 0))
        Rectangle { x: -12; width: parent.width + 24; height: parent.height; radius: 8; visible: st.choice; color: st.on ? OrbitStyle.press : sh.hovered ? OrbitStyle.hover : "transparent" }
        OrbitIcon { visible: st.icon !== ""; anchors.verticalCenter: parent.verticalCenter; name: st.icon; size: 24; color: st.on ? OrbitStyle.text : OrbitStyle.sub }
        Column { id: words; x: st.icon !== "" ? 44 : 0; y: st.under ? 10 : Math.round((parent.height - height) / 2); width: parent.width - x - (st.under ? 0 : st.choice ? 40 : end.width + 24)
            Label { width: parent.width; height: 24; text: st.name }
            Label { visible: st.about !== ""; width: parent.width; height: Math.max(22, implicitHeight); size: 14; wrapMode: Text.Wrap; elide: Text.ElideNone; text: st.about; color: OrbitStyle.sub } }
        Row { id: end; spacing: 8; x: st.under ? -14 : parent.width - width; y: st.under ? words.y + words.height + 8 : Math.round((parent.height - height) / 2) }
        OrbitIcon { visible: st.choice && st.on; anchors { right: parent.right; verticalCenter: parent.verticalCenter } name: "check"; size: 24; color: OrbitStyle.accent }
        Hit { id: sh; anchors.fill: parent; enabled: st.choice; visible: st.choice; onTapped: st.tapped() }
    }
    component Group: Label { height: 52; topPadding: 8; size: 20 }
    // two columns side by side, or one under the other
    component Two: Item {
        id: two
        default property alias parts: both.data
        readonly property bool beside: width >= 960
        readonly property real colW: beside ? Math.floor((width - 72) / 2) : width
        width: parent?.width ?? 0; height: both.height
        Flow { id: both; width: parent.width; spacing: two.beside ? 72 : 0 }
    }

    Column {
        id: nav
        visible: !root.slim; x: 24; y: 16; width: 220; spacing: 4
        Repeater { model: root.sections
            delegate: Item { id: s; required property var modelData; readonly property bool on: root.at === modelData.v
                width: nav.width; height: 46
                Rectangle { anchors.fill: parent; radius: OrbitStyle.radius; color: s.on ? OrbitStyle.picked : nh.hovered ? OrbitStyle.hover : "transparent" }
                OrbitIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: s.modelData.i; size: 22; color: s.on ? OrbitStyle.text : OrbitStyle.sub }
                Label { x: 48; height: 46; width: parent.width - 56; text: s.modelData.l; color: s.on ? OrbitStyle.text : OrbitStyle.sub }
                Hit { id: nh; anchors.fill: parent; onTapped: root.go(s.modelData.v, true) } } }
    }
    Tabs { visible: root.slim; x: 18; y: 4; model: root.sections; value: root.at; onPicked: v => root.go(v, true) }

    Flickable {
        id: body
        property bool moved: false                    // (building the page must not change the section that was asked for)
        x: root.slim ? 0 : 264; y: root.slim ? 52 : 0; width: parent.width - x; height: parent.height - y
        contentHeight: all.y + all.height + 40; clip: true; boundsBehavior: Flickable.StopAtBounds
        onContentYChanged: root.look()
        onHeightChanged: if (!moved) root.go(root.at, false)
        Component.onCompleted: Qt.callLater(() => { if (!root) return; if (contentY < 1) root.go(root.at, false); moved = true })
        Connections { target: MusicStore; function onSettingsAtChanged() { if (MusicStore.settingsAt !== root.at) root.go(root.sections.some(s => s.v === MusicStore.settingsAt) ? MusicStore.settingsAt : "account", true) } }
        NumberAnimation { id: glide; target: body; property: "contentY"; duration: BarStyle.ms(240); easing.type: Easing.OutCubic }
        WheelHandler { onWheel: e => { glide.stop(); e.accepted = false } }
        Column {
            id: all
            x: 32; y: 8; width: body.width - 64; spacing: 40
            Repeater {
                id: parts
                model: root.sections
                delegate: Column {
                    id: part
                    required property var modelData
                    width: all.width
                    Label { visible: part.modelData.v !== "account"; height: 52; size: 32; text: part.modelData.l }
                    Loader { width: parent.width; sourceComponent: ({ account: cAccount, playback: cPlayback, look: cLook, library: cLibrary, shortcuts: cShortcuts })[part.modelData.v] }
                }
            }
        }
    }

    Component { id: cAccount; Column {
        Item { width: parent.width; height: 156
            Cover { id: me; y: 8; size: 120; round: true; icon: ""; url: (MusicStore.me?.images ?? [])[0]?.url ?? ""
                Label { visible: me.url === ""; anchors.fill: parent; horizontalAlignment: Text.AlignHCenter; size: 40; text: (MusicStore.name || "?").charAt(0).toUpperCase(); elide: Text.ElideNone } }
            Label { x: 148; y: 32; width: parent.width - 148; height: 44; size: 36; text: MusicStore.name || "Loading your account" }
            Label { x: 148; y: 78; width: parent.width - 148; height: 26; color: OrbitStyle.sub
                text: [MusicStore.me?.product === "premium" ? "Premium" : "", MusicStore.lists.length === 0 ? "" : MusicStore.lists.length + (MusicStore.lists.length === 1 ? " playlist" : " playlists"), (MusicStore.me?.followers?.total ?? -1) >= 0 ? MusicStore.me.followers.total + (MusicStore.me.followers.total === 1 ? " follower" : " followers") : ""].filter(x => x !== "").join(", ") } }
        Two { id: a2
            Column { width: a2.colW
                Group { text: "At Spotify" }
                Setting { name: "Name and picture"; about: "Spotify only lets you change these on its website"; PushButton { text: "Open Spotify"; onTapped: root.open("https://www.spotify.com/account/profile/") } }
                Setting { name: "Spotify account"; about: "Plan, password and connected apps"; PushButton { text: "Open account"; onTapped: root.open("https://www.spotify.com/account/overview/") } } }
            Column { width: a2.colW
                Group { text: "This connection" }
                Setting { name: "Client ID"; about: "From your app at developer.spotify.com"; Field { width: 300; text: MusicApi.clientId; hint: "Client ID"; onDone: if (text.trim() !== MusicApi.clientId) { Config.setNestedValue("music.clientId", text.trim()); MusicStore.tell("Client ID saved") } } }
                Setting { name: "Sign out"; about: "Your playlists stay in Spotify"; PushButton { text: "Sign out"; onTapped: MusicApi.signOut() } } }
        }
    } }

    Component { id: cPlayback; Two { id: p2
        function engine(v: string): void { Config.setNestedValue("music.engine", v); if (v === "soloist") SoloistPlayer.start(); else SoloistPlayer.stop(); EchoPlayer.stop() }
        Column { width: p2.colW
            Group { text: "Player" }
            Setting { choice: true; on: EchoPlayer.engine !== "soloist"; icon: "desktop_windows"; name: "Spotify app"; about: "Orbit controls the Spotify app you already run"; onTapped: p2.engine("app") }
            Setting { choice: true; on: EchoPlayer.engine === "soloist"; icon: "bolt"; name: "Orbit player"; onTapped: p2.engine("soloist")
                about: !SoloistPlayer.installed ? "Plays on its own. Needs Spotify's Soloist, which isn't installed" : SoloistPlayer.loggedIn ? "Plays on its own, the Spotify app can stay closed" : "Plays on its own. Pick “Orbit” once in the Spotify app's list of devices" }
            Label { readonly property string say: EchoPlayer.note || (EchoPlayer.engine === "soloist" ? SoloistPlayer.note : ""); visible: say !== ""; width: parent.width; height: implicitHeight + 8; size: 14; wrapMode: Text.Wrap; text: say; color: OrbitStyle.danger }
            Item { width: 1; height: 12 }
            Group { text: "Play on" }
            Label { visible: root.devices.length === 0; width: parent.width; height: 40; color: OrbitStyle.sub; wrapMode: Text.Wrap; text: "No Spotify device is awake. Open Spotify on one, or start the Orbit player." }
            Repeater { model: root.devices
                delegate: Setting { id: dv; required property var modelData; choice: true; on: modelData.is_active === true; name: modelData.name ?? ""; about: modelData.is_active ? "Playing here" : modelData.type ?? ""
                    icon: modelData.type === "Speaker" ? "volume_up" : modelData.type === "Smartphone" ? "smartphone" : "desktop_windows"
                    onTapped: { const d = dv.modelData; MusicApi.transfer(d.id); MusicStore.tell("Playing on " + d.name); root.devices = root.devices.map(x => Object.assign({}, x, { is_active: x.id === d.id })) } } }
        }
        Column { width: p2.colW
            Group { text: "Listening" }
            Setting { name: "Autoplay"; about: "Keep playing similar songs when a list ends"; Toggle { on: MusicStore.autoplay; onTapped: MusicStore.autoplay = !MusicStore.autoplay } }
            Setting { name: "Suggested songs"; about: "Now and then, a new song that fits the list"; Toggle { on: MusicStore.suggest; onTapped: MusicStore.suggest = !MusicStore.suggest } }
            Setting { name: "Mix my playlists"; about: "Songs from all your playlists together"; Toggle { on: MusicStore.mix; onTapped: MusicStore.toggleMix() } }
            Setting { under: true; name: "Sleep timer"; about: MusicStore.sleepOn ? "Stops the music, " + MusicStore.sleepLeft : "Stops the music by itself"
                Tabs { model: [{ v: 0, l: "Off" }, { v: 15, l: "15 min" }, { v: 30, l: "30 min" }, { v: 45, l: "45 min" }, { v: 60, l: "1 hour" }, { v: -1, l: "End of song" }]; value: String(MusicStore.sleepChoice); onPicked: v => MusicStore.setSleep(parseInt(v)) } }
        }
    } }

    Component { id: cLook; Two { id: l2
        Column { width: l2.colW
            Group { text: "Window" }
            Setting { under: true; name: "Glass"; about: "How much of the wallpaper you see through Orbit"; Tabs { model: [{ v: "umbra", l: "Same as Umbra" }, { v: "clear", l: "Clearer" }, { v: "solid", l: "Solid" }]; value: MusicStore.glassMode; onPicked: v => MusicStore.glassMode = v } }
            Setting { under: true; name: "Sidebar"; about: MusicStore.narrow ? "A window this small always shows only covers" : "Names and covers, or a narrow strip of covers"; Tabs { model: [{ v: "true", l: "Full" }, { v: "false", l: "Covers only" }]; value: String(MusicStore.libOpen); onPicked: v => { MusicStore.libOpen = v === "true"; MusicStore.saveUi() } } }
            Setting { name: "Cover colours"; about: "The top of a page takes the colour of its cover"; Toggle { on: MusicStore.coverColours; onTapped: MusicStore.coverColours = !MusicStore.coverColours } }
            Setting { name: "Theme and dark mode"; about: "Orbit follows what you pick in Umbra's settings"; PushButton { text: "Open Umbra settings"; onTapped: GlobalStates.settingsOpen = true } }
        }
        Column { width: l2.colW
            Group { text: "Lyrics" }
            Setting { under: true; name: "Text size"; about: "In the side panel and full screen"; Tabs { model: [{ v: 0, l: "Small" }, { v: 1, l: "Medium" }, { v: 2, l: "Large" }]; value: String(MusicStore.lyricsSize); onPicked: v => MusicStore.lyricsSize = parseInt(v) } }
            Item { width: 1; height: 8 }
            Repeater { model: ["A line that was sung", "The line being sung", "The line after it"]
                Label { required property string modelData; required property int index; height: size * 1.8; size: MusicStore.lyricsPx; font.weight: 600; text: modelData; color: index === 1 ? OrbitStyle.text : index === 0 ? OrbitStyle.faint : OrbitStyle.sub } }
        }
    } }

    Component { id: cLibrary; Two { id: b2
        readonly property bool on: Discord.clientId !== ""
        Column { width: b2.colW
            Group { text: "Sidebar and songs" }
            Setting { name: "Show hidden items"; about: MusicStore.hidden.length === 0 ? "Playlists and albums you hide from the sidebar. None are hidden now" : "Playlists and albums you hid from the sidebar, " + MusicStore.hidden.length + " now"; Toggle { on: MusicStore.showHidden; onTapped: MusicStore.showHidden = !MusicStore.showHidden } }
            Setting { name: "Songs Orbit never plays"; about: MusicStore.trash.length === 0 ? "Pick “Never play this” in a song's menu and Orbit skips it from then on" : MusicStore.trash.length + (MusicStore.trash.length === 1 ? " song is skipped" : " songs are skipped"); PushButton { visible: MusicStore.trash.length > 0; text: "Play them again"; onTapped: MusicStore.clearTrash() } }
            // each of them by name, to bring back one at a time
            Column { width: parent.width; visible: MusicStore.hidden.length > 0
                Group { text: "Hidden" }
                Repeater { model: MusicStore.hidden
                    delegate: Setting { required property string modelData; readonly property var it: MusicStore.lists.concat(MusicStore.savedAlbums, MusicStore.followedArtists).find(x => x?.id === modelData) ?? null
                        height: 56; name: it?.name ?? "Not in your library any more"; PushButton { text: "Show again"; onTapped: MusicStore.toggleHidden(parent.parent.modelData) } } } }
            Column { width: parent.width; visible: MusicStore.trash.length > 0
                Group { text: "Never played" }
                Repeater { model: MusicStore.trash.slice(0, 30)
                    delegate: Setting { required property string modelData; readonly property var bits: modelData.split("|")
                        name: root.caps(bits[0]); about: root.caps(bits[1] ?? ""); PushButton { text: "Play again"; onTapped: MusicStore.fromTrash(parent.parent.modelData) } } } }
        }
        Column { width: b2.colW
            Group { text: "Discord" }
            Setting { name: "Show what you're listening to"; about: "Friends see the song on your Discord profile while music plays"
                Toggle { on: b2.on; onTapped: { if (b2.on) { MusicStore.discordId = Discord.clientId; MusicStore.saveUi(); Discord.setClientId("") } else if (/^[0-9]{5,}$/.test(dId.text)) Discord.setClientId(dId.text); else { dId.input.forceActiveFocus(); MusicStore.tell("Fill in the Application ID first") } } } }
            Setting { name: "Application ID"; about: "Make a free app called Orbit at discord.com/developers"
                Field { id: dId; width: 240; hint: "Application ID"; Component.onCompleted: text = Discord.clientId || MusicStore.discordId; input.validator: RegularExpressionValidator { regularExpression: /[0-9]{0,24}/ }
                    onDone: { if (text === MusicStore.discordId && !b2.on || text === Discord.clientId) return; MusicStore.discordId = text; MusicStore.saveUi(); Discord.setClientId(text) } } }
            Setting { visible: b2.on; name: "Connection"; about: "Orbit connects when the Discord app is open"; Label { height: 40; text: Discord.connected ? "Connected" : "Waiting for Discord"; color: OrbitStyle.sub; elide: Text.ElideNone } }
        }
    } }

    Component { id: cShortcuts; ShortcutList { width: parent?.width ?? 0 } }
}
