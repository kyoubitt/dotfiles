import QtQuick
import qs.services
import qs.modules.bars
import qs.modules.bars.ilya as Ilya

// The weather in full: now, today's high and low, four readings, and the next hours with their chance of rain.
Rectangle {
    id: root
    anchors.fill: parent
    radius: LockTheme.clampedBorderRadius
    color: Qt.alpha(LockTheme.surface0, LockTheme.elementOpacity)

    readonly property var now: Weather.data
    readonly property bool ready: Ilya.Weather.isReady
    readonly property var hours: (now.hourly ?? []).slice(0, 6)

    // "05:12 PM" or "17:12", in the clock the rest of the shell uses
    function minutes(s: string): int {
        const m = /(\d+):(\d+)\s*([AP]M)?/i.exec(s ?? "")
        if (!m) return -1
        return (m[3] ? Number(m[1]) % 12 + (m[3].toUpperCase() === "PM" ? 12 : 0) : Number(m[1])) * 60 + Number(m[2])
    }
    function clock(min: int): string {
        if (min < 0) return "--:--"
        const h = Math.floor(min / 60), m = String(min % 60).padStart(2, "0")
        return Ilya.DateTime.is12Hour ? (h % 12 || 12) + ":" + m : String(h).padStart(2, "0") + ":" + m
    }
    function hour(h: int): string { return Ilya.DateTime.is12Hour ? (h % 12 || 12) + (h < 12 ? " AM" : " PM") : String(h).padStart(2, "0") + ":00" }
    readonly property int minute: Ilya.DateTime.now.getHours() * 60 + Ilya.DateTime.now.getMinutes()
    readonly property int up: minutes(now.sunrise)
    readonly property int down: minutes(now.sunset)
    readonly property bool day: up >= 0 && minute >= up && minute < down

    component Words: Text { font.family: LockTheme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; color: LockTheme.subtext0; elide: Text.ElideRight }
    function dark(h: int): bool { return up >= 0 && (h * 60 + 60 <= up || h * 60 >= down) }

    Words { anchors.centerIn: parent; visible: !root.ready; text: "No weather yet" }

    Item {
        anchors.fill: parent
        anchors.margins: 16
        visible: root.ready

        // ---- now
        WeatherIcon { id: sky; y: 2; size: 58; kind: Weather.kind(root.now.wCode); night: !root.day }
        Words {
            id: temp
            anchors { left: sky.right; leftMargin: 12; verticalCenter: sky.verticalCenter }
            text: Math.round(parseFloat(Ilya.Weather.currentTemp)) + "°"; font.pixelSize: 46; font.weight: Font.DemiBold; color: LockTheme.text
        }
        Column {
            anchors { left: temp.right; leftMargin: 12; right: parent.right; verticalCenter: sky.verticalCenter }
            spacing: 2
            Words { width: parent.width; horizontalAlignment: Text.AlignRight; text: root.now.city ?? ""; font.pixelSize: 16; font.weight: Font.Bold; color: LockTheme.text }
            Words { width: parent.width; horizontalAlignment: Text.AlignRight; text: Weather.kind(root.now.wCode).name }
            Words { width: parent.width; horizontalAlignment: Text.AlignRight; visible: root.now.high !== undefined; text: "High " + root.now.high + "  Low " + root.now.low }
        }

        // ---- four readings
        Row {
            id: facts
            y: 76
            spacing: 6
            Repeater {
                model: [
                    { sign: "device_thermostat", name: "Feels like", value: parseInt(root.now.tempFeelsLike) + "°" },
                    { sign: "water_drop", name: "Humidity", value: root.now.humidity },
                    { sign: "air", name: "Wind", value: root.now.wind },
                    root.day ? { sign: "wb_twilight", name: "Sunset", value: root.clock(root.down) } : { sign: "wb_twilight", name: "Sunrise", value: root.clock(root.up) }
                ]
                Rectangle {
                    required property var modelData
                    width: (root.width - 32 - 18) / 4; height: 50; radius: 10
                    color: Qt.alpha(LockTheme.text, 0.06)
                    Column {
                        anchors.centerIn: parent
                        spacing: 2
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 4
                            BarIcon { anchors.verticalCenter: parent.verticalCenter; name: modelData.sign; size: 14; fill: 1; color: LockTheme.subtext0 }
                            Words { text: modelData.name; font.pixelSize: 11 }
                        }
                        Words { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.value ?? "--"; font.pixelSize: 14; font.weight: Font.DemiBold; color: LockTheme.text }
                    }
                }
            }
        }

        // ---- the next hours
        Row {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            Repeater {
                model: root.hours
                Column {
                    required property var modelData
                    width: (root.width - 32) / Math.max(1, root.hours.length)
                    spacing: 1
                    Words { anchors.horizontalCenter: parent.horizontalCenter; text: root.hour(modelData.hour); font.pixelSize: 11 }
                    WeatherIcon { anchors.horizontalCenter: parent.horizontalCenter; size: 30; kind: Weather.kind(modelData.code); night: root.dark(modelData.hour) }
                    Words { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.temp + "°"; font.pixelSize: 14; font.weight: Font.DemiBold; color: LockTheme.text }
                    Words { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.rain + "%"; font.pixelSize: 11; color: modelData.rain >= 30 ? "#7cc0ff" : LockTheme.subtext0 }
                }
            }
        }
    }
}
