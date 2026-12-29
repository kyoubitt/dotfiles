pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.bars

// One lock surface per monitor. First the clock with the fingerprint reader under it; any key or touch brings three panels
// of the same height, all at once: the weather and the computer, you with the password and the reader, the music and
// the messages. A side with nothing to show is not there. Unlocking folds them away again.
// Auth state lives in LockScreen (`lock`); this file is presentation only.
Item {
    id: root

    required property var lock
    property string screenName: ""

    property bool loginView: false

    readonly property string userName: Config.options?.account?.name || SystemInfo.displayName
    readonly property color fg: BarStyle.text
    readonly property color accent: BarStyle.accent

    // Lets LockScreen's watchdog know this surface actually came up.
    Component.onCompleted: {
        root.lock.surfaceShown = true
        // the picture of the desktop comes a moment later, with the name of the screen
        if (Object.keys(root.lock.pictures).length === 0) root.plain()
    }

    function plain(): void { if (intro.reveal === 0 && !intro.running) { intro.reveal = 1; appearAnim.start() } }
    Timer { interval: 150; running: true; onTriggered: root.plain() }

    // 0..1: the ring of light behind the clock comes down to the reader's place
    property real settle: 0
    SequentialAnimation {
        running: root.appear > 0.5
        PauseAnimation { duration: BarStyle.ms(260) }
        NumberAnimation { target: root; property: "settle"; to: 1; duration: BarStyle.ms(620); easing.type: Easing.InOutCubic }
    }

    // 0..1 when the surface comes up: the clock fades and rises in, under or after the effect
    property real appear: 0
    NumberAnimation { id: appearAnim; target: root; property: "appear"; from: 0; to: 1; duration: BarStyle.ms(500); easing.type: Easing.OutCubic }

    // What the password check is doing, as the shapes and the avatar ring show it.
    readonly property string authState: root.lock.unlocking ? "success"
        : root.lock.verifying ? "verifying"
        : root.lock.failed ? "fail" : "typing"
    // The length of the password handed to PAM: the field is cleared on submit, the shapes stay while it is checked
    // and for the burst or fall that follows.
    property int sentLength: 0
    readonly property int shownLength: root.authState === "typing" ? passwordInput.text.length : root.sentLength
    Timer {
        id: failClear
        interval: 950
        onTriggered: root.sentLength = 0
    }
    onAuthStateChanged: {
        if (authState === "fail") failClear.restart()
        else { failClear.stop(); if (authState === "typing") sentLength = 0 }
    }
    // 0..1 over the short success fade (LockScreen waits 260 ms before the lock drops)
    property real unlockT: 0
    NumberAnimation { id: unlockAnim; target: root; property: "unlockT"; from: 0; to: 1; duration: root.lock.leaving; easing.type: Easing.Linear }
    Connections {
        target: root.lock
        function onUnlockingChanged() { if (root.lock.unlocking) unlockAnim.restart(); else { unlockAnim.stop(); root.unlockT = 0 } }
    }

    readonly property bool capsLock: BarState.capsOn

    // "still checking" after a second or so of waiting on PAM.
    property bool slowCheck: false
    Timer {
        id: slowTimer
        interval: 1200
        running: root.lock.verifying
        onTriggered: root.slowCheck = true
    }
    Connections {
        target: root.lock
        function onVerifyingChanged() { if (!root.lock.verifying) root.slowCheck = false }
    }

    // Back to the clock after a while.
    Timer {
        id: idleTimer
        interval: 20000
        running: root.loginView && !root.lock.verifying
        onTriggered: root.showClock()
    }

    function showLogin() {
        if (loginView) return
        loginView = true
        intro.hurry()                 // whoever types does not wait for the effect
        closing.stop(); opening.restart()
        passwordInput.forceActiveFocus()
    }
    function showClock() {
        passwordInput.text = ""
        if (loginView) { opening.stop(); closing.restart() }
        loginView = false
        passwordInput.forceActiveFocus()
    }
    property real centre: 0
    NumberAnimation { id: opening; target: root; property: "centre"; to: 1; duration: BarStyle.ms(170); easing.type: Easing.OutCubic }
    NumberAnimation { id: closing; target: root; property: "centre"; to: 0; duration: BarStyle.ms(130); easing.type: Easing.InCubic }

    // A fresh lock always starts on the clock.
    Connections {
        target: root.lock
        function onLockedChanged() { if (root.lock.locked) root.showClock() }
        function onRefocusRequested() { passwordInput.forceActiveFocus() }
    }

    // The wallpaper, sharp: the glass in front of it does the softening.
    LockBackdrop { id: wall; anchors.fill: parent; clear: 1 }
    ShaderEffectSource { id: behind; anchors.fill: parent; sourceItem: wall; visible: false }
    Rectangle { anchors.fill: parent; color: "black"; opacity: 0.25 * Math.max(0, Math.min(1, root.centre)) }

    // a click does what a key does; beside the panel it closes it
    MouseArea { anchors.fill: parent; onClicked: { if (!root.loginView) root.showLogin(); else if (power.open) power.open = false; else if (passwordInput.text === "" && !root.lock.verifying) root.showClock() } }

    // Umbra's eclipse: large behind the clock, then where the reader is. With a reader it turns into it, else it stays.
    Eclipse {
        id: sun
        readonly property bool reads: root.lock.fingerprint !== ""
        readonly property real to: reads ? 0.36 : 0.24
        width: 420; moon: 0.5; light: root.accent; alive: root.appear > 0
        x: Math.round((root.width - width) / 2)
        y: { const a = clock.y + clock.height * 0.56 - height / 2, b = finger.restY + finger.big / 2 - height / 2; return a + (b - a) * root.settle }
        scale: 1 + (to - 1) * root.settle
        opacity: root.appear * (reads ? 1 - Math.max(0, (root.settle - 0.75) / 0.25) : 1 - Math.max(0, Math.min(1, root.centre * 1.5))) * (1 - root.unlockT)
        visible: opacity > 0
    }

    // Cut from clear glass, in the same place as on the power menu.
    LockClock {
        id: clock
        x: Math.round((root.width - width) / 2)
        y: Math.round(root.height * 0.11 - 40 * (1 - root.appear))
        opacity: root.appear * (1 - root.unlockT) * (panel.crowded ? 1 - Math.min(1, root.centre) : 1)
        backdrop: behind
    }

    // ---------------- the panels ----------------
    // always glass here, with the wallpaper soft behind it, whatever the look: there is nothing else on the screen
    component Pane: Item {
        id: pane
        default property alias content: inside.data
        property int side: 0          // -1 comes from the left, 1 from the right
        height: panel.height; y: panel.y
        opacity: Math.max(0, Math.min(1, root.centre)) * (1 - Math.max(0, (root.unlockT - (side === 0 ? 0.7 : 0.35)) / 0.3))
        visible: opacity > 0
        scale: (0.94 + 0.06 * root.centre) * Math.max(0, 1 - panel.gone)
        GlassPane { anchors.fill: parent; radius: BarStyle.radiusPane; backdrop: behind; frost: 7; color: Qt.alpha(BarStyle.surface, Math.min(BarStyle.solid ? 0.8 : 0.66, BarStyle.glassTint)); origin: Qt.point(pane.x, pane.y) }
        MouseArea { anchors.fill: parent }
        Item { id: inside; anchors.fill: parent }
    }
    Item {
        id: panel
        readonly property bool reads: root.lock.fingerprint !== ""
        readonly property int core: 420
        readonly property int gap: 14
        readonly property int pad: 24
        readonly property int side: Math.min(372, Math.floor((root.width - 40 - core) / 2) - gap)
        readonly property bool hasLeft: left.any && side > 260
        readonly property bool hasRight: (messages.any || song.shown) && side > 260
        // no room under the clock: the panels take the middle and the clock steps back
        readonly property int under: Math.round(clock.y + clock.height + 36)
        readonly property bool crowded: under + height + 24 > root.height
        readonly property real gone: { const x = Math.max(0, (root.unlockT - 0.3) / 0.7); return 2.3 * x * x * x - 1.3 * x * x }
        width: core + (hasLeft ? side + gap : 0) + (hasRight ? side + gap : 0)
        height: Math.min(root.height - 48, reads ? 404 : hasLeft || hasRight ? 356 : 270)
        // together they stand in the middle, however many there are
        x: Math.round((root.width - width) / 2)
        y: Math.round((crowded ? (root.height - height) / 2 : under) + 30 * (1 - root.centre))
        // a song that begins while this is open moves the others over
        readonly property int middleX: x + (hasLeft ? side + gap : 0)
        property real midX: middleX
        Behavior on midX { enabled: root.centre > 0.9; NumberAnimation { duration: BarStyle.motionSlow; easing.type: Easing.OutCubic } }
    }
    Pane {
        visible: opacity > 0 && panel.hasLeft; side: -1
        width: panel.side; x: panel.midX - panel.gap - width + 40 * (1 - root.centre)
        LockSide { id: left; awake: root.centre > 0.05 && panel.hasLeft; anchors { fill: parent; margins: panel.pad } }
    }
    Pane {
        id: rightPane
        visible: opacity > 0 && panel.hasRight; side: 1
        width: panel.side; x: panel.midX + panel.core + panel.gap - 40 * (1 - root.centre)
        Item {
            anchors { fill: parent; margins: panel.pad }
            LockMusic { id: song; width: parent.width; height: messages.any ? implicitHeight : parent.height; points: root.lock.visualizerPoints; stage: rightPane; corners: BarStyle.radiusPane }
            LockMessages { id: messages; visible: any; width: parent.width; y: song.shown ? song.height + 20 : 0; height: parent.height - y }
        }
    }
    Pane {
        id: middlePane
        width: panel.core; x: panel.midX
        Item {
            id: middle
            anchors.fill: parent
            // what is in it sits in the middle of the height, with or without a reader
            readonly property int first: Math.round((height - (panel.reads ? 366 : 218)) / 2)

            LockAvatar {
                id: avatar
                anchors.horizontalCenter: parent.horizontalCenter; y: middle.first
                size: 88
                state: root.authState
            }
            BarText { anchors.horizontalCenter: parent.horizontalCenter; y: middle.first + 96; text: root.userName; font.family: BarStyle.displayFont; font.pixelSize: BarStyle.px(24); font.weight: Font.Bold }

        Item {
            id: fieldWrap
            anchors.horizontalCenter: parent.horizontalCenter
            y: middle.first + 142; width: 372; height: 56

            property real shakeOffset: 0
            property bool showPassword: false
            transform: Translate { x: fieldWrap.shakeOffset }
            // the pill, lock glyph and button fade early on success; the shapes burst on their own
            property real chrome: 1 - Math.max(0, Math.min(1, root.unlockT * 3))

            Connections {
                target: root.lock
                function onShakeRequested() { shakeAnim.start() }
            }
            SequentialAnimation {
                id: shakeAnim
                NumberAnimation { target: fieldWrap; property: "shakeOffset"; to: -12; duration: 40 }
                NumberAnimation { target: fieldWrap; property: "shakeOffset"; to: 12; duration: 80 }
                NumberAnimation { target: fieldWrap; property: "shakeOffset"; to: -6; duration: 60 }
                NumberAnimation { target: fieldWrap; property: "shakeOffset"; to: 0; duration: 40 }
            }

            Rectangle { anchors.fill: parent; radius: height / 2; opacity: fieldWrap.chrome; color: BarStyle.cardHigh }
            Rectangle {
                anchors.fill: parent
                radius: height / 2
                opacity: fieldWrap.chrome
                color: "transparent"
                border.width: root.lock.failed || root.lock.verifying || root.lock.unlocking || root.lock.fingerprint === "off" ? 2 : 0
                border.color: root.lock.failed ? Appearance.colors.colError
                            : root.lock.verifying || root.lock.unlocking ? ColorUtils.applyAlpha(root.accent, 0.5)
                            : ColorUtils.applyAlpha(root.accent, passwordInput.activeFocus ? 0.8 : 0.4)
                Behavior on border.color { ColorAnimation { duration: 150 } }
            }

            // Status glyph: lock, turning into a warning after a bad password.
            LockIcon {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 20
                text: root.capsLock ? "keyboard_capslock" : root.lock.failed ? "error" : "lock"
                fill: 1
                iconSize: 18
                color: root.lock.failed ? Appearance.colors.colError : root.fg
                opacity: (root.lock.failed || root.capsLock ? 1 : 0.65) * fieldWrap.chrome
            }

            TextInput {
                id: passwordInput
                anchors.fill: parent
                anchors.leftMargin: 52
                anchors.rightMargin: 96
                verticalAlignment: TextInput.AlignVCenter
                echoMode: fieldWrap.showPassword ? TextInput.Normal : TextInput.Password
                color: fieldWrap.showPassword ? root.fg : "transparent"
                selectionColor: root.accent
                font.family: Appearance.font.family.expressive
                font.pixelSize: 16
                renderType: Text.NativeRendering
                clip: true
                focus: true
                // typing is paused while PAM checks; the field keeps focus so keys are swallowed, not lost to the clock view
                readOnly: root.lock.verifying || root.lock.unlocking

                Component.onCompleted: forceActiveFocus()

                // Typing on the clock view moves to login; the keystroke is
                // already in the field, so nothing is lost.
                onTextChanged: {
                    idleTimer.restart()
                    if (text.length > 0) {
                        root.lock.failed = false
                        root.showLogin()
                    }
                }
                Keys.onEscapePressed: { if (power.open) power.open = false; else root.showClock() }
                // any key opens the panel; a space that was only meant to wake it is not part of the password
                Keys.onPressed: event => {
                    if (root.loginView || event.key === Qt.Key_Escape) return
                    if (event.text === "" || event.key === Qt.Key_Space) { event.accepted = event.key === Qt.Key_Space; root.showLogin() }
                }
                onAccepted: {
                    if (!root.loginView) { root.showLogin(); return }
                    if (root.lock.pseudoLock) { root.lock.submitPassword(text); return }
                    if (text.length > 0) {
                        const n = text.length
                        root.lock.submitPassword(text)
                        // only once PAM has taken it: otherwise the text stays so Enter can be pressed again
                        if (root.lock.verifying) {
                            root.sentLength = n
                            fieldWrap.showPassword = false
                            text = ""
                        }
                    }
                }

                LockText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: opacity > 0
                    text: "Password"
                    color: root.fg
                    opacity: root.shownLength === 0 ? 0.8 : 0
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    font.pixelSize: 16
                }
            }

            // outside the TextInput (which clips): tall, so the shapes can fall past the pill
            PasswordChars {
                x: 52
                y: (fieldWrap.height - height) / 2
                width: fieldWrap.width - 52 - 96
                height: 180
                state: root.authState
                visible: !fieldWrap.showPassword && root.shownLength > 0
                length: root.shownLength
            }

            LockIcon {
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: submitBtn.left
                anchors.rightMargin: 8
                visible: passwordInput.text.length > 0 && !root.lock.verifying
                text: fieldWrap.showPassword ? "visibility_off" : "visibility"
                iconSize: 18
                color: root.fg
                opacity: 0.6
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
                    cursorShape: Qt.PointingHandCursor
                    onClicked: fieldWrap.showPassword = !fieldWrap.showPassword
                }
            }

            Rectangle {
                id: submitBtn
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: 9
                width: 36
                height: 36
                radius: width / 2
                color: root.accent
                opacity: (root.lock.verifying ? 0.45 : (passwordInput.text.length > 0 || root.lock.pseudoLock ? 1 : 0.45)) * fieldWrap.chrome
                Behavior on opacity { NumberAnimation { duration: 150 } }

                // Arrow; a check once the password is accepted. The ring and the shapes show the checking.
                LockIcon {
                    id: spinner
                    anchors.centerIn: parent
                    text: root.lock.unlocking ? "check" : "arrow_forward"
                    iconSize: 20
                    color: ScreenColors.bg
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: passwordInput.accepted()
                }
            }
        }


            // one line under the field, only when there is something to say
            BarText {
                anchors.horizontalCenter: parent.horizontalCenter; y: middle.first + 202
                readonly property bool bad: root.lock.failed
                text: root.lock.verifying ? (root.slowCheck ? "Still checking" : "Checking") : bad ? (root.lock.failCount >= 3 ? "Wrong password, " + root.lock.failCount + " times" : "Wrong password") : root.capsLock ? "Caps Lock is on" : ""
                color: bad ? BarStyle.danger : BarStyle.subtext
            }
        }
    }

    // ---------------- the reader ----------------
    // Under the clock, large; it moves into the panel when that opens. Only there while the reader listens.
    Item {
        id: finger
        readonly property string st: root.lock.fingerprint
        property string last: "ready"
        onStChanged: if (st !== "") last = st
        readonly property real t: Math.max(0, Math.min(1, root.centre))
        readonly property real big: 168
        readonly property real small: 118
        readonly property real restY: Math.min(clock.y + clock.height + 60, root.height - big - 80)
        width: big; height: big
        scale: (1 + (small / big - 1) * t) * (root.loginView ? Math.max(0, 1 - panel.gone) : 1)
        x: Math.round((root.width - width) / 2 + (panel.midX + (panel.core - root.width) / 2) * t)
        y: Math.round(restY + (panel.y + middle.first + 228 + (small - big) / 2 - restY) * t)
        opacity: (st === "" ? 0 : 1) * Math.max(root.loginView ? 1 : 0, (root.settle - 0.6) / 0.4) * (1 - Math.max(0, (root.unlockT - 0.6) / 0.4))
        Behavior on opacity { enabled: !root.lock.unlocking; NumberAnimation { duration: BarStyle.ms(250) } }
        FingerReader {
            anchors.fill: parent
            look: Config.options?.bars?.lock?.reader ?? "liquid"
            mood: finger.last; misses: root.lock.misses; allowed: root.lock.maxMisses
            ink: finger.t > 0.5 ? BarStyle.text : "#ffffff"
        }
        LockText {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: 8 }
            text: finger.st === "off" ? "Use your password" : finger.st === "miss" ? "Not recognised" : ""
            font.pixelSize: Math.round(14 / finger.scale); font.weight: Font.Medium; color: finger.t > 0.5 ? BarStyle.text : "#ffffff"
            scale: 1
        }
    }

    // before a key is pressed: a word on the weather, the battery and the messages
    LockGlance {
        id: glance
        x: Math.round((root.width - width) / 2); y: root.height - height - 40
        opacity: root.settle * (1 - Math.max(0, Math.min(1, root.centre * 1.6))) * (1 - root.unlockT)
        visible: opacity > 0
    }
    LockPower {
        id: power
        anchors { right: parent.right; bottom: parent.bottom; rightMargin: 32; bottomMargin: 32 }
        backdrop: behind; shown: root.loginView && !root.lock.unlocking
        onRun: kind => { if (!root.lock.pseudoLock) root.lock.power(kind); open = false }
    }

    // ---------------- the desktop giving way ----------------
    Image {
        id: desk
        anchors.fill: parent; visible: false
        source: root.lock.pictures[root.screenName] ?? ""
        asynchronous: false; cache: false
        onStatusChanged: {
            if (status !== Image.Ready && status !== Image.Error) return
            root.lock.used(root.screenName)
            if (status === Image.Ready && intro.reveal === 0) intro.start(); else root.plain()
        }
    }
    LockIntro {
        id: intro
        anchors.fill: parent
        visible: reveal < 1
        picture: desk; kind: root.lock.effect
        onRevealChanged: if (reveal > 0.35 && root.appear === 0 && !appearAnim.running) appearAnim.start()
        onFinished: desk.source = ""       // the picture of the desktop is not kept
    }
}
