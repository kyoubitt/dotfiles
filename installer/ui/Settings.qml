import QtQuick
Page {
    id: page; name: "settings"; first: next
    required property Item stage
    Glass { id: g; stage: page.stage; x: 150; y: 70; width: 980; height: 580; atX: page.x + x; atY: page.y + y; path: sheet(980, 580, 26) }
    Rectangle { x: 150; y: 70; width: 236; height: 580; topLeftRadius: 26; bottomLeftRadius: 26; color: Qt.alpha("black", 0.18) }
    Small { x: 170; y: 96 }
    Column {
        x: 164; y: 172; spacing: 4
        Repeater {
            model: [["download", "Apps"], ["tune", "Settings"], ["wallpaper", "Wallpaper"], ["desktop_windows", "Your desktop"]]
            Rectangle { required property var modelData; required property int index; readonly property bool me: index === 1; width: 208; height: 44; radius: 13; color: me ? Look.accent : "transparent"
                I { x: 14; anchors.verticalCenter: parent.verticalCenter; name: parent.index === 0 && App.appsDone ? "check" : parent.modelData[0]; color: parent.me ? Look.ink : Look.sub }
                T { x: 48; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData[1]; font.pixelSize: 15; font.weight: parent.me ? 600 : 400; color: parent.me ? Look.ink : Look.text } }
        }
    }
    Item {
        x: 426; y: 100; width: 664; height: 520
        T { text: "Settings"; font.pixelSize: 30; font.weight: 700 }
        T { y: 42; text: "You can change all of this later."; color: Look.sub }
        T { y: 84; text: "Glass"; font.pixelSize: 16; font.weight: 600 }
        Row {
            y: 118; spacing: 26
            Repeater {
                model: ["Clear", "Frosted", "Dark"]
                Tap {
                    id: pick; required property int index; required property string modelData; readonly property bool me: Look.glass === index
                    width: 204; height: 142; r: 12; Accessible.name: modelData; onAct: Look.glass = index
                    Item { width: 204; height: 114
                        Pic { anchors.fill: parent; r: 12; source: Look.walls[Look.wall]?.picture ?? ""; chosen: pick.me }
                        Rectangle { width: 114; height: 75; anchors.horizontalCenter: parent.horizontalCenter; bottomLeftRadius: 8; bottomRightRadius: 8; color: Qt.alpha(Look.shade, [0.5, 0.82, 1][pick.index])
                            Column { x: 10; y: 9; spacing: 5; Rectangle { width: 34; height: 4; radius: 2; color: Look.text } Rectangle { width: 22; height: 4; radius: 2; color: Look.sub } Rectangle { width: 18; height: 7; radius: 3; color: Look.accent } } } }
                    T { text: pick.modelData; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; font.weight: pick.me ? 600 : 400; color: pick.me ? Look.lit : Look.text }
                }
            }
        }
        Switch { y: 288; width: 664; icon: "terminal"; label: "Fish shell"; enabled: App.about.shell !== "fish"; on: App.fish; onAct: App.fish = !App.fish
            about: App.about.shell === "fish" ? "Already your shell" : `Suggests commands while you type. Takes the place of ${App.about.shell ?? "your shell"}` }
        Switch { readonly property string now: App.about.login ?? ""; y: 356; width: 664; icon: "login"; label: "Umbra's login screen"; on: App.login; onAct: App.login = !App.login
            about: now !== "" && now !== "sddm" ? `In the colours of your wallpaper. Takes the place of ${now}, off keeps it` : App.login ? "In the colours of your wallpaper" : now === "sddm" ? "SDDM stays as it is" : "Off: you log in as text and start it with niri-session" }
        Btn { id: next; anchors.right: parent.right; anchors.bottom: parent.bottom; label: "Next: wallpaper"; main: true; onAct: App.page = "wallpaper" }
    }
}
