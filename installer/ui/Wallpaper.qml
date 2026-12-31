import QtQuick
Page {
    id: page; name: "wallpaper"; first: next
    readonly property int n: Look.walls.length
    function step(by: int): void { Look.keys = true; Look.wall = (Look.wall + by + n) % n }
    Keys.onLeftPressed: step(-1)
    Keys.onRightPressed: step(1)
    Small { x: 40; y: 32 }
    T { anchors.horizontalCenter: parent.horizontalCenter; y: 60; text: "Pick a wallpaper"; font.pixelSize: 38; font.weight: 700 }
    T { anchors.horizontalCenter: parent.horizontalCenter; y: 112; text: "Everything takes its colours from it. There are 242, Super + W shows them all."; font.pixelSize: 16; color: Look.sub }
    Repeater {
        model: Look.walls
        Tap {
            id: card; required property var modelData; required property int index
            readonly property int d: { const h = Math.floor(page.n / 2); return ((index - Look.wall + h + page.n) % page.n) - h }
            readonly property int m: Math.abs(d)
            visible: m < 3; z: 5 - m; r: 20; activeFocusOnTab: false; Accessible.name: modelData.name; onAct: Look.wall = index
            width: m === 0 ? 540 : 240; height: [304, 216, 152][m] ?? 152; x: 640 + Math.sign(d) * ([0, 428, 698][m] ?? 900) - width / 2; y: 338 - height / 2; opacity: [1, 0.8, 0.5][m] ?? 0
            Behavior on x { NumberAnimation { duration: Look.ms; easing.type: Easing.OutCubic } }
            Behavior on width { NumberAnimation { duration: Look.ms; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: Look.ms; easing.type: Easing.OutCubic } }
            Loader { anchors.fill: parent; active: card.m < 4; sourceComponent: Pic { source: card.modelData.picture; chosen: card.m === 0; r: 20 } }
        }
    }
    // a finger pushes them along
    DragHandler { target: null; yAxis.enabled: false; onActiveChanged: if (!active && Math.abs(activeTranslation.x) > 40) { Look.wall = (Look.wall + (activeTranslation.x < 0 ? 1 : -1) + page.n) % page.n } }
    WheelHandler { acceptedDevices: PointerDevice.Mouse; onWheel: e => { Look.wall = (Look.wall + (e.angleDelta.y < 0 ? 1 : -1) + page.n) % page.n } }
    T { anchors.horizontalCenter: parent.horizontalCenter; y: 510; text: Look.walls[Look.wall]?.name ?? ""; font.pixelSize: 16; font.weight: 600 }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter; y: 550; spacing: 8
        Repeater { model: page.n; Rectangle { required property int index; readonly property bool me: index === Look.wall; width: me ? 26 : 8; height: 8; radius: 4; color: me ? Look.accent : Qt.alpha(Look.text, 0.35); MouseArea { anchors.fill: parent; anchors.margins: -4; anchors.topMargin: -16; anchors.bottomMargin: -16; onClicked: Look.wall = parent.index } } }
    }
    Btn { x: 40; y: 640; label: "Back"; onAct: App.page = "settings" }
    Btn { id: next; x: 1240 - width; y: 640; label: "Show my desktop"; main: true; onAct: App.decide() }
}
