import QtQuick

// A whole number whose digits roll like a counter: up when it grows, down when it shrinks.
Item {
    id: root
    property int value: 0
    property color color: BarStyle.text
    property int pixelSize: BarStyle.fontSize
    property int weight: Font.Normal
    property string suffix: ""
    property bool counting: false          // changes many times a second: it counts instead of rolling
    property int last: 0
    property int way: 1
    onValueChanged: { way = value >= last ? 1 : -1; last = value }
    Component.onCompleted: last = value
    implicitWidth: row.width; implicitHeight: probe.height
    TextMetrics { id: wide; font: probe.font; text: "0000000000" }
    readonly property real step: wide.advanceWidth / 10
    BarText { id: probe; visible: false; text: "0"; font.pixelSize: root.pixelSize; font.weight: root.weight; font.features: { "tnum": 1 } }
    Row {
        id: row
        Repeater {
            model: 3
            delegate: Item {
                id: place
                required property int index
                readonly property int unit: Math.pow(10, 2 - index)
                readonly property bool used: unit === 1 || root.value >= unit
                readonly property int digit: Math.floor(Math.max(0, root.value) / unit) % 10
                property real roll: 0
                property bool ready: false
                Component.onCompleted: { roll = digit; Qt.callLater(() => place.ready = true) }
                onDigitChanged: { const now = Math.round(roll), at = ((now % 10) + 10) % 10; let by = digit - at; if (root.way > 0 && by < 0) by += 10; if (root.way < 0 && by > 0) by -= 10; roll = now + by }
                Behavior on roll { enabled: place.ready && !root.counting; NumberAnimation { duration: BarStyle.ms(260); easing.type: Easing.OutCubic } }
                width: used ? Math.round(root.step * 0.92) : 0; height: probe.height; clip: true; visible: used
                readonly property int base: Math.floor(roll)
                Repeater {
                    model: 2
                    delegate: BarText {
                        required property int index
                        width: place.width; horizontalAlignment: Text.AlignHCenter
                        y: Math.round((index - (place.roll - place.base)) * probe.height)
                        text: String((((place.base + index) % 10) + 10) % 10)
                        font.pixelSize: root.pixelSize; font.weight: root.weight; font.features: { "tnum": 1 }; color: root.color
                    }
                }
            }
        }
        BarText { visible: root.suffix !== ""; text: root.suffix; font.pixelSize: root.pixelSize; font.weight: root.weight; color: root.color }
    }
}
