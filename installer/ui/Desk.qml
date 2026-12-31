import QtQuick
// The bar or the dock as they look on the finished desktop, in the bar's own measures (modules/bars/BarStyle.qml): 36 high,
// round by 18 and flaring by 18 into the edge it hangs from. A little smaller, as the whole screen is here.
Item {
    id: desk
    property string part
    readonly property real k: 0.8
    readonly property int h: 36
    readonly property int r: 18
    readonly property int f: 18
    component Say: Text { color: Look.text; font.family: Look.bar; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter }
    component Sign: I { font.pixelSize: 19; anchors.verticalCenter: parent.verticalCenter }

    Item {
        id: all; width: desk.width / desk.k; height: desk.height / desk.k; scale: desk.k; transformOrigin: Item.TopLeft
        Item {
            visible: desk.part === "bar"; anchors.fill: parent
            // in the left corner
            Glass { id: left; readonly property real w: tools.width + 34; stage: all; rim: 0.05; width: w + desk.f; height: desk.h + desk.f
                path: `M0,0 H${w + desk.f} A${desk.f},${desk.f} 0 0 0 ${w},${desk.f} V${desk.h - desk.r} A${desk.r},${desk.r} 0 0 1 ${w - desk.r},${desk.h} H${desk.f} A${desk.f},${desk.f} 0 0 0 0,${desk.h + desk.f} Z` }
            Row {
                id: tools; x: 13; height: desk.h; spacing: 15
                Sign { name: "settings" }
                Sign { name: "search" }
                Row { height: parent.height; spacing: 8
                    Pic { width: 22; height: 22; r: 6; anchors.verticalCenter: parent.verticalCenter; source: Look.walls[Look.wall]?.soft ?? "" }
                    Rectangle { width: 34; height: 2; radius: 1; anchors.verticalCenter: parent.verticalCenter; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Look.sub } GradientStop { position: 1; color: Look.accent } } }
                    Say { text: "Night Drive" } }
                Item { width: 40; height: 1 }
                Row { height: parent.height; spacing: 8; Repeater { model: 3; Rectangle { required property int index; width: index === 2 ? 22 : 8; height: 8; radius: 4; anchors.verticalCenter: parent.verticalCenter; color: index === 2 ? Look.text : Qt.alpha(Look.text, 0.5) } } }
            }
            // in the middle
            Glass { id: middle; readonly property real w: clock.width + 36; stage: all; rim: 0.05; x: Math.round((all.width - width) / 2); width: w + 2 * desk.f; height: desk.h
                path: `M0,0 H${w + 2 * desk.f} A${desk.f},${desk.f} 0 0 0 ${w + desk.f},${desk.f} V${desk.h - desk.r} A${desk.r},${desk.r} 0 0 1 ${w + desk.f - desk.r},${desk.h} H${desk.f + desk.r} A${desk.r},${desk.r} 0 0 1 ${desk.f},${desk.h - desk.r} V${desk.f} A${desk.f},${desk.f} 0 0 0 0,0 Z` }
            Row {
                id: clock; property date now: new Date(); x: middle.x + desk.f + 18; height: desk.h; spacing: 13
                Timer { interval: 5000; repeat: true; running: desk.visible; triggeredOnStart: true; onTriggered: clock.now = new Date() }
                Say { text: clock.now.toLocaleString(Qt.locale("en_GB"), "ddd d"); color: Look.sub }
                Say { text: clock.now.toLocaleString(Qt.locale("en_GB"), "HH:mm"); font.pixelSize: 15 }
                Say { text: "42°"; color: Look.sub }
            }
            // in the right corner
            Glass { id: right; readonly property real w: status.width + 34; stage: all; rim: 0.05; x: all.width - width; width: w + desk.f; height: desk.h + desk.f
                path: `M${w + desk.f},0 H0 A${desk.f},${desk.f} 0 0 1 ${desk.f},${desk.f} V${desk.h - desk.r} A${desk.r},${desk.r} 0 0 0 ${desk.f + desk.r},${desk.h} H${w} A${desk.f},${desk.f} 0 0 1 ${w + desk.f},${desk.h + desk.f} Z` }
            Row {
                id: status; x: all.width - width - 16; height: desk.h; spacing: 17
                Sign { name: "notifications" }
                Sign { name: "clipboard" }
                Sign { name: "wifi" }
                Sign { name: "bluetooth" }
                Row { height: parent.height; spacing: 6; Sign { name: "volume" } Say { text: "49"; color: Look.sub } }
                Row { height: parent.height; spacing: 7; Rectangle { width: 17; height: 17; radius: 8.5; anchors.verticalCenter: parent.verticalCenter; color: "transparent"; border.width: 2.5; border.color: Look.text } Say { text: "100"; color: Look.sub } }
            }
        }
        // the dock grows out of the bottom edge, with the terminal open
        Item {
            visible: desk.part === "dock"; anchors.fill: parent
            Glass { id: dock; readonly property real w: 76; stage: all; rim: 0.05; width: w + 2 * desk.f; height: 72; x: Math.round((all.width - width) / 2); y: all.height - height
                path: `M0,72 A${desk.f},${desk.f} 0 0 0 ${desk.f},${72 - desk.f} V20 A20,20 0 0 1 ${desk.f + 20},0 H${desk.f + w - 20} A20,20 0 0 1 ${desk.f + w},20 V${72 - desk.f} A${desk.f},${desk.f} 0 0 0 ${w + 2 * desk.f},72 Z` }
            Rectangle { x: dock.x + (dock.width - 40) / 2; y: dock.y + 14; width: 40; height: 40; radius: 10; color: "#b7bdf8"
                Rectangle { x: 7; y: 6; width: 26; height: 28; topLeftRadius: 13; topRightRadius: 13; bottomLeftRadius: 5; bottomRightRadius: 5; color: "#24273a"
                    Rectangle { x: 3; y: 3; width: 20; height: 22; topLeftRadius: 10; topRightRadius: 10; bottomLeftRadius: 3; bottomRightRadius: 3; color: "#e6e9f5"
                        Text { anchors.horizontalCenter: parent.horizontalCenter; y: 3; text: ">_"; color: "#24273a"; font.family: Look.bar; font.pixelSize: 11; font.weight: 700 } } } }
            Row { anchors.horizontalCenter: dock.horizontalCenter; y: dock.y + 60; spacing: 3; Repeater { model: 3; Rectangle { width: 4; height: 4; radius: 2; color: Qt.alpha(Look.text, 0.55) } } }
        }
    }
}
