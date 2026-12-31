import QtQuick
// Exactly what will happen. Nothing has changed before its button.
Page {
    id: page; name: "review"; first: go
    readonly property var s: App.sizes
    readonly property bool busy: App.planning || !s
    readonly property int need: busy ? 0 : s.disk + s.wallpapers + (App.eclipse ? 1500 : 0)
    readonly property bool tight: !busy && need > s.free
    readonly property var builds: busy || s.aur === "" ? [] : s.aur.split(" ")
    function gb(mb: real): string { return mb >= 1000 ? (mb / 1000).toFixed(1) + " GB" : Math.round(mb) + " MB" }
    Head { x: 120; y: 56; title: App.update ? "Update or repair" : "Ready to install"; about: App.note || (App.update ? "Fetches the newest Umbra, puts back what is missing and keeps your settings." : "Nothing has been changed yet. That starts with Install.") }

    // what goes in
    T { x: 120; y: 164; text: page.busy ? "Packages" : App.coming.length === 0 ? "All packages are there" : App.coming.length + " packages"; font.pixelSize: 18; font.weight: 600 }
    ListView {
        id: list; x: 120; y: 200; width: 470; height: 400; clip: true; model: page.busy ? [] : App.coming; boundsBehavior: Flickable.StopAtBounds; activeFocusOnTab: true
        Keys.onDownPressed: flick(0, -900); Keys.onUpPressed: flick(0, 900)
        delegate: Item {
            required property var modelData; width: list.width; height: 27
            T { width: 190; elide: Text.ElideRight; text: parent.modelData.name; font.weight: 500 }
            T { x: 200; width: parent.width - 212; elide: Text.ElideRight; text: parent.modelData.for; color: Look.sub }
        }
        Rectangle { visible: list.contentHeight > list.height; parent: list; anchors.right: parent.right; width: 3; radius: 1.5; color: Qt.alpha(Look.text, 0.3); y: list.visibleArea.yPosition * list.height; height: list.visibleArea.heightRatio * list.height }
        Rectangle { parent: list; visible: list.activeFocus && Look.keys; anchors.fill: parent; radius: 8; color: "transparent"; border.width: 2; border.color: Look.text }
    }
    component Line: Item { property string a; property string b; property bool strong: false; width: 500; height: 26; T { text: parent.a; color: parent.strong ? Look.text : Look.sub; font.weight: parent.strong ? 600 : 400 } T { anchors.right: parent.right; text: parent.b; font.weight: parent.strong ? 600 : 500 } }
    Column {
        x: 660; y: 164; width: 500; spacing: 2
        T { text: "Space"; font.pixelSize: 18; font.weight: 600; bottomPadding: 10 }
        T { visible: page.busy; text: "Working it out"; color: Look.sub }
        Column {
            visible: !page.busy
            Line { a: "Download"; b: "about " + page.gb((page.s?.download ?? 0) + (page.s?.wallpapers ?? 0)) }
            Line { a: "Packages, with all they need (" + (page.s?.packages ?? 0) + ")"; b: page.gb(page.s?.disk ?? 0) }
            Line { visible: (page.s?.wallpapers ?? 0) > 0; a: "Wallpapers"; b: page.gb(page.s?.wallpapers ?? 0) }
            Line { visible: App.eclipse && !App.update; a: "To build Eclipse, given back afterwards"; b: "about 1.5 GB" }
            Line { strong: true; a: page.tight ? "Not enough: free" : "Free"; b: page.gb(page.s?.free ?? 0) }
        }
        T { visible: page.builds.length > 0; width: parent.width; wrapMode: Text.WordWrap; topPadding: 4; font.pixelSize: 13; color: Look.sub; text: "Built here, size not known before: " + page.builds.join(", ") }
        T { topPadding: 24; bottomPadding: 10; text: App.moves.length === 0 ? "Your configs" : "Moved to the backup"; font.pixelSize: 18; font.weight: 600 }
        T { visible: page.busy || App.moves.length === 0; text: page.busy ? "Looking" : "None of yours are in the way."; color: Look.sub }
        T { visible: !page.busy && App.moves.length > 0; width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.35; text: App.moves.join("   ") }
        T { visible: !page.busy && App.moves.length > 0; width: parent.width; wrapMode: Text.WordWrap; topPadding: 8; font.pixelSize: 13; color: Look.sub; text: "They go to a dated folder in your home, and can be put back from the first screen." }
    }
    Btn { x: 40; y: 640; label: "Back"; onAct: { App.note = ""; App.page = App.update ? "check" : "choose" } }
    T { visible: !App.update; anchors.right: go.left; anchors.rightMargin: 20; anchors.verticalCenter: go.verticalCenter; text: "You choose the look while it installs"; color: Look.sub }
    Btn { id: go; x: 1240 - width; y: 640; width: Math.max(implicitWidth, 150); label: App.update ? "Update" : "Install"; main: true; enabled: !page.busy && !page.tight; onAct: App.install(true) }
}
