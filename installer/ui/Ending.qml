import QtQuick
// "welcome", then the desktop comes in, one part after the other, with what to do next
Item {
    id: end
    required property Item stage
    readonly property bool on: App.page === "ending"
    property int come: 0                    // 1 bar, 2 dock, 3 the panel
    property bool wrote: false
    anchors.fill: parent; visible: on; enabled: on && App.sheet === ""
    onOnChanged: { wrote = false; come = 0; if (!on) { write.stop(); return } if (Look.still) hold.start(); else write.restart() }
    function skip(): void { if (!wrote) { write.stop(); hold.stop(); wrote = true; come = Look.still ? 3 : 0 } }
    SequentialAnimation {
        id: write
        PauseAnimation { duration: 250 }
        NumberAnimation { target: hi; property: "at"; from: 0; to: 1; duration: 3600; easing.type: Easing.InOutSine }
        PauseAnimation { duration: 1300 }
        ScriptAction { script: end.wrote = true }
    }
    Timer { id: hold; interval: 1800; onTriggered: end.skip() }
    Timer { interval: 260; repeat: true; running: end.wrote && end.come < 3; onTriggered: end.come++ }
    Item {
        anchors.fill: parent; opacity: end.wrote ? 0 : 1; visible: opacity > 0; focus: end.on && !end.wrote; Behavior on opacity { NumberAnimation { duration: Look.ms } }
        Keys.onPressed: e => { e.accepted = true; end.skip() }
        onFocusChanged: if (focus) forceActiveFocus()
        MouseArea { anchors.fill: parent; onClicked: end.skip() }
        // the covered sun is still there and fades as its ring opens
        Rectangle { x: parent.width / 2 - 130; y: end.stage.height / 2 - 296 ; width: 260; height: 260; radius: 130; color: "#08060a"; opacity: Look.still ? 0 : Math.max(0, 1 - hi.at * 4) }
        Hello { id: hi; anchors.fill: parent; at: Look.still ? 1 : 0; middle: end.stage.height / 2 - 166 }
    }

    component Come: Item { property int n; property real dx: 0; property real dy: 0; readonly property bool here: end.come >= n; width: end.width; height: end.height; opacity: here ? 1 : 0; visible: opacity > 0; x: here ? 0 : dx; y: here ? 0 : dy
        Behavior on x { NumberAnimation { duration: Look.ms; easing.type: Easing.OutCubic } } Behavior on y { NumberAnimation { duration: Look.ms; easing.type: Easing.OutCubic } } Behavior on opacity { NumberAnimation { duration: Look.quick } } }
    Come {
        n: 1; dy: -40
        Glass { id: a; stage: end.stage; width: App.orbit ? 206 : 116; height: 38; path: hang(width, 38, 14, 12) }
        Row { x: 26; y: 10; spacing: 7; Repeater { model: 4; Rectangle { required property int index; width: index === 0 ? 22 : 8; height: 8; radius: 4; anchors.verticalCenter: parent.verticalCenter; color: index === 0 ? Look.accent : Qt.alpha(Look.text, 0.4) } } I { visible: App.orbit; name: "music_note"; font.pixelSize: 17 } T { visible: App.orbit; text: "Orbit"; font.pixelSize: 13 } }
        Glass { stage: end.stage; x: (end.width - 180) / 2; width: 180; height: 38; path: hang(180, 38, 14, 12) }
        T { property date now: new Date(); Timer { interval: 5000; repeat: true; running: end.on; triggeredOnStart: true; onTriggered: parent.now = new Date() } x: (end.width - 180) / 2; width: 180; horizontalAlignment: Text.AlignHCenter; y: 10; font.weight: 500; text: now.toLocaleString(Qt.locale("en_GB"), "ddd d   HH:mm") }
        Glass { stage: end.stage; x: end.width - 186; width: 186; height: 38; path: hang(186, 38, 14, 12) }
        Row { x: end.width - 154; y: 9; spacing: 13; Repeater { model: ["notifications", "wifi", "bluetooth", "volume_up"]; I { required property string modelData; name: modelData; font.pixelSize: 18 } } }
    }
    Come {
        n: 2; dy: 80
        Glass { id: dock; stage: end.stage; x: (end.width - width) / 2; y: end.height - 68; width: icons.width + 40; height: 58; path: sheet(width, 58, 20) }
        Row { id: icons; anchors.horizontalCenter: dock.horizontalCenter; y: dock.y + 17; spacing: 27; Repeater { model: ["terminal", "folder", "language"].concat(App.orbit ? ["music_note"] : [], ["settings"]); I { required property string modelData; font.pixelSize: 23; name: modelData } } }
    }
    Come {
        n: 3; dx: -60
        onHereChanged: if (here) Qt.callLater(() => first.forceActiveFocus())
        Glass { id: panel; stage: end.stage; y: (end.height - height) / 2; width: 440; height: Math.min(end.height - 140, words.height + 84); path: side(440, height, 26, 18) }
        Flickable {
            x: 32; y: panel.y + 42; width: 380; height: panel.height - 84; contentHeight: words.height; clip: contentHeight > height; boundsBehavior: Flickable.StopAtBounds
            Column {
                id: words; width: 376; spacing: 14
                Row { spacing: 12; Moon { width: 34; height: 34; much: 1 } T { text: App.update ? "Umbra is up to date" : "Umbra is ready"; font.pixelSize: 26; font.weight: 700; anchors.verticalCenter: parent.verticalCenter } }
                T { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.25; color: Look.sub; text: App.update ? "Everything is in place, and your settings are as they were." : (App.result.login ? "Restart once and pick niri on the login screen." : "Restart once, log in and type niri-session.") + " These keys get you around:" }
                Column { spacing: 9; Repeater { model: [["Super + A", "Launcher"], ["Super + W", "Wallpapers"], ["Super + Tab", "All workspaces"], ["Super + E", "Files"], ["Super + Shift + Q", "Lock"]].concat(App.orbit && !App.update ? [["Super + Shift + M", "Orbit"]] : [])
                    Row { required property var modelData; T { width: 170; text: parent.modelData[0]; font.weight: 600; color: Look.lit } T { text: parent.modelData[1] } } } }
                Column {
                    visible: App.warnings.length > 0; width: parent.width; spacing: 10
                    T { text: "What didn't work"; font.pixelSize: 16; font.weight: 600; topPadding: 4 }
                    Repeater { model: App.warnings; Item { required property var modelData; width: 376; height: Math.max(46, t.height); T { id: t; width: 256; wrapMode: Text.WordWrap; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData.text; color: Look.bad } Btn { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; label: "Try again"; onAct: App.again(parent.modelData.step) } } }
                    Link { x: -8; label: "Open log"; onAct: App.sheet = "details" }
                }
                T { visible: (App.result.backup ?? "") !== ""; width: parent.width; wrapMode: Text.WordWrap; font.pixelSize: 13; color: Look.sub; text: "Your old configs are in " + (App.result.backup ?? "").replace(App.home, "~") }
                T { width: parent.width; wrapMode: Text.WordWrap; font.pixelSize: 13; color: Look.sub; text: "There is a matching boot screen too. In a terminal: umbra-boot preview" }
                Row { spacing: 12; topPadding: 4; Btn { width: 182; label: App.update ? "Close" : "Later"; main: App.update; id: later; onAct: App.quit() } Btn { id: restart; width: 182; visible: !App.update; label: "Restart"; icon: "restart"; main: true; onAct: App.reboot() } }
            }
        }
    }
    readonly property Item first: App.update ? later : restart
}
