import QtQuick
import Quickshell.Io
import qs.modules.common
import qs.services

// Today: the month with its events, the clock with the day's hours going round it, and the weather. Scroll over the ring or
// the weather to go through the days. It opens from the middle tab and is the only calendar and the only weather in the shell.
// The ring's motion (orbit, spin, depth) is after ilyamiro's serpantinum calendar (AGPL-3.0).
Item {
    id: root

    readonly property real contentHeight: 436
    implicitWidth: 1040; implicitHeight: contentHeight

    property date shown: new Date()
    property date selected: new Date()
    readonly property int weeks: Math.ceil((first + days) / 7)       // only the rows this month needs
    readonly property int first: (new Date(shown.getFullYear(), shown.getMonth(), 1).getDay() + 6) % 7
    readonly property int days: new Date(shown.getFullYear(), shown.getMonth() + 1, 0).getDate()
    readonly property var dayEvents: { Events.list; return Events.getEventsForDate(root.selected).slice().sort((a, b) => new Date(a.dateTime) - new Date(b.dateTime)) }
    readonly property var w: Weather.data
    readonly property bool hasWeather: !String(w?.temp ?? "--").startsWith("--")

    function sameDay(a: date, b: date): bool { return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate() }
    function step(n: int): void { root.shown = new Date(root.shown.getFullYear(), root.shown.getMonth() + n, 1) }
    function pad(n: int): string { return (n < 10 ? "0" : "") + n }

    // ---- which day the ring and the weather show: `goal` moves at once, `view` follows in the middle of the spin
    readonly property var forecast: (w?.daily ?? []).concat(Weather.extraDays ?? []).slice(0, 7)
    property int goal: 0
    property int view: 0
    property int heading: 1
    property real spin: 0
    property real shade: 1
    readonly property var day: forecast[view] ?? null
    readonly property var hours: {
        if (!day) return []
        if (view === 0) return (w.hourly ?? []).slice(0, 8).map((h, i) => i > 0 ? h : Object.assign({}, h, { temp: parseInt(w.temp), code: w.wCode }))
        return (day.steps ?? (w.steps ?? []).filter(s => s.day === day.date)).slice(0, 8)
    }
    readonly property var facts: {
        const h = root.hours, unit = Weather.useUSCS ? " mph" : " km/h", most = k => h.length ? Math.max(...h.map(x => Number(x[k] ?? 0))) : NaN
        const wrap = (v, u) => isNaN(v) ? "--" : Math.round(v) + u
        const mean = h.length ? h.reduce((a, x) => a + Number(x.humidity ?? 0), 0) / h.length : NaN
        if (root.view === 0) return [["air", "Wind", root.w.wind], ["humidity_percentage", "Humidity", root.w.humidity], ["umbrella", "Rain", wrap(most("rain"), "%")], ["thermostat", "Feels like", String(root.w.tempFeelsLike).replace(/[CF]$/, "")]]
        return [["air", "Wind", wrap(most("wind"), unit)], ["humidity_percentage", "Humidity", wrap(mean, "%")], ["umbrella", "Rain", wrap(most("rain"), "%")], ["thermostat", "Feels like", wrap(most("feels"), "°")]]
    }
    readonly property real wanted: view === 0 ? parseInt(w?.temp) || 0 : Number(day?.high ?? 0)
    property real counted: wanted
    Behavior on counted { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
    // clear skies after dark are a moon, not a sun
    function hourOf(t: string, other: real): real {
        const m = /(\d+):(\d+)\s*(AM|PM)?/i.exec(t ?? "")
        return m ? parseInt(m[1]) % (m[3] ? 12 : 24) + (/pm/i.test(m[3] ?? "") ? 12 : 0) + parseInt(m[2]) / 60 : other
    }
    readonly property real dawn: hourOf(w?.sunrise, 6)
    readonly property real dusk: hourOf(w?.sunset, 20)
    function skyIcon(code: var, hour: int): string {
        const c = parseInt(code), night = hour < dawn - 0.5 || hour >= dusk
        return night && c === 113 ? "bedtime" : night && c === 116 ? "partly_cloudy_night" : BarStyle.weatherIcon(code)
    }
    // the calendar and the weather point at the same day
    function pick(d: date): void { root.selected = d; const i = root.forecast.findIndex(f => root.sameDay(new Date(f.date + "T12:00:00"), d)); if (i >= 0) toDay(i) }
    function toDay(n: int): void {
        const to = Math.max(0, Math.min(root.forecast.length - 1, n))
        if (to === root.goal) return
        root.heading = to > root.goal ? 1 : -1
        root.goal = to
        root.selected = new Date(root.forecast[to].date + "T12:00:00")
        turn.restart()
    }
    SequentialAnimation {
        id: turn
        ParallelAnimation {
            NumberAnimation { target: root; property: "spin"; to: -70 * root.heading; duration: 170; easing.type: Easing.InCubic }
            NumberAnimation { target: root; property: "shade"; to: 0; duration: 170; easing.type: Easing.InQuad }
        }
        ScriptAction { script: { root.view = root.goal; root.spin = 80 * root.heading } }
        ParallelAnimation {
            NumberAnimation { target: root; property: "spin"; to: 0; duration: 520; easing.type: Easing.OutQuint }
            NumberAnimation { target: root; property: "shade"; to: 1; duration: 260 }
        }
    }
    // `ipc call today day <0-6>`
    IpcHandler { target: "today"; function day(n: int): void { root.toDay(n) } }
    // a mouse wheel moves one step a notch; a touchpad has to travel as far
    component Notches: WheelHandler {
        property real travelled: 0
        signal notch(int by)
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: e => {
            travelled += e.angleDelta.y !== 0 ? e.angleDelta.y : e.angleDelta.x
            if (Math.abs(travelled) < 120) return
            notch(travelled > 0 ? -1 : 1)
            travelled = 0
        }
    }

    // ---- the month
    Item {
        id: month
        x: 24; y: 10; width: 266; height: 70 + root.weeks * 36

        BarText {
            x: 10; height: 30; text: Qt.formatDate(root.shown, "MMMM yyyy"); font.pixelSize: 15; font.weight: Font.Bold
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.shown = new Date(); root.pick(new Date()) } }
        }
        Row {
            anchors.right: parent.right; spacing: 2
            PanelButton { tone: "plain"; size: 30; icon: "chevron_left"; tip: "Previous month"; onTapped: root.step(-1) }
            PanelButton { tone: "plain"; size: 30; icon: "chevron_right"; tip: "Next month"; onTapped: root.step(1) }
        }
        Row {
            y: 42
            Repeater {
                model: ["mo", "tu", "we", "th", "fr", "sa", "su"]
                delegate: BarText { required property string modelData; width: 38; horizontalAlignment: Text.AlignHCenter; text: modelData; font.pixelSize: 12; color: BarStyle.faint }
            }
        }
        Grid {
            y: 70; columns: 7
            Repeater {
                model: root.weeks * 7
                delegate: Item {
                    id: cell
                    required property int index
                    readonly property int day: index - root.first + 1
                    readonly property bool inside: day >= 1 && day <= root.days
                    readonly property date when: new Date(root.shown.getFullYear(), root.shown.getMonth(), day)
                    readonly property bool today: root.sameDay(when, DateTime.clock.date)
                    readonly property bool picked: root.sameDay(when, root.selected)
                    readonly property bool busy: { Events.list; return Events.getEventsForDate(cell.when).length > 0 }
                    width: 38; height: 36
                    Rectangle {
                        anchors.fill: parent; anchors.margins: 2; radius: BarStyle.radiusSmall
                        color: cell.today ? BarStyle.accent : cell.picked ? BarStyle.cardHigh : dma.containsMouse ? BarStyle.card : "transparent"
                    }
                    BarText {
                        anchors.centerIn: parent; text: cell.when.getDate()
                        color: cell.today ? BarStyle.onAccent : cell.inside ? BarStyle.text : BarStyle.faint
                        font.weight: cell.today ? Font.Bold : Font.Normal
                    }
                    Rectangle { visible: cell.busy; width: 4; height: 4; radius: 2; anchors.horizontalCenter: parent.horizontalCenter; y: 28; color: cell.today ? BarStyle.onAccent : BarStyle.accent }
                    MouseArea { id: dma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.pick(cell.when); if (!cell.inside) root.shown = cell.when } }
                }
            }
        }
        Notches { onNotch: by => root.step(by) }
    }

    // ---- the chosen day's events
    Item {
        x: 24; y: month.y + month.height + 8; width: 266; height: parent.height - y - 20
        BarText { x: 10; text: Qt.formatDate(root.selected, "dddd d MMMM"); font.pixelSize: 12; color: BarStyle.subtext }

        Flickable {
            x: 10; y: 24; width: parent.width - 10; height: parent.height - 24 - 44; clip: true
            contentHeight: list.height; boundsBehavior: Flickable.StopAtBounds
            Column {
                id: list
                width: parent.width; spacing: 4
                BarText { visible: root.dayEvents.length === 0; text: "Nothing planned"; color: BarStyle.faint }
                Repeater {
                    model: root.dayEvents
                    delegate: Item {
                        id: ev
                        required property var modelData
                        width: list.width; height: 40
                        Rectangle { width: 3; height: 32; y: 4; radius: 1.5; color: BarStyle.accent }
                        BarText { x: 14; y: 2; width: parent.width - 44; elide: Text.ElideRight; text: ev.modelData.title }
                        BarText { x: 14; y: 21; text: ev.modelData.allDay ? "all day" : Qt.formatTime(new Date(ev.modelData.dateTime), "hh:mm"); font.pixelSize: 11; color: BarStyle.subtext }
                        HoverHandler { id: evh }
                        PanelButton { anchors { right: parent.right; verticalCenter: parent.verticalCenter } visible: evh.hovered; tone: "plain"; size: 28; iconSize: 16; icon: "close"; tip: "Delete"; onTapped: Events.remove(String(ev.modelData.id)) }
                    }
                }
            }
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width; height: 38; radius: BarStyle.radiusSmall
            color: add.activeFocus ? BarStyle.cardHigh : BarStyle.card
            BarText { x: 12; anchors.verticalCenter: parent.verticalCenter; visible: add.text === ""; text: "18:30 dinner"; color: BarStyle.faint }
            TextInput {
                id: add
                x: 12; width: parent.width - 24; height: parent.height; clip: true
                verticalAlignment: TextInput.AlignVCenter
                color: BarStyle.text; selectionColor: BarStyle.accent; selectedTextColor: BarStyle.onAccent
                font.family: BarStyle.displayFont; font.pixelSize: BarStyle.fontSize; renderType: Text.NativeRendering
                Keys.onEscapePressed: e => { if (text === "") e.accepted = false; else text = "" }
                onAccepted: {
                    const t = text.trim()
                    if (t === "") return
                    const m = /^(\d{1,2}:\d{2})\s+(.+)$/.exec(t)
                    const d = root.selected
                    Events.add(m ? m[2] : t, d.getFullYear() + "-" + (d.getMonth() + 1) + "-" + d.getDate(), m ? m[1] : "")
                    text = ""
                }
            }
        }
    }

    // ---- the clock, with the hours going round it
    Item {
        id: ring
        x: 306; y: 0; width: 428; height: parent.height - 10
        readonly property real rx: 184
        readonly property real ry: 150
        readonly property bool alive: visible && root.hasWeather
        Notches { onNotch: by => root.toDay(root.goal + by) }

        property real orbit: 0
        NumberAnimation on orbit { from: 0; to: 360; duration: 90000; loops: Animation.Infinite; running: ring.alive && root.view > 0 }
        property real sway: 0
        NumberAnimation on sway { from: 0; to: Math.PI * 2; duration: 9000; loops: Animation.Infinite; running: ring.alive && root.view === 0 }

        ShaderEffect {
            anchors.centerIn: parent
            visible: root.hasWeather
            width: 2 * ring.rx + 20; height: 2 * ring.ry + 20
            property vector2d itemSize: Qt.vector2d(width, height)
            property vector2d radii: Qt.vector2d(ring.rx, ring.ry)
            property vector2d dash: Qt.vector2d(3, 9)
            property real lineWidth: 1.5
            property color color: BarStyle.faint
            fragmentShader: Qt.resolvedUrl("ilya/assets/shaders/ui/dashed_ellipse.frag.qsb")
        }

        Column {
            anchors.centerIn: parent
            spacing: 2
            BarText { anchors.horizontalCenter: parent.horizontalCenter; text: DateTime.time.replace(/\s*[ap]m$/i, ""); font.pixelSize: 72; font.weight: Font.ExtraBold; font.letterSpacing: -2 }
            BarText {
                anchors.horizontalCenter: parent.horizontalCenter
                opacity: root.shade
                text: Qt.formatDate(root.day && root.view > 0 ? new Date(root.day.date + "T12:00:00") : DateTime.clock.date, "dddd d MMMM"); color: BarStyle.subtext
            }
        }

        Repeater {
            model: root.hours
            delegate: Item {
                id: hr
                required property var modelData
                required property int index
                readonly property bool now: root.view === 0 && index === 0
                // today starts with this hour in front and the rest follow round; other days go round slowly
                readonly property real rad: (90 - index * 360 / Math.max(1, root.hours.length) + (root.view > 0 ? ring.orbit : Math.sin(ring.sway + index) * 2) + root.spin) * Math.PI / 180
                readonly property real near: (Math.sin(rad) + 1) / 2
                width: 52; height: 80
                x: ring.width / 2 + Math.cos(rad) * ring.rx - width / 2
                y: ring.height / 2 + Math.sin(rad) * ring.ry - height / 2
                z: near
                scale: 0.8 + 0.25 * near
                opacity: root.shade * (0.55 + 0.45 * near)
                Rectangle { anchors.fill: parent; radius: BarStyle.radiusMedium; color: hr.now ? BarStyle.accent : BarStyle.cardHigh }
                // drawn as shapes, not on the pixel grid: these move and scale all the time
                BarText { anchors.horizontalCenter: parent.horizontalCenter; y: 8; renderType: Text.QtRendering; text: hr.now ? "now" : root.pad(hr.modelData.hour); font.pixelSize: 12; color: hr.now ? BarStyle.onAccent : BarStyle.subtext }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter; y: 28
                    text: root.skyIcon(hr.modelData.code, hr.now ? DateTime.clock.hours : hr.modelData.hour); color: hr.now ? BarStyle.onAccent : BarStyle.text
                    font.family: Appearance.font.family.iconMaterial; font.pixelSize: 22; font.variableAxes: ({ "FILL": 0, "wght": 500, "opsz": 24 })
                }
                BarText { anchors.horizontalCenter: parent.horizontalCenter; y: 55; renderType: Text.QtRendering; text: hr.modelData.temp + "°"; font.weight: Font.Bold; color: hr.now ? BarStyle.onAccent : BarStyle.text }
            }
        }
    }

    // ---- the weather
    Item {
        id: sky
        x: 750; y: 10; width: 266; height: parent.height - 30
        visible: root.hasWeather
        Notches { onNotch: by => root.toDay(root.goal + by) }

        BarText { x: 0; height: 30; text: root.goal === 0 ? "Today" : root.goal === 1 ? "Tomorrow" : Qt.formatDate(new Date((root.forecast[root.goal]?.date ?? "") + "T12:00:00"), "dddd"); font.pixelSize: 15; font.weight: Font.Bold }
        Row {
            anchors.right: parent.right; spacing: 2
            PanelButton { tone: "plain"; size: 30; icon: "chevron_left"; tip: "Day before"; opacity: root.goal > 0 ? 1 : 0.3; onTapped: root.toDay(root.goal - 1) }
            PanelButton { tone: "plain"; size: 30; icon: "chevron_right"; tip: "Next day"; opacity: root.goal < root.forecast.length - 1 ? 1 : 0.3; onTapped: root.toDay(root.goal + 1) }
        }

        BarText { id: temp; y: 32; text: Math.round(root.counted) + "°"; font.pixelSize: 56; font.weight: Font.ExtraBold; font.letterSpacing: -2 }
        Column {
            x: temp.width + 14; y: 48; width: parent.width - x; opacity: root.shade
            BarText { width: parent.width; elide: Text.ElideRight; text: BarStyle.weatherText(root.view === 0 ? root.w.wCode : root.day?.code) }
            BarText { width: parent.width; elide: Text.ElideRight; text: String(root.w.city ?? "").split(",")[0]; font.pixelSize: 12; color: BarStyle.subtext }
        }

        Grid {
            id: facts
            y: 108; columns: 2; spacing: 6
            Repeater {
                model: 4
                delegate: Rectangle {
                    id: fact
                    required property int index
                    readonly property var f: root.facts[index]
                    width: (sky.width - 6) / 2; height: 44; radius: BarStyle.radiusSmall; color: BarStyle.card
                    BarIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: fact.f[0]; size: 18; color: BarStyle.subtext }
                    BarText { x: 38; y: 5; text: fact.f[2]; opacity: root.shade; font.weight: Font.DemiBold }
                    BarText { x: 38; y: 24; text: fact.f[1]; font.pixelSize: 11; color: BarStyle.subtext }
                }
            }
        }

        // the days, each on the same scale from the coldest to the warmest; click one to see its hours
        Column {
            id: week
            y: 210
            readonly property real lo: Math.min(...root.forecast.map(d => Number(d.low)))
            readonly property real hi: Math.max(...root.forecast.map(d => Number(d.high)))
            Repeater {
                model: root.forecast
                delegate: Item {
                    id: dr
                    required property var modelData
                    required property int index
                    readonly property bool on: index === root.goal
                    width: sky.width; height: 28
                    Rectangle { anchors.fill: parent; anchors.leftMargin: -10; anchors.rightMargin: -10; radius: BarStyle.radiusSmall; color: dr.on ? BarStyle.cardHigh : dayMa.containsMouse ? BarStyle.card : "transparent" }
                    BarText { anchors.verticalCenter: parent.verticalCenter; text: dr.index === 0 ? "today" : Qt.formatDate(new Date(dr.modelData.date + "T12:00:00"), "ddd").toLowerCase(); color: dr.on ? BarStyle.text : BarStyle.subtext }
                    BarIcon { x: 54; anchors.verticalCenter: parent.verticalCenter; name: BarStyle.weatherIcon(dr.modelData.code); size: 18; fill: 1; color: dr.on ? BarStyle.text : BarStyle.subtext }
                    BarText { x: 80; width: 36; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; text: dr.modelData.low + "°"; color: BarStyle.subtext }
                    Rectangle {
                        id: rail
                        x: 128; width: parent.width - 128 - 44; height: 4; radius: 2; anchors.verticalCenter: parent.verticalCenter; color: BarStyle.cardHigh
                        readonly property real unit: width / Math.max(1, week.hi - week.lo)
                        Rectangle { height: 4; radius: 2; color: BarStyle.accent; x: rail.unit * (dr.modelData.low - week.lo); width: Math.max(4, rail.unit * (dr.modelData.high - dr.modelData.low)) }
                    }
                    BarText { width: 36; anchors { right: parent.right; verticalCenter: parent.verticalCenter } horizontalAlignment: Text.AlignRight; text: dr.modelData.high + "°" }
                    MouseArea { id: dayMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toDay(dr.index) }
                }
            }
        }
    }
    Column {
        visible: !root.hasWeather
        x: 750; width: 266; anchors.verticalCenter: parent.verticalCenter; spacing: 8
        BarText { width: parent.width; wrapMode: Text.Wrap; text: Weather.enabled ? "No weather yet. It needs the internet, or a city in Settings." : "Weather is off. Turn it on in Settings."; color: BarStyle.subtext }
        BarButton { visible: Weather.enabled; width: 100; height: 34; onTapped: Weather.getData(); BarText { anchors.centerIn: parent; text: "Try again" } }
    }
}
