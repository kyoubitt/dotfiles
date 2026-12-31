import QtQuick
// What Umbra is, with real pictures of it. The first buttons.
Page {
    id: page; name: "welcome"; first: App.carryOn ? carry : install
    readonly property bool there: App.about.installed ?? false
    readonly property var shots: [["today", "Everything takes its colours from your wallpaper"], ["launcher", "The launcher finds apps, files and settings"], ["left", "Wi-Fi, sound and tasks in one panel"], ["overview", "All your workspaces at a glance"], ["lock", "A lock screen that shows your day"], ["files", "Eclipse, a file manager of its own"]]
    property int shot: 0
    Timer { interval: 5000; repeat: true; running: page.on && !Look.still; onTriggered: page.shot = (page.shot + 1) % page.shots.length }

    Row { x: 72; y: 64; spacing: 16; Moon { width: 44; height: 44; much: 0.62 } T { text: "Umbra"; font.pixelSize: 30; font.weight: 700; anchors.verticalCenter: parent.verticalCenter } }
    Column {
        id: words; x: 72; y: App.carryOn ? 160 : 196; width: 400; spacing: 16
        T { width: parent.width; wrapMode: Text.WordWrap; text: "A desktop that follows your wallpaper"; font.pixelSize: 40; font.weight: 700; lineHeight: 1.05 }
        T { width: parent.width; wrapMode: Text.WordWrap; text: "Glass panels, a dock, a lock screen and its own apps, for Arch Linux. Your old configs are moved to a backup, never deleted."; font.pixelSize: 16; lineHeight: 1.3; color: Look.sub }
        T { visible: App.carryOn; width: parent.width; wrapMode: Text.WordWrap; text: "The last install was cut off. It can carry on where it stopped."; font.pixelSize: 16; color: Look.lit }
    }
    Column {
        x: 72; y: words.y + words.height + 32; spacing: 12
        Row {
            spacing: 12
            Btn { id: carry; visible: App.carryOn; label: "Carry on"; main: true; onAct: { App.page = "check" } }
            Btn { id: install; label: App.carryOn ? "Start over" : page.there ? "Install again" : "Install"; main: !App.carryOn && !page.there; width: Math.max(implicitWidth, 150); onAct: { App.carryOn = false; App.update = false; App.page = "check" } }
            Btn { visible: page.there && !App.carryOn; label: "Update or repair"; main: true; onAct: { App.update = true; App.page = "check" } }
        }
        Link { x: -8; visible: (App.about.backups ?? 0) > 0; label: "Restore my old configs"; onAct: { App.listBackups(); App.page = "restore" } }
    }
    Repeater {
        model: page.shots
        Pic { required property var modelData; required property int index; x: 536; y: 150; width: 680; height: 383; r: 18; source: Look.here + "docs/" + modelData[0] + ".jpg"; opacity: index === page.shot ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Look.ms } } }
    }
    T { x: 536; y: 552; width: 540; text: page.shots[page.shot][1]; font.pixelSize: 15; color: Look.sub }
    Row { x: 1216 - width; y: 543; Tap { width: 44; height: 40; Accessible.name: "Picture before"; onAct: page.shot = (page.shot + page.shots.length - 1) % page.shots.length; I { anchors.centerIn: parent; name: "arrow_back" } } Tap { width: 44; height: 40; Accessible.name: "Next picture"; onAct: page.shot = (page.shot + 1) % page.shots.length; I { anchors.centerIn: parent; name: "arrow_forward" } } }
}
