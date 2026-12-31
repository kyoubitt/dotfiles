import QtQuick
import qs.services
import qs.modules.bars

// Focus, stopwatch and timer beside each other. A click starts or pauses, a right click sets it back; the wheel changes the timer.
CardFrame {
    id: root
    implicitWidth: 380; implicitHeight: 176
    function clock(s: int): string { const h = Math.floor(s / 3600), two = n => String(n).padStart(2, "0"); return (h > 0 ? h + ":" : "") + two(Math.floor(s % 3600 / 60)) + ":" + two(s % 60) }
    component One: Item {
        id: one
        property string name; property string time; property bool going; property bool used; property real level: 0
        signal tapped(); signal back(); signal turned(int by)
        width: 64; height: 118
        Arc {
            anchors.horizontalCenter: parent.horizontalCenter; width: 62; height: 62; thick: 4; level: one.level; color: BarStyle.accent
            BarButton { id: b; anchors.centerIn: parent; width: 38; height: 38; radius: 19; toggled: one.going; onTapped: one.tapped(); onSecondary: one.back(); BarIcon { anchors.centerIn: parent; name: one.going ? "pause" : "play_arrow"; fill: 1; size: 20; color: b.ink } }
        }
        BarText { anchors.horizontalCenter: parent.horizontalCenter; y: 68; text: one.time; font.pixelSize: BarStyle.px(16); font.weight: Font.Normal; font.features: { "tnum": 1 } color: one.used ? BarStyle.text : BarStyle.subtext }
        CardLabel { anchors.horizontalCenter: parent.horizontalCenter; y: 94; text: one.name }
        WheelHandler { onWheel: e => one.turned(e.angleDelta.y > 0 ? 60 : -60) }
    }
    Item {
        anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 118; anchors.verticalCenterOffset: 2
        One { x: -2; name: "Focus"; time: root.clock(Focus.left); going: Focus.on && !Focus.paused; used: Focus.on; level: Focus.on ? Focus.level : 0; onTapped: if (Focus.on) Focus.pause(); else Focus.start(Focus.usual); onBack: Focus.stop() }
        One { anchors.horizontalCenter: parent.horizontalCenter; anchors.horizontalCenterOffset: -23; name: "Stopwatch"; time: root.clock(Math.floor(TimerService.stopwatchTime / 100)); going: TimerService.stopwatchRunning && !TimerService.stopwatchPaused; used: TimerService.stopwatchTime > 0; level: used ? TimerService.stopwatchTime / 100 % 60 / 60 : 0; onTapped: TimerService.toggleStopwatch(); onBack: TimerService.stopwatchReset() }
        One { anchors { right: parent.right; rightMargin: 42 } name: "Timer"; time: root.clock(TimerService.countdownSecondsLeft); going: TimerService.countdownRunning && !TimerService.countdownPaused; used: TimerService.countdownRunning; level: used ? TimerService.countdownSecondsLeft / Math.max(1, TimerService.countdownDuration) : 0; onTapped: TimerService.toggleCountdown(); onBack: TimerService.resetCountdown(); onTurned: by => { if (!TimerService.countdownRunning) TimerService.adjustCountdownDuration(by) } }
    }
}
