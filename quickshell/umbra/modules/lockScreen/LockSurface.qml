pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.bars
import qs.modules.lockScreen.panel

// One lock surface per monitor. Umbra's clock on the wallpaper; any key opens a panel of clear glass with the weather, the
// computer, you and the password, what came in and the song. The parts in panel/ are serpantinum's (ilyamiro, AGPL-3.0),
// in Umbra's glass, colours and letters.
// Auth state lives in LockScreen (`lock`); this file is presentation only.
FocusScope {
    id: root

    required property var lock
    property string screenName: ""
    property bool open: false
    readonly property string userName: Config.options?.account?.name || SystemInfo.displayName
    readonly property real fit: Math.min(width / 1920, height / 1080)       // everything is laid out for 1920 x 1080
    focus: true

    // Lets LockScreen's watchdog know this surface actually came up.
    Component.onCompleted: {
        root.lock.surfaceShown = true
        if (GlobalStates.sleeping) root.cover = 1
        root.refocus()
        // the picture of the desktop comes a moment later, with the name of the screen
        if (Object.keys(root.lock.pictures).length === 0) root.plain()
    }

    // ---------------- opening and closing ----------------
    property real content: 0                // the clock and all, when the surface comes up
    NumberAnimation { id: appearAnim; target: root; property: "content"; to: 1; duration: 320; easing.type: Easing.OutCubic }
    function plain(): void { if (intro.reveal === 0 && !intro.running) { intro.reveal = 1; appearAnim.start() } }
    Timer { interval: 150; running: true; onTriggered: root.plain() }

    function refocus(): void { if (open) board.field.forceInputFocus(); else root.forceActiveFocus() }
    function show(): void {
        if (open || lock.unlocking) return
        open = true
        uncover(); intro.hurry()            // whoever types does not wait for the effect
        closing.stop(); opening.restart()
        refocus()
    }
    function hide(): void {
        board.field.clear(); power.open = false
        if (open) { opening.stop(); closing.restart() }
        open = false
        refocus()
    }
    SequentialAnimation {
        id: opening
        NumberAnimation { target: board; property: "centerReveal"; to: 1; duration: 150; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
        NumberAnimation { target: board; property: "wingsReveal"; to: 1; duration: 250; easing.type: Easing.OutBack; easing.overshoot: 1.12 }
    }
    ParallelAnimation {
        id: closing
        NumberAnimation { target: board; property: "wingsReveal"; to: 0; duration: 110; easing.type: Easing.InQuad }
        NumberAnimation { target: board; property: "centerReveal"; to: 0; duration: 100; easing.type: Easing.InQuad }
    }
    SequentialAnimation {
        id: leaving
        NumberAnimation { target: board; property: "wingsReveal"; to: 0; duration: 130; easing.type: Easing.InQuad }
        ParallelAnimation {
            NumberAnimation { target: board; property: "foldScale"; to: 0; duration: 250; easing.type: Easing.InBack; easing.overshoot: 1.3 }
            NumberAnimation { target: board; property: "centerReveal"; to: 0; duration: 250; easing.type: Easing.InQuad }
            NumberAnimation { target: root; property: "content"; to: 0; duration: 250; easing.type: Easing.InQuad }
            NumberAnimation { target: wall; property: "reveal"; to: 0; duration: 250; easing.type: Easing.InOutCubic }
        }
    }
    Timer { id: idle; interval: board.field.text === "" ? 15000 : 30000; running: root.open && !root.lock.verifying; onTriggered: root.hide() }

    Connections {
        target: root.lock
        function onLockedChanged() { if (root.lock.locked) root.hide() }
        function onRefocusRequested() { root.refocus() }
        function onUnlockingChanged() { if (root.lock.unlocking) { opening.stop(); closing.stop(); power.open = false; leaving.restart() } }
        function onShakeRequested() { board.field.triggerShake(); board.field.clear(); root.refocus() }
    }

    // ---------------- keys ----------------
    // Any key opens the panel, and a letter is the first of the password; a space only wakes it. Held keys do not repeat, so
    // that one stuck over a sleep does not fill the field.
    Keys.onPressed: event => {
        event.accepted = true
        if (event.isAutoRepeat && event.key !== Qt.Key_Backspace) return
        if (event.key === Qt.Key_Escape) { if (power.open) power.open = false; else root.hide(); return }
        const enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter
        const letter = event.text.length > 0 && event.text >= " " && event.key !== Qt.Key_Delete
        const first = !root.open
        root.show(); root.refocus()
        if (letter && !(first && event.key === Qt.Key_Space)) board.field.insertText(event.text)
        else if (enter && !first) root.submit(board.field.text)
    }
    function submit(text: string): void { if (text.length > 0 || lock.pseudoLock) lock.submitPassword(text) }

    LockWall { id: wall; anchors.fill: parent; open: root.open; leaving: root.lock.unlocking; desk: desk }
    ShaderEffectSource { id: behind; width: root.width / root.fit; height: root.height / root.fit; sourceItem: wall; visible: false }      // in the measure of the panel
    MouseArea { anchors.fill: parent; onClicked: { power.open = false; root.show(); root.refocus() } }

    // ---------------- what is on it ----------------
    Item {
        width: 1920; height: 1080; anchors.centerIn: parent; scale: root.fit; opacity: root.content
        anchors.verticalCenterOffset: 20 * root.fit * (1 - root.content)
        Item {
            anchors.fill: parent
            opacity: root.open || board.centerReveal > 0.02 ? 0 : 1; visible: opacity > 0.01
            scale: root.open || board.centerReveal > 0.02 ? 0.92 : 1
            Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
            LockClock { x: Math.round((parent.width - width) / 2); y: 270; greeting: "Welcome back, " + root.userName; hello: root.hello }
            LockReader { lock: root.lock; x: 960 - width / 2; y: 994 - 36 }
        }
        LockBoard {
            id: board
            anchors.centerIn: parent
            lock: root.lock; userName: root.userName; open: root.open
            backdrop: behind; origin: Qt.point((behind.width - width) / 2, (behind.height - height) / 2)
            onSubmitted: text => root.submit(text)
            onTyped: text => { idle.restart(); if (text.length > 0) root.lock.failed = false }
            onRefocus: root.refocus()
        }
    }
    LockPowerMenu {
        id: power
        anchors { right: parent.right; bottom: parent.bottom; rightMargin: 20 * root.fit; bottomMargin: 16 * root.fit }
        scale: root.fit; transformOrigin: Item.BottomRight
        shown: root.open && !root.lock.unlocking && (Config.options?.bars?.lock?.power ?? true)
        onRun: kind => { if (!root.lock.pseudoLock) root.lock.power(kind) }
        onOpenChanged: root.refocus()
    }

    // ---------------- waking up ----------------
    // Put to sleep from the power menu the screen went dark, and stays so until it is awake: then the dark opens and the
    // clock says hello. The wall clock jumps while the computer sleeps, a timer does not.
    property real cover: 0
    property real hello: 0
    function greet(): void {
        if (root.open) { root.uncover(); return }
        GlobalStates.sleeping = false
        soon.restart()
    }
    Timer { id: soon; interval: 60; onTriggered: { patience.stop(); if (root.cover > 0) lids.restart(); hi.restart() } }      // a beat later: animations started right after a gap skip it
    function uncover(): void { GlobalStates.sleeping = false; soon.stop(); patience.stop(); lids.stop(); hi.stop(); root.cover = 0; root.hello = 0 }
    onCoverChanged: if (cover === 1) patience.restart()
    Timer { id: patience; interval: 4000; onTriggered: root.uncover() }       // it did not go to sleep after all
    Timer {
        property real last: Date.now()
        interval: 200; repeat: true; running: true
        onTriggered: { const now = Date.now(); if (now - last > 1700) root.greet(); last = now }
    }
    NumberAnimation { id: lids; target: root; property: "cover"; to: 0; duration: BarStyle.ms(900); easing.type: Easing.InOutCubic }
    SequentialAnimation {
        id: hi
        NumberAnimation { target: root; property: "hello"; to: 1; duration: BarStyle.ms(400); easing.type: Easing.OutCubic }
        PauseAnimation { duration: 2200 }
        NumberAnimation { target: root; property: "hello"; to: 0; duration: BarStyle.ms(300); easing.type: Easing.InOutQuad }
    }
    // the dark it wakes up from, the way out played backwards
    ShaderEffect {
        anchors.fill: parent; visible: root.cover > 0; blending: true
        readonly property real kind: 1
        readonly property real a: root.cover
        readonly property real b: 0
        readonly property real time: 0
        readonly property size size: Qt.size(width, height)
        readonly property color tone: BarStyle.accent
        fragmentShader: Qt.resolvedUrl("../sessionScreen/shaders/exit.frag.qsb")
    }

    // ---------------- the desktop giving way ----------------
    // The picture stays in memory until the lock is gone: it is what comes back into view on the way out. The file is deleted at once.
    property string deskSource: ""
    readonly property string offered: root.lock.pictures[root.screenName] ?? ""
    onOfferedChanged: if (offered !== "") deskSource = offered
    Image {
        id: desk
        anchors.fill: parent; visible: false
        source: root.deskSource; asynchronous: false; cache: false
        onStatusChanged: {
            if (status !== Image.Ready && status !== Image.Error) return
            root.lock.used(root.screenName)
            if (status === Image.Ready && intro.reveal === 0) { root.content = 1; intro.start() } else root.plain()
        }
    }
    LockIntro { id: intro; anchors.fill: parent; visible: reveal < 1; picture: desk; kind: root.lock.effect }
}
