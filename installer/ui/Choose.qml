import QtQuick
// What goes on the computer: Umbra's own two apps, the extra ones and the app themes
Page {
    id: page; name: "choose"; first: next
    Head { x: 120; y: 56; title: "What do you want?"; about: "The desktop itself always comes along. These are up to you." }
    component Made: Item {
        id: made
        property url icon
        property string title
        property string about
        property string need
        property bool on
        signal flip()
        width: 496; height: 262
        Row {
            spacing: 18
            Image { source: made.icon; width: 64; height: 64; sourceSize: Qt.size(128, 128) }
            Column { anchors.verticalCenter: parent.verticalCenter; spacing: 3; T { text: made.title; font.pixelSize: 26; font.weight: 700 } T { text: made.need; font.pixelSize: 14; color: Look.lit } }
        }
        T { y: 82; width: parent.width; height: 96; wrapMode: Text.WordWrap; text: made.about; font.pixelSize: 15; lineHeight: 1.3; color: Look.sub }
        Switch { y: 186; width: parent.width; label: made.on ? "Install " + made.title : "Leave " + made.title + " out"; on: made.on; onAct: made.flip() }
    }
    Made { x: 120; y: 168; icon: Look.here + "docs/orbit.svg"; title: "Orbit"; need: "Needs Spotify Premium"; on: App.orbit; onFlip: App.orbit = !App.orbit
        about: "A music player written in QML and built for this desktop: your library, synced lyrics and a mini player. You connect your Spotify the first time you open it. No extra download." }
    Made { x: 664; y: 168; icon: Look.here + "docs/eclipse.svg"; title: "Eclipse"; need: "Free, nothing to sign in to"; on: App.eclipse; onFlip: App.eclipse = !App.eclipse
        about: "A file manager built for this desktop, with tabs, split view, previews and a terminal. It is built on your computer, which takes a few minutes. Without it you get Thunar." }
    Rectangle { x: 120; y: 452; width: 1040; height: 1; color: Qt.alpha(Look.text, 0.14) }
    Item {
        x: 120; y: 472; width: 1040; height: 56
        I { name: "apps"; color: Look.sub; anchors.verticalCenter: parent.verticalCenter }
        Column { x: 36; anchors.verticalCenter: parent.verticalCenter; spacing: 2; T { text: "Extra apps"; font.pixelSize: 15; font.weight: 500 } T { text: App.extras.length === 0 ? "Looking what there is" : App.extrasOn + " of " + App.extras.length + ": terminal, screenshots, sound, fonts and more"; font.pixelSize: 13; color: Look.sub } }
        Btn { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; label: "Choose which"; enabled: App.extras.length > 0; onAct: App.sheet = "packages" }
    }
    Item {
        x: 120; y: 540; width: 1040; height: 56
        I { name: "style"; color: Look.sub; anchors.verticalCenter: parent.verticalCenter }
        Column { x: 36; anchors.verticalCenter: parent.verticalCenter; spacing: 2; T { text: "App themes and icons"; font.pixelSize: 15; font.weight: 500 } T { text: ({ no: "Apps keep the look they have now", yes: "Colloid: one theme and its icons", all: "Colloid, and also Colloid Grey, Rose Pine and Osaka. Takes the longest" })[App.themes]; font.pixelSize: 13; color: Look.sub } }
        Row { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 8
            Repeater { model: [["no", "None"], ["yes", "Colloid"], ["all", "All"]]; Btn { required property var modelData; label: modelData[1]; main: App.themes === modelData[0]; onAct: App.themes = modelData[0] } } }
    }
    Btn { x: 40; y: 640; label: "Back"; onAct: App.page = "check" }
    Btn { id: next; x: 1240 - width; y: 640; label: "Continue"; main: true; onAct: { App.plan(); App.page = "review" } }
}
