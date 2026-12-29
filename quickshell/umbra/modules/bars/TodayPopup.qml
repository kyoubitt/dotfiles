import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell.Io
import qs.modules.common
import qs.services

// Today: the clock with the day's hours going round it, and the weather in depth beside it, all of it standing in the sky
// of the hour in front of the ring (shaders/sky.frag). Scroll to go through the days,
// drag the ring round to look at another hour, and hold a part (or one of the four values) to move it somewhere else.
// Keys: left and right turn the ring, up and down change the day, Home is now, Tab picks a part and Shift+arrows move it.
// The month with its events can be put beside them (Settings, bars.today.calendar).
// The ring's motion (orbit, spin, depth) is after ilyamiro's serpantinum calendar (AGPL-3.0).
Item {
    id: root

    readonly property real contentHeight: 460
    readonly property real contentWidth: 32 + order.reduce((sum, k) => sum + blocks[k] + 16, 0)
    implicitWidth: contentWidth; implicitHeight: contentHeight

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

    // ---- the order of the three parts and of the four small boxes; hold one to pick it up (bars.today)
    readonly property var blocks: ({ calendar: 266, ring: 520, weather: 316 })
    readonly property var parts: (Config.options?.bars?.today?.calendar ?? false) ? ["calendar", "ring", "weather"] : ["ring", "weather"]
    onPartsChanged: order = tidy(Config.options?.bars?.today?.order, parts)
    function tidy(list: var, known: var): var { const l = [...(list ?? [])].filter((k, i, a) => known.includes(k) && a.indexOf(k) === i); return l.concat(known.filter(k => !l.includes(k))) }
    property var order: tidy(Config.options?.bars?.today?.order, parts)
    property var factOrder: tidy(Config.options?.bars?.today?.facts, ["feels", "wind", "humidity", "rain"])
    property string lifted: ""
    // letting a block go is not a click on what was under it
    property bool quiet: false
    onLiftedChanged: if (lifted !== "") { unhush.stop(); quiet = true } else unhush.restart()
    Timer { id: unhush; interval: 60; onTriggered: root.quiet = false }
    function slotX(key: string): real { let x = 24; for (const k of root.order) { if (k === key) return x; x += root.blocks[k] + 16 } return x }
    function moved(list: var, key: string, to: int): var { const l = list.filter(k => k !== key); l.splice(to, 0, key); return l }
    Connections {
        target: Config.options?.bars?.today ?? null
        function onOrderChanged() { root.order = root.tidy(Config.options.bars.today.order, root.parts) }
        function onFactsChanged() { root.factOrder = root.tidy(Config.options.bars.today.facts, ["feels", "wind", "humidity", "rain"]) }
    }
    // press and hold, then drag; a press that moves first belongs to whatever is underneath
    component Hold: PointHandler {
        id: hold
        required property string key
        property int wait: 250
        readonly property bool up: root.lifted === key
        readonly property real dx: up ? point.scenePosition.x - point.scenePressPosition.x : 0
        readonly property real dy: up ? point.scenePosition.y - point.scenePressPosition.y : 0
        signal dropped()
        acceptedButtons: Qt.LeftButton
        property Timer clock: Timer { interval: hold.wait; onTriggered: if (hold.active && root.lifted === "") root.lifted = hold.key }
        onActiveChanged: {
            if (active) { clock.restart(); return }
            clock.stop()
            if (up) { dropped(); root.lifted = "" }
        }
        onPointChanged: if (!up && clock.running && Math.hypot(point.scenePosition.x - point.scenePressPosition.x, point.scenePosition.y - point.scenePressPosition.y) > 6) clock.stop()
    }
    component Block: Item {
        id: block
        required property string key
        default property alias inside: content.data
        width: root.blocks[key]; height: root.contentHeight
        visible: root.parts.includes(key)
        property real grabbedX: 0
        z: grip.up ? 5 : 0
        x: grip.up ? grabbedX + grip.dx : root.slotX(key)
        Behavior on x { enabled: !grip.up; NumberAnimation { duration: BarStyle.motionNormal; easing.type: BarStyle.settle; easing.overshoot: BarStyle.give } }
        scale: grip.up ? 1.02 : 1
        Behavior on scale { NumberAnimation { duration: BarStyle.motionFast } }
        onXChanged: {
            if (!grip.up) return
            const mid = x + width / 2
            let at = 0, left = 24
            for (const k of root.order.filter(k => k !== key)) { if (mid > left + root.blocks[k] / 2) at++; left += root.blocks[k] + 16 }
            if (root.order.indexOf(key) !== at) root.order = root.moved(root.order, key, at)
        }
        Rectangle {
            anchors { fill: parent; leftMargin: -8; rightMargin: -8; topMargin: 2; bottomMargin: 10 }
            radius: BarStyle.radiusLarge; color: grip.up ? BarStyle.cardHighSolid : "transparent"; opacity: grip.up ? 0.9 : root.chosen === block.key ? 1 : 0
            border.width: 2; border.color: root.chosen === block.key ? BarStyle.focusRing : "transparent"
            Behavior on opacity { NumberAnimation { duration: BarStyle.motionFast } }
        }
        Item { id: content; anchors.fill: parent }
        Hold {
            id: grip
            key: block.key
            onUpChanged: if (up) block.grabbedX = root.slotX(block.key)
            onDropped: Config.setNestedValue("bars.today.order", root.order)
        }
    }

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
        const one = root.looking, today = root.view === 0
        return {
            wind: ["air", "Wind", one ? wrap(Number(one.wind), unit) : today ? root.w.wind : wrap(most("wind"), unit)],
            humidity: ["humidity_percentage", "Humidity", one ? wrap(Number(one.humidity), "%") : today ? root.w.humidity : wrap(mean, "%")],
            rain: ["umbrella", "Rain", one ? wrap(Number(one.rain), "%") : wrap(most("rain"), "%")],
            feels: ["thermostat", "Feels like", one ? wrap(Number(one.feels), "°") : today ? String(root.w.tempFeelsLike).replace(/[CF]$/, "") : wrap(most("feels"), "°")]
        }
    }
    // ---- the ring as a dial: how far it is turned, and the hour in front
    property real turned: 0
    readonly property real gap: 360 / Math.max(1, hours.length)
    readonly property int front: { const n = Math.max(1, hours.length); return ((Math.round(turned / gap) % n) + n) % n }
    readonly property var looking: front > 0 ? hours[front] ?? null : null        // null: now, or the whole day
    function rest(): void { roll.stop(); glide.to = Math.round(root.turned / root.gap) * root.gap; glide.restart() }
    function bring(i: int): void {
        roll.stop()
        let by = i * root.gap - root.turned
        by -= Math.round(by / 360) * 360
        glide.to = root.turned + by; glide.restart()
    }
    NumberAnimation { id: glide; target: root; property: "turned"; duration: BarStyle.ms(240); easing.type: BarStyle.settle; easing.overshoot: BarStyle.give }
    FrameAnimation {
        id: roll
        property real speed: 0          // degrees a second
        onTriggered: {
            root.turned += speed * frameTime
            speed *= Math.exp(-1.5 * frameTime)          // heavy: it rolls on for a while
            if (Math.abs(speed) < 45) root.rest()
        }
    }
    readonly property real wanted: looking ? Number(looking.temp) : view === 0 ? parseInt(w?.temp) || 0 : Number(day?.high ?? 0)
    property real counted: wanted
    Behavior on counted { NumberAnimation { duration: BarStyle.ms(200); easing.type: Easing.OutCubic } }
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
            NumberAnimation { target: root; property: "spin"; to: -70 * root.heading; duration: BarStyle.ms(80); easing.type: Easing.InCubic }
            NumberAnimation { target: root; property: "shade"; to: 0; duration: BarStyle.ms(80); easing.type: Easing.InQuad }
        }
        ScriptAction { script: { root.view = root.goal; roll.stop(); glide.stop(); root.turned = 0; root.spin = 80 * root.heading } }
        ParallelAnimation {
            NumberAnimation { target: root; property: "spin"; to: 0; duration: BarStyle.ms(260); easing.type: Easing.OutQuint }
            NumberAnimation { target: root; property: "shade"; to: 1; duration: BarStyle.ms(140) }
        }
    }
    // `ipc call today day <0-6>`
    IpcHandler { target: "today"; function day(n: int): void { root.toDay(n) } function hour(i: int): void { root.bring(i) } }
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

    // ---- keys
    property string chosen: ""             // the part Tab has picked
    property double stepped: 0
    focus: true
    onVisibleChanged: if (visible) { chosen = ""; forceActiveFocus() }
    Component.onCompleted: forceActiveFocus()
    // one hour on from wherever the ring is heading, so a held key rolls evenly
    function nudge(by: int): void {
        const at = glide.running ? glide.to : root.turned
        roll.stop(); glide.to = (Math.round(at / root.gap) + by) * root.gap; glide.restart()
    }
    function shift(dx: int, dy: int): void {
        if (chosen === "") chosen = "ring"
        if (root.parts.includes(chosen)) {
            const to = root.order.indexOf(chosen) + dx
            if (dx === 0 || to < 0 || to >= root.order.length) return
            root.order = root.moved(root.order, chosen, to)
            Config.setNestedValue("bars.today.order", root.order)
        } else {
            const at = root.factOrder.indexOf(chosen), col = at % 2 + dx, row = Math.floor(at / 2) + dy
            if (col < 0 || col > 1 || row < 0 || row > 1) return
            const l = root.factOrder.slice(), to = row * 2 + col
            l[at] = l[to]; l[to] = chosen
            root.factOrder = l
            Config.setNestedValue("bars.today.facts", l)
        }
    }
    Keys.onPressed: e => {
        const dx = e.key === Qt.Key_Right ? 1 : e.key === Qt.Key_Left ? -1 : 0, dy = e.key === Qt.Key_Down ? 1 : e.key === Qt.Key_Up ? -1 : 0
        if (dx !== 0 || dy !== 0) {
            if (e.modifiers & Qt.ShiftModifier) root.shift(dx, dy)
            else if (dx !== 0) root.nudge(dx)
            // a held key waits for the day it is on to show
            else if (!e.isAutoRepeat || Date.now() - root.stepped > 130) { root.stepped = Date.now(); root.toDay(root.goal + dy) }
        } else if (e.key === Qt.Key_Home) { root.chosen = ""; root.toDay(0); root.bring(0) }
        else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
            const all = [""].concat(root.order, root.factOrder), by = e.key === Qt.Key_Backtab || (e.modifiers & Qt.ShiftModifier) ? -1 : 1
            root.chosen = all[(all.indexOf(root.chosen) + by + all.length) % all.length]
        } else return
        e.accepted = true
    }

    // ---- the sky of the hour in front: every value glides to what that hour is like
    readonly property int skyCode: parseInt(looking ? looking.code : view === 0 ? w?.wCode : day?.code) || 113
    readonly property real skyHour: looking ? Number(looking.hour) : view === 0 ? DateTime.clock.hours + DateTime.clock.minutes / 60 : 13
    readonly property var air: {
        const c = skyCode, is = l => l.includes(c)
        const wet = is([176, 263, 266, 293, 296, 353, 185, 281, 182, 311, 317, 362, 374, 200, 386]) ? 0.4 : is([299, 302, 284, 314, 320, 350, 365, 377]) ? 0.7 : is([305, 308, 356, 359, 389]) ? 1 : 0
        const white = is([179, 323, 326, 368, 392]) ? 0.45 : is([227, 329, 332, 371]) ? 0.7 : is([230, 335, 338, 395]) ? 1 : is([182, 185, 281, 284, 311, 314, 317, 320, 350, 362, 365, 374, 377]) ? 0.35 : 0
        return { rain: wet, snow: white, storm: is([200, 386, 389, 392, 395]) ? 1 : 0, fog: is([143, 248, 260]) ? 1 : 0,
            cloud: c === 113 ? 0 : c === 116 ? 0.45 : c === 119 ? 0.75 : c === 122 ? 1 : is([143, 248, 260]) ? 0.3 : 0.85 }
    }
    ShaderEffect {
        id: heaven
        component Ease: NumberAnimation { duration: BarStyle.ms(420); easing.type: Easing.OutCubic }
        width: root.width; height: root.contentHeight
        visible: root.hasWeather
        readonly property real light: Math.max(0, Math.min(1, Math.min(root.skyHour - root.dawn + 0.8, root.dusk + 0.6 - root.skyHour) / 1.4))
        readonly property real along: light > 0.1 ? (root.skyHour - root.dawn) / Math.max(1, root.dusk - root.dawn) : ((root.skyHour - root.dusk + 24) % 24) / Math.max(1, 24 - root.dusk + root.dawn)
        readonly property real low_: 1 - Math.sin(Math.PI * Math.max(0, Math.min(1, along)))          // near the ground
        readonly property real hue: Math.max(0, BarStyle.accent.hsvHue)
        readonly property real much: BarStyle.accent.hsvSaturation
        function mix(a: color, b: color, t: real): color { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1) }
        property real time: 0
        property vector2d size: Qt.vector2d(width, height)
        property vector2d sun: Qt.vector2d(root.slotX("ring") + 520 * (0.08 + 0.84 * sunX), height * (0.17 + 0.42 * sunY))      // over the ring, never behind the numbers beside it
        property real sunX: Math.max(0, Math.min(1, along))
        property real sunY: low_
        property real night: 1 - light
        property real cloud: root.air.cloud
        property real rain: root.air.rain
        property real snow: root.air.snow
        property real fog: root.air.fog
        property real storm: root.air.storm
        property real wind: Math.min(1, (parseFloat(root.looking?.wind ?? root.w?.wind) || 0) / 45)
        property real pale: BarStyle.pale ? 1 : 0
        property real ends: Math.min(height, BarState.sheet("middle").drop || height)
        property real radius: BarStyle.radiusSheet
        property color high: pale > 0 ? Qt.hsva(hue, much * 0.25, 0.95 - 0.12 * night, 1) : Qt.hsva(hue, Math.min(0.8, much * 0.9 + 0.08), 0.42 - 0.30 * night, 1)
        property color low: pale > 0 ? Qt.hsva(hue, much * 0.12, 0.98, 1) : mix(Qt.hsva(hue, Math.min(0.7, much * 0.7), 0.30 - 0.18 * night, 1), Qt.color("#c0603a"), light * low_ * low_ * 0.45)
        property color lamp: mix(Qt.color("#ffd9a0"), Qt.color("#cfdcff"), night)
        Behavior on sunX { Ease {} }
        Behavior on sunY { Ease {} }
        Behavior on night { Ease {} }
        Behavior on cloud { Ease {} }
        Behavior on rain { Ease {} }
        Behavior on snow { Ease {} }
        Behavior on fog { Ease {} }
        Behavior on storm { Ease {} }
        Behavior on high { ColorAnimation { duration: BarStyle.ms(420) } }
        Behavior on low { ColorAnimation { duration: BarStyle.ms(420) } }
        fragmentShader: Qt.resolvedUrl("shaders/sky.frag.qsb")
        opacity: BarStyle.pale ? 0.7 : 1
        // it moves only while someone can see it, at half the screen's pace
        FrameAnimation { running: heaven.visible && root.visible && BarStyle.motion !== "off"; property real held: 0; onTriggered: { held += frameTime; if (held > 0.03) { heaven.time += Math.min(held, 0.1); held = 0 } } }
    }

    Block {
        key: "calendar"
    // ---- the month
    Item {
        id: month
        x: 0; y: 10; width: 266; height: 70 + root.weeks * 36

        BarText {
            x: 10; height: 30; text: Qt.formatDate(root.shown, "MMMM yyyy"); font.pixelSize: BarStyle.px(15); font.weight: Font.Bold
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (!root.quiet) { root.shown = new Date(); root.pick(new Date()) } }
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
                delegate: BarText { required property string modelData; width: 38; horizontalAlignment: Text.AlignHCenter; text: modelData; font.pixelSize: BarStyle.px(12); color: BarStyle.faint }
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
                    MouseArea { id: dma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (!root.quiet) { root.pick(cell.when); if (!cell.inside) root.shown = cell.when } }
                }
            }
        }
        Notches { onNotch: by => root.step(by) }
    }

    // ---- the chosen day's events
    Item {
        x: 0; y: month.y + month.height + 8; width: 266; height: parent.height - y - 20
        BarText { x: 10; text: Qt.formatDate(root.selected, "dddd d MMMM"); font.pixelSize: BarStyle.px(12); color: BarStyle.subtext }

        Flickable {
            x: 10; y: 24; width: parent.width - 10; height: parent.height - 24 - 44; clip: true
            contentHeight: list.height; boundsBehavior: Flickable.StopAtBounds; interactive: contentHeight > height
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
                        BarText { x: 14; y: 21; text: ev.modelData.allDay ? "all day" : Qt.formatTime(new Date(ev.modelData.dateTime), "hh:mm"); font.pixelSize: BarStyle.px(11); color: BarStyle.subtext }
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

    }

    // ---- the clock, with the hours going round it
    Block {
        key: "ring"
    Item {
        id: ring
        x: 0; y: 0; width: 520; height: parent.height - 14
        readonly property real rx: 218
        readonly property real ry: 160
        readonly property bool alive: visible && root.hasWeather
        Notches { onNotch: by => root.toDay(root.goal + by) }

        // drag it round like a dial; let go and it rolls on, then settles on an hour
        DragHandler {
            id: dial
            target: null; dragThreshold: 7
            property real last: 0
            property real at: 0
            property real speed: 0
            function angle(p: point): real { return Math.atan2((p.y - ring.height / 2) / ring.ry, (p.x - ring.width / 2) / ring.rx) * 180 / Math.PI }
            onActiveChanged: {
                if (root.quiet) return
                if (active) { glide.stop(); roll.stop(); last = angle(centroid.position); at = Date.now(); speed = 0; return }
                if (Date.now() - at < 60 && Math.abs(speed) > 60 && BarStyle.motion !== "off") { roll.speed = Math.max(-900, Math.min(900, speed)); roll.restart() }
                else root.rest()
            }
            onCentroidChanged: {
                if (!active || root.quiet) return
                const p = centroid.position, now = Date.now()
                if (Math.hypot((p.x - ring.width / 2) / ring.rx, (p.y - ring.height / 2) / ring.ry) < 0.2) return
                let by = angle(p) - last
                by -= Math.round(by / 360) * 360
                last += by; root.turned += by
                if (now > at) { speed = speed * 0.6 + by / (now - at) * 1000 * 0.4; at = now }
            }
        }
        TapHandler { onDoubleTapped: if (!root.quiet) { root.toDay(0); root.bring(0) } }
        HoverHandler { id: over; cursorShape: dial.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor }

        property real sway: 0
        NumberAnimation on sway { from: 0; to: Math.PI * 2; duration: 9000; loops: Animation.Infinite; running: ring.alive; paused: running && (!over.hovered || dial.active) }

        ShaderEffect {
            anchors.centerIn: parent
            visible: root.hasWeather; opacity: root.shade
            width: 2 * ring.rx + 80; height: 2 * ring.ry + 80
            property vector2d size: Qt.vector2d(width, height)
            property vector2d radii: Qt.vector2d(ring.rx, ring.ry)
            property real turned: (root.turned + root.spin) * Math.PI / 180
            property real hours: root.hours.length
            property color color: BarStyle.text
            property color lit: BarStyle.accent
            fragmentShader: Qt.resolvedUrl("shaders/dial.frag.qsb")
        }

        Column {
            anchors.centerIn: parent
            spacing: 2
            BarText { anchors.horizontalCenter: parent.horizontalCenter; text: DateTime.time.replace(/\s*[ap]m$/i, ""); font.pixelSize: BarStyle.px(92); font.weight: Font.ExtraBold; font.letterSpacing: -3 }
            BarText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.looking ? root.pad(root.looking.hour) + ":00, " + BarStyle.weatherText(root.looking.code).toLowerCase() : Qt.formatDate(root.day && root.view > 0 ? new Date(root.day.date + "T12:00:00") : DateTime.clock.date, "dddd d MMMM"); color: BarStyle.text; opacity: 0.85 * root.shade; font.pixelSize: BarStyle.px(17); font.weight: Font.DemiBold
            }
        }

        Repeater {
            model: root.hours
            delegate: Item {
                id: hr
                required property var modelData
                required property int index
                readonly property bool now: root.view === 0 && index === 0
                readonly property bool lit: index === root.front && (root.view === 0 || root.front > 0)
                // the first hour starts in front and the rest follow round
                readonly property real rad: (90 - index * 360 / Math.max(1, root.hours.length) + Math.sin(ring.sway + index) * 2 + root.turned + root.spin) * Math.PI / 180
                readonly property real near: (Math.sin(rad) + 1) / 2
                readonly property real close: Math.pow(near, 3)               // 1 only right in front
                width: 84; height: 104
                x: ring.width / 2 + Math.cos(rad) * ring.rx - width / 2
                y: ring.height / 2 + Math.sin(rad) * ring.ry - height / 2 - 6 * close
                z: near
                scale: 0.66 + 0.14 * near + 0.36 * close
                opacity: root.shade * (0.5 + 0.2 * near + 0.3 * close)
                TapHandler { onTapped: if (!root.quiet) root.bring(hr.index) }
                HoverHandler { id: hrh; cursorShape: Qt.PointingHandCursor }
                // its own light, once it stands in front
                Rectangle {
                    anchors.centerIn: parent; width: 96; height: 96; radius: 48; opacity: hr.close
                    gradient: null; color: "transparent"
                    RectangularShadow { anchors.fill: parent; radius: 48; blur: 46; spread: -14; color: Qt.alpha(BarStyle.accent, BarStyle.pale ? 0.35 : 0.42) }
                }
                // drawn as shapes, not on the pixel grid: these move and scale all the time
                BarText { anchors.horizontalCenter: parent.horizontalCenter; y: 5; renderType: Text.QtRendering; text: hr.now ? "now" : root.pad(hr.modelData.hour); font.pixelSize: BarStyle.px(15); font.weight: Font.DemiBold; color: BarStyle.text; opacity: hrh.hovered ? 1 : 0.8 }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter; y: 27
                    text: root.skyIcon(hr.modelData.code, hr.now ? DateTime.clock.hours : hr.modelData.hour); color: hr.lit ? BarStyle.accent : BarStyle.text
                    font.family: Appearance.font.family.iconMaterial; font.pixelSize: BarStyle.px(38); font.variableAxes: ({ "FILL": 1, "wght": 500, "opsz": 40 })
                    Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
                }
                BarText { anchors.horizontalCenter: parent.horizontalCenter; y: 70; renderType: Text.QtRendering; text: hr.modelData.temp + "°"; font.pixelSize: BarStyle.px(23); font.weight: Font.ExtraBold; color: BarStyle.text }
            }
        }
    }

    }

    // ---- the weather
    Block {
        key: "weather"
    Item {
        id: sky
        x: 0; y: 16; width: 316; height: parent.height - 36
        visible: root.hasWeather
        Notches { onNotch: by => root.toDay(root.goal + by) }

        BarText { x: 0; height: 30; text: (root.goal === 0 ? "Today" : root.goal === 1 ? "Tomorrow" : Qt.formatDate(new Date((root.forecast[root.goal]?.date ?? "") + "T12:00:00"), "dddd")) + (root.looking ? ", " + root.pad(root.looking.hour) + ":00" : ""); font.pixelSize: BarStyle.px(20); font.weight: Font.ExtraBold }
        Row {
            anchors.right: parent.right; spacing: 2
            PanelButton { tone: "plain"; size: 30; icon: "chevron_left"; tip: "Day before"; opacity: root.goal > 0 ? 1 : 0.3; onTapped: root.toDay(root.goal - 1) }
            PanelButton { tone: "plain"; size: 30; icon: "chevron_right"; tip: "Next day"; opacity: root.goal < root.forecast.length - 1 ? 1 : 0.3; onTapped: root.toDay(root.goal + 1) }
        }

        BarText { id: temp; y: 30; text: Math.round(root.counted) + "°"; font.pixelSize: BarStyle.px(78); font.weight: Font.ExtraBold; font.letterSpacing: -4 }
        Column {
            x: temp.width + 14; y: 58; width: parent.width - x; opacity: root.shade
            BarText { width: parent.width; elide: Text.ElideRight; text: BarStyle.weatherText(root.looking ? root.looking.code : root.view === 0 ? root.w.wCode : root.day?.code); font.pixelSize: BarStyle.px(18); font.weight: Font.Bold }
            BarText { width: parent.width; elide: Text.ElideRight; text: String(root.w.city ?? "").split(",")[0]; font.pixelSize: BarStyle.px(14); color: BarStyle.subtext }
        }

        Item {
            id: facts
            y: 136; width: parent.width; height: 92
            Repeater {
                model: ["feels", "wind", "humidity", "rain"]
                delegate: Rectangle {
                    id: fact
                    required property string modelData
                    readonly property var f: root.facts[modelData]
                    readonly property int at: root.factOrder.indexOf(modelData)
                    readonly property real slotX: (at % 2) * (width + 6)
                    readonly property real slotY: Math.floor(at / 2) * 46
                    property point from: Qt.point(0, 0)
                    width: (facts.width - 6) / 2; height: 44; radius: BarStyle.radiusMedium
                    color: pin.up ? BarStyle.cardHighSolid : "transparent"
                    z: pin.up ? 2 : 0; scale: pin.up ? 1.05 : 1
                    x: pin.up ? from.x + pin.dx : slotX
                    y: pin.up ? from.y + pin.dy : slotY
                    Behavior on x { enabled: !pin.up; NumberAnimation { duration: BarStyle.motionNormal; easing.type: BarStyle.settle; easing.overshoot: BarStyle.give } }
                    Behavior on y { enabled: !pin.up; NumberAnimation { duration: BarStyle.motionNormal; easing.type: BarStyle.settle; easing.overshoot: BarStyle.give } }
                    Behavior on scale { NumberAnimation { duration: BarStyle.motionFast } }
                    function place(): void {
                        if (!pin.up) return
                        const col = x + width / 2 > facts.width / 2 ? 1 : 0, row = y + height / 2 > 45 ? 1 : 0
                        if (row * 2 + col !== at) root.factOrder = root.moved(root.factOrder, modelData, row * 2 + col)
                    }
                    onXChanged: place()
                    onYChanged: place()
                    Hold {
                        id: pin
                        key: fact.modelData
                        onUpChanged: if (up) fact.from = Qt.point(fact.slotX, fact.slotY)
                        onDropped: Config.setNestedValue("bars.today.facts", root.factOrder)
                    }
                    border.width: root.chosen === modelData ? 2 : 0; border.color: BarStyle.focusRing
                    BarIcon { x: 0; anchors.verticalCenter: parent.verticalCenter; name: fact.f[0]; size: 24; fill: 1; color: BarStyle.accent }
                    BarText { x: 34; y: 1; text: fact.f[2]; opacity: root.shade; font.pixelSize: BarStyle.px(18); font.weight: Font.Bold }
                    BarText { x: 34; y: 24; text: fact.f[1]; font.pixelSize: BarStyle.px(13); color: BarStyle.subtext }
                }
            }
        }

        // the days as one line, from the coldest to the warmest; click one to see its hours
        Item {
            id: week
            y: 242; width: parent.width; height: parent.height - y
            readonly property int n: Math.max(1, root.forecast.length)
            readonly property real cell: width / n
            readonly property real lo: Math.min(...root.forecast.map(d => Number(d.low)))
            readonly property real hi: Math.max(...root.forecast.map(d => Number(d.high)))
            readonly property real top_: 74
            readonly property real deep: height - top_ - 26
            function py(v: var): real { return top_ + (hi - Number(v)) / Math.max(1, hi - lo) * deep }
            // a smooth line through the middle of every day, carried on to both edges
            function line(key: string, back: bool): string {
                const p = root.forecast.map((d, i) => [(i + 0.5) * cell, py(d[key])])
                if (p.length < 2) return ""
                if (back) p.reverse()
                let s = p[0][0] + "," + p[0][1]
                for (let i = 1; i < p.length; i++) { const m = (p[i - 1][0] + p[i][0]) / 2; s += " C" + m + "," + p[i - 1][1] + " " + m + "," + p[i][1] + " " + p[i][0] + "," + p[i][1] }
                return s
            }
            readonly property string warm: root.forecast.length > 1 ? "M" + line("high", false) : ""
            Rectangle {
                x: root.goal * week.cell; width: week.cell; height: parent.height; radius: BarStyle.radiusMedium; color: BarStyle.cardHigh
                Behavior on x { NumberAnimation { duration: BarStyle.motionNormal; easing.type: BarStyle.settle; easing.overshoot: BarStyle.give } }
            }
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer; visible: week.warm !== ""
                ShapePath {
                    strokeWidth: -1
                    fillGradient: LinearGradient { y1: week.top_; y2: week.top_ + week.deep; GradientStop { position: 0; color: Qt.alpha(BarStyle.accent, 0.42) } GradientStop { position: 1; color: Qt.alpha(BarStyle.accent, 0.04) } }
                    PathSvg { path: week.warm === "" ? "" : week.warm + " L" + week.line("low", true) + " Z" }
                }
                ShapePath { strokeWidth: 9; strokeColor: Qt.alpha(BarStyle.accent, 0.22); fillColor: "transparent"; capStyle: ShapePath.RoundCap; PathSvg { path: week.warm } }
                ShapePath { strokeWidth: 3; strokeColor: BarStyle.accent; fillColor: "transparent"; capStyle: ShapePath.RoundCap; PathSvg { path: week.warm } }
            }
            Repeater {
                model: root.forecast
                delegate: Item {
                    id: dr
                    required property var modelData
                    required property int index
                    readonly property bool on: index === root.goal
                    x: index * week.cell; width: week.cell; height: week.height
                    Rectangle { anchors.fill: parent; radius: BarStyle.radiusMedium; color: BarStyle.card; visible: dayMa.containsMouse && !dr.on }
                    BarText { anchors.horizontalCenter: parent.horizontalCenter; y: 7; text: Qt.formatDate(new Date(dr.modelData.date + "T12:00:00"), "ddd"); font.weight: dr.on ? Font.Bold : Font.DemiBold; color: dr.on ? BarStyle.text : BarStyle.subtext }
                    BarIcon { anchors.horizontalCenter: parent.horizontalCenter; y: 27; name: BarStyle.weatherIcon(dr.modelData.code); size: 20; fill: 1; color: dr.on ? BarStyle.accent : BarStyle.subtext }
                    Rectangle { visible: dr.on; width: 11; height: 11; radius: 5.5; x: parent.width / 2 - 5.5; y: week.py(dr.modelData.high) - 5.5; color: BarStyle.text; border.width: 3; border.color: BarStyle.accent }
                    BarText { anchors.horizontalCenter: parent.horizontalCenter; y: week.py(dr.modelData.high) - 24; text: dr.modelData.high + "°"; font.pixelSize: BarStyle.px(14); font.weight: Font.Bold }
                    BarText { anchors.horizontalCenter: parent.horizontalCenter; y: week.py(dr.modelData.low) + 5; text: dr.modelData.low + "°"; color: BarStyle.subtext }
                    MouseArea { id: dayMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (!root.quiet) root.toDay(dr.index) }
                }
            }
        }
    }
    Column {
        visible: !root.hasWeather
        x: 0; width: 266; anchors.verticalCenter: parent.verticalCenter; spacing: 8
        BarText { width: parent.width; wrapMode: Text.Wrap; text: Weather.enabled ? "No weather yet. It needs the internet, or a city in Settings." : "Weather is off. Turn it on in Settings."; color: BarStyle.subtext }
        BarButton { visible: Weather.enabled; width: 100; height: 34; onTapped: Weather.getData(); BarText { anchors.centerIn: parent; text: "Try again" } }
    }
    }
}
