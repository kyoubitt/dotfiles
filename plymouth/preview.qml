import QtQuick
import QtQuick.Effects

// umbra-boot preview: the boot menu, starting and shutting down in a window, with the pictures that would be installed.
// The movement is the one of umbra/umbra.script. Space goes on, Esc closes. Nothing on the computer is changed.
Window {
    id: win
    readonly property string dir: "file://" + Qt.application.arguments[Qt.application.arguments.length - 1] + "/"
    readonly property int card: Number(Qt.application.arguments[Qt.application.arguments.length - 2]) || 0     // the height of the screen the card was measured for
    property int part: 0                          // 0 menu, 1 starting, 2 shutting down
    property real ticks: 0                        // 50 a second, as in Plymouth
    property real level: 0
    property real goal: 0
    property real dawn: 0
    readonly property bool leaving: part === 2
    readonly property real swell: ease((ticks - 6) / 40)              // the small ring growing into the large one
    readonly property real much: leaving ? ease((ticks - 44) / 22) * (0.3 + 0.7 * level) : Math.min(1, ticks / 33) * (0.94 + 0.06 * Math.cos(ticks / 60))
    width: 1280; height: 720; visibility: Window.FullScreen; color: "black"; title: "Umbra boot preview"
    function clamp(v: real): real { return Math.max(0, Math.min(1, v)) }
    function ease(v: real): real { v = clamp(v); return v * v * (3 - 2 * v) }
    function next(): void { part = (part + 1) % 3; ticks = 0; level = part === 2 ? 1 : 0; goal = 0; dawn = 0 }
    Timer {
        interval: 20; repeat: true; running: true
        onTriggered: {
            win.ticks++
            if (win.part === 1) {
                if (win.goal < 0.85) win.goal += (0.87 - win.goal) * 0.006
                if (win.ticks > 200) win.goal = 1
                if (win.level < 1) win.level = win.clamp(win.level + Math.max((win.goal - win.level) * 0.06, win.goal === 1 ? 0.008 : 0))
                else win.dawn = win.clamp(win.dawn + 0.024)
            } else if (win.leaving && win.ticks > 46) win.level += (0.04 - win.level) * 0.008
            if (win.ticks > [250, 400, 350][win.part]) win.next()
        }
    }
    component Shot: Image { property string name; source: win.dir + name + ".png"; visible: opacity > 0 }
    Item {
        focus: true; anchors.centerIn: parent; width: 1920; height: 1080; scale: Math.min(win.width / 1920, win.height / 1080)
        Keys.onEscapePressed: Qt.quit(); Keys.onSpacePressed: win.next()
        Item {
            anchors.fill: parent; visible: win.part === 0
            Shot { anchors.fill: parent; name: "menu"; fillMode: Image.PreserveAspectCrop }
            // the very letters Limine is given
            component Line: Row {
                id: line
                property string text; property color color: "#e6e6ea"
                Repeater {
                    model: line.text.length
                    Item {
                        id: cell
                        required property int index
                        width: 16; height: 32; clip: true
                        Image { source: win.dir + "letters.png"; x: -16 * line.text.charCodeAt(cell.index); smooth: false; layer.enabled: true; layer.effect: MultiEffect { colorization: 1; colorizationColor: line.color; brightness: line.color.hslLightness < 0.1 ? -1 : 0 } }
                    }
                }
            }
            // where Limine puts it: in the middle, the countdown in the last row but one. In real pixels, so on a screen of
            // another height everything here is as much larger or smaller
            Item {
                id: list
                readonly property int tall: win.card > 0 ? win.card : 1080
                readonly property int rows: Math.floor((tall - 240) / 32)
                readonly property int start: 120 + ((tall - 240) % 32) / 2
                function row(n: int): int { return start + (Math.floor((rows - 3) / 2) + n) * 32 }
                anchors.centerIn: parent; width: 1920; height: tall; scale: 1080 / tall
                Line { visible: win.card === 0; anchors.horizontalCenter: parent.horizontalCenter; y: list.start + 32; text: "Umbra"; color: "#ecd2ba" }
                Line { x: 744; y: list.row(0); text: "[-] CachyOS" }
                Line { x: 760; y: list.row(1); text: "\xc3\xc4\xc4\x10" }
                Rectangle { x: 824; y: list.row(1); width: sel.width + 32; height: 32; color: "#e6e6ea"; Line { id: sel; x: 16; text: "linux-cachyos"; color: "black" } }
                Line { x: 760; y: list.row(2); text: "\xc0\xc4\xc4\x10 linux-cachyos-lts" }
                Line { anchors.horizontalCenter: parent.horizontalCenter; y: list.start + (list.rows - 2) * 32; text: "Booting automatically in 5s..."; color: "#a8a8b0" }
            }
        }
        Item {
            id: sky
            readonly property real end: (win.level - 0.125) * 2 * Math.PI               // where the star is
            anchors.fill: parent; visible: win.part > 0
            Shot { name: "near"; anchors.centerIn: parent; width: 1380; height: 1080; opacity: win.ease(win.dawn / 0.5) }
            Shot { name: "back"; anchors.fill: parent; fillMode: Image.PreserveAspectCrop; opacity: win.ease((win.dawn - 0.28) / 0.72) }
            Repeater { model: 3; Shot { required property int index; name: "corona-" + index; anchors.centerIn: parent; opacity: win.much * (0.5 + 0.5 * Math.cos(1.1 + win.ticks * 0.0114 - index * 2 * Math.PI / 3)) } }
            Shot { name: "moon"; anchors.centerIn: parent; opacity: win.dawn > 0 ? 1 : 0 }
            Shot { name: "ring"; anchors.centerIn: parent; opacity: win.level < 1 ? 0 : win.leaving ? win.ease((win.ticks - 2) / 10) : 1; scale: win.leaving ? (96 + 120 * win.swell) / 216 : 1 }
            Repeater {
                model: win.level < 1 ? 24 : 0
                Shot {
                    required property int index
                    readonly property real a: ((index + 0.5) / 24 - 0.125) * 2 * Math.PI
                    name: "part-" + index; x: 960 + 216 * Math.cos(a) - width / 2; y: 540 + 216 * Math.sin(a) - height / 2
                    opacity: win.clamp((win.level * 24 - index - 0.3) * 1.45) * (win.leaving ? 1 : win.clamp(win.ticks / 33))
                }
            }
            Shot { name: "star"; x: 960 + 216 * Math.cos(sky.end) - width / 2; y: 540 + 216 * Math.sin(sky.end) - height / 2; opacity: win.leaving ? (win.ticks > 45 ? 1 : 0) : win.clamp(win.ticks / 33) }
            Shot { name: "flare"; x: 960 + 216 * Math.SQRT1_2 - width / 2; y: 540 - 216 * Math.SQRT1_2 - height / 2; opacity: win.leaving ? 0.7 * win.clamp((win.ticks - 46) / 4) * (1 - win.ease((win.ticks - 50) / 36)) : win.clamp(win.dawn * 9) * (1 - win.ease((win.dawn - 0.1) / 0.6)) }
            Shot { name: "eclipse"; anchors.centerIn: parent; opacity: win.leaving ? 1 - win.ease((win.ticks - 4) / 10) : 0 }
            Shot { name: "off"; anchors.horizontalCenter: parent.horizontalCenter; y: 696; opacity: win.leaving ? 1 - win.ease((win.ticks - 4) / 12) : 0 }
            Shot { name: win.leaving ? "off-in" : "title"; anchors.centerIn: parent; opacity: win.leaving ? win.ease((win.ticks - 54) / 34) : win.ease((win.ticks - 25) / 40) * (1 - win.ease((win.dawn - 0.15) / 0.5)) }
        }
    }
    MouseArea { anchors.fill: parent; onClicked: win.next() }
}
