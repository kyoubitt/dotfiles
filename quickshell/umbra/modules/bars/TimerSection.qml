import QtQuick
import qs.services
import qs.modules.common

// Countdown and stopwatch, backed by the shell's TimerService (so they keep running with the panel closed).
Column {
    id: root

    property string tab: "countdown"
    spacing: 10

    function clock(sec: int): string {
        const m = Math.floor(sec / 60), s = sec % 60
        return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s
    }
    function stopwatchText(t: int): string {
        const cs = t % 100, s = Math.floor(t / 100) % 60, m = Math.floor(t / 6000)
        return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s + "." + (cs < 10 ? "0" : "") + cs
    }

    Row {
        spacing: 6
        Repeater {
            model: [{ id: "countdown", label: "Timer" }, { id: "stopwatch", label: "Stopwatch" }].concat(Focus.offered ? [{ id: "focus", label: "Focus" }] : [])
            delegate: Rectangle {
                required property var modelData
                readonly property bool on: root.tab === modelData.id
                width: (root.width - 12) / (Focus.offered ? 3 : 2); height: 30; radius: BarStyle.radiusSmall
                color: on ? BarStyle.accent : BarStyle.cardHigh
                Behavior on color { ColorAnimation { duration: BarStyle.ms(100) } }
                BarText { anchors.centerIn: parent; text: modelData.label; font.pixelSize: BarStyle.px(12); color: parent.on ? BarStyle.inkOnAccent : BarStyle.text }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.tab = modelData.id }
            }
        }
    }

    component Btn: Rectangle {
        id: b
        property string icon
        property bool primary: false
        signal tapped()
        width: primary ? 56 : 40; height: primary ? 56 : 40; radius: width / 2
        color: primary ? BarStyle.accent : (m.pressed ? BarStyle.border : BarStyle.cardHigh)
        Behavior on color { ColorAnimation { duration: BarStyle.ms(100) } }
        BarIcon { anchors.centerIn: parent; name: b.icon; size: primary ? 26 : 20; fill: 1; color: primary ? BarStyle.inkOnAccent : BarStyle.text }
        MouseArea { id: m; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: b.tapped() }
    }

    // Countdown
    Column {
        visible: root.tab === "countdown"
        width: parent.width
        spacing: 10
        BarText { anchors.horizontalCenter: parent.horizontalCenter; text: root.clock(TimerService.countdownSecondsLeft); font.pixelSize: BarStyle.px(40); font.weight: Font.DemiBold }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 12
            Btn { icon: "remove"; opacity: TimerService.countdownRunning ? 0.4 : 1; onTapped: if (!TimerService.countdownRunning) TimerService.adjustCountdownDuration(-60) }
            Btn { icon: TimerService.countdownRunning && !TimerService.countdownPaused ? "pause" : "play_arrow"; primary: true; onTapped: TimerService.toggleCountdown() }
            Btn { icon: "add"; opacity: TimerService.countdownRunning ? 0.4 : 1; onTapped: if (!TimerService.countdownRunning) TimerService.adjustCountdownDuration(60) }
            Btn { icon: "restart_alt"; onTapped: TimerService.resetCountdown() }
        }
    }

    // Stopwatch
    Column {
        visible: root.tab === "stopwatch"
        width: parent.width
        spacing: 10
        BarText { anchors.horizontalCenter: parent.horizontalCenter; text: root.stopwatchText(TimerService.stopwatchTime); font.pixelSize: BarStyle.px(36); font.weight: Font.DemiBold }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 12
            Btn { icon: "flag"; onTapped: TimerService.stopwatchRecordLap() }
            Btn { icon: TimerService.stopwatchRunning && !TimerService.stopwatchPaused ? "pause" : "play_arrow"; primary: true; onTapped: TimerService.toggleStopwatch() }
            Btn { icon: "restart_alt"; onTapped: TimerService.stopwatchReset() }
        }
        Repeater {
            model: (TimerService.stopwatchLaps ?? []).slice(-4).reverse()
            delegate: BarText { required property var modelData; required property int index; anchors.horizontalCenter: parent.horizontalCenter; text: "Lap " + ((TimerService.stopwatchLaps?.length ?? 0) - index) + "   " + root.stopwatchText(modelData); font.pixelSize: BarStyle.px(12); color: BarStyle.subtext }
        }
    }

    // Focus: the same one as in the quick panel and the launcher
    Column {
        visible: root.tab === "focus"
        width: parent.width
        spacing: 12
        BarText { anchors.horizontalCenter: parent.horizontalCenter; text: root.clock(Focus.left); font.pixelSize: BarStyle.px(40); font.weight: Font.DemiBold; font.features: ({ tnum: 1 }); color: Focus.on && !Focus.paused ? BarStyle.accent : BarStyle.text }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - 40; height: 4; radius: 2; color: BarStyle.cardHigh
            Rectangle { width: parent.width * Focus.level; height: 4; radius: 2; color: BarStyle.accent; Behavior on width { NumberAnimation { duration: BarStyle.ms(400) } } }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 12
            Btn { icon: "remove"; opacity: Focus.on ? 0.4 : 1; onTapped: if (!Focus.on) Config.options.bars.extras.focus.minutes = Math.max(5, Focus.usual - 5) }
            Btn { icon: Focus.on && !Focus.paused ? "pause" : "play_arrow"; primary: true; onTapped: Focus.on ? Focus.pause() : Focus.start(Focus.usual) }
            Btn { icon: "add"; onTapped: Focus.on ? Focus.more(5) : Config.options.bars.extras.focus.minutes = Math.min(180, Focus.usual + 5) }
            Btn { visible: Focus.on; icon: "stop"; onTapped: Focus.stop() }
        }
        BarText { anchors.horizontalCenter: parent.horizontalCenter; text: Focus.on ? (Focus.paused ? "Paused" : "Messages wait until you are done") : "Quiet minutes"; font.pixelSize: BarStyle.px(12); color: BarStyle.subtext }
    }
}
