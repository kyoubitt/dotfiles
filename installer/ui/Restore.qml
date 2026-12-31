import QtQuick
// Puts back the configs from before Umbra, after showing which
Page {
    id: page; name: "restore"; first: App.restored ? quit : App.backup ? (go.enabled ? go : back) : back
    property bool withSystem: true
    function day(folder: string): string { const m = folder.match(/(\d{4})(\d\d)(\d\d)_(\d\d)(\d\d)/); return m ? new Date(m[1], m[2] - 1, m[3], m[4], m[5]).toLocaleString(Qt.locale("en_GB"), "d MMMM yyyy, HH:mm") : folder }
    Head { x: 240; y: 64; title: App.restored ? "Your old configs are back" : App.backup ? "This is put back" : "Restore your old configs"; about: App.restored ? "Log out and in again to see it." : App.backup ? "From " + page.day(App.backup) + ". Nothing has been changed yet." : "Each install that moved something made a backup. The oldest is from before Umbra." }
    Column {
        visible: App.backup === ""; x: 240; y: 180; width: 800; spacing: 4
        Repeater { model: App.backups; Tap { required property var modelData; width: 800; height: 60; r: 12; Accessible.name: page.day(modelData.folder); onAct: App.showBackup(modelData.folder)
            Rectangle { z: -1; anchors.fill: parent; radius: 12; color: Qt.alpha(Look.text, parent.hot ? 0.12 : 0) }
            I { x: 14; anchors.verticalCenter: parent.verticalCenter; name: "restore"; color: Look.lit } Column { x: 52; anchors.verticalCenter: parent.verticalCenter; spacing: 2; T { text: page.day(parent.parent.modelData.folder); font.pixelSize: 16; font.weight: 600 } T { text: parent.parent.modelData.items + (parent.parent.modelData.items === 1 ? " config" : " configs"); color: Look.sub } } } }
    }
    Column {
        visible: App.backup !== "" && !App.restored; x: 240; y: 170; width: 800; spacing: 8
        T { visible: App.backs.length === 0 && App.system.length === 0; text: "Nothing in this one that can be put back."; font.pixelSize: 16 }
        Repeater { model: App.backs; Row { required property var modelData; spacing: 14; I { name: "check"; color: Look.lit; font.pixelSize: 18 } T { width: 330; text: modelData.file; font.pixelSize: 15; font.weight: 500 } T { visible: modelData.aside; text: "What is there now goes to a new backup"; color: Look.sub } } }
        Item { width: 1; height: 8 }
        Switch { visible: App.system.length > 0; width: 800; on: page.withSystem; onAct: page.withSystem = !page.withSystem; label: App.system.map(s => s.what === "shell" ? s.value.split("/").pop() + " as your shell again" : s.value + " as your login screen again").join(", "); about: "Needs your password" }
        T { width: 800; wrapMode: Text.WordWrap; color: Look.sub; text: "Installed packages stay." }
    }
    Column { visible: App.trouble.length > 0; x: 240; y: 470; width: 800; spacing: 6; Repeater { model: App.trouble; T { required property string modelData; width: 800; wrapMode: Text.WordWrap; text: modelData; color: Look.bad } } }
    Btn { id: back; visible: !App.restored; x: 40; y: 640; label: "Back"; enabled: !App.restoring; onAct: { if (App.backup !== "") App.backup = ""; else App.page = "welcome" } }
    Btn { id: go; visible: App.backup !== "" && !App.restored; x: 1240 - width; y: 640; label: App.restoring ? "Putting them back" : "Put these back"; main: true; enabled: !App.restoring && App.backs.length + App.system.length > 0; onAct: App.restore(page.withSystem && App.system.length > 0) }
    Btn { id: quit; visible: App.restored !== ""; x: 1240 - width; y: 640; label: "Close"; main: true; onAct: App.quit() }
}
