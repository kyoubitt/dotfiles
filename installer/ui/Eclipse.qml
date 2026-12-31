import QtQuick
// While it installs: the moon covers the sun as far as the work is done
Page {
    id: page; name: "eclipse"; first: choose.visible ? choose : details
    // with your choices made there is time to look around, until everything is put in place
    readonly property bool tour: App.decided && !App.appsDone && !App.finished && !App.error
    readonly property var shots: [["launcher", "Super + A", "The launcher finds apps, files, settings and sums"], ["today", "Click the clock", "The weather, your calendar and what is next"], ["left", "Super + D", "Wi-Fi, sound, screenshots and tasks in one panel"], ["overview", "Super + Tab", "All your workspaces at a glance"], ["music", "Click the song", "Music, an equaliser and lyrics"], ["lock", "Super + Shift + Q", "The lock screen shows your day"], ["settings", "The gear in the bar", "Everything can be changed in Settings"], ["power", "Super + Shift + E", "Log out, sleep or shut down"]]
    property int shot: 0
    Timer { interval: 8000; repeat: true; running: page.on && page.tour; onTriggered: page.shot = (page.shot + 1) % page.shots.length }
    function nice(id: string): string {
        return ({ "": "Getting started", get_repo: "Getting Umbra's files", update_system: "Updating your system", required_packages: "Installing the desktop", optional_packages: "Installing your apps", file_manager: "Building Eclipse", window_pictures: "Building the window pictures",
            link_configs: "Putting it all in place", settings: "Putting it all in place", login_screen: "Setting up the login screen", colours: "Taking the colours from your wallpaper", themes: "Installing themes and icons", services: "Switching everything on", start_shell: "Last checks" })[id] ?? "Installing"
    }
    Item {
        id: middle; width: 520; height: 600; y: 40; x: page.tour ? 40 : 380
        Behavior on x { NumberAnimation { duration: Look.ms; easing.type: Easing.OutCubic } }
        Moon { anchors.horizontalCenter: parent.horizontalCenter; y: 24; width: 260; height: 260; much: App.done }
        T { anchors.horizontalCenter: parent.horizontalCenter; y: 318; text: App.stopping ? "Stopping" : App.finished ? "Done" : page.nice(App.step); font.pixelSize: 30; font.weight: 700 }
        T { anchors.horizontalCenter: parent.horizontalCenter; y: 364; width: 500; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; font.pixelSize: 16; color: Look.sub
            text: App.stopping ? "Finishing the running package, so nothing is left half done" : App.count || App.says }
        Column {
            y: 410; width: parent.width; spacing: 10; visible: !App.finished && ["required_packages", "optional_packages", "update_system"].includes(App.step)
            Repeater {
                model: App.recent
                Row { required property var modelData; required property int index; spacing: 12; opacity: index < App.recent.length - 1 ? 0.6 : 1
                    I { name: index < App.recent.length - 1 ? "check" : "download"; font.pixelSize: 18; color: Look.lit }
                    T { width: 200; elide: Text.ElideRight; text: modelData.name; font.weight: 500 }
                    T { width: 266; elide: Text.ElideRight; text: modelData.use || "needed by another one"; color: Look.sub } }
            }
        }
    }
    Item {
        x: 580; y: 122; width: 660; height: 440; opacity: page.tour ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Look.ms } }
        Repeater { model: page.shots; Pic { required property var modelData; required property int index; width: 660; height: 371; r: 18; source: Look.here + "docs/" + modelData[0] + ".jpg"; opacity: index === page.shot ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Look.ms } } } }
        Row { y: 392; spacing: 16; T { text: page.shots[page.shot][1]; font.pixelSize: 15; font.weight: 600; color: Look.lit } T { text: page.shots[page.shot][2]; font.pixelSize: 15; color: Look.sub } }
    }
    Btn { id: details; x: 40; y: 640; label: "Details"; icon: "article"; onAct: App.sheet = "details" }
    Btn { id: choose; visible: !App.update && !App.decided && !App.stopping && !App.error; x: 1240 - width; y: 640; label: App.waiting ? "Choose your settings" : "Choose your settings meanwhile"; main: true; onAct: App.page = "settings" }
}
