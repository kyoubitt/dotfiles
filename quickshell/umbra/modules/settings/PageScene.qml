import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.modules.bars
import qs.modules.common
import qs.modules.lockScreen
import qs.services

// The picture at the top of a settings page: your own desktop, small, with the thing this page is about. It is drawn from
// the saved settings, so it changes while you change them.
Item {
    id: root
    property string show: "wallpaper"
    property string head: ""
    property string title: ""
    property string blurb: ""
    height: 196
    readonly property color ink: "#ffffff"
    readonly property bool dim: ["lock", "power", "launcher"].includes(show)
    readonly property bool bar: !["lock", "power", "wallpaper"].includes(show)
    function get(path: string, or: var): var { return Config.getNestedValue(path, or) }

    component Glass: Rectangle { radius: Math.min(BarStyle.radiusSheet, 14); color: Qt.alpha(BarStyle.surface, Math.max(0.55, BarStyle.glassTint)); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.10 * BarStyle.rim) }
    component Line: Rectangle { height: 5; radius: 2.5; color: Qt.alpha(BarStyle.text, 0.55) }
    component Dot: Rectangle { width: 7; height: 7; radius: 3.5; color: BarStyle.subtext }

    ClippingRectangle {
        id: screen
        anchors.fill: parent; radius: BarStyle.radiusLarge; color: "#000000"
        Image { anchors.fill: parent; source: WallpaperState.thumbUrl(WallpaperState.current) || "file://" + WallpaperState.current; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 1200 }
        Rectangle { anchors.fill: parent; color: "#000000"; opacity: root.dim ? 0.3 : 0 }
        // so the title reads on any picture
        Rectangle { width: parent.width * 0.62; height: parent.height; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.62) } GradientStop { position: 1; color: "transparent" } } }

        // ---- the bar, on every page that has one
        Item {
            id: strip
            visible: root.bar; width: parent.width
            readonly property real tall: Math.round(BarStyle.barHeight * (root.show === "bar" ? 0.84 : 0.55))
            readonly property bool whole: root.get("bars.top.look", "tabs") === "strip"
            GlassSheet { visible: strip.whole; width: parent.width; height: strip.tall; radius: 0; flare: 0; cornerStart: true; cornerEnd: true; color: BarStyle.glassClear }
            GlassSheet { id: tabL; bare: strip.whole; width: 104; height: strip.tall; cornerStart: true; radius: Math.min(BarStyle.radiusSheet, height / 2); flare: Math.min(BarStyle.flare, 10); color: BarStyle.glassClear
                Row { anchors.centerIn: parent; spacing: 5; Repeater { model: 4; Dot { required property int index; anchors.verticalCenter: parent.verticalCenter; width: index === 1 ? 20 : 7; color: index === 1 ? BarStyle.accent : BarStyle.subtext } } } }
            GlassSheet { bare: strip.whole; x: Math.round((parent.width - width) / 2); width: root.show === "bar" ? 150 : 84; height: strip.tall; radius: Math.min(BarStyle.radiusSheet, height / 2); flare: Math.min(BarStyle.flare, 10); color: BarStyle.glassClear
                BarText { anchors.centerIn: parent; font.pixelSize: root.show === "bar" ? 13 : 10; font.weight: Font.DemiBold
                    text: (root.show === "bar" && root.get("bars.top.clockShowDate", true) ? DateTime.shortDate + "  " : "") + DateTime.time + (root.show === "bar" && root.get("bars.top.showWeather", true) ? "  " + String(Weather.data.temp).replace(/[CF]$/, "") : "") } }
            GlassSheet { bare: strip.whole; x: parent.width - width; width: 92; height: strip.tall; cornerEnd: true; radius: Math.min(BarStyle.radiusSheet, height / 2); flare: Math.min(BarStyle.flare, 10); color: BarStyle.glassClear
                Row { anchors.centerIn: parent; spacing: 8; Repeater { model: ["notifications", "wifi", "volume_up"]; BarIcon { required property string modelData; name: modelData; size: root.show === "bar" ? 14 : 11; fill: 1 } } } }
        }

        // ---- the dock
        GlassSheet {
            visible: root.show === "dock"; edge: "bottom"
            readonly property int each: Math.round(root.get("iris.dock.iconSize", 40) * 0.8)
            width: 5 * (each + 8) + 20; height: each + 18; x: Math.round((parent.width - width) * 0.66); y: parent.height - height; color: BarStyle.glassClear
            Row { anchors.centerIn: parent; spacing: 8; Repeater { model: ["terminal", "folder", "language", "music_note", "chat"]
                Rectangle { required property string modelData; required property int index; width: parent.parent.each; height: width; radius: width * 0.28; color: index === 0 ? BarStyle.accent : BarStyle.cardHighSolid; BarIcon { anchors.centerIn: parent; name: parent.modelData; size: parent.width * 0.56; fill: 1; color: parent.index === 0 ? BarStyle.onAccent : BarStyle.text } } } }
        }

        // ---- the two side panels
        Repeater {
            model: root.show === "panels" ? ["left", "right"] : []
            GlassSheet {
                required property string modelData
                readonly property bool reachable: [modelData, "both"].includes(root.get("bars.sidebars.edgeSide", "both")) && root.get("bars.sidebars.edgeHover", true)
                edge: modelData; width: 92; height: 116; x: modelData === "left" ? parent.width - 330 : parent.width - width; y: 44; color: BarStyle.glass; opacity: 1
                visible: modelData === "right"
                Column { x: 12; y: 12; spacing: 9; width: parent.width - 24; Repeater { model: 4; Rectangle { required property int index; width: parent.width; height: 16; radius: 5; color: index === 0 ? BarStyle.accent : BarStyle.cardHigh } } }
            }
        }

        // ---- the locked screen, and the power menu
        Item {
            visible: root.show === "lock"; width: 330; height: parent.height; x: parent.width - width - 36
            BarText { anchors.horizontalCenter: parent.horizontalCenter; y: 6; text: Qt.formatTime(DateTime.clock.date, "hh:mm"); color: "#ffffff"; opacity: root.get("bars.lock.clock", "glass") === "glass" ? 0.8 : 1; font.family: BarStyle.displayFont; font.pixelSize: 44; font.weight: Font.Bold }
            Glass {
                id: mini
                readonly property bool l: root.get("bars.lock.weather", true) || root.get("bars.lock.system", true)
                readonly property bool r: root.get("lock.showNotifications", true) || root.get("bars.lock.music", true)
                x: l ? 0 : 100; width: 330 - (l ? 0 : 100) - (r ? 0 : 100); y: 66; height: 112
                Behavior on width { NumberAnimation { duration: BarStyle.motionNormal } }
                Behavior on x { NumberAnimation { duration: BarStyle.motionNormal } }
                Column { visible: mini.l; x: 8; y: 8; spacing: 6
                    Rectangle { visible: root.get("bars.lock.weather", true); width: 88; height: root.get("bars.lock.system", true) ? 42 : 96; radius: 6; color: BarStyle.cardHigh; BarIcon { anchors.centerIn: parent; name: "partly_cloudy_day"; size: 20; fill: 1; color: BarStyle.accent } }
                    Grid { visible: root.get("bars.lock.system", true); columns: 2; spacing: 6; Repeater { model: 4; Rectangle { width: 41; height: root.get("bars.lock.weather", true) ? 21 : 45; radius: 5; color: BarStyle.cardHigh; Rectangle { anchors.centerIn: parent; width: 11; height: 11; radius: 6; color: "transparent"; border.width: 2; border.color: BarStyle.accent } } } }
                }
                Item { x: (mini.l ? 100 : 0); width: 130; height: parent.height
                    LockAvatar { anchors.horizontalCenter: parent.horizontalCenter; y: 10; size: 30 }
                    Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 50; width: 108; height: 15; radius: 8; color: BarStyle.cardHigh; Row { x: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 4; Repeater { model: 5; Dot { width: 5; height: 5 } } } }
                    BarIcon { anchors.horizontalCenter: parent.horizontalCenter; y: 76; name: "fingerprint"; size: 24; color: BarStyle.accent }
                }
                Column { visible: mini.r; x: parent.width - 96; y: 8; spacing: 6
                    Rectangle { visible: root.get("lock.showNotifications", true); width: 88; height: root.get("bars.lock.music", true) ? 62 : 96; radius: 6; color: BarStyle.cardHigh; Column { x: 8; y: 9; spacing: 8; Repeater { model: 3; Line { required property int index; width: [56, 40, 62][index] } } } }
                    Rectangle { visible: root.get("bars.lock.music", true); width: 88; height: root.get("lock.showNotifications", true) ? 28 : 96; radius: 6; color: BarStyle.cardHigh; BarIcon { anchors.centerIn: parent; name: "music_note"; size: 14; fill: 1; color: BarStyle.accent } }
                }
            }
        }
        Glass {
            visible: root.show === "power"; width: tiles.width + 28; height: 112; x: parent.width - width - 36; y: 42
            Behavior on width { NumberAnimation { duration: BarStyle.motionNormal } }
            Row { id: tiles; x: 14; y: 34; spacing: 8; Repeater {
                model: [{ v: "logout", i: "logout" }, { v: "lock", i: "lock" }, { v: "sleep", i: "bedtime" }, { v: "restart", i: "restart_alt" }, { v: "off", i: "power_settings_new" }].filter(a => ![...root.get("bars.power.hidden", [])].includes(a.v))
                Rectangle { required property var modelData; width: 52; height: 62; radius: 10; color: BarStyle.cardHigh; BarIcon { anchors.centerIn: parent; name: parent.modelData.i; size: 22; fill: 1; color: parent.modelData.v === "off" ? "#e5534b" : BarStyle.text } } } }
            Rectangle { x: 14; y: 10; width: 16; height: 16; radius: 8; color: BarStyle.accent } Line { x: 38; y: 15; width: 60 }
        }

        // ---- messages, the volume pop-up
        Glass {
            visible: root.show === "messages"
            readonly property bool corner: root.get("bars.notifications.engine", "bar") === "corner"
            width: 230; height: 62; x: corner ? parent.width - width - 14 : Math.round((parent.width - width) * 0.72); y: corner ? 34 : 28
            Behavior on x { NumberAnimation { duration: BarStyle.motionSlow; easing.type: BarStyle.settle } }
            Rectangle { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 36; height: 36; radius: 18; color: BarStyle.accent; BarIcon { anchors.centerIn: parent; name: "chat"; size: 18; fill: 1; color: BarStyle.onAccent } }
            BarText { x: 60; y: 12; text: "New message"; font.weight: Font.DemiBold } BarText { x: 60; y: 32; text: "This is how one looks"; color: BarStyle.subtext; font.pixelSize: 12 }
        }
        Glass {
            visible: root.show === "osd"; width: 190; height: 34; radius: 17; x: parent.width - width - 90; y: root.get("bars.osd.position", "bottom") === "top" ? 40 : parent.height - height - 22; opacity: root.get("bars.osd.enable", true) ? 1 : 0.25
            Behavior on y { NumberAnimation { duration: BarStyle.motionSlow; easing.type: BarStyle.settle } }
            BarIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: "volume_up"; size: 16; fill: 1 }
            Rectangle { x: 38; anchors.verticalCenter: parent.verticalCenter; width: 136; height: 6; radius: 3; color: BarStyle.cardHigh; Rectangle { width: 82; height: 6; radius: 3; color: BarStyle.accent } }
        }

        // ---- the launcher, screen capture, the equaliser, the weather
        Glass {
            visible: root.show === "launcher"; width: 270; height: 146; x: parent.width - width - 56; y: 32
            Rectangle { x: 10; y: 10; width: 250; height: 28; radius: 14; color: BarStyle.cardHigh; BarIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 14 } BarText { x: 32; anchors.verticalCenter: parent.verticalCenter; text: "10 km in miles"; font.pixelSize: 12 } }
            Column { x: 10; y: 46; spacing: 4; Repeater { model: [{ i: "straighten", t: "6.214 miles" }, { i: "settings", t: "Glass" }, { i: "folder", t: "Pictures" }]
                Rectangle { required property var modelData; required property int index; width: 250; height: 26; radius: 8; color: index === 0 ? BarStyle.accent : "transparent"; BarIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: parent.modelData.i; size: 14; fill: 1; color: parent.index === 0 ? BarStyle.onAccent : BarStyle.subtext } BarText { x: 32; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData.t; font.pixelSize: 12; color: parent.index === 0 ? BarStyle.onAccent : BarStyle.text } } } }
        }
        Item {
            visible: root.show === "shots"; x: parent.width - 330; y: 38; width: 270; height: 100
            Rectangle { anchors.fill: parent; color: Qt.rgba(1, 1, 1, 0.08); border.width: 2; border.color: BarStyle.accent }
            Repeater { model: 4; Rectangle { required property int index; width: 10; height: 10; radius: 5; color: "#ffffff"; border.width: 2; border.color: BarStyle.accent; x: index % 2 ? 265 : -5; y: index > 1 ? 95 : -5 } }
            Glass { anchors.horizontalCenter: parent.horizontalCenter; y: 112; width: 170; height: 32; radius: 16; Row { anchors.centerIn: parent; spacing: 12; Repeater { model: ["content_copy", "save", "edit", "blur_on", "videocam"]; BarIcon { required property string modelData; name: modelData; size: 16; fill: 1; color: modelData === "videocam" ? BarStyle.accent : BarStyle.text } } } }
        }
        Glass {
            visible: root.show === "eq"; width: 280; height: 140; x: parent.width - width - 48; y: 36; opacity: Equaliser.on ? 1 : 0.65
            Row { anchors.centerIn: parent; spacing: 13; Repeater { model: 10; Rectangle { required property int index; readonly property real k: 0.5 + (Equaliser.bands[index] ?? 0) / Equaliser.reach / 2; width: 12; height: 108; radius: 6; color: BarStyle.cardHigh
                Rectangle { anchors.bottom: parent.bottom; width: 12; height: Math.max(12, parent.height * parent.k); radius: 6; color: BarStyle.accent; Behavior on height { NumberAnimation { duration: BarStyle.ms(260); easing.type: Easing.OutCubic } } } } } }
        }
        Glass {
            visible: root.show === "weather"; width: 150; height: 150; radius: 75; x: parent.width - width - 90; y: 32
            Rectangle { anchors { fill: parent; margins: 10 } radius: 65; color: "transparent"; border.width: 5; border.color: BarStyle.cardHigh }
            Column { anchors.centerIn: parent; BarIcon { anchors.horizontalCenter: parent.horizontalCenter; name: Icons.getWeatherIcon(Weather.data.wCode, false) ?? "cloud"; size: 38; fill: 1; color: BarStyle.accent } BarText { anchors.horizontalCenter: parent.horizontalCenter; text: String(Weather.data.temp).replace(/[CF]$/, ""); font.pixelSize: 24; font.weight: Font.Bold } }
        }
        // the sun over the day, and a phone
        Item {
            visible: root.show === "extras"; x: parent.width - 320; y: 38; width: 280; height: 140
            Repeater { model: ["wb_twilight", "light_mode", "routine", "bedtime"]
                Glass { required property string modelData; required property int index; x: index * 46; y: [34, 8, 8, 34][index]; width: 40; height: 40; radius: 20
                    readonly property bool now: DayWallpaper.on && Math.max(0, ["morning", "day", "evening", "night"].indexOf(DayWallpaper.slot)) === index
                    color: now ? BarStyle.accent : Qt.alpha(BarStyle.surface, Math.max(0.55, BarStyle.glassTint)); opacity: root.get("bars.extras.day.on", false) ? 1 : 0.6
                    BarIcon { anchors.centerIn: parent; name: parent.modelData; size: 20; fill: 1; color: parent.now ? BarStyle.onAccent : BarStyle.text } } }
            Glass { x: 206; width: 70; height: 128; radius: 14; opacity: root.get("bars.extras.phone.on", false) ? 1 : 0.6
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 8; width: 18; height: 4; radius: 2; color: BarStyle.faint }
                BarIcon { anchors.horizontalCenter: parent.horizontalCenter; y: 34; name: "ring_volume"; size: 26; fill: 1; color: BarStyle.accent }
                Rectangle { x: 12; y: 84; width: 46; height: 8; radius: 4; color: BarStyle.cardHigh; Rectangle { width: 34; height: 8; radius: 4; color: BarStyle.accent } }
                Rectangle { x: 12; y: 100; width: 46; height: 14; radius: 7; color: BarStyle.cardHigh } }
        }
        Glass {
            visible: root.show === "text"; width: 240; height: 116; radius: BarStyle.radiusSheet; x: parent.width - width - 56; y: 46
            BarText { x: 20; y: 16; text: "Aa"; font.pixelSize: BarStyle.px(38); font.weight: Font.Bold } BarText { x: 20; y: 72; text: "The moon slides over the sun"; color: BarStyle.subtext }
        }
        Glass {
            visible: root.show === "clip"; width: 220; height: 140; x: parent.width - width - 40; y: 32
            Column { x: 10; y: 10; spacing: 6; Repeater { model: 3; Rectangle { required property int index; width: 200; height: 36; radius: 9; color: index === 0 ? BarStyle.cardHigh : BarStyle.card; Line { x: 12; y: 10; width: [120, 90, 150][parent.index] } Line { x: 12; y: 21; width: 60; opacity: 0.5 } } } }
        }
    }
    Column {
        x: 24; anchors { bottom: parent.bottom; bottomMargin: 20 } width: parent.width * 0.42
        BarText { visible: root.head !== root.title; text: root.head; color: Qt.rgba(1, 1, 1, 0.8); font.weight: Font.Medium }
        BarText { width: parent.width; wrapMode: Text.WordWrap; text: root.title; color: "#ffffff"; font.family: BarStyle.displayFont; font.pixelSize: BarStyle.px(28); font.weight: Font.Bold }
        BarText { visible: text !== ""; width: parent.width; wrapMode: Text.WordWrap; text: root.blurb; color: Qt.rgba(1, 1, 1, 0.85) }
    }
}
