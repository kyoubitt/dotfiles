pragma Singleton

import QtQuick
import Quickshell
import qs.modules.common

// A stopwatch and a countdown. Both only remember when they began, so they are right after a restart too; a pause turns that
// into how long they had run. Focus has a service of its own.
Singleton {
    id: root

    readonly property var watch: Persistent.states.timer.stopwatch
    readonly property var count: Persistent.states.timer.countdown
    // what an older version has left behind counts from another day
    function ran(it: var, now: real): real { const t = it.paused ? it.start : now - it.start; return !it.running || t < 0 || t > 3e8 ? 0 : t }
    function flip(it: var, now: real): void { const t = ran(it, now); it.start = it.paused ? now - t : t; it.paused = !it.paused }
    readonly property bool ready: Persistent.ready
    onReadyChanged: { lookWatch(); lookCount() }

    // ---- the stopwatch, in hundredths
    readonly property bool stopwatchRunning: watch.running
    readonly property bool stopwatchPaused: watch.paused
    readonly property var stopwatchLaps: watch.laps
    property int stopwatchTime: 0
    function hundredths(): real { return Math.floor(Date.now() / 10) }
    function lookWatch(): void { stopwatchTime = ran(watch, hundredths()) }
    Timer { interval: 33; repeat: true; running: root.stopwatchRunning && !root.stopwatchPaused; onTriggered: root.lookWatch() }
    function toggleStopwatch(): void {
        if (watch.running) flip(watch, hundredths())
        else { watch.laps = []; watch.paused = false; watch.start = hundredths(); watch.running = true }
        lookWatch()
    }
    function stopwatchRecordLap(): void { watch.laps = [...watch.laps, stopwatchTime] }
    function stopwatchReset(): void { watch.running = false; watch.paused = false; watch.laps = []; lookWatch() }

    // ---- the countdown, in seconds
    readonly property bool countdownRunning: count.running
    readonly property bool countdownPaused: count.paused
    readonly property int countdownDuration: count.duration
    property int countdownSecondsLeft: 0
    function seconds(): real { return Math.floor(Date.now() / 1000) }
    function lookCount(): void {
        countdownSecondsLeft = Math.max(0, count.duration - ran(count, seconds()))
        if (count.running && countdownSecondsLeft === 0) ring()
    }
    function ring(): void {
        resetCountdown()
        Quickshell.execDetached(["notify-send", "-a", "Shell", "-i", "alarm-symbolic", "Timer", "Time's up!"])
        if (Config.options?.sounds?.timer ?? false) Audio.playSystemSound("alarm-clock-elapsed")
    }
    SystemClock { precision: SystemClock.Seconds; enabled: root.countdownRunning && !root.countdownPaused; onDateChanged: root.lookCount() }
    function toggleCountdown(): void {
        if (count.running) flip(count, seconds())
        else { count.paused = false; count.start = seconds(); count.running = true }
        lookCount()
    }
    function resetCountdown(): void { count.running = false; count.paused = false; lookCount() }
    // longer or shorter, from a minute to a day; one that runs goes on from where it is
    function adjustCountdownDuration(by: int): void { count.duration = Math.max(60, Math.min(86400, count.duration + by)); lookCount() }
}
