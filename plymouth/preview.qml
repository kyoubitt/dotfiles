import QtQuick

// umbra-boot preview: the boot menu, starting and shutting down in a window, with the pictures that would be installed.
// The movement is the one of umbra/umbra.script. Space goes on, Esc closes. Nothing on the computer is changed.
Window {
    id: win
    readonly property string dir: "file://" + Qt.application.arguments[Qt.application.arguments.length - 1] + "/"
    property int part: 0                          // 0 menu, 1 starting, 2 shutting down
    property real ticks: 0                        // 50 a second, as in Plymouth
    property real level: 0
    property real goal: 0
    readonly property real k: Math.min(width / 1920, height / 1080)
    width: 1280; height: 720; visibility: Window.FullScreen; color: "black"; title: "Umbra boot preview"
    function next(): void { part = (part + 1) % 3; ticks = 0; level = 0; goal = 0 }
    Timer {
        interval: 20; repeat: true; running: true
        onTriggered: {
            win.ticks++
            if (win.part === 1) { if (win.goal < 0.85) win.goal += (0.87 - win.goal) * 0.006; if (win.ticks > 280) win.goal = 1; win.level += (win.goal - win.level) * 0.06 }
            else if (win.part === 2) win.level += (0.8 - win.level) * 0.006
            if (win.ticks > [250, 420, 420][win.part]) win.next()
        }
    }
    Item {
        focus: true; anchors.centerIn: parent; width: 1920; height: 1080; scale: win.k
        Keys.onEscapePressed: Qt.quit(); Keys.onSpacePressed: win.next()
        Item {
            anchors.fill: parent; visible: win.part === 0
            Image { anchors.fill: parent; source: win.dir + "menu.png" }
            component Line: Text { color: "#e6e6ea"; font.family: "monospace"; font.pixelSize: 28 }
            Line { anchors.horizontalCenter: parent.horizontalCenter; y: 160; text: "Umbra" }
            Column { x: 700; y: 440; Line { text: "[-] CachyOS" } Rectangle { x: 80; width: sel.width + 20; height: 34; color: "#e6e6ea"; Line { id: sel; x: 10; text: "linux-cachyos"; color: "black" } } Line { x: 90; text: "linux-cachyos-lts" } }
        }
        Item {
            anchors.fill: parent; visible: win.part > 0
            readonly property real rest: 1 - win.level
            readonly property real off: rest * (0.35 + 0.65 * rest) * 96 * 2.15
            readonly property real bright: Math.max(0, Math.min(1, (win.level - 0.9) / 0.1))
            id: sky
            Image { anchors.centerIn: parent; source: win.dir + "sun.png"; visible: win.part === 1; opacity: (1 - sky.bright) * Math.min(1, win.ticks / 20) }
            Image { x: 960 + sky.off * 0.94 - width / 2; y: 540 - sky.off * 0.34 - height / 2; source: win.dir + "moon.png"; visible: win.part === 1 }
            Image { anchors.centerIn: parent; source: win.dir + "eclipse.png"; opacity: win.part === 1 ? sky.bright : 1 - win.level + 0.06 * Math.sin(win.ticks / 40) }
            Image {
                anchors.horizontalCenter: parent.horizontalCenter; y: 540 + 96 + 60
                source: win.dir + (win.part === 1 ? (win.level > 0.75 ? "up-3" : win.level > 0.3 ? "up-2" : "up-1") : win.ticks > 260 ? "off-3" : win.ticks > 140 ? "off-2" : win.ticks > 30 ? "off-1" : "off-0") + ".png"
            }
        }
    }
    MouseArea { anchors.fill: parent; onClicked: win.next() }
}
