import QtQuick
// Whether it can work here. Each problem says how to solve it.
Page {
    id: page; name: "check"; first: App.fine ? next : again
    onOnChanged: if (on) App.check()
    readonly property int bad: App.checks.filter(c => c.state === "bad").length
    Head { x: 240; y: 64; title: App.checking ? "Checking your computer" : page.bad === 0 ? "Ready to go" : page.bad === 1 ? "One thing to fix first" : page.bad + " things to fix first"; about: App.checking ? "This changes nothing." : page.bad === 0 ? "Nothing has been changed yet." : "Fix this, then check again." }
    Flickable {
        x: 240; y: 164; width: 800; height: 452; contentHeight: rows.height; clip: true; boundsBehavior: Flickable.StopAtBounds
        Column {
            id: rows; width: parent.width; spacing: 6
            Repeater {
                model: App.checks
                Item {
                    id: row; required property var modelData; readonly property bool wrong: modelData.state !== "ok"
                    width: rows.width; height: words.height + 20
                    I { y: 11; font.pixelSize: 22; name: ({ ok: "check", bad: "error" })[row.modelData.state] ?? "warning"; color: row.modelData.state === "bad" ? Look.bad : Look.lit }
                    Column {
                        id: words; x: 42; y: 10; width: parent.width - 42; spacing: 4
                        T { text: row.modelData.title; font.pixelSize: 16; font.weight: 600 }
                        T { width: parent.width; wrapMode: Text.WordWrap; text: row.modelData.text; font.pixelSize: 15; color: Look.sub }
                        T { visible: row.wrong && text !== ""; width: parent.width; wrapMode: Text.WordWrap; text: row.modelData.fix ?? ""; font.pixelSize: 15 }
                        TextEdit { visible: row.wrong && text !== ""; readOnly: true; selectByMouse: true; activeFocusOnPress: true; text: row.modelData.command ?? ""; color: Look.lit; selectionColor: Look.accent; selectedTextColor: Look.ink; font.family: "monospace"; font.pixelSize: 15 }
                    }
                }
            }
        }
    }
    Btn { x: 40; y: 640; label: "Back"; onAct: App.page = "welcome" }
    Row {
        x: 1240 - width; y: 640; spacing: 12
        Btn { id: again; label: App.checking ? "Checking" : "Check again"; icon: "refresh"; enabled: !App.checking; main: !App.checking && page.bad > 0; onAct: App.check() }
        Btn { id: next; label: App.carryOn ? "Carry on" : "Continue"; main: true; visible: App.fine; onAct: { if (App.carryOn) App.install(false); else if (App.update) { App.plan(); App.page = "review" } else App.page = "choose" } }
    }
}
