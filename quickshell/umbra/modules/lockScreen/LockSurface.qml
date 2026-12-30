pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.bars
import qs.modules.bars.ilya as Ilya

// One lock surface per monitor, in one column: the clock, a line of facts, the song, and the reader; any key or touch puts you
// and the password in its place. The clock stands where the power menu has it and never
// moves. What can be used is clear glass, what is only to be read stands on the wallpaper. The timing is from ilyamiro's lock
// screen (serpantinum, AGPL-3.0).
// Auth state lives in LockScreen (`lock`); this file is presentation only.
Item {
    id: root

    required property var lock
    property string screenName: ""

    property bool loginView: false

    readonly property string userName: Config.options?.account?.name || SystemInfo.displayName
    readonly property real k: Math.max(0.3, Math.min(root.height / 1080, root.width / 560))       // everything is laid out for 1080

    // Lets LockScreen's watchdog know this surface actually came up.
    Component.onCompleted: {
        root.lock.surfaceShown = true
        if (GlobalStates.sleeping) root.cover = 1
        // the picture of the desktop comes a moment later, with the name of the screen
        if (Object.keys(root.lock.pictures).length === 0) root.plain()
    }

    function plain(): void { if (intro.reveal === 0 && !intro.running) { intro.reveal = 1; appearAnim.start() } }
    Timer { interval: 150; running: true; onTriggered: root.plain() }

    // 0..1 when the surface comes up: the clock fades and rises in, under or after the effect
    property real appear: 0
    NumberAnimation { id: appearAnim; target: root; property: "appear"; from: 0; to: 1; duration: BarStyle.ms(320); easing.type: Easing.OutCubic }

    // What the password check is doing, as the typed characters show it.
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
        interval: passwordInput.text === "" ? 15000 : 30000
        running: root.loginView && !root.lock.verifying
        onTriggered: root.showClock()
    }

    function showLogin() {
        if (loginView) return
        loginView = true
        root.uncover()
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
    property real open: 0
    NumberAnimation { id: opening; target: root; property: "open"; to: 1; duration: BarStyle.ms(220); easing.type: Easing.OutCubic }
    NumberAnimation { id: closing; target: root; property: "open"; to: 0; duration: BarStyle.ms(140); easing.type: Easing.InOutQuad }

    // A fresh lock always starts on the clock.
    Connections {
        target: root.lock
        function onLockedChanged() { if (root.lock.locked) root.showClock() }
        function onRefocusRequested() { passwordInput.forceActiveFocus() }
    }

    LockBackdrop { id: wall; anchors.fill: parent; open: root.loginView }
    ShaderEffectSource { id: behind; anchors.fill: parent; sourceItem: wall; visible: false }

    // a click does what a key does; beside the panel it closes it
    MouseArea { anchors.fill: parent; onClicked: { if (power.open) power.open = false; else if (!root.loginView) root.showLogin(); else if (passwordInput.text === "" && !root.lock.verifying) root.showClock() } }

    // ---------------- waking up ----------------
    // Put to sleep from the power menu the screen went dark, and stays so until it is awake: then the dark opens and the
    // clock says hello. The wall clock jumps while the computer sleeps, a timer does not.
    property real cover: 0
    property real hello: 0
    function greet(): void {
        if (root.loginView) { root.uncover(); return }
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

    LockClock {
        k: root.k
        greeting: "Welcome back, " + root.userName; hello: root.hello
        x: Math.round((parent.width - width) / 2); y: Math.round(root.height * 0.11 + 20 * (1 - root.appear))
        opacity: root.appear * (1 - root.unlockT); visible: opacity > 0.01
    }
    // the reader near the foot of the screen, while there is nothing else
    Item {
        anchors.fill: parent
        opacity: root.appear * (root.loginView ? 0 : 1) * (1 - root.unlockT) * (1 - root.hello); visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Reader { x: Math.round((parent.width - width) / 2); y: Math.round(parent.height * 0.11 + (root.below + 58) * root.k) }
    }
    component Reader: FingerReader {
        readonly property string st: root.lock.fingerprint
        property string last: "ready"
        onStChanged: if (st !== "") last = st
        opacity: st === "" ? 0 : 1; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 250 } }
        look: Config.options?.bars?.lock?.finger ?? "classic"
        family: "Google Sans Flex"; textSize: Math.round(17 * root.k); mood: last; misses: root.lock.misses; allowed: root.lock.maxMisses
        label: last === "off" ? "Use your password" : last === "miss" ? "Not recognised" : last === "ok" ? "Welcome back" : "Touch the reader"
    }

    // ---------------- the password, and what there is to know ----------------
    Item {
        id: stack
        readonly property real k: root.k
        width: Math.round(360 * k); height: 220 * k
        x: Math.round((root.width - width) / 2); y: Math.round(root.height * 0.11 + root.below * k + 16 * (1 - root.open))
        opacity: root.open * (1 - Math.max(0, (root.unlockT - 0.7) / 0.3)); visible: opacity > 0.01
        MouseArea { anchors.fill: parent }        // beside the field a click closes nothing
        LockAvatar { size: Math.round(96 * stack.k); x: Math.round((parent.width - width) / 2); opacity: fieldWrap.chrome }
        LockText { x: Math.round((parent.width - width) / 2); y: 134 * stack.k - baselineOffset; width: Math.min(implicitWidth, parent.width); elide: Text.ElideRight; opacity: fieldWrap.chrome; text: root.userName; font.pixelSize: Math.round(22 * stack.k); font.weight: Font.DemiBold }
        Item {
            id: fieldWrap
            y: parent.height - height; width: parent.width; height: 60 * stack.k

            property real shakeOffset: 0
            property bool showPassword: false
            transform: Translate { x: fieldWrap.shakeOffset }
            scale: root.lock.failed ? 1.02 : root.lock.verifying ? 0.98 : 1
            Behavior on scale { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
            // the pill, lock glyph and button fade early on success; the shapes burst on their own
            property real chrome: 1 - Math.max(0, Math.min(1, root.unlockT * 3))

            Connections {
                target: root.lock
                function onShakeRequested() { shakeAnim.start(); Ilya.Sounds.power("wrong") }
            }
            SequentialAnimation {
                id: shakeAnim
                NumberAnimation { target: fieldWrap; property: "shakeOffset"; to: -6; duration: 50 }
                NumberAnimation { target: fieldWrap; property: "shakeOffset"; to: 6; duration: 50 }
                NumberAnimation { target: fieldWrap; property: "shakeOffset"; to: -4; duration: 50 }
                NumberAnimation { target: fieldWrap; property: "shakeOffset"; to: 4; duration: 50 }
                NumberAnimation { target: fieldWrap; property: "shakeOffset"; to: 0; duration: 50 }
            }

            LockGlass { anchors.fill: parent; k: stack.k; frost: 14 * k; bend: 12 * k; backdrop: behind; origin: Qt.point(stack.x + fieldWrap.shakeOffset, stack.y + fieldWrap.y); opacity: fieldWrap.chrome; color: root.lock.failed ? Qt.alpha(ScreenColors.red, 0.3) : Qt.alpha(ScreenColors.bright, 0.13) }
            // a light along its foot while the password is checked
            Item {
                x: 14 * stack.k; y: parent.height - 3; width: parent.width - 2 * x; height: 3; clip: true
                opacity: root.lock.verifying || root.lock.unlocking ? fieldWrap.chrome : 0; Behavior on opacity { NumberAnimation { duration: 140 } }
                Rectangle {
                    property real run: 0
                    NumberAnimation on run { running: root.lock.verifying; from: 0; to: 1; duration: 1000; loops: Animation.Infinite; easing.type: Easing.InOutSine }
                    readonly property bool full: root.lock.unlocking
                    width: parent.width * (full ? 1 : 0.36); height: 3; radius: 1.5; color: full ? ScreenColors.bright : ScreenColors.mid; x: full ? 0 : -width + (parent.width + width) * run
                }
            }

            // The lock: a press opens it and shows the password; it turns while the password is checked.
            Rectangle {
                id: lockBox
                readonly property color state: root.lock.failed ? ScreenColors.red : root.lock.unlocking ? ScreenColors.bright : ScreenColors.mid
                x: 5 * stack.k; y: x; width: 50 * stack.k; height: width; radius: 10 * stack.k; opacity: fieldWrap.chrome
                color: eye.hovered ? ScreenColors.tileHigh : "transparent"
                HoverHandler { id: eye }
                BarIcon {
                    id: lockGlyph
                    anchors.centerIn: parent; name: fieldWrap.showPassword || root.lock.unlocking ? "lock_open" : "lock"; size: Math.round(28 * stack.k); fill: 1; color: lockBox.state
                    SequentialAnimation {
                        running: root.lock.verifying; loops: Animation.Infinite
                        onRunningChanged: if (!running) lockGlyph.rotation = 0
                        NumberAnimation { target: lockGlyph; property: "rotation"; from: 0; to: 360; duration: 540; easing.type: Easing.InOutCubic }
                        PauseAnimation { duration: 480 }
                    }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { fieldWrap.showPassword = !fieldWrap.showPassword; chevronTurn.restart(); passwordInput.forceActiveFocus() } }
            }

            TextInput {
                id: passwordInput
                anchors.fill: parent
                anchors.leftMargin: 62 * stack.k
                anchors.rightMargin: 62 * stack.k
                horizontalAlignment: TextInput.AlignHCenter
                cursorVisible: false
                cursorDelegate: Item {}
                verticalAlignment: TextInput.AlignVCenter
                echoMode: fieldWrap.showPassword ? TextInput.Normal : TextInput.Password
                color: fieldWrap.showPassword ? ScreenColors.text : "transparent"
                selectionColor: ScreenColors.mid
                font.family: "Google Sans Flex"
                font.pixelSize: Math.round(20 * stack.k)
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

                // the empty field says all there is to say
                LockText {
                    readonly property string st: root.lock.fingerprint
                    readonly property bool bad: root.lock.failed || st === "miss"
                    anchors.centerIn: parent; font.pixelSize: Math.round(18 * stack.k); color: bad ? ScreenColors.red : root.capsLock ? ScreenColors.text : ScreenColors.soft
                    text: root.lock.unlocking ? "Welcome back" : root.lock.verifying ? (root.slowCheck ? "Still checking" : "Checking") : root.lock.failed ? (root.lock.failCount >= 3 ? "Wrong " + root.lock.failCount + " times" : "Wrong password")
                        : st === "miss" ? "That finger is not known" : root.capsLock ? "Caps Lock is on" : st === "ready" ? "Password or finger" : "Password"
                    visible: opacity > 0; opacity: root.shownLength === 0 ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }
            }

            // outside the TextInput (which clips): tall, so the shapes can fall past the pill
            PasswordChars {
                // in the middle of the field, however long the password is
                width: Math.min(fieldWrap.width - 124 * stack.k, root.shownLength * 21 + 5)
                x: (fieldWrap.width - width) / 2; y: (fieldWrap.height - height) / 2
                height: 180
                state: root.authState
                visible: !fieldWrap.showPassword && root.shownLength > 0
                length: root.shownLength
            }

            // while something is typed the caps lock warning stands beside it
            BarIcon { visible: root.capsLock && root.shownLength > 0; x: submitBtn.x - width - 8 * stack.k; anchors.verticalCenter: parent.verticalCenter; name: "keyboard_capslock"; size: Math.round(22 * stack.k); color: ScreenColors.text; opacity: fieldWrap.chrome }
            Rectangle {
                id: submitBtn
                readonly property bool busy: root.lock.verifying || root.lock.unlocking
                x: parent.width - 55 * stack.k; y: 5 * stack.k; width: 50 * stack.k; height: width; radius: 10 * stack.k
                color: root.lock.failed ? ScreenColors.red : press.pressed ? ScreenColors.mid : over.hovered ? Qt.lighter(ScreenColors.bright, 1.08) : ScreenColors.bright
                Behavior on color { ColorAnimation { duration: 150 } }
                opacity: (busy ? 0.5 : 1) * fieldWrap.chrome
                scale: busy ? 1 : press.pressed ? 1.08 : over.hovered ? 1.04 : 1
                Behavior on scale { NumberAnimation { duration: 250; easing.type: Easing.OutQuint } }
                BarIcon {
                    id: chevron
                    anchors.centerIn: parent; name: "chevron_right"; size: Math.round(28 * stack.k); color: ScreenColors.onAccent
                    NumberAnimation { id: chevronTurn; target: chevron; property: "rotation"; from: 0; to: 360; duration: 400; easing.type: Easing.OutCubic }
                }
                HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
                MouseArea { id: press; anchors.fill: parent; enabled: !submitBtn.busy; onClicked: { chevronTurn.restart(); passwordInput.accepted() } }
            }
        }
    }

    // ---------------- the song, and the corner ----------------
    readonly property real calm: root.appear * (1 - Math.min(1, root.unlockT * 3))
    property real below: song.shown ? 412 : 326        // where the reader and you stand: without a song they move up
    Behavior on below { enabled: root.appear === 1; NumberAnimation { duration: BarStyle.ms(220); easing.type: Easing.OutCubic } }
    LockMusic {
        id: song
        k: root.k; backdrop: behind; opacity: root.calm
        x: Math.round((parent.width - width) / 2); y: Math.round(root.height * 0.11 + 284 * root.k)
    }
    Row {
        id: facts
        x: Math.round((parent.width - width) / 2); y: Math.round(root.height * 0.11 + 232 * root.k)
        height: 24 * root.k; spacing: 24 * root.k; opacity: root.calm * (1 - root.hello)
        LockFact { k: root.k; anchors.verticalCenter: parent.verticalCenter; visible: Weather.enabled && (Config.options?.bars?.lock?.weather ?? true); icon: Weather.icon(Weather.data.wCode, Weather.isNightNow()); text: String(Weather.data.temp).replace(/[CF]$/, "") }
        LockFact { k: root.k; anchors.verticalCenter: parent.verticalCenter; visible: glance.battery; alarm: !glance.plugged && glance.level < 0.2; icon: glance.plugged ? "battery_charging_full" : alarm ? "battery_alert" : "battery_full"; text: Math.round(glance.level * 100) + "%" }
        LockMessages { k: root.k; anchors.verticalCenter: parent.verticalCenter }
    }
    QtObject {
        id: glance
        readonly property var dev: UPower.displayDevice
        readonly property bool battery: dev.ready && dev.isLaptopBattery
        readonly property real level: battery ? dev.percentage : 0
        readonly property bool plugged: battery && [UPowerDeviceState.FullyCharged, UPowerDeviceState.Charging, UPowerDeviceState.PendingCharge].includes(dev.state)
    }

    LockPower {
        id: power
        anchors { right: parent.right; bottom: parent.bottom; rightMargin: 28 * root.k; bottomMargin: 28 * root.k }
        k: root.k; backdrop: behind; shown: root.loginView && !root.lock.unlocking
        onRun: kind => { if (!root.lock.pseudoLock) root.lock.power(kind); open = false }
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
    Image {
        id: desk
        anchors.fill: parent; visible: false
        source: root.lock.pictures[root.screenName] ?? ""
        asynchronous: false; cache: false
        onStatusChanged: {
            if (status !== Image.Ready && status !== Image.Error) return
            root.lock.used(root.screenName)
            if (status === Image.Ready && intro.reveal === 0) { root.appear = 1; intro.start() } else root.plain()
        }
    }
    LockIntro {
        id: intro
        anchors.fill: parent
        visible: reveal < 1
        picture: desk; kind: root.lock.effect
        onFinished: desk.source = ""       // the picture of the desktop is not kept
    }
}
