pragma Singleton
pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common

import Quickshell
import Quickshell.Io
import QtQuick

/**
 * Countdown and stopwatch. Focus has its own service (Focus.qml).
 */
Singleton {
    id: root

    property bool stopwatchRunning: Persistent.states?.timer?.stopwatch?.running ?? false
    property bool stopwatchPaused: Persistent.states?.timer?.stopwatch?.paused ?? false
    property int stopwatchTime: 0
    property int stopwatchStart: Persistent.states?.timer?.stopwatch?.start ?? 0
    property var stopwatchLaps: Persistent.states?.timer?.stopwatch?.laps ?? []

    // Countdown Timer
    property bool countdownRunning: Persistent.states?.timer?.countdown?.running ?? false
    property bool countdownPaused: Persistent.states?.timer?.countdown?.paused ?? false
    property int countdownDuration: Persistent.states?.timer?.countdown?.duration ?? 300
    property int countdownSecondsLeft: countdownDuration

    // Initialize when Persistent is ready
    Connections {
        target: Persistent
        function onReadyChanged() {
            if (Persistent.ready) {
                // Reset local state if not running (don't write to Persistent, just sync local vars)
                if (!root.stopwatchRunning) {
                    root.stopwatchTime = 0
                }
                if (!root.countdownRunning) {
                    root.countdownSecondsLeft = root.countdownDuration
                }
            }
        }
    }

    function getCurrentTimeInSeconds() {
        return Math.floor(Date.now() / 1000);
    }

    function getCurrentTimeIn10ms() {  // Stopwatch uses 10ms
        return Math.floor(Date.now() / 10);
    }

    function refreshSecondTimers(): void {
        if (!Persistent.ready) return;
        if (root.countdownRunning && !root.countdownPaused) root.refreshCountdown();
    }

    SystemClock {
        precision: SystemClock.Seconds
        enabled: Persistent.ready && root.countdownRunning && !root.countdownPaused
        // Let start/resume finish writing its timestamp before the first refresh.
        onDateChanged: Qt.callLater(root.refreshSecondTimers)
    }

    // Stopwatch
    function refreshStopwatch() {  // Stopwatch stores time in 10ms
        stopwatchTime = getCurrentTimeIn10ms() - stopwatchStart;
    }

    Timer {
        id: stopwatchTimer
        interval: 33
        running: root.stopwatchRunning && !root.stopwatchPaused
        repeat: true
        onTriggered: refreshStopwatch()
    }

    function toggleStopwatch() {
        if (root.stopwatchRunning) {
            Persistent.states.timer.stopwatch.paused = !stopwatchPaused;
            if (!stopwatchPaused) {
                // Resuming - adjust start time
                Persistent.states.timer.stopwatch.start = getCurrentTimeIn10ms() - stopwatchTime;
            }
        } else {
            if (stopwatchTime === 0) Persistent.states.timer.stopwatch.laps = [];
            Persistent.states.timer.stopwatch.running = true;
            Persistent.states.timer.stopwatch.paused = false;
            Persistent.states.timer.stopwatch.start = getCurrentTimeIn10ms() - stopwatchTime;
        }
    }

    function stopStopwatch() {
        stopwatchReset();
    }

    function stopwatchPause() {
        Persistent.states.timer.stopwatch.paused = true;
    }

    function stopwatchResume() {
        if (stopwatchTime === 0) Persistent.states.timer.stopwatch.laps = [];
        Persistent.states.timer.stopwatch.paused = false;
        Persistent.states.timer.stopwatch.start = getCurrentTimeIn10ms() - stopwatchTime;
        if (!stopwatchRunning) Persistent.states.timer.stopwatch.running = true;
    }

    function stopwatchReset() {
        stopwatchTime = 0;
        Persistent.states.timer.stopwatch.laps = [];
        Persistent.states.timer.stopwatch.running = false;
        Persistent.states.timer.stopwatch.paused = false;
    }

    function stopwatchRecordLap() {
        const laps = (Persistent.states?.timer?.stopwatch?.laps ?? []).slice(0)
        laps.push(stopwatchTime)
        Persistent.states.timer.stopwatch.laps = laps
    }

    // Countdown Timer
    function refreshCountdown() {
        const elapsed = getCurrentTimeInSeconds() - Persistent.states.timer.countdown.start;
        countdownSecondsLeft = Math.max(0, countdownDuration - elapsed);
        
        if (countdownSecondsLeft <= 0 && countdownRunning) {
            Persistent.states.timer.countdown.running = false;
            Persistent.states.timer.countdown.paused = false;
            Quickshell.execDetached(["/usr/bin/notify-send", "Timer", Translation.tr("Time's up!"), "-a", "Shell", "-i", "alarm-symbolic"]);
            if (Config.options?.sounds?.timer ?? false) {
                Audio.playEvent("timerDone");
            }
        }
    }

    function toggleCountdown(): void {
        if (countdownRunning) {
            Persistent.states.timer.countdown.paused = !countdownPaused;
            if (!countdownPaused) {
                // Resuming - adjust start time
                Persistent.states.timer.countdown.start = getCurrentTimeInSeconds() - (countdownDuration - countdownSecondsLeft);
            }
        } else {
            Persistent.states.timer.countdown.running = true;
            Persistent.states.timer.countdown.paused = false;
            Persistent.states.timer.countdown.start = getCurrentTimeInSeconds() - (countdownDuration - countdownSecondsLeft);
        }
    }

    function stopCountdown(): void {
        resetCountdown();
    }

    function resetCountdown(): void {
        Persistent.states.timer.countdown.running = false;
        Persistent.states.timer.countdown.paused = false;
        countdownSecondsLeft = countdownDuration;
        Persistent.states.timer.countdown.start = getCurrentTimeInSeconds();
    }

    function setCountdownDuration(seconds: int): void {
        Persistent.states.timer.countdown.duration = seconds;
        countdownDuration = seconds;
        if (!countdownRunning) {
            countdownSecondsLeft = seconds;
        }
    }

    function adjustCountdownDuration(deltaSeconds: int): void {
        if (!Persistent.ready || deltaSeconds === 0)
            return;

        const previousDuration = root.countdownDuration;
        const nextDuration = Math.max(60, Math.min(24 * 60 * 60,
            previousDuration + deltaSeconds));
        const appliedDelta = nextDuration - previousDuration;
        if (appliedDelta === 0)
            return;

        Persistent.states.timer.countdown.duration = nextDuration;
        root.countdownDuration = nextDuration;

        if (!root.countdownRunning) {
            // Editing an idle/expired countdown establishes a fresh duration.
            root.countdownSecondsLeft = nextDuration;
            Persistent.states.timer.countdown.start = root.getCurrentTimeInSeconds();
            return;
        }

        root.countdownSecondsLeft = Math.max(0, Math.min(nextDuration,
            root.countdownSecondsLeft + appliedDelta));
        if (!root.countdownPaused) {
            // Preserve elapsed time while extending/shortening a live timer.
            Persistent.states.timer.countdown.start = root.getCurrentTimeInSeconds()
                - (nextDuration - root.countdownSecondsLeft);
        }
    }
}
