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

// One lock surface per monitor, laid out and timed after ilyamiro's lock screen (serpantinum, src/quickshell/lock,
// AGPL-3.0): a big clock over the softened wallpaper. Any key or touch moves it up and brings a column with you and the
// password below it, which opens sideways into one wide panel: the weather and the computer on the left, messages and
// music on the right. Without those the computer stands on the right. Unlocking closes the sides and folds the rest away.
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
    // the column comes first, then the sides; closing is the same backwards
    property real centre: 0
    property real wings: 0
    SequentialAnimation {
        id: opening
        NumberAnimation { target: root; property: "centre"; to: 1; duration: BarStyle.ms(150); easing.type: Easing.OutBack; easing.overshoot: 1.2 }
        NumberAnimation { target: root; property: "wings"; to: 1; duration: BarStyle.ms(250); easing.type: Easing.OutBack; easing.overshoot: 1.12 }
    }
    SequentialAnimation {
        id: closing
        NumberAnimation { target: root; property: "wings"; to: 0; duration: BarStyle.ms(110); easing.type: Easing.InQuad }
        NumberAnimation { target: root; property: "centre"; to: 0; duration: BarStyle.ms(100); easing.type: Easing.InQuad }
    }

    // A fresh lock always starts on the clock.
    Connections {
        target: root.lock
        function onLockedChanged() { if (root.lock.locked) root.showClock() }
        function onRefocusRequested() { passwordInput.forceActiveFocus() }
    }

    LockBackdrop { id: wall; anchors.fill: parent; open: root.loginView; still: intro.running || root.lock.unlocking }
    ShaderEffectSource { id: behind; anchors.fill: parent; sourceItem: wall; visible: false }

    // a click does what a key does; beside the panel it closes it
    MouseArea { anchors.fill: parent; onClicked: { if (!root.loginView) root.showLogin(); else if (power.open) power.open = false; else if (passwordInput.text === "" && !root.lock.verifying) root.showClock() } }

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

    // The clock stands large on its own and moves up, smaller, to make room for the panel.
    LockClock {
        property real up: root.loginView && panel.clocked ? 1 : 0
        Behavior on up { NumberAnimation { duration: BarStyle.ms(250); easing.type: Easing.OutCubic } }
        property real gone: root.loginView && !panel.clocked ? 0 : 1
        Behavior on gone { NumberAnimation { duration: 150 } }
        readonly property real big: Math.min(1.7, root.height / 640)
        greeting: "Welcome back, " + root.userName; hello: root.hello
        x: Math.round((parent.width - width) / 2); y: Math.round(((parent.height * 0.36 - height / 2) + 20 * (1 - root.appear)) * (1 - up) + (shell.y - 40 - height / 2 - 100 * 0.8) * up)
        scale: big * (1 - up) + 0.8 * up
        opacity: root.appear * gone * (1 - root.unlockT); visible: opacity > 0.01
    }
    // the reader near the foot of the screen, while there is nothing else
    Item {
        anchors.fill: parent
        opacity: root.appear * (root.loginView ? 0 : 1) * (1 - root.unlockT) * (1 - root.hello); visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Reader { x: Math.round((parent.width - width) / 2); y: Math.round(parent.height * 0.92 - 49) }
    }
    component Reader: FingerReader {
        readonly property string st: root.lock.fingerprint
        property string last: "ready"
        onStChanged: if (st !== "") last = st
        opacity: st === "" ? 0 : 1; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 250 } }
        look: Config.options?.bars?.lock?.finger ?? "classic"
        mood: last; misses: root.lock.misses; allowed: root.lock.maxMisses
        label: last === "off" ? "Use your password" : last === "miss" ? "Not recognised" : last === "ok" ? "Welcome back" : "Touch the reader"
    }

    // ---------------- the panel ----------------
    // Everything in it is laid out for a panel 1280 by 566 and made smaller together on a small screen (`k`).
    QtObject {
        id: panel
        readonly property bool reads: root.lock.fingerprint !== ""
        readonly property int core: 440
        readonly property int wing: 420
        readonly property bool room: root.width >= 1100
        readonly property bool news: messages.any || song.shown
        readonly property bool halves: !news && left.sky2 && left.machine2          // nothing new: the weather left, the computer right
        readonly property bool hasLeft: (left.sky2 || left.machine2) && room
        readonly property bool hasRight: (news || halves) && room
        readonly property int full: core + (hasLeft ? wing : 0) + (hasRight ? wing : 0)
        readonly property int high: news && room ? 566 : 420
        readonly property bool clocked: root.height >= 700
        readonly property int head: clocked ? 176 : 0                               // the clock above it
        readonly property real k: Math.min(1, (root.width - (root.width < 1500 ? 164 : 48)) / full, (root.height - 48 - head) / high)
        // unlocking: the sides close first, then the column folds away
        readonly property real shut: { const x = Math.min(1, root.unlockT / 0.35); return x * x }
        readonly property real fold: { const x = Math.max(0, (root.unlockT - 0.3) / 0.7); return 2.3 * x * x * x - 1.3 * x * x }
        readonly property real open: root.wings * (1 - shut)
        // a song that begins while this is open moves the others over
        property real leftW: hasLeft ? wing : 0
        property real rightW: hasRight ? wing : 0
        Behavior on leftW { enabled: root.wings > 0.9; NumberAnimation { duration: BarStyle.motionSlow; easing.type: Easing.OutCubic } }
        Behavior on rightW { enabled: root.wings > 0.9; NumberAnimation { duration: BarStyle.motionSlow; easing.type: Easing.OutCubic } }
        property real rise: root.loginView ? 0 : 90
        Behavior on rise { NumberAnimation { duration: BarStyle.ms(250); easing.type: Easing.OutCubic } }
    }
    Item {
        id: shell
        width: (panel.core + (panel.leftW + panel.rightW) * panel.open) * panel.k; height: panel.high * panel.k
        x: (root.width - width) / 2; y: Math.round((root.height - panel.high * panel.k + panel.head) / 2 + panel.rise)
        opacity: Math.max(0, Math.min(1, root.centre)) * (1 - Math.max(0, (root.unlockT - 0.7) / 0.3)); visible: opacity > 0.01
        scale: (0.92 + 0.08 * root.centre) * Math.max(0, 1 - panel.fold)
        GlassPane { anchors.fill: parent; radius: BarStyle.radiusPane; backdrop: behind; frost: 7; color: BarStyle.glass; origin: Qt.point(shell.x, shell.y) }
        MouseArea { anchors.fill: parent }

        Item {
            anchors.fill: parent; clip: panel.open < 0.999
            Item {
                id: board
                width: panel.leftW + panel.core + panel.rightW; height: panel.high
                scale: panel.k; transformOrigin: Item.TopLeft
                x: -panel.leftW * (1 - panel.open) * panel.k

                LockSide { id: left; only: panel.halves ? "sky" : ""; readonly property bool sky2: Weather.enabled && (opts?.weather ?? true); readonly property bool machine2: opts?.system ?? true; awake: root.wings > 0.5 && panel.hasLeft; visible: panel.leftW > 0 && panel.open > 0; opacity: Math.min(1, panel.open); x: panel.leftW - panel.wing + 20; y: 20; width: 380; height: parent.height - 40 }
                Item {
                    id: right
                    readonly property int gap: 8
                    visible: panel.rightW > 0 && panel.open > 0; opacity: Math.min(1, panel.open)
                    x: panel.leftW + panel.core + (panel.halves ? 20 : 0); y: 20; width: 400; height: parent.height - 40
                    LockSide { only: "machine"; visible: panel.halves; awake: root.wings > 0.5 && panel.halves && panel.room; anchors { fill: parent; rightMargin: 20 } }
                    Rectangle {
                        id: post; visible: messages.any; width: parent.width; height: song.shown ? parent.height - 96 - right.gap : parent.height; radius: BarStyle.radiusLarge; color: BarStyle.card
                        LockMessages { id: messages; anchors { fill: parent; margins: 18 } }
                    }
                    Rectangle {
                        id: songCard
                        visible: song.shown; anchors.bottom: parent.bottom; width: parent.width; height: messages.any ? parent.height - post.height - right.gap : parent.height; radius: BarStyle.radiusLarge; color: BarStyle.card
                        LockMusic { id: song; tall: songCard.height > 230; anchors { fill: parent; margins: tall ? 22 : 14 } points: root.lock.visualizerPoints; stage: songCard; corners: BarStyle.radiusLarge }
                    }
                }

                Item {
                    id: middle
                    x: panel.leftW; width: panel.core; height: parent.height
                    readonly property int down: Math.round((height - 350) / 2)          // you, the password and the line below it, in the middle
                    LockAvatar {
                        id: avatar
                        anchors.horizontalCenter: parent.horizontalCenter; y: middle.down + 16
                        size: 150
                    }
                    BarText {
                        id: names
                        anchors.horizontalCenter: parent.horizontalCenter; y: middle.down + 200; width: Math.min(implicitWidth, 380); elide: Text.ElideRight; textFormat: Text.PlainText
                        text: root.userName; font.pixelSize: BarStyle.px(24); font.weight: Font.Bold
                    }
        Item {
            id: fieldWrap
            x: 30; y: middle.down + 248; width: 380; height: 48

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

            Rectangle { anchors.fill: parent; radius: BarStyle.radiusMedium; opacity: fieldWrap.chrome; color: root.lock.failed ? Qt.alpha(BarStyle.danger, 0.2) : BarStyle.card; Behavior on color { ColorAnimation { duration: 140 } } }
            // a light along its foot while the password is checked
            Item {
                x: BarStyle.radiusMedium; y: parent.height - 3; width: parent.width - 2 * x; height: 3; clip: true
                opacity: root.lock.verifying || root.lock.unlocking ? fieldWrap.chrome : 0; Behavior on opacity { NumberAnimation { duration: 140 } }
                Rectangle {
                    property real run: 0
                    NumberAnimation on run { running: root.lock.verifying; from: 0; to: 1; duration: 1000; loops: Animation.Infinite; easing.type: Easing.InOutSine }
                    readonly property bool full: root.lock.unlocking
                    width: parent.width * (full ? 1 : 0.36); height: 3; radius: 1.5; color: full ? BarStyle.success : BarStyle.accent; x: full ? 0 : -width + (parent.width + width) * run
                }
            }

            // The lock: a press opens it and shows the password; it turns while the password is checked.
            Rectangle {
                id: lockBox
                readonly property color state: root.lock.failed ? BarStyle.danger : root.lock.unlocking ? BarStyle.success : root.lock.verifying ? BarStyle.accent : BarStyle.subtext
                readonly property bool calm: !root.lock.failed && !root.lock.unlocking && !root.lock.verifying
                x: 6; y: 6; width: 36; height: 36; radius: Math.max(4, BarStyle.radiusMedium - 4); opacity: fieldWrap.chrome
                color: calm ? BarStyle.cardHigh : Qt.alpha(state, 0.16)
                BarIcon {
                    id: lockGlyph
                    anchors.centerIn: parent; name: fieldWrap.showPassword || root.lock.unlocking ? "lock_open" : "lock"; size: 22; fill: 1; color: lockBox.state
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
                anchors.leftMargin: 46
                anchors.rightMargin: 46
                horizontalAlignment: TextInput.AlignHCenter
                cursorVisible: false
                cursorDelegate: Item {}
                verticalAlignment: TextInput.AlignVCenter
                echoMode: fieldWrap.showPassword ? TextInput.Normal : TextInput.Password
                color: fieldWrap.showPassword ? root.fg : "transparent"
                selectionColor: root.accent
                font.family: Appearance.font.family.expressive
                font.pixelSize: 14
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

                BarText {
                    anchors.centerIn: parent; text: "Password"; font.pixelSize: 14; color: BarStyle.subtext
                    visible: opacity > 0; opacity: root.shownLength === 0 ? 0.6 : 0
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                }
            }

            // outside the TextInput (which clips): tall, so the shapes can fall past the pill
            PasswordChars {
                // in the middle of the field, however long the password is
                width: Math.min(fieldWrap.width - 92, root.shownLength * 21 + 5)
                x: (fieldWrap.width - width) / 2; y: (fieldWrap.height - height) / 2
                height: 180
                state: root.authState
                visible: !fieldWrap.showPassword && root.shownLength > 0
                length: root.shownLength
            }

            Rectangle {
                id: submitBtn
                readonly property bool busy: root.lock.verifying || root.lock.unlocking
                x: parent.width - 42; y: 6; width: 36; height: 36; radius: lockBox.radius
                color: root.lock.unlocking ? BarStyle.success : root.lock.failed ? BarStyle.danger : press.pressed ? Qt.darker(root.accent, 1.12) : over.hovered ? Qt.lighter(root.accent, 1.12) : root.accent
                Behavior on color { ColorAnimation { duration: 150 } }
                opacity: (busy ? 0.5 : 1) * fieldWrap.chrome
                scale: busy ? 1 : press.pressed ? 1.08 : over.hovered ? 1.04 : 1
                Behavior on scale { NumberAnimation { duration: 250; easing.type: Easing.OutQuint } }
                BarIcon {
                    id: chevron
                    anchors.centerIn: parent; name: "chevron_right"; size: 24; color: BarStyle.inkOnAccent
                    NumberAnimation { id: chevronTurn; target: chevron; property: "rotation"; from: 0; to: 360; duration: 400; easing.type: Easing.OutCubic }
                }
                HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
                MouseArea { id: press; anchors.fill: parent; enabled: !submitBtn.busy; onClicked: { chevronTurn.restart(); passwordInput.accepted() } }
            }
        }

                    // one line for all there is to say
                    Row {
                        id: tell
                        readonly property string st: root.lock.fingerprint
                        readonly property bool bad: root.lock.failed || st === "miss"
                        readonly property color ink: bad ? BarStyle.danger : root.capsLock || root.lock.unlocking ? BarStyle.accent : BarStyle.subtext
                        anchors.horizontalCenter: parent.horizontalCenter; y: middle.down + 310; height: 40; spacing: 8
                        BarIcon {
                            anchors.verticalCenter: parent.verticalCenter; size: 20; fill: 1; color: tell.ink
                            name: root.lock.unlocking ? "lock_open" : root.lock.verifying ? "hourglass_empty" : tell.bad ? "error" : root.capsLock ? "keyboard_capslock" : tell.st === "ready" ? "fingerprint" : "lock"
                        }
                        BarText {
                            anchors.verticalCenter: parent.verticalCenter; color: tell.ink; font.weight: Font.Medium
                            text: root.lock.unlocking ? "Welcome back" : root.lock.verifying ? (root.slowCheck ? "Still checking" : "Checking") : root.lock.failed ? (root.lock.failCount >= 3 ? "Wrong " + root.lock.failCount + " times" : "Wrong password")
                                : tell.st === "miss" ? "That finger is not known" : root.capsLock ? "Caps Lock is on" : tell.st === "ready" ? "Touch the reader or type your password" : tell.st === "off" ? "Use your password" : "Type your password"
                        }
                    }
                    Row {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 20 } spacing: 8; visible: panel.high > 500
                        Chip { visible: NiriService.keyboardLayoutNames.length > 1; icon: "keyboard"; text: String(NiriService.keyboardLayoutNames[NiriService.currentKeyboardLayoutIndex] ?? "").slice(0, 2).toUpperCase() }
                        Chip { visible: glance.battery; icon: glance.plugged ? "battery_charging_full" : glance.level < 0.2 ? "battery_alert" : "battery_full"; text: Math.round(glance.level * 100) + "%"; ink: !glance.plugged && glance.level < 0.2 ? BarStyle.danger : BarStyle.text }
                    }
                }
            }
        }
    }
    component Chip: Rectangle {
        id: chip
        property string icon
        property string text
        property color ink: BarStyle.text
            width: words.width + 24; height: 32; radius: BarStyle.radiusMedium; color: BarStyle.card
        Row {
            id: words
            anchors.centerIn: parent; spacing: 8
            BarIcon { anchors.verticalCenter: parent.verticalCenter; name: chip.icon; size: 16; fill: 1; color: chip.ink }
            BarText { anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; text: chip.text; color: chip.ink; font.pixelSize: 13; font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
        }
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
        anchors { right: parent.right; bottom: parent.bottom; rightMargin: 20; bottomMargin: 16 }
        backdrop: behind; shown: root.loginView && !root.lock.unlocking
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
        readonly property color tone: root.accent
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
